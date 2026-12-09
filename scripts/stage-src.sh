#!/usr/bin/env bash
# Turns a SunshineOS checkout into the source tarball of sunshine-payload (the tree is laid out
# like the installed files). sunshine-base and sunshine-update are packages of the SunshineOS repository now (tools/stage-base.sh there).
# usage: scripts/stage-src.sh /path/to/SunshineOS      (the payload needs a finished tools/import-end4.sh run in that checkout)
set -euo pipefail
SRC=${1:?path to the SunshineOS checkout}
HERE=$(cd "$(dirname "$0")/.." && pwd)
A=$SRC/profile/airootfs
# File modes are normalised (dirs 755, files 644, or 755 when the owner can execute), owner root: a checkout made with a restrictive
# umask or ACL (770/660) must never reach another machine, where rsync/pacman would apply it to system directories.
normalise() { find "$1" -type d -exec chmod u=rwx,go=rx,g-s {} +; find "$1" -type f -perm -u+x -exec chmod 755 {} +; find "$1" -type f ! -perm -u+x -exec chmod 644 {} +; }
pack() { tar --zstd --owner=0 --group=0 --numeric-owner -C "$1" -cf "$2" .; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

# ---- sunshine-payload: the Hyprland dots, Python venv, session files (applied by sunshine-doctor / sunshine-payload-apply)
P=$A/usr/share/sunshine/hyprland
if [ -d "$P/root" ]; then
  mkdir -p "$T/pay/usr/share/sunshine/hyprland"; cp -a "$P/root" "$P/packages.txt" "$T/pay/usr/share/sunshine/hyprland/"
  normalise "$T/pay"; pack "$T/pay" "$HERE/packages/sunshine-payload/sunshine-payload-src.tar.zst"
  echo "sunshine-payload source: $(du -h "$HERE/packages/sunshine-payload/sunshine-payload-src.tar.zst" | cut -f1)"
else echo "no Hyprland payload in the checkout (run tools/import-end4.sh); sunshine-payload not staged"; fi
