#!/usr/bin/env python3
"""scripts/release-family.sh (and release-channels.sh --repo): gentoo, nix and testing releases are built into scratch directories with a throwaway key
and a throwaway keyring checkout; the signatures verify with the public key alone, alpha rules are enforced, nothing is published (no network)."""
import os
import pathlib
import shutil
import subprocess
import tarfile
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
SCRIPTS = REPO / "scripts"
URL = "https://github.com/o/r/releases/download/repo-2026d"


def real_keyring():
    """The release library comes from the sunshine-keyring checkout (same lookup as scripts/channel-env.sh); without it the tests are skipped."""
    for c in (os.environ.get("SUNSHINE_KEYRING_SRC"), REPO / "../../newpkgs/sunshine-keyring", REPO / "../keyring", REPO / "../sunshine-keyring"):
        if c and (pathlib.Path(c) / "release/lib.sh").is_file():
            return pathlib.Path(c)
    return None


@unittest.skipUnless(real_keyring() and shutil.which("gpg") and shutil.which("bsdtar") and shutil.which("repo-add"), "needs gpg, bsdtar, repo-add and a sunshine-keyring checkout")
class Family(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.dir = pathlib.Path(tempfile.mkdtemp())
        cls.home = cls.dir / "gnupg"; cls.home.mkdir(mode=0o700)
        gpg = ["gpg", "--homedir", str(cls.home), "--batch", "--quiet"]
        subprocess.run([*gpg, "--passphrase", "", "--pinentry-mode", "loopback", "--quick-gen-key", "Test Key <t@example.invalid>", "ed25519", "sign", "never"], check=True, capture_output=True)
        out = subprocess.run([*gpg, "--with-colons", "--list-secret-keys"], check=True, capture_output=True, text=True).stdout
        cls.fpr = next(l.split(":")[9] for l in out.splitlines() if l.startswith("fpr:"))
        (cls.home / "key-fingerprint").write_text(cls.fpr)
        k = cls.dir / "keyring"
        (k / "release").mkdir(parents=True); (k / "pins").mkdir(); (k / "keyrings").mkdir()
        shutil.copy(real_keyring() / "release/lib.sh", k / "release/lib.sh")
        (k / "channels.conf").write_text(f"SUNSHINE_REPO_URL={URL}\nSUNSHINE_TOOLS_URL=https://github.com/o/t/releases/download/tools-2026d\nSUNSHINE_KEYRING=test\n")
        (k / "pins/sunshine.pins").write_text(cls.fpr + "\n")
        with open(k / "keyrings/test.gpg", "wb") as f:
            subprocess.run([*gpg, "--export", cls.fpr], check=True, stdout=f)
        cls.env = dict(os.environ, SUNSHINE_KEYRING_SRC=str(k))

    @classmethod
    def tearDownClass(cls):
        shutil.rmtree(cls.dir, ignore_errors=True)

    def setUp(self):
        self.out = pathlib.Path(tempfile.mkdtemp(dir=self.dir)) / "out"

    def run_(self, *args, script="release-family.sh"):
        return subprocess.run(["bash", str(SCRIPTS / script), *args, "--key-dir", str(self.home), "--out", str(self.out)], capture_output=True, text=True, env=self.env, timeout=120)

    def verify(self, path):
        h = pathlib.Path(tempfile.mkdtemp(dir=self.dir)); h.chmod(0o700)
        subprocess.run(["gpg", "--homedir", str(h), "--batch", "--quiet", "--import", str(self.dir / "keyring/keyrings/test.gpg")], check=True, capture_output=True)
        return subprocess.run(["gpg", "--homedir", str(h), "--batch", "--trust-model", "always", "--verify", f"{path}.sig", str(path)], capture_output=True).returncode == 0

    def package(self, name, desc, files=("usr/bin/x",)):
        root = pathlib.Path(tempfile.mkdtemp(dir=self.dir)) / name
        for f in files:
            (root / f).parent.mkdir(parents=True, exist_ok=True); (root / f).write_text(name)
        (root / ".PKGINFO").write_text(f"pkgname = {name}\npkgver = 1-1\npkgdesc = {desc}\narch = any\n")
        pk = root.parent / "pk"; pk.mkdir(exist_ok=True)
        f = pk / f"{name}-1-1-any.pkg.tar.zst"
        subprocess.run(["bsdtar", "--zstd", "-cf", str(f), "-C", str(root), ".PKGINFO", "usr"], check=True)
        return pk

    def test_gentoo_overlay_tree_key_and_signed_tarball(self):
        r = self.run_("--repo", "gentoo"); self.assertEqual(r.returncode, 0, r.stderr)
        a = self.out / "repo-gentoo-2026d"
        self.assertEqual((a / "sunshine-gentoo/profiles/repo_name").read_text(), "sunshine-gentoo\n")
        self.assertIn("masters = gentoo", (a / "sunshine-gentoo/metadata/layout.conf").read_text())
        asc = (a / "sunshine-gentoo/sec-keys/openpgp-keys-sunshine/files/sunshine.asc").read_text()
        self.assertIn("BEGIN PGP PUBLIC KEY BLOCK", asc); self.assertNotIn("PRIVATE", asc)
        self.assertEqual(asc, (a / "sunshine.asc").read_text())
        self.assertTrue(self.verify(a / "sunshine-gentoo-2026d.tar.xz"))
        with tarfile.open(a / "sunshine-gentoo-2026d.tar.xz") as t:
            names = t.getnames()
        self.assertIn("sunshine-gentoo/app-admin/sunshine-tools-gentoo/sunshine-tools-gentoo-0.1.1.ebuild", names)
        self.assertEqual(oct((a / "sunshine-gentoo/profiles/repo_name").stat().st_mode & 0o044), "0o44")      # world-readable whatever the umask
        self.assertIn("Nothing was published", r.stdout)

    def test_nix_flake_tree_and_signature(self):
        r = self.run_("--repo", "nix"); self.assertEqual(r.returncode, 0, r.stderr)
        a = self.out / "repo-nix-2026d"
        for f in ("flake.nix", "overlay.nix", "default.nix", "pkgs/sunshine-tools-nixos.nix"):
            self.assertTrue((a / "sunshine-nix" / f).is_file(), f)
        self.assertTrue(self.verify(a / "sunshine-nix-2026d.tar.xz"))

    def test_testing_without_packages_is_a_valid_empty_signed_database(self):
        r = self.run_("--repo", "testing"); self.assertEqual(r.returncode, 0, r.stderr)
        a = self.out / "repo-testing-2026d"
        for n in ("sunshine-testing.db", "sunshine-testing.db.tar.gz", "sunshine-testing.files"):
            self.assertTrue((a / n).is_file() and self.verify(a / n), n)
        self.assertEqual(tarfile.open(a / "sunshine-testing.db").getnames(), [])
        self.assertEqual((a / "sunshine-testing/profiles/repo_name").read_text(), "sunshine-testing\n")
        self.assertTrue((a / "sunshine-testing/flake.nix").is_file())

    def test_testing_packages_must_say_alpha_and_get_into_the_database(self):
        bad = self.run_("--repo", "testing", "--packages", str(self.package("tool-blood", "A tool")))
        self.assertNotEqual(bad.returncode, 0); self.assertIn("[alpha]", bad.stderr)
        self.out = self.out.parent / "out2"
        ok = self.run_("--repo", "testing", "--packages", str(self.package("tool-blood", "[alpha] A tool in Blood")))
        self.assertEqual(ok.returncode, 0, ok.stderr)
        a = self.out / "repo-testing-2026d"
        self.assertTrue(any(n.startswith("tool-blood-1-1") for n in tarfile.open(a / "sunshine-testing.db").getnames()))
        self.assertTrue(self.verify(a / "tool-blood-1-1-any.pkg.tar.zst"))

    def test_testing_may_not_reuse_a_stable_name_or_file(self):
        t = self.package("tool", "[alpha] same name")
        s = self.package("tool", "stable")
        r = self.run_("--repo", "testing", "--packages", str(t), "--stable-packages", str(s))
        self.assertNotEqual(r.returncode, 0); self.assertIn("also in the stable repository", r.stderr)

    def test_ferum_and_sangvine_are_signed_pacman_repositories_with_their_own_names(self):
        for repo, ok_name, bad_name in (("ferum", "clock-rust", "clock-blood"), ("sangvine", "clock-blood", "clock-rust")):
            with self.subTest(repo):
                self.out = pathlib.Path(tempfile.mkdtemp(dir=self.dir)) / "out"
                r = self.run_("--repo", repo); self.assertEqual(r.returncode, 0, r.stderr)         # no packages: a valid empty signed database
                a = self.out / f"repo-{repo}-2026d"
                for n in (f"sunshine-{repo}.db", f"sunshine-{repo}.db.tar.gz", f"sunshine-{repo}.files"):
                    self.assertTrue((a / n).is_file() and self.verify(a / n), n)
                self.assertEqual(tarfile.open(a / f"sunshine-{repo}.db").getnames(), [])
                self.assertIn("GNU GENERAL PUBLIC LICENSE", (a / f"sunshine-{repo}/LICENSE").read_text())
                self.assertTrue(self.verify(a / f"sunshine-{repo}-2026d.tar.xz"))
                self.out = self.out.parent / "o2"
                bad = self.run_("--repo", repo, "--packages", str(self.package(bad_name, "A tool")))
                self.assertNotEqual(bad.returncode, 0); self.assertIn("is named", bad.stderr)
                self.out = self.out.parent / "o3"
                good = self.run_("--repo", repo, "--packages", str(self.package(ok_name, "A tool")))     # no [alpha] marker is demanded here
                self.assertEqual(good.returncode, 0, good.stderr)
                a = self.out / f"repo-{repo}-2026d"
                self.assertTrue(any(n.startswith(ok_name + "-1-1") for n in tarfile.open(a / f"sunshine-{repo}.db").getnames()))
                self.assertTrue(self.verify(a / f"{ok_name}-1-1-any.pkg.tar.zst"))
                self.out = self.out.parent / "o4"
                t = self.package("sunshine-tool-" + ok_name.split("-")[-1], "x"); s = self.package("sunshine-tool-" + ok_name.split("-")[-1], "stable")
                self.assertNotEqual(self.run_("--repo", repo, "--packages", str(t), "--stable-packages", str(s)).returncode, 0)   # wrong name first: refused either way

    def test_a_family_package_may_not_shadow_a_stable_one(self):
        t = self.package("sunshine-ferum-tools", "x", files=("usr/bin/shared",)); s = self.package("other", "stable", files=("usr/bin/shared",))
        r = self.run_("--repo", "ferum", "--packages", str(t), "--stable-packages", str(s))
        self.assertNotEqual(r.returncode, 0); self.assertIn("owns files of a stable package", r.stderr)

    def test_release_channels_hands_the_other_repos_over_and_guards_the_rest(self):
        r = self.run_("--repo", "gentoo", script="release-channels.sh"); self.assertEqual(r.returncode, 0, r.stderr)
        self.assertTrue((self.out / "repo-gentoo-2026d").is_dir())
        self.assertNotEqual(self.run_("--repo", "bogus", script="release-channels.sh").returncode, 0)
        self.out = self.out.parent / "o3"
        self.assertNotEqual(self.run_("--repo", "gentoo", "--packages", "/x", script="release-channels.sh").returncode, 0)   # packages are for testing only

    def test_a_key_that_installed_systems_do_not_pin_is_refused_and_a_used_directory_too(self):
        (self.dir / "keyring/pins/sunshine.pins").write_text("A" * 40 + "\n")
        try:
            r = self.run_("--repo", "nix"); self.assertNotEqual(r.returncode, 0); self.assertIn("not in", r.stderr)
        finally:
            (self.dir / "keyring/pins/sunshine.pins").write_text(self.fpr + "\n")
        self.out.mkdir(parents=True); (self.out / "x").write_text("x")
        self.assertIn("is not empty", self.run_("--repo", "nix").stderr)


if __name__ == "__main__":
    unittest.main()
