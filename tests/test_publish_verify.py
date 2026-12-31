#!/usr/bin/env python3
"""scripts/verify-assets.sh (used by publish.sh at its end and by publish.sh --verify-only): the release is compared with the local files by
sha256 digest, only missing or different files are uploaded again (3 tries), and the sunshine.db signature is checked. gh is a stub; no network."""
import hashlib
import os
import pathlib
import shutil
import subprocess
import tempfile
import unittest

REPO = pathlib.Path(__file__).resolve().parent.parent
LIB = REPO / "scripts/verify-assets.sh"

# the release is the file "remote" (name<space>digest); "stuck" names are never stored by an upload, "flaky" names fail the first upload
GH = r'''#!/bin/bash
S=$STUB_DIR
case "$1 $2" in
  "api repos/o/r/releases/tags/t") echo 7 ;;
  "api --paginate") cat "$S/remote" ;;
  "release upload")
    tag=$3; shift 3
    skip=0
    for a in "$@"; do
      if [ $skip = 1 ]; then skip=0; continue; fi
      case $a in --repo) skip=1; continue ;; --*) continue ;; esac
      n=$(basename "$a"); echo "$n" >> "$S/uploads"
      grep -qx "$n" "$S/stuck" 2>/dev/null && continue
      if grep -qx "$n" "$S/flaky" 2>/dev/null && [ ! -e "$S/flaked-$n" ]; then touch "$S/flaked-$n"; exit 1; fi
      grep -v "^$n " "$S/remote" > "$S/remote.new" || true; mv "$S/remote.new" "$S/remote"
      echo "$n sha256:$(sha256sum "$a" | cut -d' ' -f1)" >> "$S/remote"
    done ;;
  *) echo "unexpected gh $*" >&2; exit 9 ;;
esac
'''


def digest(data):
    return "sha256:" + hashlib.sha256(data).hexdigest()


class VerifyAssets(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        t = pathlib.Path(self.tmp.name)
        self.stub, self.assets, self.bin = t / "stub", t / "assets", t / "bin"
        for d in (self.stub, self.assets, self.bin):
            d.mkdir()
        (self.bin / "gh").write_text(GH)
        (self.bin / "gh").chmod(0o755)
        self.files = {"a.pkg.tar.zst": b"pkg-a", "a.pkg.tar.zst.sig": b"S" * 566, "sunshine.db": b"db", "sunshine.db.sig": b"T" * 566}
        for name, data in self.files.items():
            (self.assets / name).write_bytes(data)

    def release(self, **content):
        """content: name -> bytes the release holds (default: the local file); a name given as None is missing"""
        lines = []
        for name, data in self.files.items():
            held = content.get(name.replace(".", "_").replace("-", "_"), data)
            if held is not None:
                lines.append(f"{name} {digest(held)}")
        (self.stub / "remote").write_text("\n".join(lines) + "\n")

    def run_verify(self, stuck=(), flaky=()):
        (self.stub / "stuck").write_text("\n".join(stuck) + "\n")
        (self.stub / "flaky").write_text("\n".join(flaky) + "\n")
        env = {"PATH": f"{self.bin}:/usr/bin:/bin", "STUB_DIR": str(self.stub), "SUNSHINE_VERIFY_SLEEP": "0", "REL_REPO": "o/r", "REL_TAG": "t"}
        script = f'. {LIB}; REL_REPO=o/r; REL_TAG=t; verify_assets {self.assets}'
        r = subprocess.run(["bash", "-c", script], capture_output=True, text=True, env=env, timeout=60)
        up = self.stub / "uploads"
        return r, (up.read_text().split() if up.exists() else [])

    def test_all_digests_match_uploads_nothing(self):
        self.release()
        r, uploads = self.run_verify()
        self.assertEqual((r.returncode, uploads), (0, []), r.stderr)
        self.assertIn("verified", r.stdout)

    def test_stale_signature_of_the_same_size_and_a_missing_file_are_uploaded_again_and_only_those(self):
        self.release(sunshine_db_sig=b"X" * 566, a_pkg_tar_zst=None)    # same name, same size, other content
        r, uploads = self.run_verify()
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual(sorted(uploads), ["a.pkg.tar.zst", "sunshine.db.sig"])
        self.assertEqual(uploads[-1], "sunshine.db.sig")                # the database files go last

    def test_a_failed_upload_is_tried_again(self):
        self.release(a_pkg_tar_zst=None)
        r, uploads = self.run_verify(flaky=["a.pkg.tar.zst"])
        self.assertEqual((r.returncode, uploads), (0, ["a.pkg.tar.zst", "a.pkg.tar.zst"]), r.stderr)

    def test_a_file_that_never_arrives_fails_with_the_list_after_three_tries(self):
        self.release(a_pkg_tar_zst_sig=b"old")
        r, uploads = self.run_verify(stuck=["a.pkg.tar.zst.sig"])
        self.assertEqual(r.returncode, 1)
        self.assertEqual(uploads, ["a.pkg.tar.zst.sig"] * 3)
        self.assertIn("a.pkg.tar.zst.sig digest-differs", r.stderr)
        self.assertIn("--verify-only", r.stderr)

    def test_a_release_without_digests_is_not_trusted(self):
        (self.stub / "remote").write_text("".join(f"{n} \n" for n in self.files))
        r, uploads = self.run_verify()
        self.assertEqual(r.returncode, 0)
        self.assertEqual(sorted(uploads), sorted(self.files))           # replaced once, then the digests are there

    def test_publish_uses_the_check_and_deletes_only_after_it(self):
        text = (REPO / "scripts/publish.sh").read_text()
        self.assertIn("--verify-only", text)
        self.assertLess(text.index('verify_assets "$dir" || exit 1'), text.index("delete-asset"))
        self.assertEqual(text.count("delete-asset"), 1)


@unittest.skipUnless(shutil.which("gpg"), "needs gpg")
class DatabaseSignature(unittest.TestCase):
    def test_signature_is_checked_with_the_published_keyring(self):
        with tempfile.TemporaryDirectory() as d:
            d = pathlib.Path(d)
            home = d / "key"
            home.mkdir(mode=0o700)
            gpg = ["gpg", "--homedir", str(home), "--batch", "--pinentry-mode", "loopback", "--passphrase", ""]
            subprocess.run([*gpg, "--quick-gen-key", "Test <t@invalid>", "ed25519", "sign", "0"], capture_output=True, check=True)
            out = d / "assets"
            out.mkdir()
            (out / "sunshine.db").write_bytes(b"database")
            subprocess.run([*gpg, "--detach-sign", "-o", str(out / "sunshine.db.sig"), str(out / "sunshine.db")], capture_output=True, check=True)
            (out / "sunshine.gpg").write_bytes(subprocess.run([*gpg, "--export"], capture_output=True, check=True).stdout)
            env = {**os.environ, "PATH": "/usr/bin:/bin"}
            check = f". {LIB}; db_signature_ok {out}"
            self.assertEqual(subprocess.run(["bash", "-c", check], env=env).returncode, 0)
            (out / "sunshine.db").write_bytes(b"tampered")
            self.assertEqual(subprocess.run(["bash", "-c", check], env=env).returncode, 1)
            subprocess.run(["gpgconf", "--homedir", str(home), "--kill", "all"], capture_output=True)


if __name__ == "__main__":
    unittest.main()
