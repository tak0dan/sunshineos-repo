#!/usr/bin/env python3
"""sunshine-converge: which systems are accepted, the record made before the first change and --undo, the safe GRUB menu rebuild,
the care framework step. Stubs and a fake root only (no network, no real pacman, no systemd)."""
import pathlib
import stat
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import test_converge_options as base  # noqa: E402

MKCONFIG = '#!/bin/sh\n[ "$1" = -o ] && cat "$MKOUT" > "$2"\n'
CHECK = '#!/bin/sh\ngrep -q BROKEN "$1" && exit 1\nexit 0\n'
OLD_CFG = "menuentry 'Arch Linux' {\n}\nmenuentry 'Windows Boot Manager (on /dev/sda1)' {\n}\n"
NEW_CFG = "menuentry 'Sunshine OS' {\n}\nmenuentry 'Windows Boot Manager (on /dev/sda1)' {\n}\nmenuentry 'Power off' {\n}\n"
IDENT = "#!/bin/sh\necho \"identity $*\" >> $FAKE/calls\n[ \"$1\" = check ] && exit 1\nexit 0\n"
SELFHEAL = "#!/bin/sh\necho \"selfheal $*\" >> $FAKE/calls\n[ -e $FAKE/selfheal-bad ] && [ \"$1\" = verify ] && exit 1\nexit ${SELFHEAL_RC:-0}\n"
CARE = "#!/bin/sh\necho \"care $*\" >> $FAKE/calls\n[ -e $FAKE/care-bad ] && exit 1\nexit 0\n"


class System(unittest.TestCase):
    setUp = base.Converge.setUp
    script = base.Converge.script
    run_converge = base.Converge.run_converge
    calls = base.Converge.calls

    def os_release(self, text):
        (self.root / "etc/os-release").write_text(text)

    def test_arch_endeavouros_cachyos_are_accepted(self):
        for rel in ("ID=arch\n", "ID=endeavouros\nID_LIKE=arch\n", "ID=cachyos\nID_LIKE=arch\n"):
            self.os_release(rel)
            r = self.run_converge(loop=False)
            self.assertIn(r.returncode, (0, 1), (rel, r.stdout))
            self.assertNotIn("refused", r.stdout)

    def test_garuda_needs_the_flag_manjaro_steamos_artix_never(self):
        self.os_release("ID=garuda\nID_LIKE=arch\nPRETTY_NAME=Garuda\n")
        r = self.run_converge()
        self.assertEqual(r.returncode, 2); self.assertIn("--force-derivative", r.stdout)
        self.assertEqual(self.calls(), "")
        self.assertEqual(self.run_converge("--force-derivative", loop=False).returncode, 1)
        for rel, word in (("ID=manjaro\nID_LIKE=arch\n", "Manjaro"), ("ID=steamos\nID_LIKE=arch\n", "SteamOS"),
                          ("ID=artix\nID_LIKE=arch\n", "Artix"), ("ID=ubuntu\nID_LIKE=debian\n", "not an Arch based")):
            self.os_release(rel)
            before = self.conf.read_text()
            r = self.run_converge("--force-derivative")
            self.assertEqual(r.returncode, 2, rel); self.assertIn("refused" if "not an" not in word else word, r.stdout)
            self.assertEqual(self.conf.read_text(), before)

    def test_record_before_the_first_change_and_undo(self):
        (self.root / "usr/lib").mkdir(parents=True)
        (self.root / "usr/lib/os-release").write_text("ID=arch\nNAME=Arch\n")
        original = self.conf.read_text()
        r = self.run_converge()
        pre = self.root / "var/lib/sunshine/pre-conversion"
        self.assertTrue((pre / "done").exists(), r.stdout)
        self.assertEqual((pre / "files/etc/pacman.conf").read_text(), original)
        self.assertTrue((pre / "RESTORE.txt").exists())
        self.assertNotEqual(self.conf.read_text(), original)          # [sunshine] was added after the record
        (self.root / "usr/lib/os-release").write_text("ID=sunshine\n")
        r = self.run_converge("--undo", loop=False)
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(self.conf.read_text(), original)
        self.assertEqual((self.root / "usr/lib/os-release").read_text(), "ID=arch\nNAME=Arch\n")
        self.assertIn("packages stay installed", r.stdout)

    def test_the_record_is_made_once(self):
        self.run_converge()
        pre = self.root / "var/lib/sunshine/pre-conversion"
        (pre / "files/etc/pacman.conf").write_text("marker")
        self.run_converge()
        self.assertEqual((pre / "files/etc/pacman.conf").read_text(), "marker")

    def test_undo_without_record_changes_nothing(self):
        r = self.run_converge("--undo", loop=False)
        self.assertEqual(r.returncode, 2); self.assertIn("no record", r.stdout)

    # ---- the boot menu
    def boot(self, cfg_old=OLD_CFG, new=NEW_CFG, extra=()):
        self.script(self.bin / "mkconfig", MKCONFIG); self.script(self.bin / "check", CHECK)
        self.script(self.bin / "sunshine-identity", IDENT)
        (self.root / "boot/grub").mkdir(parents=True)
        (self.root / "boot/grub/grub.cfg").write_text(cfg_old)
        (self.tmp / "mkout").write_text(new)
        self.env.update(MKOUT=str(self.tmp / "mkout"), SUNSHINE_MKCONFIG=str(self.bin / "mkconfig"),
                        SUNSHINE_SCRIPT_CHECK=str(self.bin / "check"), SUNSHINE_IDENTITY=str(self.bin / "sunshine-identity"))
        return self.run_converge("--convert", *extra)

    def test_grub_menu_is_rebuilt_with_backup_and_is_a_no_op_the_second_time(self):
        r = self.boot()
        cfg = self.root / "boot/grub/grub.cfg"
        self.assertEqual(cfg.read_text(), NEW_CFG, r.stdout)
        self.assertEqual((self.root / "boot/grub/grub.cfg.pre-sunshine").read_text(), OLD_CFG)
        self.assertEqual((self.root / "var/lib/sunshine/pre-conversion/files/boot/grub/grub.cfg").read_text(), OLD_CFG)
        self.assertIn("GRUB menu is current", self.run_converge("--convert").stdout)

    def test_grub_menu_that_fails_the_check_is_not_installed(self):
        r = self.boot(new=NEW_CFG + "BROKEN\n")
        self.assertEqual((self.root / "boot/grub/grub.cfg").read_text(), OLD_CFG)
        self.assertEqual(r.returncode, 2); self.assertIn("grub-script-check", r.stdout)

    def test_grub_menu_that_would_drop_windows_is_not_installed(self):
        r = self.boot(new="menuentry 'Sunshine OS' {\n}\n")
        self.assertEqual((self.root / "boot/grub/grub.cfg").read_text(), OLD_CFG)
        self.assertEqual(r.returncode, 2); self.assertIn("other systems", r.stdout); self.assertIn("os-prober", r.stdout)

    def test_no_boot_and_other_boot_loaders_are_left_alone(self):
        r = self.boot(extra=("--no-boot",))
        self.assertEqual((self.root / "boot/grub/grub.cfg").read_text(), OLD_CFG); self.assertIn("--no-boot", r.stdout)
        (self.root / "boot/grub/grub.cfg").unlink()
        (self.root / "boot/loader/entries").mkdir(parents=True)
        r = self.run_converge("--convert")
        self.assertIn("systemd-boot", r.stdout); self.assertFalse((self.root / "boot/grub/grub.cfg").exists())

    # ---- the framework
    def test_framework_steps_are_reported_not_faked_and_checked_when_present(self):
        r = self.run_converge()
        self.assertIn("sunshine-selfheal is not installed", r.stdout)
        self.script(self.bin / "selfheal", SELFHEAL); self.script(self.bin / "care", CARE)
        self.env.update(SUNSHINE_SELFHEAL=str(self.bin / "selfheal"), SUNSHINE_CARE=str(self.bin / "care"))
        r = self.run_converge()
        self.assertIn("framework files are intact", r.stdout); self.assertIn("sunshine-care check: clean", r.stdout)
        (self.fake / "care-bad").write_text("")
        r = self.run_converge()
        self.assertEqual(r.returncode, 2); self.assertIn("sunshine-care check reports", r.stdout)
        (self.fake / "care-bad").unlink(); (self.fake / "selfheal-bad").write_text("")
        r = self.run_converge()
        self.assertEqual(r.returncode, 2); self.assertIn("selfheal verify still reports", r.stdout)
        self.assertIn("selfheal repair", self.calls())

    def test_channel_is_pinned_to_the_signing_key_fingerprint(self):
        src = base.CONVERGE.read_text()
        self.assertIn("probe_channel", src); self.assertIn('list-keys "$REPO_KEY"', src)
        self.assertNotIn("TrustAll", src.replace("grep -qE '^SigLevel.*TrustAll'", ""))
        self.assertIn("PackageRequired DatabaseOptional", src)


if __name__ == "__main__":
    unittest.main()
