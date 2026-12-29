#!/usr/bin/env python3
"""check-channels.sh on fixture checkouts: the recipes in SunshineOS pkgs/ follow their own repositories, retired keys are refused."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
URL = "https://example.invalid/repo"
KEY = "A" * 40
OLD = "2FEC611A7F97ED9A37294C90D16F3BE763A4B6BE"


class CheckChannels(unittest.TestCase):
    def setUp(self):
        d = tempfile.TemporaryDirectory()
        self.addCleanup(d.cleanup)
        self.t = pathlib.Path(d.name)
        for name in ("check-channels.sh", "channel-env.sh"):
            (self.t / "repo/scripts").mkdir(parents=True, exist_ok=True)
            shutil.copy2(REPO / "scripts" / name, self.t / "repo/scripts" / name)
        self.write("repo/overlay/usr/bin/sunshine-converge", f"REPO_URL=${{SUNSHINE_REPO_URL:-{URL}}}\nREPO_KEY={KEY}\n")
        self.write("repo/README.md", f"Server = {URL}\n")
        self.write("keyring/release/lib.sh", f"channel() {{ echo {URL}; }}\npinned_keys() {{ echo {KEY}; }}\n")
        for path, text in (("PKGBUILD", "keyring\n"), ("sunshine-keyring.install", "install\n")):
            self.write(f"keyring/{path}", text)
            self.write(f"os/pkgs/sunshine-keyring/{path}", text)
        self.write("repo-keys/PKGBUILD", "keys\n")
        self.write("os/pkgs/repo-keys/PKGBUILD", "keys\n")
        self.write("os/profile/airootfs/etc/pacman.conf", f"[sunshine]\nServer = {URL}\n")
        self.write("os/profile/packages.x86_64", "repo-keys\nsunshine-keyring\n")

    def write(self, name, text):
        p = self.t / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)

    def check(self):
        for repo in ("repo", "os"):
            subprocess.run(["git", "init", "-q", str(self.t / repo)], check=True)
            subprocess.run(["git", "-C", str(self.t / repo), "add", "-A"], check=True)
        env = {"PATH": "/usr/bin:/bin", "SUNSHINE_KEYRING_SRC": str(self.t / "keyring")}
        return subprocess.run(["bash", str(self.t / "repo/scripts/check-channels.sh"), str(self.t / "os")],
                              env=env, capture_output=True, text=True, timeout=30)

    def assert_fails(self, message):
        r = self.check()
        self.assertEqual(r.returncode, 1, r.stdout + r.stderr)
        self.assertIn(message, r.stdout)

    def test_agreeing_checkouts_pass(self):
        r = self.check()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_a_drifted_recipe_is_refused(self):
        self.write("os/pkgs/repo-keys/PKGBUILD", "other\n")
        self.assert_fails("pkgs/repo-keys/PKGBUILD differs")

    def test_a_missing_checkout_is_refused(self):
        shutil.rmtree(self.t / "repo-keys")
        self.assert_fails("pkgs/repo-keys/PKGBUILD differs")

    def test_a_retired_key_in_the_sources_is_refused(self):
        self.write("os/pkgs/sunshine-update/engine/src/trust.py", f'KEY = "{OLD}"\n')
        self.assert_fails("retired key")

    def test_the_engines_historic_fixtures_are_allowed(self):
        self.write("os/pkgs/sunshine-update/engine/tests/test_trust.py", f'OLD = "{OLD}"\n')
        r = self.check()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_the_testing_repository_must_name_a_pinned_key(self):
        toml = 'always_on = []\n[[repo]]\nid = "testing"\nneeds_key_fingerprint = "%s"\n'
        self.write("os/overlay/system/usr/share/sunshine/repos.toml", toml % KEY)
        self.write("keyring/release/lib.sh", f"channel() {{ echo {URL}/repo-2026d; }}\npinned_keys() {{ echo {KEY}; }}\n")
        self.write("repo/README.md", f"Server = {URL}/repo-2026d\n")
        self.write("repo/overlay/usr/bin/sunshine-converge", f"REPO_URL=${{SUNSHINE_REPO_URL:-{URL}/repo-2026d}}\nREPO_KEY={KEY}\n")
        self.write("os/profile/airootfs/etc/pacman.conf", f"[sunshine]\nServer = {URL}/repo-2026d\n")
        r = self.check()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.write("os/overlay/system/usr/share/sunshine/repos.toml", toml % ("B" * 40))
        self.assert_fails("which is not pinned")


if __name__ == "__main__":
    unittest.main()
