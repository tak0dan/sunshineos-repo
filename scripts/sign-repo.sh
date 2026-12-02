#!/usr/bin/env bash
# Signs every package in REPO_DIR and writes the signed repository database, then checks each signature with the public
# key alone. usage: scripts/sign-repo.sh KEY_DIR [REPO_DIR=out/repo]     KEY_DIR: GnuPG home with the private key
# The key must be pinned in sunshine-keyring: installed systems refuse any other.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/channel-env.sh"
[ $# -ge 1 ] || die "usage: sign-repo.sh KEY_DIR [REPO_DIR]"
use_key "$1"
require_pinned
cd "${2:-$here/../out/repo}"
shopt -s nullglob
# GitHub renames ':' (a version epoch) in release asset names to '.': a database that keeps the ':' points at a 404
for p in ./*:*.pkg.tar.zst; do mv -f "$p" "${p//:/.}"; done
pkgs=(./*.pkg.tar.zst)
[ ${#pkgs[@]} -gt 0 ] || die "no packages in $PWD"
rm -f ./*.sig sunshine.db* sunshine.files*
for p in "${pkgs[@]}"; do sign_file "$p"; done
repo-add -q sunshine.db.tar.gz "${pkgs[@]}"
sign_file sunshine.db.tar.gz
sign_file sunshine.files.tar.gz
ring=$(public_keyring)
for f in "${pkgs[@]}" sunshine.db.tar.gz sunshine.files.tar.gz; do
  check_sig "$ring" "$KEY" "$f" "$f.sig" || die "the signature of $f does not verify with $ring"
done
echo "signed and verified: ${#pkgs[@]} packages and the database, key $KEY"
