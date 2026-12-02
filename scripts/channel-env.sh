# shellcheck shell=bash
# Sourced by the release scripts: loads sunshine-keyring/release/lib.sh (addresses, pins, public keys, signing).
: "${SUNSHINE_KEYRING_SRC:=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/../../newpkgs/sunshine-keyring}"
[ -f "$SUNSHINE_KEYRING_SRC/release/lib.sh" ] || { echo "error: no sunshine-keyring checkout at $SUNSHINE_KEYRING_SRC (set SUNSHINE_KEYRING_SRC)" >&2; exit 1; }
. "$SUNSHINE_KEYRING_SRC/release/lib.sh"
