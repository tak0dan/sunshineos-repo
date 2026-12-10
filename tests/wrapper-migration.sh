#!/usr/bin/env bash
# Usage: PUBLISHED=/path/to/seven/published/desktop-wrapper/archives tests/wrapper-migration.sh
# Fixture upstream payloads isolate the real pacman migration from desktop runtime
# testing. The desktop install matrix separately installs real upstream packages.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
: "${PUBLISHED:?directory containing the seven published sunshine-app-desktop archives}"
PUBLISHED=$(cd "$PUBLISHED" && pwd)
docker run --rm --memory 1g --network none \
  -v "$here:/test:ro" -v "$PUBLISHED:/published:ro" \
  "${IMAGE:-sunshineos-builder}" bash /test/tests/wrapper-migration-inside.sh
