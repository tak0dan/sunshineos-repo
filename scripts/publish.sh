#!/usr/bin/env bash
# Uploads a signed repository (the directory scripts/release-channels.sh wrote) to the release that channels.conf names.
# usage: scripts/publish.sh ASSETS_DIR       Files are replaced one by one, the database last; leftovers are removed after.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/channel-env.sh"
dir=${1:?usage: publish.sh ASSETS_DIR}
release_of "$(channel SUNSHINE_REPO_URL)"
[ -f "$dir/sunshine.db" ] && [ -f "$dir/sunshine.db.sig" ] && [ -f "$dir/sunshine.gpg" ] || die "$dir is not a signed repository (run scripts/release-channels.sh)"
good=0; for key in $(pinned_keys); do check_sig "$dir/sunshine.gpg" "$key" "$dir/sunshine.db" "$dir/sunshine.db.sig" && good=1; done
[ $good = 1 ] || die "the database in $dir is not signed by a pinned key"
if gh release view "$REL_TAG" --repo "$REL_REPO" >/dev/null 2>&1; then
  old=$(gh release view "$REL_TAG" --repo "$REL_REPO" --json assets --jq '.assets[].name')
  # dropping a published key statement would hide rotations from systems installed later
  if grep -qx sunshine-keys.json <<<"$old" && [ ! -f "$dir/sunshine-keys.json" ]; then die "the release has a key statement, $dir has none: use --statement-dir"; fi
else
  old=
  gh release create "$REL_TAG" --repo "$REL_REPO" --title "pacman repository ($REL_TAG)" \
    --notes "The [sunshine] pacman repository (see the README). Files here are replaced on every publish." --latest=false
fi
upload() { [ $# = 0 ] || gh release upload "$REL_TAG" "$@" --repo "$REL_REPO" --clobber; }
shopt -s nullglob
upload "$dir"/*.pkg.tar.zst "$dir"/*.pkg.tar.zst.sig
upload "$dir"/sunshine-keys-*.json "$dir"/sunshine-keys-*.json.sig "$dir"/sunshine.gpg "$dir"/sunshine-trusted
upload "$dir"/sunshine.files "$dir"/sunshine.files.sig "$dir"/sunshine.files.tar.gz "$dir"/sunshine.files.tar.gz.sig
upload "$dir"/sunshine.db.tar.gz "$dir"/sunshine.db.tar.gz.sig
upload "$dir"/sunshine.db.sig "$dir"/sunshine.db
[ -f "$dir/sunshine-keys.json" ] && upload "$dir/sunshine-keys.json.sig" "$dir/sunshine-keys.json"
while read -r a; do
  [ -z "$a" ] || [ -e "$dir/$a" ] || gh release delete-asset "$REL_TAG" "$a" --repo "$REL_REPO" -y
done <<<"$old"
echo "published: https://github.com/$REL_REPO/releases/tag/$REL_TAG"
