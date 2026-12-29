#!/usr/bin/env bash
# The files that must repeat the addresses or the key of sunshine-keyring still agree with it, and nothing active still
# names the retired key or the old releases. usage: scripts/check-channels.sh [SUNSHINEOS_CHECKOUT]
# With a SunshineOS checkout, its copies of the sunshine-keyring and repo-keys recipes must match those two repositories
# (SUNSHINE_KEYRING_SRC and SUNSHINE_REPO_KEYS_SRC; repo-keys defaults to ../repo-keys).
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
# the retired key and the old releases may only be named by the transition release (and in documents)
stale='2FEC611A7F97ED9A37294C90D16F3BE763A4B6BE|8253720323C575207CC781B5DB345EF676CCD13D|releases/download/(repo|tools)([^-A-Za-z0-9]|$)'
scan() { git -C "$1" grep -nIE "$stale" -- "${@:2}" 2>/dev/null; }
hits=$(scan "$repo" overlay scripts packages bootstrap.sh ':!scripts/publish-transition.sh' ':!scripts/check-channels.sh' ':!scripts/test-release.sh' ':!scripts/test-release-inside.sh' ':!packages/*/engine/*')
[ -z "$hits" ] || bad "retired key or old release still named:
$hits"
if [ -n "$src" ]; then
  [ "$(awk '/^\[sunshine\]/{f=1;next} /^\[/{f=0} f&&/^Server/{print $3}' "$src/profile/airootfs/etc/pacman.conf")" = "$repo_url" ] || bad "profile/airootfs/etc/pacman.conf: [sunshine] Server differs from channels.conf"
  # the update engine's own tests and its rotation record name the old keys as history, not as trust
  hits=$(scan "$src" overlay profile tools test pkgs build.sh make-iso.sh sunshineos-wsl-build.sh ':!pkgs/*/engine/tests/*' ':!pkgs/*/engine/bootstrap-rust/ROTATION.md' ':!pkgs/*/engine/bootstrap-rust/src/gpg.rs')
  [ -z "$hits" ] || bad "retired key or old release still named in SunshineOS:
$hits"
  extra=$(git -C "$src" ls-files overlay profile | grep -E '(pacman/keyrings/sunshine|sunshine/trust/|repo-keys/|sunshine/channels\.conf)')
  [ -z "$extra" ] || bad "SunshineOS carries its own copy of trust files (they belong to sunshine-keyring): $extra"
  # the converter must not carry copies that drift: its sddm helper is the one SunshineOS ships, and its package lists are what gen-lists.sh makes of the ISO's
  [ ! -f "$src/overlay/system/usr/local/bin/sunshine-sddm-theme" ] || cmp -s "$repo/overlay/usr/bin/sunshine-sddm-theme" "$src/overlay/system/usr/local/bin/sunshine-sddm-theme" || bad "sunshine-sddm-theme differs from SunshineOS overlay/system/usr/local/bin/sunshine-sddm-theme"
  if [ -f "$src/profile/packages.x86_64" ] && [ -f "$src/hyprland/packages.txt" ]; then tmp=$(mktemp -d); cp -r "$repo/scripts" "$repo/package-list" "$tmp/" 2>/dev/null; mkdir -p "$tmp/package-list"
  "$tmp/scripts/gen-lists.sh" "$src" >/dev/null 2>&1; for l in desktop hyprland; do cmp -s "$tmp/package-list/$l.txt" "$repo/package-list/$l.txt" || bad "package-list/$l.txt is stale: run scripts/gen-lists.sh $src"; done; rm -rf "$tmp"; fi
  # the opt-in family repositories ([sunshine-testing], [sunshine-ferum], [sunshine-sangvine]; docs/REPOSITORIES.md) are signed by a key that installed systems pin, and their addresses are derivable (repo-2026d -> repo-<id>-2026d)
  toml=$src/overlay/system/usr/share/sunshine/repos.toml
  for rid in testing ferum sangvine; do
    if [ -f "$toml" ] && grep -q "^id = \"$rid\"" "$toml"; then
      tkey=$(sed -n "/^id = \"$rid\"/,/^\[\[/s/^needs_key_fingerprint = \"\(.*\)\"/\1/p" "$toml")
      pinned_keys | grep -qx "$tkey" || bad "repos.toml: the $rid repository names key '${tkey:-none}', which is not pinned"
      [[ $repo_url =~ /repo-[0-9A-Za-z.]+$ ]] || bad "channels.conf: SUNSHINE_REPO_URL does not end in repo-<suffix>: no $rid address can be derived"
    fi
  done
  : "${SUNSHINE_REPO_KEYS_SRC:=$repo/../repo-keys}"
  same() { cmp -s "$src/pkgs/$1" "$2" || bad "SunshineOS pkgs/$1 differs from $2 (or one of them is missing)"; }
  same sunshine-keyring/PKGBUILD "$SUNSHINE_KEYRING_SRC/PKGBUILD"
  same sunshine-keyring/sunshine-keyring.install "$SUNSHINE_KEYRING_SRC/sunshine-keyring.install"
  same repo-keys/PKGBUILD "$SUNSHINE_REPO_KEYS_SRC/PKGBUILD"
  for p in repo-keys sunshine-keyring; do
    grep -qx "$p" "$src/profile/packages.x86_64" || bad "profile/packages.x86_64 lacks $p"
  done
fi
[ $fail = 0 ] && echo "channels, keys and package recipes agree"
exit $fail
