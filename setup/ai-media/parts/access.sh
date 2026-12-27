# Short commands and launchers.
# shellcheck shell=bash
tools=(ai-gpu comfy-run gpu-watch)
apps=("AI Chat|http://localhost:8080" "ComfyUI|http://localhost:8188")

own_address() { ip -4 route get 1.1.1.1 | awk '{ for (i = 1; i < NF; i++) if ($i == "src") print $(i + 1) }'; }
reachable() { timeout 2 bash -c "exec 3<>/dev/tcp/$1/$2"; } # ADDRESS PORT
launcher() { grep -lF "$1" "$HOME"/.local/share/applications/*.desktop 2>/dev/null | head -n 1; }

setup_access() {
  local tool app
  mkdir -p "$HOME/.local/bin"
  for tool in "${tools[@]}"; do
    if [[ $(readlink "$HOME/.local/bin/$tool") == "$KIT/bin/$tool" ]]; then ok "$tool"
    elif [[ -e $HOME/.local/bin/$tool && ! -L $HOME/.local/bin/$tool ]]; then fail "$HOME/.local/bin/$tool is a file of yours"
    else ln -sfn "$KIT/bin/$tool" "$HOME/.local/bin/$tool"; changed "$tool"; fi
  done
  for app in "${apps[@]}"; do
    if [[ -n $(launcher "${app#*|}") ]]; then ok "launcher ${app%|*}"; continue; fi
    omarchy webapp install "${app%|*}" "${app#*|}" "${app#*|}/favicon.ico" >/dev/null || return 1
    changed "launcher ${app%|*}"
  done
}
verify_access() {
  local tool app port
  for tool in "${tools[@]}"; do check "$tool" test -x "$HOME/.local/bin/$tool"; done
  for app in "${apps[@]}"; do check "launcher ${app%|*}" test -n "$(launcher "${app#*|}")"; done
  check "this test can see an open port (22)" reachable "$(own_address)" 22
  for port in 8080 8188 11434 1234; do
    check "port $port is closed to the network" refused reachable "$(own_address)" "$port"
  done
}
remove_access() {
  local tool app
  for tool in "${tools[@]}"; do [[ $(readlink "$HOME/.local/bin/$tool") != "$KIT/bin/$tool" ]] || rm "$HOME/.local/bin/$tool"; done
  for app in "${apps[@]}"; do [[ -z $(launcher "${app#*|}") ]] || omarchy webapp remove "${app%|*}" >/dev/null; done
  changed "commands and launchers removed"
}
