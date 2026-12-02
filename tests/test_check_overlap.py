#!/usr/bin/env python3
"""Two packages that own one file fail the release (sunshine-base 0.9-8 shipped files of sunshine-plasma-theme)."""
import pathlib
import subprocess
import sys
import tempfile
import unittest

SCRIPTS = pathlib.Path(__file__).resolve().parent.parent / "scripts"
THEME = "usr/share/plasma/desktoptheme/Sunshine/metadata.json"


class Overlap(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.t = pathlib.Path(tmp.name)

    def package(self, name, files, extra=""):
        root = self.t / name
        for f in files:
            (root / f).parent.mkdir(parents=True, exist_ok=True)
            (root / f).write_text(name)
        (root / ".PKGINFO").write_text(f"pkgname = {name}\n{extra}")
        out = self.t / f"{name}-1-1-any.pkg.tar.zst"
        subprocess.run(["bsdtar", "--zstd", "-cf", str(out), "-C", str(root), ".PKGINFO", "usr"], check=True)
        return str(out)

    def check(self, *packages):
        return subprocess.run([sys.executable, str(SCRIPTS / "check-overlap.py"), *packages], capture_output=True, text=True, timeout=30)

    def test_a_shared_file_fails_and_is_named(self):
        r = self.check(self.package("sunshine-base", [THEME, "usr/bin/sunshine-doctor"]), self.package("sunshine-plasma-theme", [THEME]))
        self.assertEqual(r.returncode, 1)
        self.assertIn("sunshine-base and sunshine-plasma-theme", r.stderr)
        self.assertIn(THEME, r.stderr)

    def test_shared_directories_are_fine(self):
        r = self.check(self.package("a", ["usr/share/x/a"]), self.package("b", ["usr/share/x/b"]))
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_declared_conflicts_may_share_files(self):
        r = self.check(self.package("engine", ["usr/bin/e"], "conflict = old-engine\n"),
                       self.package("old-engine-git", ["usr/bin/e"], "provides = old-engine=1\n"))
        self.assertEqual(r.returncode, 0, r.stderr)

    def test_the_release_script_runs_it(self):
        self.assertIn('check-overlap.py" "$work"/*.pkg.tar.zst || die', (SCRIPTS / "release-channels.sh").read_text())


if __name__ == "__main__":
    unittest.main()
