#!/usr/bin/env python3
"""/usr/bin/sunshine-update belonged to sunshine-base up to 0.8; it must reach every system that gets a newer sunshine-base."""
import io
import os
import pathlib
import subprocess
import sys
import tarfile
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
# the packages sunshine-base and sunshine-update live in the SunshineOS repository (pkgs/): SUNSHINE_SRC, default the checkout next to this one
SRC = pathlib.Path(os.environ.get("SUNSHINE_SRC", REPO.parent / "SunshineOS"))


def array(package, name):
    script = f'source "$1" >/dev/null; printf "%s\\n" "${{{name}[@]}}"'
    return subprocess.run(["bash", "-c", script, "_", str(SRC / "pkgs" / package / "PKGBUILD")],
                          capture_output=True, text=True, check=True).stdout.split("\n")[:-1]


def db(path, packages):
    with tarfile.open(path, "w") as tar:
        for name, (version, depends) in packages.items():
            text = f"%FILENAME%\n{name}-{version}.pkg\n\n%NAME%\n{name}\n\n%VERSION%\n{version}\n\n"
            text += "%DEPENDS%\n" + "".join(d + "\n" for d in depends)
            data = text.encode()
            info = tarfile.TarInfo(f"{name}-{version}/desc")
            info.size = len(data)
            tar.addfile(info, io.BytesIO(data))


@unittest.skipUnless((SRC / "pkgs/sunshine-base/PKGBUILD").exists(), "needs a SunshineOS checkout (SUNSHINE_SRC)")
class Kept(unittest.TestCase):
    def test_sunshine_base_requires_the_update_command(self):
        self.assertTrue(any(d.split(">")[0] == "sunshine-update" for d in array("sunshine-base", "depends")))
        self.assertIn('"$U/usr/bin/sunshine-update"', (SRC / "tools/stage-base.sh").read_text())

    def test_the_transition_release_gets_it(self):
        with tempfile.TemporaryDirectory() as tmp:
            t = pathlib.Path(tmp)
            db(t / "old", {"sunshine-base": ("0.8-11", [])})
            db(t / "new", {"sunshine-base": ("0.9-9", array("sunshine-base", "depends")),
                           "sunshine-update": ("1.0.0-3", array("sunshine-update", "depends"))})
            r = subprocess.run([sys.executable, str(REPO / "scripts/transition-plan.py"), str(t / "old"), str(t / "old"),
                                str(t / "new"), str(t / "new"), "sunshine-base"], capture_output=True, text=True, timeout=20)
            self.assertIn("add sunshine-update-1.0.0-3.pkg", r.stdout.split("\n"), r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
