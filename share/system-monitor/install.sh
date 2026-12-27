#!/bin/bash
# System Monitor for Omarchy's bar.
#   ./install.sh              install or update, and put it on the bar
#   ./install.sh --uninstall  take it off the bar and remove its files
set -euo pipefail
export OMARCHY_PATH="${OMARCHY_PATH:-/usr/share/omarchy}"

src=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/plugin
id=gnomeways.system-monitor
target="$HOME/.config/omarchy/plugins/$id"
shell_json="$HOME/.config/omarchy/shell.json"

for need in omarchy python3 jq; do command -v "$need" >/dev/null || { echo "Missing: $need. This needs Omarchy 4." >&2; exit 1; }; done
on_bar() { [[ -f $shell_json ]] && jq -e --arg id "$id" '[.. | objects | select(.id? == $id)] | length > 0' "$shell_json" >/dev/null; }

case ${1:-} in
  "") ;;
  --uninstall)
    if on_bar && timeout 5 omarchy plugin disable "$id" >/dev/null 2>&1; then for _ in {1..20}; do on_bar || break; sleep 0.1; done; fi
    if on_bar; then # the shell does not answer: take it out of the settings file, swapped in whole
      file=$(readlink -f -- "$shell_json"); new=$(mktemp -- "$file.XXXXXX")
      if jq --arg id "$id" 'walk(if type == "array" then map(select((type == "object" and .id == $id) | not)) else . end)' "$file" >"$new" && [[ -s $new ]]; then
        chmod --reference="$file" -- "$new"; mv -f -- "$new" "$file"
      else
        rm -f -- "$new"; echo "Could not take $id out of $shell_json; nothing was removed." >&2; exit 1
      fi
    fi
    rm -rf -- "$target"
    timeout 5 omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
    echo "System Monitor is removed."
    exit ;;
  *) sed -n '2,4s/^# *//p' "$0"; exit 1 ;;
esac

if [[ -f $shell_json ]]; then
  backup="${XDG_STATE_HOME:-$HOME/.local/state}/gnome-ways/backups/system-monitor-$(date +%Y%m%dT%H%M%S)"
  mkdir -p "$backup" && cp -- "$shell_json" "$backup/"
fi
updating=false; [[ -d $target ]] && updating=true
if $updating && ! diff -rq -x __pycache__ -- "$src" "$target" >/dev/null; then # it may hold changes of yours
  backup="${backup:-${XDG_STATE_HOME:-$HOME/.local/state}/gnome-ways/backups/system-monitor-$(date +%Y%m%dT%H%M%S)}"
  mkdir -p "$backup" && cp -r -- "$target" "$backup/plugin" || { echo "Could not save $target; nothing was changed." >&2; exit 1; }
fi
mkdir -p "$(dirname "$target")"
rm -rf -- "$target.new"
cp -r -- "$src" "$target.new"
rm -rf -- "$target.new/__pycache__"
if ! omarchy plugin validate "$target.new" >/dev/null; then
  rm -rf -- "$target.new"
  echo "This copy of the plugin does not pass omarchy plugin validate. Nothing was changed." >&2
  exit 1
fi
rm -rf -- "$target"
mv -- "$target.new" "$target"
omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
on_bar || omarchy bar put "$id" --section right >/dev/null
# The shell keeps a plugin's old code in memory.
if $updating && ! timeout 75 omarchy restart shell >/dev/null 2>&1; then
  echo "The new files are in place, but the shell did not confirm its restart. If the bar still shows the old version: omarchy restart shell" >&2
fi
echo "System Monitor is on the bar. Rest the pointer on a number for its details."
