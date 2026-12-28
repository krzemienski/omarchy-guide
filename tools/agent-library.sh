#!/bin/bash
# Take your own agent skills and plugins to another machine. They are private, so they are not in this repository.
#
#   tools/agent-library.sh pack FOLDER [FILE]   on the old machine: FOLDER holds the skills your agents link to;
#                                               writes FILE (default: ~/agent-library.tar.zst)
#   tools/agent-library.sh unpack FILE          on the new one; ./setup.sh agents does this when AGENT_LIBRARY names FILE
#   tools/agent-library.sh check [FILE]         whether FILE is what is unpacked, and every link in place; changes nothing
#
# The file has everything that is in FOLDER. Look through it for keys first, and send it only to yourself.
set -euo pipefail
shelf=$HOME/.local/share/agent-library
hash_of() { if [[ $(uname -s) == Darwin ]]; then shasum -a 256; else sha256sum; fi; } # both write "HASH  -"
die() { echo "agent-library: $*" >&2; exit 1; }

case ${1:-} in
pack)
  [[ $(uname -s) != Darwin ]] || die "packing needs GNU tar and runs on Linux; a Mac can check and unpack"
  folder=$(realpath -- "${2:?name the folder}") out=$(realpath -m -- "${3:-$HOME/agent-library.tar.zst}")
  [[ -d $folder ]] || die "no folder $folder"
  umask 077; lists=$(mktemp -d); trap 'rm -f -- "$lists"/{links.tsv,marketplaces,plugins}; rmdir -- "$lists"' EXIT
  # Links in your home folder that lead into FOLDER: where each one is, and where it leads.
  python3 -I - "$HOME" "$folder" >"$lists/links.tsv" <<'P'
import os, sys
home, folder = sys.argv[1:]
for here, folders, files in os.walk(home):
    if here in (folder, home + "/.local/share") or here[len(home):].count("/") >= 5: folders[:] = []
    for name in folders + files:
        place = os.path.join(here, name)
        if os.path.islink(place):
            leads = os.path.normpath(os.path.join(here, os.readlink(place)))
            if not leads.startswith(folder + "/"): leads = os.path.realpath(place)
            if leads.startswith(folder + "/") and not {"\t", "\n"} & set(place + leads):
                print(os.path.relpath(place, home), os.path.relpath(leads, folder), sep="\t")
P
  : >"$lists/marketplaces"; : >"$lists/plugins"
  if [[ -f $HOME/.claude/plugins/known_marketplaces.json ]]; then
    jq -r --arg f "$folder/" 'to_entries[] | select(.value.source.path? // "" | startswith($f)) | [.key, (.value.source.path | ltrimstr($f))] | @tsv' \
      "$HOME/.claude/plugins/known_marketplaces.json" >"$lists/marketplaces"
    while IFS=$'\t' read -r name _; do
      jq -r --arg m "@$name" '.enabledPlugins | to_entries[] | select(.value == true and (.key | endswith($m))) | .key' "$HOME/.claude/settings.json" >>"$lists/plugins"
    done <"$lists/marketplaces"
  fi
  tar --zstd -cf "$out" -C "$lists" links.tsv marketplaces plugins -C "$(dirname "$folder")" --transform 'flags=r;s#^\./'"$(basename "$folder")"'\(/\|$\)#library\1#' "./$(basename "$folder")"
  echo "$out: $(wc -l <"$lists/links.tsv") links, $(wc -l <"$lists/plugins") plugins, $(du -h "$out" | cut -f1)"
  ;;
unpack)
  [[ -f ${2:-} ]] || die "no file ${2:-}"
  tar -tf "$2" | awk '/^\// || /(^|\/)\.\.(\/|$)/ { bad = 1 } END { exit bad }' || die "$2 has paths that lead outside"
  if [[ -e $shelf/library ]]; then # another one was here: it is set aside, with what you changed in it
    old=$shelf/before-$(date +%Y%m%dT%H%M%S); mkdir -p "$old"; mv -- "$shelf/library" "$old/"; echo "    the earlier library is kept in $old"
  fi
  mkdir -p "$shelf"; tar --no-same-owner -xf "$2" -C "$shelf"
  made=0
  while IFS=$'\t' read -r place inside; do
    [[ -n $place && $place != /* && $place != *..* && $inside != *..* && -e $shelf/library/$inside ]] || continue
    [[ ! -e $HOME/$place && ! -L $HOME/$place ]] || continue # what is there stays
    mkdir -p "$(dirname "$HOME/$place")"; ln -s -- "$shelf/library/$inside" "$HOME/$place"; made=$((made + 1))
  done <"$shelf/links.tsv"
  hash_of <"$2" >"$shelf/from"
  echo "    $made links made"
  ;;
check)
  [[ -f $shelf/from ]] || exit 1
  [[ ! -f ${2:-} || $(hash_of <"$2") == "$(<"$shelf/from")" ]] || exit 1
  while IFS=$'\t' read -r place inside; do [[ -e $HOME/$place || -L $HOME/$place || ! -e $shelf/library/$inside ]] || exit 1; done <"$shelf/links.tsv"
  ;;
*) sed -n '2,/^set /p' "$0" | sed -e '/^set /d' -e 's/^# \{0,1\}//'; exit 2 ;;
esac
