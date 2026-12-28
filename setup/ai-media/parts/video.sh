# Video models for ComfyUI.
# shellcheck shell=bash
source "$KIT/parts/image.sh"
video_models=(wan5b ltx ltx-uncensored)

setup_video() {
  comfy_up || { fail "set up image first"; return 1; }
  fetch_models "${video_models[@]}"
}
verify_video() {
  check_models "${video_models[@]}"
  check "ffprobe, to check clips" have ffprobe
  $generate || return 0
  made "clip without sound" --watch wan5b-t2v
  made "clip from text" --watch ltx25-t2v
  made "clip from an image" --watch ltx25-i2v
  made "clip from text, uncensored" --watch ltx25-t2v --uncensored
}
remove_video() {
  local model files=()
  for model in "${video_models[@]}"; do
    while IFS= read -r file; do [[ -f $comfy_home/models/$file ]] && files+=("$comfy_home/models/$file"); done \
      < <(awk -F'\t' -v m="$model" '$1 == m { print $6 }' "$KIT/models.tsv")
  done
  ((${#files[@]})) || { skipped "no video models here"; return; }
  du -ch "${files[@]}"
  if confirm "Delete these files?"; then rm -f "${files[@]}" && changed "video models removed"; fi
}
