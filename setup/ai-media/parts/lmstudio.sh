# LM Studio beside Ollama, started only when wanted, so the two do not fight over the GPU.
# shellcheck shell=bash
lms_url=http://127.0.0.1:1234

lms_ready() { [[ -x $HOME/.lmstudio/bin/lms ]]; }
lms_open() { pgrep -f '/(lm-studio|llmster)( |$)' >/dev/null; }
lms_code() { curl -s -m 5 -o /dev/null -w '%{http_code}' "$lms_url/v1/models"; }

# lms_setting FILE FILTER CHECK: change one of its settings files, unless it is right already.
lms_setting() {
  local new
  jq -e "$3" "$1" >/dev/null 2>&1 && return 1
  new=$(mktemp "$1.XXXXXX") || return 2
  if jq "$2" "$1" >"$new" && [[ -s $new ]]; then chmod --reference="$1" "$new" && mv "$new" "$1"
  else rm -f "$new"; return 2; fi
}

# Its server answers anyone on this machine until a token is required, so it must not start by itself.
# LM Studio writes these files when it closes, so they are changed only while it is closed.
lms_settings() {
  local server=$HOME/.lmstudio/.internal/http-server-config.json app=$HOME/.lmstudio/settings.json did=false
  [[ -f $server && -f $app ]] || { skipped "LM Studio's settings: open it once first"; return; }
  if lms_open; then skipped "LM Studio's settings: close it, then run this part again"; return; fi
  lms_setting "$server" '.autoStartOnLaunch = false | .networkInterface = "127.0.0.1"' \
    '.autoStartOnLaunch == false and .networkInterface == "127.0.0.1"'
  case $? in 0) did=true ;; 2) fail "could not change $server"; return ;; esac
  lms_setting "$app" '.developer.jitModelTTL = { enabled: true, ttlSeconds: 300 }' \
    '.developer.jitModelTTL == { enabled: true, ttlSeconds: 300 }'
  case $? in 0) did=true ;; 2) fail "could not change $app"; return ;; esac
  if $did; then changed "its server starts only when you start it, and unloads after 5 idle minutes"
  else ok "its server starts only when you start it"; fi
}

setup_lmstudio() {
  if pacman -Qq lmstudio-bin >/dev/null 2>&1; then ok "LM Studio"; else
    omarchy pkg add lmstudio-bin || return 1
    changed "LM Studio"
  fi
  if ! lms_ready; then
    say "  Open LM Studio once, then run this part again. In Developer > Server Settings:"
    say "  serve on the local network off, require authentication on."
    say "  Create a token there; Open WebUI asks for it under Settings > Connections, with"
    say "  the address http://172.30.77.1:1234/v1"
    return
  fi
  lms_settings
  local blob link
  blob=/var/lib/ollama-models/blobs/sha256-$(awk -F'\t' '$1 == "coder" { print $8 }' "$KIT/models.tsv")
  link=$HOME/.lmstudio/models/AtomicChat/Muse-Glimmer-1.5-30B-Uncensored-GGUF/$(awk -F'\t' '$1 == "coder" { print $5 }' "$KIT/models.tsv")
  # Look at the file: asking lms would start LM Studio in the background.
  if [[ -r $link ]]; then ok "the coding model is in LM Studio"; return; fi
  [[ -r $blob ]] || { skipped "the coding model: set up ollama first"; return; }
  mkdir -p "$(dirname "$link")"
  ln -sfn "$blob" "$link"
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
