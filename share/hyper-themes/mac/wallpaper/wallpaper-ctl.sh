#!/bin/bash
# Start, stop or remove the Hyper desktop video as a LaunchAgent. The one owner of that agent: the theme installer
# and the setup both call this.
#
#   wallpaper-ctl.sh start BINARY VIDEO   write the agent and start it; it plays now and at every login
#   wallpaper-ctl.sh check [VIDEO]        does it run, and (with VIDEO) does it play that one?
#   wallpaper-ctl.sh stop                 off for this session (it starts again at the next login)
#   wallpaper-ctl.sh remove               off, and the agent file deleted; nothing stays behind
#   wallpaper-ctl.sh status               say what is the case
#
# It touches only ~/Library/LaunchAgents/com.hyper-themes.wallpaper.plist and ~/Library/Logs/hyper-themes/.
# It never changes the desktop picture setting.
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
running() { launchctl print "$domain/$LABEL" 2>/dev/null | grep -qE '^[[:space:]]*pid = [0-9]+'; }
wait_until() { # COMMAND, for at most five seconds
  local n=0
  while ! "$@"; do n=$((n + 1)); [ $n -lt 50 ] || return 1; sleep 0.1; done
}
gone() { ! loaded; }
unload() { # `bootout` answers before launchd is done, and a start in between fails
  loaded || return 0
  launchctl bootout "$domain/$LABEL" 2>/dev/null || launchctl bootout "$domain" "$plist" 2>/dev/null || true
  wait_until gone || die "launchd did not let go of the old player"
}

# plist-safe text: & < > escaped, since the paths go inside XML
xml() { printf '%s' "$1" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g'; }
# sed replacement text: escape \ & and the | delimiter
rep() { printf '%s' "$1" | sed -e 's/[\\&|]/\\&/g'; }
filled() { # BINARY VIDEO -> the agent file
  sed -e "s|@BINARY@|$(rep "$(xml "$1")")|g" -e "s|@VIDEO@|$(rep "$(xml "$2")")|g" -e "s|@LOGDIR@|$(rep "$(xml "$logdir")")|g" "$template"
}

case "${1:-}" in
  start)
    [ $# -eq 3 ] || die "usage: $0 start BINARY VIDEO"
    case "$2" in /*) ;; *) die "BINARY must be an absolute path: $2" ;; esac
    case "$3" in /*) ;; *) die "VIDEO must be an absolute path: $3" ;; esac
    [ -x "$2" ] || die "$2 is not an executable (build it with build.sh first)"
    [ -r "$3" ] || die "cannot read the video $3"
    [ -f "$template" ] || die "template missing: $template"
    mkdir -p "$agents" "$logdir"
    filled "$2" "$3" >"$plist.tmp"
    plutil -lint "$plist.tmp" >/dev/null || { rm -f "$plist.tmp"; die "the generated agent file is not a valid plist"; }
    unload
    mv "$plist.tmp" "$plist"
    launchctl enable "$domain/$LABEL" 2>/dev/null || true # a job that was switched off once would not start, without a word
    launchctl bootstrap "$domain" "$plist" 2>/dev/null || { sleep 1; launchctl bootstrap "$domain" "$plist"; } ||
      die "launchd did not start it; look in System Settings, General, Login Items & Extensions"
    wait_until running && sleep 1 && running || die "it ended at once; the reason is in $logdir/hyper-wallpaper.log"
    echo "started: $3 (log: $logdir/hyper-wallpaper.log)"
    ;;
  check)
    running || exit 1
    [ $# -lt 2 ] || grep -qF "<string>$(xml "$2")</string>" "$plist" 2>/dev/null
    ;;
  stop)
    if loaded; then unload; echo "stopped (it starts again at the next login; use remove to end that)"; else echo "not running"; fi
    ;;
  remove)
    unload
    rm -f "$plist"
    echo "removed $plist (logs stay in $logdir; delete that folder if you want)"
    ;;
  status)
    if running; then echo "playing"; elif loaded; then echo "loaded, but the player has ended; see $logdir/hyper-wallpaper.log"; else echo "not loaded"; fi
    if [ -f "$plist" ]; then echo "agent file: $plist"; else echo "no agent file"; fi
    ;;
  *) die "usage: $0 start BINARY VIDEO | check [VIDEO] | stop | remove | status" ;;
esac
