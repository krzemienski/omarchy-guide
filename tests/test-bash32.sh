#!/bin/bash
# Both sides of the setup under bash 3.2, the version that macOS brings, in the public bash:3.2 image.
# Usage: tests/test-bash32.sh [docker|podman]
set -uo pipefail
engine=${1:-docker}
repo=$(cd "$(dirname "$0")/.." && pwd)
image=omarchy-guide-bash32
"$engine" build -q -t "$image" - >/dev/null <<'E' || exit 1
FROM bash:3.2
RUN apk add --no-cache git jq perl-utils coreutils diffutils findutils grep sed gawk zsh && ln -sf /usr/local/bin/bash /bin/bash
E
failed=0
for os in linux mac; do
  "$engine" run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e SETUP_OS=$os -v "$repo:/repo:ro" "$image" bash -c '
    bash --version | head -n 1
    bash /repo/tests/test-setup.sh' || failed=1
done
exit $failed
