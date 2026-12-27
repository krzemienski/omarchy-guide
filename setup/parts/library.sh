about="279 more dark themes with moving or lively backgrounds from the Omarchy community (26 GB download)"
recommended=no
# The list: setup/lists/community-themes.tsv (name, repository). A theme that no longer exists is named and skipped.
library_has() { [[ -f $HOME/.config/omarchy/themes/$1/colors.toml || -f $HOME/.config/omarchy/themes/$1/alacritty.toml ]]; }
library_do() { clone_do "$2" ".config/omarchy/themes/$1"; }
library_undo() {
  [[ $(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null) != "$1" ]] || { leave "$1 is the theme you have on"; return 0; }
  clone_undo "$2" ".config/omarchy/themes/$1"
}
steps() { while IFS=$'\t' read -r name url; do step "$name" library "$name" "$url"; done < <(read_list community-themes.tsv); }
