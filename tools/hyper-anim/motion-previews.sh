#!/usr/bin/env bash
# Make a small moving picture (animated WebP, 480x300, the whole 20 s loop) of every
# background loop, for READMEs: GitHub plays those and does not play mp4 files.
#   ./motion-previews.sh [THEME...]     only the missing or outdated ones are made
# Output: share/hyper-themes/media/THEME/NN-slug.webp
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/../../share"
themes=("$@"); ((${#themes[@]})) || { themes=(hyper-black); for d in hyper-themes/backgrounds/*/; do themes+=("$(basename "$d")"); done; }
gate=(); if command -v ak >/dev/null 2>&1; then gate=(ak host gate --); fi
for t in "${themes[@]}"; do
  src=hyper-themes/backgrounds/$t/loops; [[ $t == hyper-black ]] && src=hyper-black/backgrounds/loops
  out=hyper-themes/media/$t; mkdir -p "$out"
  for old in "$out"/*.webp; do [[ ! -e $old || -e $src/$(basename "$old" .webp).mp4 ]] || rm "$old"; done
  for f in "$src"/*.mp4; do
    w=$out/$(basename "$f" .mp4).webp
    [[ -s $w && $w -nt $f ]] && continue
    "${gate[@]}" ffmpeg -nostdin -v error -y -i "$f" -vf "fps=10,scale=480:-2:flags=lanczos" -c:v libwebp_anim -q:v 50 -compression_level 4 -loop 0 -an "$out/.new.webp"
    mv "$out/.new.webp" "$w"; echo "$w $(stat -c %s "$w")"
  done
done
