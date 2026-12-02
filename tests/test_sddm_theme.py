#!/usr/bin/env python3
"""sunshine-converge selects the Sunshine SDDM theme in a drop-in, backs up another choice and changes nothing else."""
import pathlib
import shutil
import subprocess
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
CONVERGE = REPO / "overlay/usr/bin/sunshine-converge"
HELPER = REPO / "overlay/usr/bin/sunshine-sddm-theme"
DROPIN = pathlib.Path("etc/sddm.conf.d/zz-sunshine-theme.conf")
EXPECTED = "[Theme]\nCurrent=sunshine-sunrise\n"


class ConvergeTheme(unittest.TestCase):
    def setUp(self):
        self.root = pathlib.Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.root)
        self.write("usr/share/sddm/themes/sunshine-sunrise/Main.qml", "")

    def path(self, name):
        return self.root / name

    def write(self, name, text):
        p = self.path(name)
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
        return p

    def converge(self, *args):
        return subprocess.run(["bash", str(CONVERGE), "--theme-only", "--root", str(self.root), *args],
                              capture_output=True, text=True, timeout=20)

    def helper(self, *args):
        return subprocess.run(["bash", str(HELPER), "--root", str(self.root), *args],
                              capture_output=True, text=True, timeout=20)

    def test_converge_selects_the_theme_and_keeps_other_settings(self):
        original = "[Theme]\nCurrent=breeze\n\n[Autologin]\nUser=alice\nSession=plasma\n"
        user = self.write("etc/sddm.conf.d/50-user.conf", original)
        autologin = self.write("etc/sddm.conf.d/10-autologin.conf", "[Autologin]\nUser=alice\n")
        r = self.converge()
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.path(DROPIN).read_text(), EXPECTED)
        self.assertEqual(user.read_text(), original)
        self.assertEqual(self.path(str(user) + ".pre-sunshine").read_text(), original)
        self.assertEqual(autologin.read_text(), "[Autologin]\nUser=alice\n")

    def test_converge_is_idempotent_and_undoable(self):
        original = "[Theme]\nCurrent=breeze\n[Autologin]\nUser=alice\n"
        target = self.write(DROPIN, original)
        self.assertEqual(self.converge().returncode, 0)
        self.assertEqual(self.path(DROPIN).read_text().splitlines()[0], "[Theme]")
        self.assertIn("Current=sunshine-sunrise", self.path(DROPIN).read_text())
        before = (self.path(DROPIN).read_text(), self.path(DROPIN).stat().st_mtime_ns)
        second = self.converge()
        self.assertEqual(second.returncode, 0, second.stdout + second.stderr)
        self.assertEqual((self.path(DROPIN).read_text(), self.path(DROPIN).stat().st_mtime_ns), before)
        undo = self.helper("undo")
        self.assertEqual(undo.returncode, 0, undo.stdout + undo.stderr)
        self.assertEqual(target.read_text(), original)

    def test_an_empty_root_means_the_real_system(self):
        r = subprocess.run(["bash", str(HELPER), "--root", "", "--help"], capture_output=True, text=True, timeout=20)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)

    def test_converge_without_a_root_passes_none_on(self):
        self.write("bin/id", "#!/bin/sh\necho 0\n").chmod(0o755)          # no sudo: only the stub helper runs
        stub = self.write("theme", '#!/bin/sh\necho "$@"\n')
        stub.chmod(0o755)
        env = {"PATH": f"{self.root}/bin:/usr/bin:/bin", "SUNSHINE_SDDM_THEME": str(stub)}
        r = subprocess.run(["bash", str(CONVERGE), "--theme-only"], capture_output=True, text=True, timeout=20, env=env)
        self.assertEqual((r.returncode, r.stdout), (0, "apply\n"), r.stderr)

    def test_dry_run_does_not_create_the_drop_in(self):
        r = self.converge("--dry-run")
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertFalse(self.path(DROPIN).exists())


if __name__ == "__main__":
    unittest.main()
