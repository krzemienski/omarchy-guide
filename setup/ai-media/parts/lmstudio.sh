# LM Studio beside Ollama, started only when wanted, so the two do not fight over the GPU.
# shellcheck shell=bash
lms_url=http://127.0.0.1:1234

lms() { "$HOME/.lmstudio/bin/lms" "$@"; }
lms_ready() { [[ -x $HOME/.lmstudio/bin/lms ]]; }
lms_code() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$lms_url/v1/models"; }

setup_lmstudio() {
  if pacman -Qq lmstudio-bin >/dev/null 2>&1; then ok "LM Studio"; else
    omarchy pkg add lmstudio-bin || return 1
    changed "LM Studio"
  fi
  if ! lms_ready; then
    say "  Open LM Studio once, then run this part again. In Developer > Server Settings:"
    say "  port 1234, serve on the local network off, require authentication on, idle unload 5 minutes."
    say "  Create a token there; Open WebUI asks for it under Settings > Connections, with"
    say "  the address http://172.30.77.1:1234/v1"
    return
  fi
  if lms ls 2>/dev/null | grep -qi 'muse-glimmer'; then ok "the coding model is in LM Studio"; return; fi
  local blob
  blob=/var/lib/ollama-models/blobs/sha256-$(awk -F'\t' '$1 == "coder" { print $8 }' "$KIT/models.tsv")
  [[ -r $blob ]] || { skipped "the coding model: set up ollama first"; return; }
  mkdir -p "$HOME/.lmstudio/models/AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF"
  ln -sfn "$blob" "$HOME/.lmstudio/models/AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF/$(awk -F'\t' '$1 == "coder" { print $5 }' "$KIT/models.tsv")"
  changed "the coding model is linked into LM Studio"
}
verify_lmstudio() {
  check "LM Studio" pacman -Qq lmstudio-bin
  check "opened once" lms_ready
  if [[ $(lms_code) == 000 ]]; then skipped "its server is off, as it should be when not in use"
  else
    check "its server wants a token" bash -c "[[ $(lms_code) == 401 || $(lms_code) == 403 ]]"
    check "only this machine can reach it" bash -c "! ss -Hltn 'sport = :1234' | awk '{ print \$4 }' | grep -vqE '^(127\.0\.0\.1|172\.30\.77\.1):'"
  fi
}
remove_lmstudio() {
  if confirm "Remove LM Studio and every model downloaded in it?"; then omarchy remove ai lm studio && changed "LM Studio removed"
  else skipped "LM Studio stays"; fi
}
