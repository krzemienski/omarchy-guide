#!/bin/bash
# Run install-mac.sh under bash 3.2 (public bash:3.2 image) against a stand-in home.
# osascript, code and omp inside are stubs. Usage: test-mac.sh [docker|podman]
set -u
ENGINE=${1:-docker}
REPO=$(cd "$(dirname "$0")/../../.." && pwd)
BG=$(mktemp -d /tmp/hyper-bg.XXXXXX)
trap 'rm -rf "$BG"' EXIT
mkdir -p "$BG/loops"
for n in 01-one 02-two; do
  printf 'fake png' >"$BG/$n.png"
  printf 'fake mp4' >"$BG/loops/$n.mp4"
done
"$ENGINE" run --rm -v "$REPO/share/hyper-themes:/work:ro" -v "$BG:/bg:ro" \
  -v "$REPO/tools/hyper-themes/tests/mac-in-container.sh:/test.sh:ro" bash:3.2 bash /test.sh
