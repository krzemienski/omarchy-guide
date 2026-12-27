about="the ten Hyper themes for Omarchy, Ghostty, Oh My Pi, Claude Code and VS Code; switches to hyper-black"
recommended=yes
# Its own page: share/hyper-themes/README.md
tool=$here/share/hyper-themes/install.sh
kind=--animated; suffix=""; if [[ -n ${SETUP_PLAIN:-} ]]; then kind=--plain; suffix=-plain; fi
wanted=${SETUP_THEME:-hyper-black}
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
on_has() { [[ $(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null) == "$1" ]]; }
# Only the desktop: Omarchy carries its theme on to the terminals and editors, and one set there would stay put.
on_do() { bash "$tool" --theme "$wanted" "$kind" --only omarchy --activate >/dev/null; }
on_undo() { bash "$tool" --theme all --uninstall --animated --plain >/dev/null; }

steps() {
  [[ " ${all[*]} " == *" $wanted "* ]] || { step "no such theme: $wanted" false; return; }
  if [[ $mode == remove ]]; then step "the Hyper themes, and back to your earlier one" on; return; fi
  for t in "${all[@]}"; do step "$t$suffix" theme "$t"; done
  if [[ -n ${SETUP_KEEP_THEME:-} ]]; then skip "switching the theme: you asked to stay with yours"
  elif [[ $mode == check ]] && [[ $(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null) == hyper-* ]]; then line ok "one of them is on"
  else step "$wanted$suffix is on" on "$wanted$suffix"; fi
}
