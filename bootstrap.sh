#!/bin/sh
# Turns an Arch Linux system into Sunshine OS. Needs only pacman and curl:
#   curl -fsSL https://raw.githubusercontent.com/tak0dan/sunshineos-repo/main/bootstrap.sh | sudo sh -s -- --loop
# Pass --convert to also switch identity, services and the boot menu (see the README), --dry-run to only look.
# Also: --sun NAME [--moons a,b,c] (choose an edition and its add-ons), --repos cachyos,athena,garuda,steamos (optional repositories),
# --list-suns (print what can be chosen). Bad names are refused before anything changes.
set -eu
[ "$(id -u)" -eq 0 ] || { echo "run as root: ... | sudo sh -s -- --loop"; exit 1; }
command -v pacman >/dev/null || { echo "this is not an Arch based system"; exit 1; }
command -v curl >/dev/null || pacman -Sy --noconfirm curl
tmp=$(mktemp); trap 'rm -f "$tmp"' EXIT
# SUNSHINE_CONVERGE_REF pins the converter to a tag or commit (default: main). Everything it installs is signed with the pinned key.
curl --proto '=https' --tlsv1.2 -fsSL "https://raw.githubusercontent.com/tak0dan/sunshineos-repo/${SUNSHINE_CONVERGE_REF:-main}/overlay/usr/bin/sunshine-converge" -o "$tmp"
chmod +x "$tmp"
exec bash "$tmp" "$@"
