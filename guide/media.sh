#!/bin/bash
# Small copies of the moving backgrounds for the interactive guide: guide/media.sh DIR
set -euo pipefail
out=$(realpath -m -- "${1:?name a folder}"); cd "$(dirname "$0")/.." ; mkdir -p "$out"
for f in share/hyper-black/backgrounds/loops/*.mp4 share/hyper-themes/backgrounds/*/loops/*.mp4; do
  theme=hyper-black; [[ $f == share/hyper-black/* ]] || theme=$(basename "$(dirname "$(dirname "$f")")")
  width=360 quality=33; [[ $(basename "$f") != 01* ]] || width=720 quality=32 # scene 1 is also the desktop on the page
  nice -n 19 ffmpeg -nostdin -v error -y -threads 2 -i "$f" -an -vf "fps=15,scale=$width:-2,format=yuv420p" \
    -c:v libx264 -threads 2 -preset medium -crf "$quality" -movflags +faststart -map_metadata -1 "$out/$theme.$(basename "$f")"
done
