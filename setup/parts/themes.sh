about="the ten Hyper themes for Omarchy, Ghostty, Oh My Pi, Claude Code and VS Code; switches to hyper-black"
recommended=yes
# Its own page: share/hyper-themes/README.md
tool=$here/share/hyper-themes/install.sh
source "$here/setup/kinds/choice.sh"
kind=--animated; suffix=""; if [[ $(choice moving "${SETUP_MOVING:-}") == no ]]; then kind=--plain; suffix=-plain; fi
wanted=${SETUP_THEME:-hyper-black}
theme_now() { cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null; }
all=(hyper-black hyper-ember hyper-phosphor hyper-violet hyper-cobalt hyper-gold hyper-crimson hyper-ice hyper-mono hyper-lagoon)

theme_has() { # NAME: every file of the theme is in place and the same
  local to=$HOME/.config/omarchy/themes/$1$suffix from=$here/share/hyper-themes/backgrounds/$1 f
  [[ $1 == hyper-black ]] && from=$here/share/hyper-black/backgrounds
  for f in "$here/share/hyper-themes/omarchy/$1$suffix"/*; do [[ -d $f ]] || cmp -s "$f" "$to/${f##*/}" || return 1; done
  for f in "$from"/*.png; do cmp -s "$f" "$to/backgrounds/${f##*/}" || return 1; done
  [[ -n $suffix ]] || for f in "$from"/loops/*.mp4; do cmp -s "$f" "$to/backgrounds/loops/${f##*/}" || return 1; done
}
theme_there() { [[ -d $HOME/.config/omarchy/themes/$1$suffix ]]; }
theme_do() { bash "$tool" --theme "$1" "$kind" >/dev/null; }
theme_undo() { bash "$tool" --theme "$1" --uninstall --animated --plain >/dev/null; }
on_has() { # switched once; after that your choice stays, unless you name a theme
  [[ $(theme_now) == "$1" ]] && return
  [[ -z ${SETUP_THEME:-} ]] && { [[ $(theme_now) == hyper-* ]] || made "theme switched"; } && yours=yours
}
# Only the desktop: Omarchy carries its theme on to the terminals and editors, and one set there would stay put. look_do has the two that it does not reach.
on_do() { bash "$tool" --theme "$wanted" "$kind" --only omarchy --activate >/dev/null && mark "theme switched"; }
# The same colours in the programs that are here; the themes above may have been installed before them.
apps_here() { local c list=""; for c in ghostty omp claude; do ! have $c || list+=,$c; done; ! have code || list+=,vscode; echo "${list#,}"; }
files_has() { local list out; list=$(apps_here); [[ -z $list ]] || { out=$(bash "$tool" --theme all "$kind" --only "$list" --dry-run 2>&1) && ! grep -q ' would ' <<<"$out"; }; }
files_do() { bash "$tool" --theme all "$kind" --only "$(apps_here)" >/dev/null; }
# Omarchy does not carry its theme on to these two. Switched once, and only where you have chosen none.
look_now() {
  case $1 in
  omp) omp config list --scope global 2>/dev/null | sed -n 's/^ *theme\.dark = \(.*\) (string)$/\1/p' ;;
  claude) jq -r '.theme // empty' "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json" 2>/dev/null ;;
  esac
}
look_has() { # APP THEME
  local now; now=$(look_now "$1"); now=${now#custom:}
  [[ $now != "$2" ]] || return 0
  [[ -z ${SETUP_THEME:-} ]] && { [[ -n $now ]] || made "look $1"; } && yours=yours
}
look_do() { bash "$tool" --theme "$2" "$kind" --only "$1" --activate >/dev/null && mark "look $1"; }
on_undo() { bash "$tool" --theme all --uninstall --animated --plain >/dev/null && { for a in "theme switched" "look omp" "look claude"; do ! made "$a" || unmark "$a"; done; } && rm -f "$state/choice/moving" "$state/choice/keep" && { [[ $(theme_now) != hyper-* ]] || leave "the theme that is on stays until you choose another"; }; }

steps() {
  [[ " ${all[*]} " == *" $wanted "* ]] || { step "no such theme: $wanted" false; return; }
  if [[ $mode == remove ]]; then step "the Hyper themes, and back to your earlier one" on; return; fi
  for t in "${all[@]}"; do step "$t$suffix" theme "$t"; done
  step "the ten themes in the terminal, the agents and VS Code" files
  if [[ -z ${SETUP_THEME:-} && $(choice keep "${SETUP_KEEP_THEME:-}") == 1 ]]; then skip "switching the theme: you asked to stay with yours"
  else
    step "$wanted$suffix is on" on "$wanted$suffix"
    if have omp; then step "$wanted in Oh My Pi" look omp "$wanted"; fi
    if have claude; then step "$wanted in Claude Code" look claude "$wanted"; fi
  fi
}
