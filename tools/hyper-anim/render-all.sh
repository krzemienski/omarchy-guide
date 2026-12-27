#!/usr/bin/env bash
# Render hyper-black loops at full size, then verify them and rebuild the showcase.
#
#   ./render-all.sh            all ten loops
#   ./render-all.sh 3 7        only loops 3 and 7 (metrics and showcase still cover all ten)
#
# Each heavy step runs through `ak host gate` when ak is installed, so it waits
# while the machine is saturated. Extra render.py options go in RENDER_ARGS,
# for example RENDER_ARGS="--res 2560x1600".
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

uv_bin=$(command -v uv || true)
[[ -n $uv_bin ]] || { echo "render-all: uv is not on PATH" >&2; exit 1; }
gate=()
if command -v ak >/dev/null 2>&1; then gate=(ak host gate --); fi

loops=("$@")
(( ${#loops[@]} )) || loops=(1 2 3 4 5 6 7 8 9 10)
read -r -a render_args <<<"${RENDER_ARGS:-}"

start=$(date +%s)
for n in "${loops[@]}"; do
  "${gate[@]}" "$uv_bin" run python render.py video "$n" "${render_args[@]}"
done
echo "render: $(( $(date +%s) - start ))s for ${#loops[@]} loop(s)"

evidence=out
mkdir -p "$evidence"
# re-check every loop, so a partial re-render keeps a complete determinism record
"$uv_bin" run python render.py hashes all | tee "$evidence/determinism.tsv"
"${gate[@]}" "$uv_bin" run python showcase.py
"${gate[@]}" "$uv_bin" run python metrics.py --extra \
  ../../share/hyper-black/showcase/hyper-black-reel.mp4 ../../share/hyper-black/showcase/contact-sheet.jpg
