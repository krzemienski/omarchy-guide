#!/bin/bash
# Both sides of the setup under bash 3.2, the version that macOS brings, in the public bash:3.2 image.
# Usage: tests/test-bash32.sh [docker|podman]
set -uo pipefail
engine=${1:-docker}
repo=$(cd "$(dirname "$0")/.." && pwd)
image=omarchy-guide-bash32
"$engine" build -q -t "$image" - >/dev/null <<'E' || exit 1
FROM bash:3.2
RUN apk add --no-cache git jq perl-utils coreutils diffutils findutils grep sed gawk zsh python3 && ln -sf /usr/local/bin/bash /bin/bash
E
failed=0
"$engine" run --rm "$image" bash --version | head -n 1
in_it() { "$engine" run --rm --user "$(id -u):$(id -g)" -e HOME=/tmp -e "SETUP_OS=$1" -v "$repo:/repo:ro" "$image" bash "/repo/tests/$2" 2>&1 | sed "s/^/$1 ${2%.sh}: /"; return "${PIPESTATUS[0]}"; }
jobs=()
in_it linux test-setup.sh & jobs+=($!)
in_it mac test-setup.sh & jobs+=($!)
in_it mac test-mac-parts.sh & jobs+=($!)
for job in "${jobs[@]}"; do wait "$job" || failed=1; done
exit $failed
