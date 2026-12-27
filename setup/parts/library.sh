about="279 more dark themes with moving or lively backgrounds from the Omarchy community (26 GB download)"
recommended=no
# The list: setup/lists/community-themes.tsv (name, repository). A theme that no longer exists is named and skipped.
library_has() { [[ -f $HOME/.config/omarchy/themes/$1/colors.toml || -f $HOME/.config/omarchy/themes/$1/alacritty.toml ]]; }
library_do() { GIT_TERMINAL_PROMPT=0 timeout 300 git clone -q --depth 1 -- "$2" "$HOME/.config/omarchy/themes/$1"; }
library_undo() { # only a clone of that repository without changes of yours
  local d=$HOME/.config/omarchy/themes/$1
  [[ -d $d ]] || return 0
  [[ $(cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null) != "$1" ]] || { note "$1 is the theme you have on, left alone"; return 0; }
  [[ $(git -C "$d" config --get remote.origin.url) == "$2" && -z $(git -C "$d" status --porcelain) ]] || { note "$1 was changed or is not from this list, left alone"; return 0; }
  rm -rf -- "$d"
}
steps() { while IFS=$'\t' read -r name url; do step "$name" library "$name" "$url"; done < <(read_list community-themes.tsv); }
