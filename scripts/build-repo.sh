#!/usr/bin/env bash
# Builds the [sunshine] repository: stages the sources from a SunshineOS checkout, builds packages/* in a clean Arch container, adds the
# AUR-built packages the ISO build already made (SunshineOS/repo), and writes the repo database. Result: out/repo/
# Signs it too when SUNSHINE_SIGNING_HOME names the key directory (releases are signed by scripts/release-channels.sh).
# usage: scripts/build-repo.sh /path/to/SunshineOS        (needs Docker and the sunshineos-builder image from the SunshineOS build)
set -euo pipefail
SRC=${1:?path to the SunshineOS checkout}
cd "$(dirname "$0")/.."
OUT=$PWD/out/repo; mkdir -p "$OUT"
scripts/gen-lists.sh "$SRC" >/dev/null
scripts/stage-src.sh "$SRC"
chmod -R a+rX packages "$SRC/repo" 2>/dev/null || true
docker run --rm --network host -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" -v "$PWD/packages:/packages:ro" -v "$OUT:/out" -v "$SRC/repo:/aur:ro" -v "$PWD/scripts:/scripts:ro" \
  "${SUNSHINE_BUILDER:-sunshineos-builder}" bash -c '
  set -e
  id builder &>/dev/null || useradd -m builder
  mkdir -p /build && chown builder /build
  if ! command -v cargo >/dev/null 2>&1; then
    pacman -Syu --noconfirm --needed rust >/dev/null
  fi
  pacman -S --needed --noconfirm python-pillow gtk4 libadwaita >/dev/null   # the theme package tests need Pillow; windfall compiles against GTK4
  for d in /packages/*/; do
    p=$(basename "$d"); [ -f "$d/PKGBUILD" ] || continue
    sudo -H -u builder bash -c "rm -rf /build/$p && cp -r /packages/$p /build/$p && cd /build/$p && makepkg -df --noconfirm >/tmp/build-$p.log 2>&1" \
      || { echo "FAILED: $p"; tail -20 /tmp/build-$p.log; exit 1; }
    rm -f /out/$p-[0-9]*.pkg.tar.zst; cp /build/$p/*.pkg.tar.zst /out/   # as root: the builder user cannot write to a host-owned directory
    echo "built $p"
  done
  # our own packages built by the ISO build
  for f in /aur/*.pkg.tar.zst; do
    case "$f" in *-debug-*|*/calamares-*|*/illogical-impulse-*) continue;; esac   # illogical-impulse comes from end-4 (ISO only)
    n=${f##*/}; n=${n%-*-*-*}
    # A prepacked third-party copy (pkgrel 0.1) is for the ISO only: published here, the AUR would never update it. The Store and UNI
    # stay, sunshine-base depends on them.
    case "$f" in *-0.1-*.pkg.*) case "$n" in sunshine-*|uni-pkg*) ;; *) continue;; esac;; esac
    if [ -d "/packages/$n" ]; then continue; fi   # built from packages/ above: an older copy in SunshineOS/repo must never replace it
    for o in /out/"$n"-*.pkg.tar.zst*; do b=${o##*/}; [ "${b%-*-*-*}" != "$n" ] || rm -f "$o"; done   # an older version listed after the new one would win in the database
    cp -f "$f" /out/
  done
  bash /scripts/fix-pkg-modes-inside.sh /out
  cd /out && rm -f sunshine.db* sunshine.files* && repo-add -q sunshine.db.tar.gz ./*.pkg.tar.zst
  chown -R "$HOST_UID:$HOST_GID" /out'
if [ -n "${SUNSHINE_SIGNING_HOME:-}" ]; then scripts/sign-repo.sh "$SUNSHINE_SIGNING_HOME" "$OUT"; else echo "unsigned (sign with scripts/release-channels.sh --key-dir DIR)"; fi
ls -la "$OUT" | awk '{print $5, $9}' | tail -n +4
