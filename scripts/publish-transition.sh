#!/usr/bin/env bash
# THE TRANSITION RELEASE. Run on the machine that holds the OLD private key (2FEC...A4B6BE).
#
# Installed systems trust only that key and read only the release "repo". This adds to that release, signed with the old
# key, the new sunshine-base together with sunshine-keyring, repo-keys and whatever else they need that the old release
# lacks. A normal update then installs them: sunshine-keyring makes pacman trust the 2026 key, and sunshine-base points
# the system at the release repo-2026. Publish repo-2026 and tools-2026 FIRST.
# Nothing is removed from the old release; its sunshine.gpg and sunshine-trusted are left exactly as they are (old
# systems refuse a list that names another key).
#
#   scripts/publish-transition.sh --key-dir OLD_KEY_DIR --new-repo DIR --out DIR             build and check only
#   scripts/publish-transition.sh --key-dir OLD_KEY_DIR --new-repo DIR --out DIR --publish   ... and upload
#     --new-repo  the signed repo-2026 directory (from release-channels.sh, or downloaded from that release)
# Needs: gpg, repo-add and vercmp (pacman), python3, curl; gh to publish; a checkout of sunshine-keyring
# (SUNSHINE_KEYRING_SRC). Passphrase: pinentry, or SUNSHINE_PASSPHRASE_FILE.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/channel-env.sh"
# the retired channel: written here and nowhere else (the two TRANSITION_ variables exist for tests)
OLD_URL=${TRANSITION_OLD_URL:-https://github.com/tak0dan/sunshineos-repo/releases/download/repo}
OLD_KEY=${TRANSITION_OLD_KEY:-2FEC611A7F97ED9A37294C90D16F3BE763A4B6BE}
ROOTS=(sunshine-base sunshine-keyring repo-keys)

keydir=; new=; out=; publish=0
while [ $# -gt 0 ]; do case $1 in
  --key-dir) keydir=${2:?}; shift;; --new-repo) new=${2:?}; shift;; --out) out=${2:?}; shift;; --publish) publish=1;;
  -h|--help) sed -n 2,19p "$0"; exit 0;; *) die "unknown option $1";; esac; shift; done
[ -n "$keydir" ] && [ -n "$new" ] && [ -n "$out" ] || die "--key-dir, --new-repo and --out are required (see --help)"
for tool in gpg repo-add vercmp python3 curl bsdtar; do command -v $tool >/dev/null || die "$tool is needed"; done
use_key "$keydir" "$OLD_KEY"
new=$(cd "$new" && pwd)
mkdir -p "$out"; out=$(cd "$out" && pwd)
[ -z "$(ls -A "$out")" ] || die "$out is not empty"
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
mkdir -p "$out/upload" "$out/before"
before=$out/before; up=$out/upload

echo "== the old release, as published now"
for f in sunshine.db sunshine.db.sig sunshine.files sunshine.gpg sunshine-trusted; do
  curl -fsSL --retry 3 --max-time 300 "$OLD_URL/$f" -o "$before/$f" || die "cannot download $OLD_URL/$f"
done
check_sig "$before/sunshine.gpg" "$OLD_KEY" "$before/sunshine.db" "$before/sunshine.db.sig" ||
  die "the published database is not signed by $OLD_KEY"
others=$(sed -n 's/^\([0-9A-F]\{40\}\):.*/\1/p' "$before/sunshine-trusted" | grep -vx "$OLD_KEY" || true)
[ -z "$others" ] || die "the old release's sunshine-trusted names other keys ($others): old systems would refuse it. Restore it first."

echo "== the new repository"
good=0; for k in $(pinned_keys); do check_sig "$(public_keyring)" "$k" "$new/sunshine.db" "$new/sunshine.db.sig" && { good=1; newkey=$k; }; done
[ $good = 1 ] || die "$new/sunshine.db is not signed by a pinned new key"
python3 "$here/transition-plan.py" "$before/sunshine.db" "$before/sunshine.files" "$new/sunshine.db" "$new/sunshine.files" "${ROOTS[@]}" > "$work/plan" ||
  die "the transition is not safe to publish (see above)"
mapfile -t files < <(sed -n 's/^add //p' "$work/plan")
external=$(sed -n 's/^external //p' "$work/plan" | tr '\n' ' ')
for f in "${files[@]}"; do
  case $f in sunshine-base-[0-9]*) bsdtar -xOf "$new/$f" .INSTALL | grep -q '^pre_upgrade' ||
    die "$f has no pre_upgrade: upgrading would delete the rescue image of installed systems";; esac
done
echo "added to the old release:"; printf '  %s\n' "${files[@]}"
echo "dependencies that must come from the Arch repositories: ${external:-none}"
if command -v pacman >/dev/null && pacman -Slq core >/dev/null 2>&1; then
  for d in $external; do pacman -Sp --print-format %n "$d" >/dev/null 2>&1 || echo "WARNING: this machine's repositories do not know '$d'"; done
fi

echo "== signing with the old key"
for f in "${files[@]}"; do
  [[ $f =~ ^[A-Za-z0-9@._+:~-]+$ && $f != .* ]] || die "unexpected package file name: $f"
  # the input is only accepted with its signature by the new key
  check_sig "$(public_keyring)" "$newkey" "$new/$f" "$new/$f.sig" || die "$f is not signed by the new key"
  [ ! -e "$up/$f" ] || die "$f listed twice"
  cp "$new/$f" "$up/$f"
  sign_file "$up/$f"
done
# the old database plus the new entries: everything already published stays listed and keeps its signature
cp "$before/sunshine.db" "$work/sunshine.db.tar.gz"
cp "$before/sunshine.files" "$work/sunshine.files.tar.gz"
(cd "$work" && repo-add -q sunshine.db.tar.gz "${files[@]/#/$up/}")
for kind in db files; do
  sign_file "$work/sunshine.$kind.tar.gz"
  cp "$work/sunshine.$kind.tar.gz" "$up/sunshine.$kind.tar.gz"; cp "$work/sunshine.$kind.tar.gz.sig" "$up/sunshine.$kind.tar.gz.sig"
  cp "$work/sunshine.$kind.tar.gz" "$up/sunshine.$kind"; cp "$work/sunshine.$kind.tar.gz.sig" "$up/sunshine.$kind.sig"
done

echo "== checking with the old public key alone"
n=0
for sig in "$up"/*.sig; do check_sig "$before/sunshine.gpg" "$OLD_KEY" "${sig%.sig}" "$sig" || die "verification failed: $sig"; n=$((n+1)); done
echo "$n signatures verify. Result: $up (the database before this change: $before)"
if [ $publish = 0 ]; then echo "Nothing was published. Run again with --publish and an empty --out to upload."; exit 0; fi

echo "== publishing"
[[ $OLD_URL =~ ^https://github\.com/([^/]+/[^/]+)/releases/download/(repo)$ ]] || die "refusing to publish: $OLD_URL is not the old release"
slug=${BASH_REMATCH[1]}; tag=${BASH_REMATCH[2]}
release_of "$(channel SUNSHINE_REPO_URL)"
curl -fsIL --max-time 60 "$(channel SUNSHINE_REPO_URL)/sunshine.db" >/dev/null ||
  die "the new release is not reachable yet: publish repo-2026 first, or updated systems would have nowhere to go"
curl -fsSL --max-time 300 "$OLD_URL/sunshine.db" -o "$work/now.db"
cmp -s "$work/now.db" "$before/sunshine.db" || die "the old release changed while this ran: start again"
upload() { gh release upload "$tag" "$@" --repo "$slug" --clobber; }
upload "$up"/*.pkg.tar.zst "$up"/*.pkg.tar.zst.sig
upload "$up"/sunshine.files "$up"/sunshine.files.sig "$up"/sunshine.files.tar.gz "$up"/sunshine.files.tar.gz.sig
upload "$up"/sunshine.db.tar.gz "$up"/sunshine.db.tar.gz.sig
upload "$up"/sunshine.db.sig "$up"/sunshine.db
echo "published to https://github.com/$slug/releases/tag/$tag"
echo "to undo: upload $before/sunshine.db and sunshine.db.sig (and sunshine.files) back to that release"
