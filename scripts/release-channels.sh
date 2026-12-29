#!/usr/bin/env bash
# Signs a release for the new channels. Publishes nothing: it writes the complete asset directories and verifies them.
#   scripts/release-channels.sh --key-dir DIR --src SUNSHINEOS --out DIR [--packages DIR] [--statement-dir DIR]
#     --key-dir        GnuPG home that holds the private key (DIR/key-fingerprint selects it if there are several)
#     --src            SunshineOS checkout (the tools release is made from it)
#     --out            new or empty directory; gets one subdirectory per release, named like its tag
#     --packages       built packages (default out/repo of this repository, from scripts/build-repo.sh)
#     --statement-dir  publish directory of "repo-keys statement": its statement, history and keyring are included
#     --repo           arch (default: everything above), or gentoo | nix | testing | ferum | sangvine: the other members of the repository family,
#                      built by scripts/release-family.sh (only --key-dir, --out, --packages and --stable-packages apply; see docs/REPOSITORIES.md)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/channel-env.sh"
keydir=; src=; out=; packages=$here/../out/repo; statements=; repo=arch; given=; stable=
while [ $# -gt 0 ]; do case $1 in
  --key-dir) keydir=${2:?}; shift;; --src) src=${2:?}; shift;; --out) out=${2:?}; shift;;
  --packages) packages=${2:?}; given=$2; shift;; --repo) repo=${2:?}; shift;; --stable-packages) stable=${2:?}; shift;; --statement-dir) statements=${2:?}; shift;;
  -h|--help) sed -n 2,11p "$0"; exit 0;;
  *) die "unknown option $1";; esac; shift; done
case $repo in arch) ;; gentoo|nix|testing|ferum|sangvine) exec "$here/release-family.sh" --repo "$repo" --key-dir "${keydir:?--key-dir is required}" --out "${out:?--out is required}" ${given:+--packages "$given"} ${stable:+--stable-packages "$stable"};; *) die "--repo arch|gentoo|nix|testing|ferum|sangvine";; esac
[ -n "$keydir" ] && [ -n "$src" ] && [ -n "$out" ] || die "--key-dir, --src and --out are required (see --help)"
[ -x "$src/tools/publish-tools.sh" ] || die "$src is not a SunshineOS checkout"
"$SUNSHINE_KEYRING_SRC/tests/run.sh" >/dev/null || die "the sunshine-keyring checkout is inconsistent"
"$here/check-channels.sh" "$src" >/dev/null || die "addresses or keys disagree between the checkouts (run scripts/check-channels.sh $src)"
use_key "$keydir"
require_pinned
ring=$(public_keyring)
release_of "$(channel SUNSHINE_REPO_URL)"; repo_tag=$REL_TAG
release_of "$(channel SUNSHINE_TOOLS_URL)"; tools_tag=$REL_TAG
mkdir -p "$out"; out=$(cd "$out" && pwd)
[ -z "$(ls -A "$out")" ] || die "$out is not empty"
work=$out/.work; assets=$out/$repo_tag
mkdir -p "$work" "$assets"

# --- the packages: current ones, and the trust packages must match this checkout (a stale build would pin other keys)
shopt -s nullglob
for p in "$packages"/*.pkg.tar.zst; do case $p in *-debug-*) ;; *) cp "$p" "$work/";; esac; done
only() {   # only NAME: the one package file of that name
  local f found=()
  for f in "$work/$1"-*.pkg.tar.zst; do [ "$(bsdtar -xOf "$f" .PKGINFO | sed -n 's/^pkgname = //p')" = "$1" ] && found+=("$f"); done
  [ ${#found[@]} = 1 ] || die "expected exactly one package '$1' in $packages, found ${#found[@]}"
  echo "${found[0]}"
}
base=$(only sunshine-base); keyring=$(only sunshine-keyring); only repo-keys >/dev/null
bsdtar -xOf "$base" .PKGINFO | grep -q '^depend = sunshine-keyring' || die "$(basename "$base") does not depend on sunshine-keyring: rebuild it"
bsdtar -tf "$base" | grep -qE '^usr/share/(pacman/keyrings/|repo-keys/|sunshine/(channels\.conf|trust/))' && die "$(basename "$base") still ships keys or channel files: rebuild it"
for pair in usr/share/repo-keys/sunshine.pins:pins/sunshine.pins usr/share/sunshine/channels.conf:channels.conf \
            "usr/share/pacman/keyrings/$(basename "$ring"):keyrings/$(basename "$ring")"; do
  bsdtar -xOf "$keyring" "${pair%%:*}" | cmp -s - "$SUNSHINE_KEYRING_SRC/${pair##*:}" || die "$(basename "$keyring"): ${pair%%:*} differs from the checkout: rebuild it"
done

"$here/check-overlap.py" "$work"/*.pkg.tar.zst || die "packages own the same files: pacman would refuse to install them together"

"$here/sign-repo.sh" "$keydir" "$work"

# --- flat release assets (pacman asks for sunshine.db and sunshine.files; release assets cannot be links)
cp "$work"/*.pkg.tar.zst "$work"/*.pkg.tar.zst.sig "$assets/"
for kind in db files; do
  cp "$work/sunshine.$kind.tar.gz" "$assets/sunshine.$kind.tar.gz"; cp "$work/sunshine.$kind.tar.gz.sig" "$assets/sunshine.$kind.tar.gz.sig"
  cp "$work/sunshine.$kind.tar.gz" "$assets/sunshine.$kind"; cp "$work/sunshine.$kind.tar.gz.sig" "$assets/sunshine.$kind.sig"
done
if [ -n "$statements" ]; then
  [ -f "$statements/sunshine-keys.json" ] || die "no sunshine-keys.json in $statements"
  python3 - "$statements/sunshine-keys.json" "$KEY" <<'PY' || die "the key statement does not list the signing key as valid"
import json, sys
sys.exit(sys.argv[2] not in json.load(open(sys.argv[1]))["valid"])
PY
  cp "$statements"/sunshine-keys.json "$statements"/sunshine-keys.json.sig "$statements"/sunshine-keys-*.json "$statements"/sunshine-keys-*.json.sig "$assets/"
  cp "$statements/sunshine.gpg" "$statements/sunshine-trusted" "$assets/"
else
  cp "$ring" "$assets/sunshine.gpg"; cp "${ring%.gpg}-trusted" "$assets/sunshine-trusted"
fi

"$src/tools/publish-tools.sh" --key-dir "$keydir" --build "$out/$tools_tag"

# --- final check of what would be uploaded, with the public key alone
n=0
for sig in "$assets"/*.sig "$out/$tools_tag"/*.sig; do
  case $sig in */sunshine-keys*) continue;; esac
  check_sig "$ring" "$KEY" "${sig%.sig}" "$sig" || die "verification failed: $sig"; n=$((n+1))
done
rm -rf "$work"
cat <<DONE

release ready, $n signatures verified with $KEY. Nothing was published. To publish:
  $here/publish.sh $assets
  $src/tools/publish-tools.sh --publish $out/$tools_tag
DONE
