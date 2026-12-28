# Short commands and launchers.
# shellcheck shell=bash
tools=(ai-gpu comfy-run gpu-watch)
# Name|address|icon path, or a few letters for a made icon. Open WebUI answers /favicon.ico with a web
# page, so each icon is named; the Stable Diffusion WebUI has none and is not running until it is opened.
apps=("AI Chat|http://localhost:8080|/static/favicon.png" "ComfyUI|http://localhost:8188|/assets/favicon.ico"
  "Stable Diffusion|http://localhost:7860|SD")

own_address() { ip -4 route get 1.1.1.1 | awk '{ for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1) }'; }
reachable() { timeout 2 bash -c "exec 3<>/dev/tcp/$1/$2"; } # ADDRESS PORT
launcher() { grep -lF "$1" "$HOME"/.local/share/applications/*.desktop 2>/dev/null | head -n 1; }

# The largest picture in an icon file at URL, saved as a real PNG at DEST. Omarchy stores a
# downloaded icon as .png whatever it is, and ComfyUI's is an .ico.
icon_png() { # URL DEST
  local tmp frame rc
  # ImageMagick tells an .ico by its extension only, so the download keeps it.
  tmp=$(mktemp --suffix=".${1##*.}") || return 1
  curl -fsS -m 10 -o "$tmp" "$1" || { rm -f "$tmp"; return 1; }
  frame=$(magick identify -format '%[fx:w*h] %p\n' "$tmp" 2>/dev/null | sort -rn | awk 'NR == 1 { print $2 }')
  magick "${tmp}[${frame:-0}]" -resize '256x256>' "png:$2"
  rc=$?
  rm -f "$tmp"
  return "$rc"
}

setup_access() {
  local tool app name url icon png
  mkdir -p "$HOME/.local/bin"
  for tool in "${tools[@]}"; do
    if [[ $(readlink "$HOME/.local/bin/$tool") == "$KIT/bin/$tool" ]]; then ok "$tool"
    elif [[ -e $HOME/.local/bin/$tool && ! -L $HOME/.local/bin/$tool ]]; then fail "$HOME/.local/bin/$tool is a file of yours"
    else ln -sfn "$KIT/bin/$tool" "$HOME/.local/bin/$tool"; changed "$tool"; fi
  done
  for app in "${apps[@]}"; do
    IFS='|' read -r name url icon <<<"$app"
    if [[ -n $(launcher "$url") ]]; then ok "launcher $name"; continue; fi
    png=$(mktemp --suffix=.png) || return 1
    if [[ $icon != /* ]]; then
      magick -size 256x256 xc:'#121212' -fill '#e8590c' -font "$(fc-match -f '%{file}' sans:bold)" -pointsize 120 -gravity center \
        -annotate 0 "$icon" "png:$png" || { rm -f "$png"; return 1; }
    elif ! icon_png "$url$icon" "$png"; then
      rm -f "$png"
      fail "launcher $name: no icon at $url$icon; is the service running?"
      continue
    fi
    omarchy webapp install "$name" "$url" "$png" >/dev/null || { rm -f "$png"; return 1; }
    rm -f "$png"
    changed "launcher $name"
  done
}
verify_access() {
  local tool app name url port
  for tool in "${tools[@]}"; do check "$tool" test -x "$HOME/.local/bin/$tool"; done
  for app in "${apps[@]}"; do
    IFS='|' read -r name url _ <<<"$app"
    check "launcher $name" test -n "$(launcher "$url")"
  done
  check "this test can see an open port (22)" reachable "$(own_address)" 22
  for port in 8080 8188 11434 1234; do
    check "port $port is closed to the network" refused reachable "$(own_address)" "$port"
  done
}
remove_access() {
  local tool app name url
  for tool in "${tools[@]}"; do [[ $(readlink "$HOME/.local/bin/$tool") != "$KIT/bin/$tool" ]] || rm "$HOME/.local/bin/$tool"; done
  for app in "${apps[@]}"; do
    IFS='|' read -r name url _ <<<"$app"
    [[ -z $(launcher "$url") ]] || omarchy webapp remove "$name" >/dev/null
  done
  changed "commands and launchers removed"
}
