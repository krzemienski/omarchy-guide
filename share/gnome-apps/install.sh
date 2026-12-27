#!/bin/bash
# GNOME's "Switch applications" on Super + Space, and its overview with search on Super alone, for Omarchy 4.
#   ./install.sh              install or update (your shortcuts file is backed up first)
#   ./install.sh --uninstall  take it out again; also works from a text console with the desktop down
#   GNOME_APPS_BACKUP=DIR ./install.sh --restore   go back to what an install found (gnome-ways uses this)
set -euo pipefail
export OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}" # unset over SSH

src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
hypr="$HOME/.config/hypr"
plugins="$HOME/.config/omarchy/plugins"
shell_json="$HOME/.config/omarchy/shell.json"
id="gnomeways.apps"
bindings="$hypr/bindings.lua"
module="$hypr/gnome_apps.lua"
begin="-- >>> gnome-apps >>>"
end="-- <<< gnome-apps <<<"
backup="${GNOME_APPS_BACKUP:-${XDG_STATE_HOME:-$HOME/.local/state}/gnome-ways/backups/apps-$(date +%Y%m%dT%H%M%S.%N)}"

[[ -f $bindings ]] || { echo "No $bindings: this needs Omarchy 4." >&2; exit 1; }
command -v jq >/dev/null || { echo "Missing: jq" >&2; exit 1; }
if [[ $(grep -cFx -- "$begin" "$bindings") != "$(grep -cFx -- "$end" "$bindings")" ]]; then
  echo "The gnome-apps block in $bindings is damaged. Remove it by hand, then run this again." >&2
  exit 1
fi

# Every call has a limit, because a frozen desktop must not stop an uninstall.
hc() {
  if [[ -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then timeout 2 hyprctl "$@"; else timeout 2 hyprctl --instance 0 "$@"; fi
}
plugin() { timeout 3 omarchy plugin "$@" >/dev/null 2>&1; }
rescan() { timeout 2 omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true; }
# The shell keeps a plugin's code in memory, even after the plugin is removed, so changed files need a new shell.
# It also fails when the shell is up but notifications are late, so the check that follows decides, not its answer.
restart_shell() { timeout 75 omarchy restart shell >/dev/null 2>&1 || true; }
enabled() { jq -e --arg id "$1" 'any(.plugins[]?; .id == $id)' "$shell_json" >/dev/null 2>&1; }
# Reload and read in one request: Hyprland clears its errors within a tenth of a second.
reload_errors() { # fails when Hyprland does not answer
  local out
  out=$(hc --batch 'reload ; configerrors' 2>/dev/null) || return 1
  sed '/^ok$/d; /^$/d' <<<"$out"
}

# This plugin's folders under any id: earlier versions had another one.
installed_ids() {
  local manifest
  for manifest in "$plugins"/*/manifest.json; do
    [[ -f $manifest ]] || continue
    jq -r --arg id "$id" 'select(.id == $id or .name == "GNOME Apps") | .id' "$manifest" 2>/dev/null || true
  done
}

# The file without our block and the one empty line added before it, otherwise byte for byte.
without_block() {
  awk -v b="$begin" -v e="$end" '
    $0 == b { skip = 1; if (blank > 0) blank--; next }
    skip { if ($0 == e) skip = 0; next }
    $0 == "" { blank++; next }
    { while (blank > 0) { print ""; blank-- } print }
    END { while (blank > 0) { print ""; blank-- } }' "$bindings"
}

# Omarchy Shell watches its settings file and falls back to defaults if it catches it half written,
# which would lose the user's bar and dock. So the file is always swapped in whole.
replace_file() { # FILE, new content on stdin
  local target new
  target=$(readlink -f -- "$1")
  new=$(mktemp -- "$target.XXXXXX")
  cat >"$new" && [[ -s $new ]] && chmod --reference="$target" -- "$new" && mv -f -- "$new" "$target" || { rm -f -- "$new"; return 1; }
}

# Takes the plugin out of the shell, or out of its settings file when the shell does not answer.
drop_plugin() {
  if enabled "$1"; then
    # The shell answers before it has saved, so give the file a moment before editing it here.
    if plugin disable "$1"; then
      for _ in {1..20}; do enabled "$1" || break; sleep 0.1; done
    fi
    if enabled "$1"; then
      local text
      text=$(jq --arg id "$1" '.plugins |= map(select(.id != $id))' "$shell_json") &&
        printf '%s\n' "$text" | replace_file "$shell_json"
    fi
  fi
  rm -rf -- "${plugins:?}/${1:?}"
}

restore() {
  trap - EXIT INT TERM
  set +e
  local old new_code=0
  if [[ -d $backup/plugins/$id ]] && ! diff -rq "$backup/plugins/$id" "$plugins/$id" >/dev/null 2>&1; then new_code=1; fi
  cat -- "$backup/bindings.lua" >"$bindings"
  if [[ -f $backup/gnome_apps.lua ]]; then cp -- "$backup/gnome_apps.lua" "$module"; else rm -f -- "$module"; fi
  if [[ ! -d $backup/plugins/$id ]]; then drop_plugin "$id"; fi
  for old in "$backup"/plugins/*/; do
    [[ -d $old ]] || continue
    old=$(basename -- "$old")
    rm -rf -- "${plugins:?}/$old"
    cp -r -- "$backup/plugins/$old" "$plugins/"
    rescan
    if jq -e --arg id "$old" 'any(.plugins[]?; .id == $id)' "$backup/shell.json" >/dev/null && ! enabled "$old"; then plugin enable "$old"; fi
  done
  rescan
  if ((new_code)); then restart_shell; fi
  hc reload >/dev/null 2>&1
  echo "Failed. Your shortcuts are back as they were." >&2
  exit 1
}

if [[ ${1:-} == "--restore" ]]; then
  [[ -f $backup/bindings.lua ]] || { echo "No backup in $backup" >&2; exit 1; }
  restore
fi

if [[ ${1:-} == "--uninstall" ]]; then
  mkdir -p "$backup"
  cp -- "$bindings" "$backup/"
  text=$(without_block; echo .)
  printf '%s' "${text%.}" >"$bindings"
  rm -f -- "$module"
  for old in $(installed_ids); do drop_plugin "$old"; done
  rescan
  if hc reload >/dev/null 2>&1; then
    echo "Removed. Super + Space does what it did before."
  else
    echo "Removed. Hyprland does not answer, so this takes effect when it next loads its settings."
  fi
  exit 0
fi

for tool in omarchy hyprctl fd; do
  command -v "$tool" >/dev/null || { echo "Missing: $tool" >&2; exit 1; }
done

before=$(reload_errors) || before=""
mapfile -t old_ids < <(installed_ids)
mkdir -p "$backup/plugins"
cp -- "$bindings" "$backup/"
if [[ -f $module ]]; then cp -- "$module" "$backup/"; fi
if [[ -f $shell_json ]]; then cp -- "$shell_json" "$backup/"; fi
for old in "${old_ids[@]}"; do cp -r -- "$plugins/$old" "$backup/plugins/"; done

trap restore EXIT INT TERM

changed=1
if diff -rq "$src/plugin" "$plugins/$id" >/dev/null 2>&1; then changed=0; fi

omarchy plugin validate "$src/plugin"
for old in "${old_ids[@]}"; do [[ $old == "$id" ]] || drop_plugin "$old"; done
rm -rf -- "${plugins:?}/$id"
mkdir -p "$plugins"
cp -r -- "$src/plugin" "$plugins/$id"

if ((changed)); then restart_shell; fi
# A new plugin takes the shell a moment to notice.
ok=0
for _ in {1..20}; do
  rescan
  if plugin enable "$id"; then ok=1; break; fi
  sleep 0.5
done
((ok)) || { echo "Omarchy did not accept the plugin." >&2; false; }

cp -- "$src/gnome_apps.lua" "$module"
if [[ -f $hypr/gnome_ways/core.lua ]]; then
  load='pcall(function() require("hypr.gnome_ways.core").load("apps") end)'
else
  load='if not pcall(require, "hypr.gnome_apps") then hl.exec_cmd("notify-send '"'Super + Space did not load'"'") end'
fi
# Loaded last, so it takes Super + Space over from whatever had it.
text=$(without_block; printf '\n%s\n%s\n%s\n' "$begin" "$load" "$end")
printf '%s\n' "$text" >"$bindings"

after=$(reload_errors) || after="" # without an answer it loads at the next login
[[ -z $after || $after == "$before" ]] || { echo "Hyprland reported: $after" >&2; false; }
trap - EXIT INT TERM
echo "Installed. Super + Space switches applications; Super alone opens the overview and search."
echo "Backup: $backup"
