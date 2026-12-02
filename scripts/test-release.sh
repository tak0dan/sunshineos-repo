#!/usr/bin/env bash
# Rehearses a whole release with THROW-AWAY keys in a disposable container without network: builds the packages, runs
# release-channels.sh and publish-transition.sh, then upgrades a system that only trusts the "old" key, and checks
# sunshine-toolsync, the pre-update hooks and sunshine-converge. github.com is a local HTTPS server in the container.
#   SRC=  KEYRING_SRC=  REPOKEYS_SRC=   checkouts (committed state is tested)
#   DEPS=        directory with the other packages sunshine-base needs (an out/repo)
#   OLD_TREE=    the usr/ tree of the PUBLISHED old sunshine-base (its tools are what installed systems run)
#   WORK=        empty scratch directory (kept for inspection)
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
: "${SRC:?}" "${KEYRING_SRC:?}" "${REPOKEYS_SRC:?}" "${DEPS:?}" "${OLD_TREE:?}" "${WORK:?}"
IMAGE=${IMAGE:-sunshineos-builder}
mkdir -p "$WORK"; WORK=$(cd "$WORK" && pwd)
[ -z "$(ls -A "$WORK")" ] || { echo "$WORK is not empty" >&2; exit 1; }
for pair in "src:$SRC" "keyring:$KEYRING_SRC" "repo-keys:$REPOKEYS_SRC" "dist:$here"; do
  git clone -q --depth 1 "file://$(cd "${pair#*:}" && pwd)" "$WORK/${pair%%:*}"
done
mkdir -p "$WORK/deps" "$WORK/old-tree"; cp -r "$OLD_TREE/." "$WORK/old-tree/"
for n in sunshine-snapshot sunshine-pacman-guard sunshine-preflight sunshine-mirrors sunshine-handoff sunshine-toolbox uni-pkg-git; do
  f=$(ls "$DEPS/$n"-[0-9r]*.pkg.tar.zst | sort -V | tail -1); cp "$f" "$WORK/deps/"
done
run() { docker run --rm --memory 2g --network none --add-host github.com:127.0.0.1 --add-host archlinux.org:127.0.0.1 \
  --name "${NAME:-t4-keys-release-$$}" -e HOST_UID="$(id -u)" -e HOST_GID="$(id -g)" -v "$WORK:/w" "$IMAGE" bash /w/dist/scripts/test-release-inside.sh "$1"; }
run keys
( cd "$WORK/dist" && scripts/gen-lists.sh "$WORK/src" >/dev/null && scripts/stage-src.sh "$WORK/src" )
run rehearse
