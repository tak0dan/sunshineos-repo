#!/usr/bin/env bash
# The files that must repeat the addresses or the key of sunshine-keyring still agree with it, and nothing active still
# names the retired key or the old releases. usage: scripts/check-channels.sh [SUNSHINEOS_CHECKOUT]
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
. "$here/channel-env.sh"
fail=0; bad() { echo "FAIL: $*"; fail=1; }
repo=$(cd "$here/.." && pwd); src=${1:-}
repo_url=$(channel SUNSHINE_REPO_URL); key=$(pinned_keys | head -n 1)
[ "$(sed -n 's/^REPO_URL=${SUNSHINE_REPO_URL:-\(.*\)}$/\1/p' "$repo/overlay/usr/bin/sunshine-converge")" = "$repo_url" ] || bad "sunshine-converge: REPO_URL differs from channels.conf"
conv_key=$(sed -n 's/^REPO_KEY=//p' "$repo/overlay/usr/bin/sunshine-converge")
pinned_keys | grep -qx "$conv_key" || bad "sunshine-converge: REPO_KEY is not pinned"
grep -qx "Server = $repo_url" "$repo/README.md" || bad "README.md: Server line differs from channels.conf"
for p in repo-keys sunshine-keyring; do [ -f "$repo/packages/$p/PKGBUILD" ] || bad "packages/$p/PKGBUILD is missing"; done
cmp -s "$repo/packages/sunshine-keyring/PKGBUILD" "$SUNSHINE_KEYRING_SRC/PKGBUILD" || bad "packages/sunshine-keyring/PKGBUILD differs from the sunshine-keyring checkout"
cmp -s "$repo/packages/sunshine-keyring/sunshine-keyring.install" "$SUNSHINE_KEYRING_SRC/sunshine-keyring.install" || bad "sunshine-keyring.install differs from the checkout"
# the retired key and the old releases may only be named by the transition release (and in documents)
stale='2FEC611A7F97ED9A37294C90D16F3BE763A4B6BE|8253720323C575207CC781B5DB345EF676CCD13D|releases/download/(repo|tools)([^-A-Za-z0-9]|$)'
scan() { git -C "$1" grep -nIE "$stale" -- "${@:2}" 2>/dev/null; }
hits=$(scan "$repo" overlay scripts packages bootstrap.sh ':!scripts/publish-transition.sh' ':!scripts/check-channels.sh' ':!scripts/test-release.sh' ':!scripts/test-release-inside.sh' ':!packages/*/engine/*')
[ -z "$hits" ] || bad "retired key or old release still named:
$hits"
if [ -n "$src" ]; then
  [ "$(awk '/^\[sunshine\]/{f=1;next} /^\[/{f=0} f&&/^Server/{print $3}' "$src/profile/airootfs/etc/pacman.conf")" = "$repo_url" ] || bad "profile/airootfs/etc/pacman.conf: [sunshine] Server differs from channels.conf"
  hits=$(scan "$src" overlay profile tools test pkgs build.sh make-iso.sh sunshineos-wsl-build.sh)
  [ -z "$hits" ] || bad "retired key or old release still named in SunshineOS:
$hits"
  extra=$(git -C "$src" ls-files overlay profile | grep -E '(pacman/keyrings/sunshine|sunshine/trust/|repo-keys/|sunshine/channels\.conf)')
  [ -z "$extra" ] || bad "SunshineOS carries its own copy of trust files (they belong to sunshine-keyring): $extra"
  for p in repo-keys sunshine-keyring; do
    cmp -s "$src/pkgs/$p/PKGBUILD" "$repo/packages/$p/PKGBUILD" || bad "SunshineOS pkgs/$p/PKGBUILD differs"
    grep -qx "$p" "$src/profile/packages.x86_64" || bad "profile/packages.x86_64 lacks $p"
  done
fi
[ $fail = 0 ] && echo "channels, keys and package recipes agree"
exit $fail
