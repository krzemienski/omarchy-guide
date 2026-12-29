about="GNOME-style shortcuts, tiling, a layout picker, app switcher, overview by workspace, touchpad and touchscreen gestures"
recommended=yes
# The tool behind it, with a page of its own: gnome-ways/README.md
ways=$here/gnome-ways/gnome-ways
installed=$HOME/.local/share/gnome-ways
pieces=(apps tiling layouts workspaces shortcuts touchpad touchscreen animations)

on() { grep -qxF -- "$1" "$HOME/.local/state/gnome-ways/pieces" 2>/dev/null; }
chosen() { [[ -s $HOME/.local/state/gnome-ways/pieces ]]; } # an update keeps to the pieces that are on
piece_has() {
  if on "$1"; then current; else chosen && yours=yours; fi
}
piece_there() { on "$1"; }
same_plugin() { ! on "$1" || diff -rq -x .git "$here/$2" "$HOME/.config/omarchy/plugins/gnomeways.$1" >/dev/null 2>&1; }
current() { [[ -d $installed ]] && diff -rq -x lab -x .git -x .gitignore -x "*.md" -x gnome-apps "$here/gnome-ways" "$installed" >/dev/null && same_plugin apps share/gnome-apps/plugin && same_plugin layouts gnome-ways/plugins/layouts; }

# All pieces in one go: they are checked together, and one reload is enough.
all_has() { chosen && current; }
all_do() {
  local rc=0; "$ways" apply "${pieces[@]}" --yes --replace-own-keys || rc=$?
  ((rc)) || return 0
  ((rc < 128)) || exit "$rc" # Ctrl+C: everything is back, and nothing more is wanted
  # A gesture of your own on the same fingers is an error for Hyprland, and must not cost you the other pieces.
  local rest=() p; for p in "${pieces[@]}"; do [[ $p == touchpad ]] || rest+=("$p"); done
  note "Once more, without the touchpad gestures. gnome-ways/README.md names the likely cause."
  "$ways" apply "${rest[@]}" --yes --replace-own-keys
  return 1
}
all_undo() { [[ ! -s $HOME/.local/state/gnome-ways/pieces ]] || "$ways" undo --yes; }

steps() {
  # The direction GNOME scrolls in. A line of its own in your input.lua; Hyprland reloads by itself.
  step "touchpad: the page follows the fingers" setting .config/hypr/input.lua '^hl\.config\(\{ input = \{ touchpad = \{ natural_scroll = ' 'hl.config({ input = { touchpad = { natural_scroll = true } } })'
  if [[ $mode == check ]]; then for p in "${pieces[@]}"; do step "$p" piece "$p"; done; return; fi
  if chosen; then mapfile -t pieces <"$HOME/.local/state/gnome-ways/pieces"; fi
  if [[ $mode == dry ]]; then "$ways" apply "${pieces[@]}" --dry-run 2>&1 | grep 'covered by' | sed 's/^/    a shortcut of yours gets a new meaning: /'; fi
  step "gnome-ways: ${pieces[*]}" all
}
