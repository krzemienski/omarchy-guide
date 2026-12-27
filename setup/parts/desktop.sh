about="GNOME-style shortcuts, tiling, app switcher, overview by workspace, touchpad and touchscreen gestures"
recommended=yes
# The tool behind it, with a page of its own: gnome-ways/README.md
ways=$here/gnome-ways/gnome-ways
installed=$HOME/.local/share/gnome-ways
pieces=(apps tiling workspaces shortcuts touchpad touchscreen animations)

on() { grep -qxF -- "$1" "$HOME/.local/state/gnome-ways/pieces" 2>/dev/null; }
chosen() { [[ -s $HOME/.local/state/gnome-ways/pieces ]]; } # an update keeps to the pieces that are on
piece_has() {
  if on "$1"; then current; else [[ $1 != apps || ! -d $HOME/.config/omarchy/plugins/nick.gnome-apps ]] && chosen && yours=yours; fi
}
piece_there() { on "$1" || { [[ $1 == apps ]] && [[ -d $HOME/.config/omarchy/plugins/nick.gnome-apps ]]; }; } # an older version
current() { [[ -d $installed ]] && diff -rq -x lab -x .git -x .gitignore -x "*.md" -x gnome-apps "$here/gnome-ways" "$installed" >/dev/null && diff -rq -x .git "$here/share/gnome-apps/plugin" "$HOME/.config/omarchy/plugins/gnomeways.apps" >/dev/null; }

# All pieces in one go: they are checked together, and one reload is enough.
all_has() { chosen && current; }
all_do() {
  if chosen; then mapfile -t pieces <"$HOME/.local/state/gnome-ways/pieces"; fi
  "$ways" apply "${pieces[@]}" --yes --replace-own-keys && return
  # A gesture of your own on the same fingers is an error for Hyprland, and must not cost you the other pieces.
  local rest=() p; for p in "${pieces[@]}"; do [[ $p == touchpad ]] || rest+=("$p"); done
  note "Once more, without the touchpad gestures. gnome-ways/README.md names the likely cause."
  "$ways" apply "${rest[@]}" --yes --replace-own-keys
  return 1
}
all_undo() { [[ ! -s $HOME/.local/state/gnome-ways/pieces ]] || "$ways" undo --yes; }

steps() {
  if [[ $mode == check ]]; then for p in "${pieces[@]}"; do step "$p" piece "$p"; done; return; fi
  if [[ $mode == dry ]]; then "$ways" apply "${pieces[@]}" --dry-run 2>&1 | grep 'covered by' | sed 's/^/    a shortcut of yours gets a new meaning: /'; fi
  step "gnome-ways: ${pieces[*]}" all
}
