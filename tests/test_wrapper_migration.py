#!/usr/bin/env python3
"""Safety decisions use pacman's actual local-database format, without invoking pacman."""
import importlib.machinery
import importlib.util
import pathlib
import tempfile
import unittest

HELPER = pathlib.Path(__file__).resolve().parents[1] / 'overlay/usr/lib/sunshine/migrate-wrappers'


def load_helper():
    loader = importlib.machinery.SourceFileLoader('migration', str(HELPER))
    spec = importlib.util.spec_from_loader(loader.name, loader)
    module = importlib.util.module_from_spec(spec)
    loader.exec_module(module)
    return module


class Migration(unittest.TestCase):
    def setUp(self):
        self.m = load_helper()
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.db = pathlib.Path(self.tmp.name)

    def pkg(self, name, version='1-1', depends=(), provides=(), files=()):
        path = self.db / f'{name}-{version}'
        path.mkdir()
        fields = {'NAME': [name], 'VERSION': [version], 'DEPENDS': depends, 'PROVIDES': provides}
        (path / 'desc').write_text(''.join(f'%{key}%\n' + '\n'.join(values) + '\n\n' for key, values in fields.items()))
        (path / 'files').write_text('%FILES%\n' + '\n'.join(files) + '\n\n')

    def test_a_wrapper_left_installed_does_not_fail_the_update_check(self):
        from unittest import mock
        self.pkg('sunshine-app-zen')
        (self.db / 'sunshine-app-zen-1-1' / 'install').write_text('')
        self.m.PENDING = pathlib.Path(self.tmp.name) / 'pending'; self.m.PENDING.touch()
        with mock.patch.object(self.m.subprocess, 'check_output', return_value=self.tmp.name + '\n'), \
             mock.patch.object(self.m.pathlib.Path, 'exists', lambda p: p == self.m.PENDING), \
             mock.patch.object(self.m, 'plan', return_value=([], [], ['sunshine-app-zen: has an install script; left installed'])):
            self.assertEqual(self.m.main([]), 0)
        self.assertFalse(self.m.PENDING.exists())

    def wrapper_with_install(self, script=None):
        self.pkg('sunshine-base'); self.pkg('sunshine-app-zen', depends=['sunshine-base'], files=['usr/share/sunshine/apps.d/zen.json'])
        (self.db / 'sunshine-app-zen-1-1' / 'install').write_text(
            script or 'post_install() {\n  mkdir -p /var/lib/sunshine/pending\n  : > /var/lib/sunshine/pending/zen\n}\n')
        other = tempfile.TemporaryDirectory(); self.addCleanup(other.cleanup); apps = pathlib.Path(other.name)
        (apps / 'zen.json').write_text('{"id": "zen", "aur": ["zen-browser-bin"]}')
        return apps

    def test_wrapper_is_retired_when_its_upstream_is_installed_and_not_older_than_offered(self):
        apps = self.wrapper_with_install(); self.pkg('zen-browser-bin', '1.26b-1')
        from unittest import mock
        with mock.patch.object(self.m.subprocess, 'check_output', return_value='0\n'):
            queued = []
            w, keep, blocked = self.m.plan(self.db, apps, lambda n: '1.26b-1', catalogue=None, apps_json=None, queue=queued)
            self.assertEqual((w, blocked, queued), (['sunshine-app-zen'], [], [])); self.assertIn('zen-browser-bin', keep)
            self.assertEqual(self.m.plan(self.db, apps, lambda n: None, catalogue=None, apps_json=None)[0], ['sunshine-app-zen'])   # AUR
        with mock.patch.object(self.m.subprocess, 'check_output', return_value='-1\n'):
            w, keep, blocked = self.m.plan(self.db, apps, lambda n: '2.0-1', catalogue=None, apps_json=None)
            self.assertEqual(w, []); self.assertIn('older than the 2.0-1', blocked[0])

    def test_wrapper_is_retired_and_queued_when_its_upstream_is_missing(self):
        apps = self.wrapper_with_install()
        queued = []
        w, keep, blocked = self.m.plan(self.db, apps, lambda n: None, catalogue=None, apps_json=None, queue=queued)
        self.assertEqual((w, blocked, queued), (['sunshine-app-zen'], [], ['zen']))
        self.pkg('zen-browser-bin', '1-1')
        (self.db / 'sunshine-app-zen-1-1' / 'install').write_text('post_install() { rm -rf /home; }\n')
        w, _, blocked = self.m.plan(self.db, apps, lambda n: None, catalogue=None, apps_json=None)
        self.assertEqual(w, []); self.assertIn('has an install script', blocked[0])

    def test_legacy_wrapper_manifests_map_webapps_blackarch_and_dependencies(self):
        self.pkg('sunshine-base')
        for package_name, manifest, depends in (
            ('netflix', {'id': 'netflix', 'webapp': {'url': 'https://www.netflix.com/', 'name': 'Netflix'}}, []),
            ('blackarch', {'id': 'blackarch', 'setup': 'blackarch'}, []),
            ('heroic', {'id': 'heroic', 'aur': ['heroic-games-launcher-bin']}, []),
            ('gwenview', {'id': 'gwenview', 'setup': 'default-viewer'}, ['gwenview']),
        ):
            wrapper = 'sunshine-app-' + package_name
            self.pkg(wrapper, depends=('sunshine-base', *depends),
                     files=('usr/', f'usr/share/sunshine/apps.d/{package_name}.json'))
            (self.db / f'{wrapper}-1-1' / 'install').write_text(
                'post_install() {\n  mkdir -p /var/lib/sunshine/pending\n  : > /var/lib/sunshine/pending/%s\n}\n' % package_name)
        self.pkg('gwenview', '26.12.0-1')
        apps_dir = tempfile.TemporaryDirectory(); self.addCleanup(apps_dir.cleanup); apps = pathlib.Path(apps_dir.name)
        for package_name, data in (
            ('netflix', {'id': 'netflix', 'name': 'Netflix', 'webapp': {'url': 'https://www.netflix.com/', 'name': 'Netflix'}}),
            ('blackarch', {'id': 'blackarch', 'name': 'BlackArch', 'setup': 'blackarch'}),
            ('heroic', {'id': 'heroic', 'name': 'Heroic', 'aur': ['heroic-games-launcher-bin']}),
            ('gwenview', {'id': 'gwenview', 'name': 'Gwenview', 'setup': 'default-viewer'}),
        ):
            (apps / f'{package_name}.json').write_text(__import__('json').dumps(data))
        queued = []
        w, keep, blocked = self.m.plan(self.db, apps, lambda n: None, catalogue=None, apps_json=None, queue=queued)
        self.assertEqual(w, ['sunshine-app-blackarch', 'sunshine-app-gwenview', 'sunshine-app-heroic', 'sunshine-app-netflix'])
        self.assertEqual(queued, ['blackarch', 'heroic', 'netflix'])
        self.assertIn('gwenview', keep)
        self.assertEqual(blocked, [])

    def test_current_catalogue_and_apps_json_supply_replacement_packages(self):
        self.pkg('sunshine-base'); self.pkg('sunshine-webapp-netflix', '1-1')
        for app, dep, manifest in (
            ('netflix', 'sunshine-webapp-netflix', {'id': 'netflix', 'webapp': {'url': 'https://www.netflix.com/'}}),
            ('notion', None, {'id': 'notion', 'webapp': {'url': 'https://www.notion.so/'}}),
        ):
            self.pkg('sunshine-app-' + app, depends=('sunshine-base',),
                     files=(f'usr/share/sunshine/apps.d/{app}.json',))
            (self.db / f'sunshine-app-{app}-1-1' / 'install').write_text(
                'post_install() {\n  mkdir -p /var/lib/sunshine/pending\n  : > /var/lib/sunshine/pending/%s\n}\n' % app)
        apps_dir = tempfile.TemporaryDirectory(); self.addCleanup(apps_dir.cleanup); apps = pathlib.Path(apps_dir.name)
        (apps / 'netflix.json').write_text('{"id":"netflix"}')
        cat_dir = tempfile.TemporaryDirectory(); self.addCleanup(cat_dir.cleanup)
        catalogue = pathlib.Path(cat_dir.name) / 'catalogue.toml'
        catalogue.write_text('[[app]]\nid = "netflix"\nsunshine = ["sunshine-webapp-netflix"]\n[[app]]\nid = "notion"\nsunshine = ["sunshine-webapp-notion"]\n')
        apps_json = pathlib.Path(cat_dir.name) / 'apps.json'
        apps_json.write_text('{"apps":[{"id":"netflix","packages":{"arch":["sunshine-webapp-netflix"]}},'
                             '{"id":"notion","packages":{"arch":["sunshine-webapp-notion"]}}]}')
        queued = []
        w, keep, blocked = self.m.plan(self.db, apps, lambda n: None, catalogue=catalogue, apps_json=apps_json, queue=queued)
        self.assertEqual(w, ['sunshine-app-netflix', 'sunshine-app-notion'])
        self.assertEqual(queued, ['notion'])
        self.assertIn('sunshine-webapp-netflix', keep)
        self.assertEqual(blocked, [])
        # apps.json alone (no catalogue) is enough to map packages.arch
        queued = []
        w, keep, blocked = self.m.plan(self.db, apps, lambda n: None, catalogue=None, apps_json=apps_json, queue=queued)
        self.assertEqual((w, queued, blocked), (['sunshine-app-netflix', 'sunshine-app-notion'], ['notion'], []))

    def test_selects_all_seven_legacy_desktop_markers_and_keeps_dependencies(self):
        self.pkg('sunshine-base')
        for name in ('cinnamon', 'gnome', 'i3', 'lxqt', 'mate', 'sway', 'xfce'):
            self.pkg(name + '-session')
            wrapper = 'sunshine-app-desktop-' + name
            self.pkg(wrapper, depends=(name + '-session', 'sunshine-base'),
                     files=('usr/', 'usr/share/sunshine/apps.d/desktop-' + name + '.json'))
        wrappers, keep, blocked = self.m.plan(self.db)
        self.assertEqual(len(wrappers), 7)
        self.assertEqual(set(keep), {'sunshine-base', *(name + '-session' for name in ('cinnamon', 'gnome', 'i3', 'lxqt', 'mate', 'sway', 'xfce'))})
        self.assertEqual(blocked, [])

    def test_retains_installed_provider_for_virtual_dependency(self):
        self.pkg('actual-browser', provides=('web-browser',))
        self.pkg('sunshine-app-browser', depends=('web-browser',))
        self.assertEqual(self.m.plan(self.db), (['sunshine-app-browser'], ['actual-browser'], []))

    def test_payload_and_missing_dependencies_are_never_removed(self):
        self.pkg('sunshine-app-owned', files=('usr/lib/owned/helper',))
        self.pkg('sunshine-app-missing', depends=('absent',))
        wrappers, keep, blocked = self.m.plan(self.db)
        self.assertEqual(wrappers, [])
        self.assertEqual(keep, [])
        self.assertEqual(len(blocked), 2)

    def test_unrelated_package_and_nested_wrappers(self):
        self.pkg('upstream')
        self.pkg('sunshine-appliance', files=('usr/bin/appliance',))
        self.pkg('sunshine-app-a', depends=('sunshine-app-b',))
        self.pkg('sunshine-app-b', depends=('upstream',))
        wrappers, keep, blocked = self.m.plan(self.db)
        self.assertEqual(wrappers, ['sunshine-app-a', 'sunshine-app-b'])
        self.assertEqual(keep, ['upstream'])
        self.assertEqual(blocked, [])

    def test_package_with_install_scripts_is_not_a_declarative_wrapper(self):
        self.pkg('sunshine-app-custom')
        (self.db / 'sunshine-app-custom-1-1/install').write_text('post_remove() { :; }')
        self.assertEqual(self.m.plan(self.db)[0], [])
        self.assertTrue(self.m.plan(self.db)[2])

    def test_missing_file_manifest_fails_closed(self):
        self.pkg('sunshine-app-a')
        (self.db / 'sunshine-app-a-1-1/files').unlink()
        self.assertEqual(self.m.plan(self.db)[0], [])
        self.assertTrue(self.m.plan(self.db)[2])


if __name__ == '__main__':
    unittest.main()
