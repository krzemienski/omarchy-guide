about="the ten Hyper themes for macOS, its terminals, the coding agents and VS Code; switches to hyper-black"
recommended=yes
# Its own page: share/hyper-themes/README.md

source "$here/setup/kinds/choice.sh"
source "$here/setup/kinds/stats.sh"
tool=$here/share/hyper-themes/install-mac.sh
kind=--animated; if [[ $(choice moving "${SETUP_MOVING:-}") == no ]]; then kind=--plain; fi
theme_now() { sed -n 's/^value=//p' "${XDG_STATE_HOME:-$HOME/.local/state}/hyper-themes/active.system" 2>/dev/null; }
themes() { /bin/bash "$tool" "$@" 2>&1; }
problems() { grep -E 'FAILED|error:|Automation' <<<"$1" | sed 's/^ */    /'; }

# Every file in every terminal and agent that is here. A look finds nothing left to do, then all is in place.
files_has() { local out; out=$(themes --theme all "$kind" --dry-run) && ! grep -qE ' would |would (install|run|update)' <<<"$out"; }
files_do() { local out; out=$(themes --theme all "$kind") || { problems "$out"; return 1; }; }

on_has() { # switched once; after that your choices stay, unless you name a theme
  made "theme switched" || return 1
  [[ -z ${SETUP_THEME:-} || $(theme_now) == "$SETUP_THEME" ]] || return 1
  [[ $(theme_now) == "$1" ]] || yours=yours
}
on_do() {
  local out
  note "macOS may ask whether this terminal may control System Events. That is for dark mode and the desktop picture;"
  note "every program in this terminal can use it then. You find it again under Privacy & Security, Automation."
  out=$(themes --theme "$1" "$kind" --with system --activate) || { problems "$out"; return 1; }
  grep -E 'by hand|need a restart' <<<"$out" | sed 's/^ */    /'
  mark "theme switched"
}
on_undo() {
  local out; out=$(themes --theme all --uninstall --animated --plain) || { problems "$out"; return 1; }
  ! made "theme switched" || unmark "theme switched"
  rm -f "$state/choice/moving" "$state/choice/keep"
}

steps() {
  local wanted=${SETUP_THEME:-hyper-black} stats_changed=""
  [[ -f $here/share/hyper-themes/palettes/$wanted.toml ]] || { step "no such theme: $wanted" false; return; }
  if [[ $mode == remove ]]; then step "the Hyper themes, and back to your earlier colours" on; return; fi
  step "the ten themes, for every terminal and agent that is here" files
  if [[ -z ${SETUP_THEME:-} && $(choice keep "${SETUP_KEEP_THEME:-}") == 1 ]]; then skip "switching the theme: you asked to stay with yours"
  else step "$wanted is on" on "$wanted"; fi
  if was_applied monitor; then stats_colours; stats_again; fi # its records belong to the monitor part
}
