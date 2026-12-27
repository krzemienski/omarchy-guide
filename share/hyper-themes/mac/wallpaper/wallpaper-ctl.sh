#!/bin/bash
# Start, stop or remove the Hyper desktop video as a LaunchAgent.
#
#   wallpaper-ctl.sh start BINARY VIDEO   write the agent, load it, the video starts now and at every login
#   wallpaper-ctl.sh stop                 unload it for this session (it starts again at next login)
#   wallpaper-ctl.sh remove               unload it and delete the agent file; nothing stays behind
#   wallpaper-ctl.sh status               say whether it is loaded
#
# NOT RUN on a Mac. Written on Linux; checked there with `bash -n` only (bash 3.2 syntax).
# It touches only ~/Library/LaunchAgents/com.hyper-themes.wallpaper.plist and
# ~/Library/Logs/hyper-themes/. It never changes the desktop picture setting.
# launchctl calls follow `man launchctl` for macOS 10.10 and later: bootstrap/bootout gui/UID.
set -eu

LABEL=com.hyper-themes.wallpaper
here=$(cd "$(dirname "$0")" && pwd)
template="$here/$LABEL.plist.template"
agents="$HOME/Library/LaunchAgents"
plist="$agents/$LABEL.plist"
logdir="$HOME/Library/Logs/hyper-themes"
domain="gui/$(id -u)"

die() { echo "wallpaper-ctl: $*" >&2; exit 1; }
[ "$(uname -s)" = "Darwin" ] || die "this is for macOS (this is $(uname -s))"

loaded() { launchctl print "$domain/$LABEL" >/dev/null 2>&1; }
unload() { if loaded; then launchctl bootout "$domain/$LABEL" 2>/dev/null || launchctl bootout "$domain" "$plist" 2>/dev/null || true; fi; }

# plist-safe text: & < > escaped, since the paths go inside XML
xml() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
# sed replacement text: escape \ & and the | delimiter
rep() { printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'; }

case "${1:-}" in
  start)
    [ $# -eq 3 ] || die "usage: $0 start BINARY VIDEO"
    case "$2" in /*) ;; *) die "BINARY must be an absolute path: $2" ;; esac
    case "$3" in /*) ;; *) die "VIDEO must be an absolute path: $3" ;; esac
    [ -x "$2" ] || die "$2 is not an executable (build it with build.sh first)"
    [ -r "$3" ] || die "cannot read the video $3"
    [ -f "$template" ] || die "template missing: $template"
    mkdir -p "$agents" "$logdir"
    b=$(rep "$(xml "$2")"); v=$(rep "$(xml "$3")"); l=$(rep "$(xml "$logdir")")
    sed -e "s|@BINARY@|$b|g" -e "s|@VIDEO@|$v|g" -e "s|@LOGDIR@|$l|g" "$template" > "$plist.tmp"
    plutil -lint "$plist.tmp" >/dev/null || { rm -f "$plist.tmp"; die "the generated agent file is not a valid plist"; }
    mv "$plist.tmp" "$plist"
    unload
    launchctl bootstrap "$domain" "$plist"
    echo "started: $3 (log: $logdir/hyper-wallpaper.log)"
    ;;
  stop)
    if loaded; then unload; echo "stopped (it starts again at next login; use remove to end that)"; else echo "not running"; fi
    ;;
  remove)
    unload
    rm -f "$plist"
    echo "removed $plist (logs stay in $logdir; delete that folder if you want)"
    ;;
  status)
    if loaded; then echo "loaded"; else echo "not loaded"; fi
    [ -f "$plist" ] && echo "agent file: $plist" || echo "no agent file"
    ;;
  *) die "usage: $0 start BINARY VIDEO | stop | remove | status" ;;
esac
