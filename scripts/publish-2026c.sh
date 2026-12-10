#!/usr/bin/env bash
# Prepare the INITIAL repo-2026c release on the signing host. No upload unless --publish is given.
# usage: scripts/publish-2026c.sh --key-dir DIR --packages DIR --out NEW_DIR [--publish]
# SUNSHINE_KEYRING_SRC: reviewed sunshine-keyring checkout (default: sibling checkout).
# Passphrase: pinentry, or SUNSHINE_PASSPHRASE_FILE. Never use this script on a machine without the C key.
# Existing repo/repo-2026/tools releases are never written. An existing repo-2026c release is also refused.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
: "${SUNSHINE_KEYRING_SRC:=$here/../../sunshine-keyring}"
# shellcheck source-path=SCRIPTDIR
. "$here/channel-env.sh"
expected=3C3DAF1291CF343D16E2C11C606C659613D69B87
slug=tak0dan/sunshineos-repo
tag=repo-2026c
url=https://github.com/$slug/releases/download/$tag
keydir=; packages=; out=; publish=0
while [ $# -gt 0 ]; do
  case $1 in
    --key-dir) keydir=${2:?}; shift;;
    --packages) packages=${2:?}; shift;;
    --out) out=${2:?}; shift;;
    --publish) publish=1;;
    -h|--help) sed -n '2,7p' "$0"; exit 0;;
    *) die "unknown option: $1";;
  esac
  shift
done
[ -n "$keydir" ] && [ -n "$packages" ] && [ -n "$out" ] || die '--key-dir, --packages and --out are required'
for tool in gpg repo-add python3 bsdtar sha256sum; do command -v "$tool" >/dev/null || die "$tool is required"; done
[ "$(channel SUNSHINE_REPO_URL)" = "$url" ] || die 'sunshine-keyring must name repo-2026c; old channels must stay untouched'
pinned_keys | grep -qx "$expected" || die '2026-C is not pinned in sunshine-keyring'
for retained in E748DE96A5233ECCEA291583D3967EB8630509CB 79E9CC8785123550DA3A8DD907A5CF31B9E0AC54; do
  pinned_keys | grep -qx "$retained" || die "old trust root removed: $retained"
done
ring=$(public_keyring)
[ -f "$ring" ] && [ -f "${ring%.gpg}-trusted" ] || die 'missing public keyring/trust list'
packages=$(cd "$packages" && pwd)
mkdir -p "$out"; out=$(cd "$out" && pwd)
[ -z "$(ls -A "$out")" ] || die "$out is not empty"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -m 700 "$work/public"
# Public files are inspected with an isolated GnuPG home, never the default user keyring.
have=$(gpg --homedir "$work/public" --batch --with-colons --show-keys "$ring" 2>/dev/null |
  awk -F: '$1=="pub"{p=1;next} p&&$1=="fpr"{print $10;p=0}' | sort)
pins=$(pinned_keys | sort)
expected_pins=$(printf '%s\n' "$expected" E748DE96A5233ECCEA291583D3967EB8630509CB 79E9CC8785123550DA3A8DD907A5CF31B9E0AC54 | sort)
[ "$pins" = "$expected_pins" ] || die 'initial C keyring must pin exactly the two old keys and C'
trusted=$(sed -n 's/^\([0-9A-F]\{40\}\):4:$/\1/p' "${ring%.gpg}-trusted" | sort)
[ -n "$have" ] && [ "$have" = "$pins" ] && [ "$trusted" = "$pins" ] || die 'public keyring, pins and trust list disagree'
if gpg --homedir "$work/public" --batch --list-packets "$ring" 2>/dev/null | grep -q 'secret .*packet'; then die 'secret key material in public keyring'; fi

assets=$out/$tag
mkdir "$assets"
# Read archive metadata without extracting payloads or running any package script.
python3 -I - "$packages" "$assets" <<'PY'
import pathlib, re, shutil, subprocess, sys
src, dest = map(pathlib.Path, sys.argv[1:])
names = set()
for path in sorted(src.glob('*.pkg.tar.zst')):
    if path.is_symlink() or not path.is_file():
        sys.exit(f'error: package is not a regular file: {path.name}')
    filename = path.name.replace(':', '.')  # GitHub normalises epochs in asset names.
    if not re.fullmatch(r'[A-Za-z0-9_+@.~-]+\.pkg\.tar\.zst', filename) or filename.startswith('.'):
        sys.exit(f'error: unsafe asset name: {path.name}')
    raw = subprocess.check_output(['bsdtar', '-xOf', str(path), '.PKGINFO'], text=True)
    found = [line.removeprefix('pkgname = ') for line in raw.splitlines() if line.startswith('pkgname = ')]
    if len(found) != 1 or not re.fullmatch(r'[a-z0-9@_+][a-z0-9@._+~-]*', found[0]):
        sys.exit(f'error: invalid package name in {path.name}')
    if found[0] in names:
        sys.exit(f'error: duplicate package: {found[0]}')
    if (dest / filename).exists():
        sys.exit(f'error: duplicate asset name: {filename}')
    names.add(found[0])
    shutil.copyfile(path, dest / filename)
for required in ('sunshine-base', 'sunshine-keyring', 'repo-keys'):
    if required not in names:
        sys.exit(f'error: required package missing: {required}')
print(f'preflight: {len(names)} packages')
PY
only() {
  local p
  for p in "$assets"/*.pkg.tar.zst; do
    if [ "$(bsdtar -xOf "$p" .PKGINFO | sed -n 's/^pkgname = //p')" = "$1" ]; then printf '%s\n' "$p"; return; fi
  done
  die "package missing: $1"
}
keyring=$(only sunshine-keyring)
for pair in usr/share/sunshine/channels.conf:channels.conf usr/share/repo-keys/sunshine.pins:pins/sunshine.pins \
  "usr/share/pacman/keyrings/$(basename "$ring"):keyrings/$(basename "$ring")" \
  "usr/share/pacman/keyrings/$(basename "${ring%.gpg}-trusted"):keyrings/$(basename "${ring%.gpg}-trusted")"; do
  bsdtar -xOf "$keyring" "${pair%%:*}" | cmp -s - "$SUNSHINE_KEYRING_SRC/${pair#*:}" || die "rebuild sunshine-keyring: ${pair%%:*} differs from reviewed checkout"
done
base=$(only sunshine-base)
bsdtar -xOf "$base" .PKGINFO | grep -q '^depend = sunshine-keyring\([<>=].*\)\?$' || die 'sunshine-base must depend on sunshine-keyring'
if bsdtar -tf "$base" | grep -qE '^usr/share/(pacman/keyrings/|repo-keys/|sunshine/(channels\.conf|trust/))'; then
  die 'sunshine-base still owns trust files; rebuild it'
fi
python3 -I "$here/check-overlap.py" "$assets"/*.pkg.tar.zst

# Only now is the explicitly supplied signing home consulted.
use_key "$keydir" "$expected"
require_pinned
for package in "$assets"/*.pkg.tar.zst; do sign_file "$package"; done
(cd "$assets" && repo-add -q sunshine.db.tar.gz ./*.pkg.tar.zst)
sign_file "$assets/sunshine.db.tar.gz"
sign_file "$assets/sunshine.files.tar.gz"
for kind in db files; do
  # GitHub assets are regular files, never repository symlinks.
  rm -f "$assets/sunshine.$kind" "$assets/sunshine.$kind.sig"
  cp "$assets/sunshine.$kind.tar.gz" "$assets/sunshine.$kind"
  cp "$assets/sunshine.$kind.tar.gz.sig" "$assets/sunshine.$kind.sig"
done
cp "$ring" "$assets/sunshine.gpg"
cp "${ring%.gpg}-trusted" "$assets/sunshine-trusted"
# Initial statement for the NEW channel: keeps all three pinned keys; revokes none.
# Its C signature provides no old-key-to-C authorization for existing installations.
python3 -I - "$assets/sunshine-keys.json" "$(pinned_keys)" <<'PY'
import datetime, json, sys
statement = dict(type='repo-keys-statement', format=1, repository='sunshine', serial=1,
                 issued=datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'),
                 expires=None, valid=sorted(sys.argv[2].split()), revoked=[])
with open(sys.argv[1], 'w') as stream:
    json.dump(statement, stream, indent=2)
    stream.write('\n')
PY
sign_file "$assets/sunshine-keys.json"
cp "$assets/sunshine-keys.json" "$assets/sunshine-keys-1.json"
cp "$assets/sunshine-keys.json.sig" "$assets/sunshine-keys-1.json.sig"
cat > "$assets/CHANNEL-TRANSITION.txt" <<NOTICE
Sunshine OS: separate 2026-C package channel

New channel: $url
Signing key: $expected

The old repo and repo-2026 releases remain untouched. Existing installations
must keep their current channel and trusted keys until their owner explicitly
verifies the C fingerprint through a trusted, independent source and installs
the reviewed sunshine-keyring package that pins C and selects repo-2026c.
Do not disable signature checks or import a key merely because it was downloaded.

The serial-1 key statement in this release is signed by C. It is an initial
statement for systems already pinning C, not a transition authorized by an old
key. Neither unavailable old private key was used. No old key is revoked or
retired. A seamless automatic handover requires an old-key-signed statement or
transition package, which is not available in this release.

This publication changes no tools channel. Existing tools-2026 stays untouched.
NOTICE
sign_file "$assets/CHANNEL-TRANSITION.txt"
(cd "$assets" && sha256sum -- * > SHA256SUMS)
sign_file "$assets/SHA256SUMS"
for sig in "$assets"/*.sig; do
  check_sig "$ring" "$KEY" "${sig%.sig}" "$sig" || die "signature does not verify: $sig"
done
(cd "$assets" && sha256sum --check SHA256SUMS >/dev/null)
echo "Ready: $assets; all signatures verified with public keys alone."
[ "$publish" = 1 ] || { echo 'Nothing was published. Use a new --out and --publish on the signing host to publish.'; exit 0; }
command -v gh >/dev/null || die 'gh is required to publish'
if gh release view "$tag" --repo "$slug" >/dev/null 2>&1; then
  die 'repo-2026c already exists; refusing to overwrite it (including an interrupted draft)'
fi
# A private draft keeps clients from observing a half-uploaded database or signature.
# Upload errors stop here and leave an unpublished draft for inspection; never delete or clobber it.
gh release create "$tag" --repo "$slug" --draft --latest=false --title 'Sunshine package repository (2026-C)' \
  --notes-file "$assets/CHANNEL-TRANSITION.txt"
gh release upload "$tag" "$assets"/* --repo "$slug"
gh release edit "$tag" --repo "$slug" --draft=false
echo "Published: https://github.com/$slug/releases/tag/$tag"
