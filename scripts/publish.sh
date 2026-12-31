#!/usr/bin/env bash
# Uploads a signed repository (the directory scripts/release-channels.sh wrote) to the release that channels.conf names.
# usage: scripts/publish.sh ASSETS_DIR       Files are replaced one by one, the database last; leftovers are removed after.
#        scripts/publish.sh --verify-only ASSETS_DIR   only compare the release with ASSETS_DIR by sha256 and upload again what differs
# At the end every file is compared by its GitHub sha256 digest (not by name); what differs is uploaded again (3 tries) and the script
# fails with the list if something still differs. Leftovers are removed only after that check passed.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/channel-env.sh"
. "$here/verify-assets.sh"
verify_only=0; [ "${1:-}" != --verify-only ] || { verify_only=1; shift; }
dir=${1:?usage: publish.sh [--verify-only] ASSETS_DIR}
release_of "$(channel SUNSHINE_REPO_URL)"
[ -f "$dir/sunshine.db" ] && [ -f "$dir/sunshine.db.sig" ] && [ -f "$dir/sunshine.gpg" ] || die "$dir is not a signed repository (run scripts/release-channels.sh)"
good=0; for key in $(pinned_keys); do check_sig "$dir/sunshine.gpg" "$key" "$dir/sunshine.db" "$dir/sunshine.db.sig" && good=1; done
[ $good = 1 ] || die "the database in $dir is not signed by a pinned key"
if [ $verify_only = 1 ]; then verify_assets "$dir"; exit; fi
if gh release view "$REL_TAG" --repo "$REL_REPO" >/dev/null 2>&1; then
  old=$(gh release view "$REL_TAG" --repo "$REL_REPO" --json assets --jq '.assets[].name')
  # dropping a published key statement would hide rotations from systems installed later
  if grep -qx sunshine-keys.json <<<"$old" && [ ! -f "$dir/sunshine-keys.json" ]; then die "the release has a key statement, $dir has none: use --statement-dir"; fi
else
  old=
  gh release create "$REL_TAG" --repo "$REL_REPO" --title "pacman repository ($REL_TAG)" \
    --notes "The [sunshine] pacman repository (see the README). Files here are replaced on every publish." --latest=false
fi
# a failed upload (GitHub 500s) does not end the run: the check at the end uploads again what is missing or different
UPLOAD_FAILED=0
upload() { [ $# = 0 ] || gh release upload "$REL_TAG" "$@" --repo "$REL_REPO" --clobber || { UPLOAD_FAILED=1; echo "warning: upload failed: $*" >&2; }; }
shopt -s nullglob
upload "$dir"/*.pkg.tar.zst "$dir"/*.pkg.tar.zst.sig
upload "$dir"/sunshine-keys-*.json "$dir"/sunshine-keys-*.json.sig "$dir"/sunshine.gpg "$dir"/sunshine-trusted
upload "$dir"/sunshine.files "$dir"/sunshine.files.sig "$dir"/sunshine.files.tar.gz "$dir"/sunshine.files.tar.gz.sig
upload "$dir"/sunshine.db.tar.gz "$dir"/sunshine.db.tar.gz.sig
if [ $UPLOAD_FAILED = 0 ]; then upload "$dir"/sunshine.db.sig "$dir"/sunshine.db; else echo "note: the database waits until the other files are checked" >&2; fi
[ ! -f "$dir/sunshine-keys.json" ] || upload "$dir/sunshine-keys.json.sig" "$dir/sunshine-keys.json"
verify_assets "$dir" || exit 1
while read -r a; do
  [ -z "$a" ] || [ -e "$dir/$a" ] || gh release delete-asset "$REL_TAG" "$a" --repo "$REL_REPO" -y
done <<<"$old"
echo "published: https://github.com/$REL_REPO/releases/tag/$REL_TAG"
