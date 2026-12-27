about="Chrome as the browser, the Hyper terminal, and two commands that install and remove AppImages like real apps"
recommended=yes
# Their page: share/appimage/README.md
hyper_url=https://github.com/vercel/hyper/releases/download/v3.4.1/Hyper-3.4.1.AppImage
hyper_sum=5050be667fe56d6871ed6f86b3b03a023b2b75aa91329a82c2f15ff7ed66b63c
bin=$HOME/.local/bin

tool_has() { [[ -x $bin/$1 ]] && cmp -s "$here/share/appimage/$1" "$bin/$1"; }
tool_there() { [[ -e $bin/$1 ]]; }
tool_do() { file_from "$here/share/appimage/$1" ".local/bin/$1" 755; }
tool_undo() { file_undo - ".local/bin/$1"; }
hyper_has() { [[ -f $HOME/.local/share/applications/hyper.desktop && $(sum "$HOME/.local/share/appimages/hyper/Hyper.AppImage" 2>/dev/null) == "$hyper_sum" ]]; }
hyper_do() {
  local to had=""; [[ ! -f $HOME/.local/share/applications/hyper.desktop ]] || had=1; to=$(mktemp -d) || return 1
  curl -fsSL --max-time 600 -o "$to/Hyper.AppImage" "$hyper_url" && [[ $(sum "$to/Hyper.AppImage") == "$hyper_sum" ]] && "$here/share/appimage/appimage-install" --extract-and-run "$to/Hyper.AppImage" >/dev/null
  local result=$?; rm -rf "$to"; ((result)) || [[ $had ]] || mark "app hyper"; return $result
}
# --extract-and-run: this AppImage has the old runtime, and this way it needs no extra package.
hyper_undo() { [[ ! -f $HOME/.local/share/applications/hyper.desktop ]] || { marked "app hyper" || return 0; "$here/share/appimage/appimage-remove" hyper >/dev/null && unmark "app hyper"; }; }

browser_get() { omarchy default browser 2>/dev/null; }
browser_set() {
  local command=$1; [[ -n $1 ]] || return 0
  case $1 in chrome) command=google-chrome-stable ;; edge) command=microsoft-edge-stable ;; zen) command=zen-browser ;; esac
  # Chrome is installed when it is missing; your earlier browser is not, when you have removed it since.
  if [[ $1 == chrome ]]; then have "$command" || can_root || return 1
  elif ! have "$command"; then note "$1 is not installed any more, so it cannot be the default"; return 1; fi
  omarchy default browser --install "$1" >/dev/null # right here, not in a window of its own
}

steps() {
  step "Chrome is the default browser" value browser chrome browser
  step "appimage-install" tool appimage-install
  step "appimage-remove" tool appimage-remove
  step "Hyper 3.4.1" hyper
}
