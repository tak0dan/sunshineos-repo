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
            w, keep, blocked = self.m.plan(self.db, apps, lambda n: '1.26b-1')
            self.assertEqual((w, blocked), (['sunshine-app-zen'], [])); self.assertIn('zen-browser-bin', keep)
            self.assertEqual(self.m.plan(self.db, apps, lambda n: None)[0], ['sunshine-app-zen'])          # not in a repository: AUR
        with mock.patch.object(self.m.subprocess, 'check_output', return_value='-1\n'):
            w, keep, blocked = self.m.plan(self.db, apps, lambda n: '2.0-1')
            self.assertEqual(w, []); self.assertIn('older than the 2.0-1', blocked[0])

    def test_wrapper_stays_without_its_upstream_or_with_another_install_script(self):
        apps = self.wrapper_with_install()
        w, _, blocked = self.m.plan(self.db, apps, lambda n: None)
        self.assertEqual(w, []); self.assertIn('is not installed', blocked[0])
        self.pkg('zen-browser-bin', '1-1')
        (self.db / 'sunshine-app-zen-1-1' / 'install').write_text('post_install() { rm -rf /home; }\n')
        w, _, blocked = self.m.plan(self.db, apps, lambda n: None)
        self.assertEqual(w, []); self.assertIn('has an install script', blocked[0])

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
