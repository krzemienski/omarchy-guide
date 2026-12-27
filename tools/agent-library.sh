#!/bin/bash
# Take your own agent skills and plugins to another machine. They are private, so they are not in this repository.
#
#   tools/agent-library.sh pack FOLDER [FILE]   on the old machine: FOLDER holds the skills your agents link to;
#                                               writes FILE (default: ~/agent-library.tar.zst)
#   tools/agent-library.sh unpack FILE          on the new one; ./setup.sh agents does this when AGENT_LIBRARY names FILE
#   tools/agent-library.sh check                whether every link is in place; changes nothing
#
# The file has everything that is in FOLDER. Look through it for keys first, and send it only to yourself.
set -euo pipefail
shelf=$HOME/.local/share/agent-library
die() { echo "agent-library: $*" >&2; exit 1; }

case ${1:-} in
pack)
  folder=$(realpath -- "${2:?name the folder}") out=$(realpath -m -- "${3:-$HOME/agent-library.tar.zst}")
  [[ -d $folder ]] || die "no folder $folder"
  umask 077; lists=$(mktemp -d)
  # Links in your home folder that lead into FOLDER: where each one is, and where it leads.
  find "$HOME" -maxdepth 6 -path "$HOME/.local/share" -prune -o -type l -lname "$folder/*" -printf '%P\t%l\n' 2>/dev/null |
    F=$folder/ awk -F'\t' -v OFS='\t' '{ print $1, substr($2, length(ENVIRON["F"]) + 1) }' >"$lists/links.tsv" || true
  : >"$lists/marketplaces"; : >"$lists/plugins"
  if [[ -f $HOME/.claude/plugins/known_marketplaces.json ]]; then
    jq -r --arg f "$folder/" 'to_entries[] | select(.value.source.path? // "" | startswith($f)) | [.key, (.value.source.path | ltrimstr($f))] | @tsv' \
      "$HOME/.claude/plugins/known_marketplaces.json" >"$lists/marketplaces"
    while IFS=$'\t' read -r name _; do
      jq -r --arg m "@$name" '.enabledPlugins | to_entries[] | select(.value == true and (.key | endswith($m))) | .key' "$HOME/.claude/settings.json" >>"$lists/plugins"
    done <"$lists/marketplaces"
  fi
  tar --zstd --transform "s#^$(basename "$folder")#library#S" -cf "$out" -C "$lists" links.tsv marketplaces plugins -C "$(dirname "$folder")" "$(basename "$folder")"
  echo "$out: $(wc -l <"$lists/links.tsv") links, $(wc -l <"$lists/plugins") plugins, $(du -h "$out" | cut -f1)"
  ;;
unpack)
  [[ -f ${2:-} ]] || die "no file ${2:-}"
  tar -tf "$2" | awk '/^\// || /(^|\/)\.\.(\/|$)/ { bad = 1 } END { exit bad }' || die "$2 has paths that lead outside"
  mkdir -p "$shelf"; tar --no-same-owner -xf "$2" -C "$shelf"
  made=0
  while IFS=$'\t' read -r place inside; do
    [[ -n $place && $place != /* && $place != *..* && $inside != *..* && -e $shelf/library/$inside ]] || continue
    [[ ! -e $HOME/$place && ! -L $HOME/$place ]] || continue # what is there stays
    mkdir -p "$(dirname "$HOME/$place")"; ln -s -- "$shelf/library/$inside" "$HOME/$place"; made=$((made + 1))
  done <"$shelf/links.tsv"
  echo "    $made links made"
  ;;
check)
  [[ -f $shelf/links.tsv ]] || exit 1
  while IFS=$'\t' read -r place inside; do [[ -e $HOME/$place || ! -e $shelf/library/$inside ]] || exit 1; done <"$shelf/links.tsv"
  ;;
*) sed -n '2,/^set /p' "$0" | sed -e '/^set /d' -e 's/^# \{0,1\}//'; exit 2 ;;
esac
