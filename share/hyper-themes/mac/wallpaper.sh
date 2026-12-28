# The desktop picture of a Mac: the still of a theme, and the player that shows its loop above it.
# install.sh loads this. Paths go to AppleScript as arguments, never inside its text: a file name could run commands.
# shellcheck shell=bash disable=SC2086,SC2154  # shared with install.sh

LIVE_DIR="$WALL_DIR/live"
CTL=$HERE/mac/wallpaper/wallpaper-ctl.sh

# ---- the still ----

wallpaper_install() { # theme
  local theme=$1 bg f
  bg=$(bg_dir "$theme") || bg=""
  if [ -z "$bg" ]; then
    fail wallpaper "$theme: no still pictures found (looked in $(tilde "$HERE/backgrounds/$theme")). Render them first"
    return 1
  fi
  for f in "$bg"/*.png; do copy_file wallpaper "$f" "$WALL_DIR/$theme/$(basename "$f")"; done
}

wallpaper_remove() { # theme. A still that was shown may be on Spaces that no script can reach, so it stays.
  local f list still
  still=$(first_still "$1")
  list=$(manifest_under "$WALL_DIR/$1")
  [ -n "$list" ] || return 0
  while IFS= read -r f; do
    if [ "$f" = "$still" ] && grep -qxF "$1" "$STATE_DIR/stills-shown" 2>/dev/null; then
      say wallpaper "kept $(tilde "$f"): other Spaces may still show it, and macOS lets no script change those. Delete it when you have chosen another picture there"
    else remove_file wallpaper "$f"; fi
  done <<EOF
$list
EOF
}

first_still() { # theme
  first_file "$WALL_DIR/$1"/*.png || true
}

pictures_now() { # a line "ID<TAB>PATH" for each desktop in view
  osascript -e 'on run
set found to ""
tell application "System Events"
repeat with d in desktops
set p to ""
try
set p to picture of d
if class of p is not text or p does not start with "/" then set p to POSIX path of p
end try
set found to found & (id of d) & tab & p & linefeed
end repeat
end tell
return found
end run' 2>/dev/null
}
picture_set() { # PATH [ID]: on every desktop in view, or on one
  osascript -e 'on run argv
set f to POSIX file (item 1 of argv)
tell application "System Events"
repeat with d in desktops
if (count of argv) is 1 or (id of d as text) is (item 2 of argv) then set picture of d to f
end repeat
end tell
end run' "$@" >/dev/null 2>&1
}
all_show() { # PATH: did every desktop take it over?
  local now
  now=$(pictures_now)
  [ -n "$now" ] && ! printf '%s\n' "$now" | grep -v '^$' | cut -f2- | grep -qvxF "$1"
}

PICTURES="$HOME/Library/Application Support/com.apple.wallpaper/Store/Index.plist" # where macOS keeps every Space's choice
prior_of() { sed -n "s/^prior_$1=//p" "$STATE_DIR/active.wallpaper" 2>/dev/null | tail -n 1; } # ID

wallpaper_activate() { # theme
  local theme=$1 pic id now all f=$TMP/state.wallpaper
  pic=$(first_still "$theme")
  if [ -n "$pic" ] && [ "$(state_get wallpaper value)" = "$pic" ] && [ -z "$(state_get wallpaper unsure)" ]; then
    say wallpaper "the picture is already $(tilde "$pic")"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would wallpaper "set the desktop picture to $(tilde "${pic:-$WALL_DIR/$theme/<first still>}") with osascript"
    return 0
  fi
  [ -n "$pic" ] || {
    fail wallpaper "no still installed for $theme"
    return 1
  }
  have osascript || {
    fail wallpaper "osascript was not found; set the picture by hand: $pic"
    return 1
  }
  all=$(pictures_now)
  [ -n "$all" ] || {
    fail wallpaper "macOS did not say which picture is on, so nothing was changed. Allow this terminal under System Settings, Privacy & Security, Automation"
    return 1
  }
  mkdir -p "$STATE_DIR"
  [ ! -f "$PICTURES" ] || [ -f "$STATE_DIR/pictures-before.plist" ] || cp "$PICTURES" "$STATE_DIR/pictures-before.plist"
  # What is there now is written down before anything changes: a run can be cut short, and macOS can answer late.
  # A picture of yours counts, also one that you chose between two of our themes; one of ours never does.
  : >"$f"
  while IFS="$(printf '\t')" read -r id now; do
    [ -n "$id" ] || continue
    case $now in
    "$WALL_DIR"/*) now=$(prior_of "$id") ;;
    /*) ! printf '%s' "$now" | LC_ALL=C grep -q '[[:cntrl:]]' || now="" ;;
    *) now="" ;;
    esac
    if [ -n "$now" ]; then printf 'prior_%s=%s\n' "$id" "$now" >>"$f"
    else warn wallpaper "display $id: its picture now is not one with a file (a moving or a changing one, perhaps). It cannot be put back later; choose it again in System Settings then"; fi
  done <<EOF
$all
EOF
  # displays that are not connected now
  if [ -f "$STATE_DIR/active.wallpaper" ]; then
    grep '^prior_' "$STATE_DIR/active.wallpaper" | while IFS= read -r now; do grep -q "^${now%%=*}=" "$f" || echo "$now"; done >"$TMP/away"
    cat "$TMP/away" >>"$f"
  fi
  echo "value=$pic" >>"$f"
  { cat "$f"; echo "unsure=1"; } >"$f.unsure"
  state_put wallpaper "$f.unsure"
  grep -qxF "$theme" "$STATE_DIR/stills-shown" 2>/dev/null || echo "$theme" >>"$STATE_DIR/stills-shown"
  if picture_set "$pic" && { all_show "$pic" || { sleep 1; all_show "$pic"; }; }; then
    state_put wallpaper "$f"
    say wallpaper "desktop picture set to $(tilde "$pic") on the desktops in view; on other Spaces it is set by hand"
  else
    fail wallpaper "macOS did not take the picture over. Allow this terminal under System Settings, Privacy & Security, Automation"
  fi
}

wallpaper_restore() { # theme
  local value now id prior bad="" any="" away=$TMP/away tab
  tab=$(printf '\t')
  value=$(state_get wallpaper value)
  case "$value" in "$WALL_DIR/$1"/*) ;; *) return 0 ;; esac
  if [ $DRY -eq 1 ]; then
    would wallpaper "put the earlier desktop pictures back"
    return 0
  fi
  now=$(pictures_now)
  [ -n "$now" ] || {
    fail wallpaper "macOS did not say which picture is on, so none was put back. Allow this terminal under System Settings, Privacy & Security, Automation, and try again"
    return 1
  }
  : >"$away"
  while IFS= read -r prior; do
    [ -n "$prior" ] || continue
    any=1 id=${prior%%=*}
    id=${id#prior_}
    case "
$now" in
    *"
$id$tab"*) ;;
    *) echo "$prior" >>"$away"; continue ;;
    esac
    prior=${prior#*=}
    # a picture that you chose since stays
    case "
$now" in *"
$id$tab$WALL_DIR/"*) ;; *) continue ;; esac
    if [ ! -e "$prior" ]; then say wallpaper "your earlier picture $(tilde "$prior") is not there any more; choose another in System Settings"
    else picture_set "$prior" "$id" || bad="$bad $prior"; fi
  done <<EOF
$(grep '^prior_' "$STATE_DIR/active.wallpaper" 2>/dev/null)
EOF
  if [ -n "$bad" ]; then fail wallpaper "could not put these pictures back; choose them in System Settings:$bad"; return 1; fi
  if [ -s "$away" ]; then # kept, so that a later run can still do it
    { cat "$away"; echo "value=$value"; echo "unsure=1"; } >"$TMP/state.wallpaper"
    state_put wallpaper "$TMP/state.wallpaper"
    say wallpaper "a display that is not connected keeps our picture: connect it and run install-mac.sh --uninstall --only wallpaper once more"
  else state_drop wallpaper; fi
  if [ -n "$any" ]; then say wallpaper "earlier desktop pictures put back on the desktops in view"
  else say wallpaper "the earlier picture was not one with a file; choose one in System Settings"; fi
}

# ---- the player, only when asked for ----

live_first() { # theme -> its first loop in this repository, also when the clone left the videos out
  local bg still loop
  bg=$(bg_dir "$1") || return 1
  still=$(first_file "$bg"/*.png) || return 1
  loop=$bg/loops/$(basename "$still" .png).mp4
  if [ ! -f "$loop" ] && ! first_file "$bg"/loops/*.mp4 >/dev/null; then live_fetch "$loop" >&2 || return 1; fi
  [ -f "$loop" ] || loop=$(first_file "$bg"/loops/*.mp4) || return 1
  echo "$loop"
}
live_fetch() { # file: bring one video of a clone without them, and only that one
  local top rel dir
  dir=$(cd "$(dirname "$(dirname "$1")")" && pwd -P) || return 1
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || return 1
  top=$(cd "$top" && pwd -P)
  rel=${dir#"$top"}/loops/$(basename "$1")
  [ -n "$(git -C "$top" ls-files -- "${rel#/}")" ] || return 1
  if [ $DRY -eq 1 ]; then would live "fetch $(basename "$1")"; return 1; fi
  say live "fetching $(basename "$1")"
  GIT_TERMINAL_PROMPT=0 git -C "$top" -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 sparse-checkout add "$rel" >/dev/null 2>&1
  [ -f "$1" ]
}

live_build() { # built again when its source is another one than last time
  local build=$HERE/mac/wallpaper/build.sh out=$TMP/live-build source
  source=$(cat "$HERE/mac/wallpaper/HyperWallpaper.swift" "$build" | cksum)
  if [ -x "$LIVE_DIR/hyper-wallpaper" ] && [ $FORCE -eq 0 ] && [ "$(cat "$STATE_DIR/live-source" 2>/dev/null)" = "$source" ]; then return 0; fi
  mkdir -p "$out" "$STATE_DIR"
  if ! "${BASH:-/bin/bash}" "$build" "$out" >"$TMP/live-build.log" 2>&1; then
    sed 's/^/    /' "$TMP/live-build.log" >&2
    fail live "building the player failed"
    return 1
  fi
  # a new file in its place, not a write into the one that runs
  if ! { mkdir -p "$LIVE_DIR" && cp "$out/hyper-wallpaper" "$LIVE_DIR/hyper-wallpaper.new" && mv -f "$LIVE_DIR/hyper-wallpaper.new" "$LIVE_DIR/hyper-wallpaper"; }; then
    fail live "the build left no hyper-wallpaper file in its output folder"
    return 1
  fi
  manifest_add "$LIVE_DIR/hyper-wallpaper"
  echo "$source" >"$STATE_DIR/live-source"
  say live "built the player"
}

live_install() { # theme: the player and the theme's first loop
  local theme=$1 loop
  [ -f "$HERE/mac/wallpaper/build.sh" ] || {
    fail live "missing $(tilde "$HERE/mac/wallpaper/build.sh"), so the live wallpaper cannot be built"
    return 1
  }
  if [ $DRY -eq 1 ]; then
    if [ -f "$(state_get live value)" ] && [ "$(state_get live theme)" = "$theme" ] && "${BASH:-/bin/bash}" "$CTL" check "$(state_get live value)"; then say live "already plays"
    else would live "build the player and copy the first loop of $theme to $(tilde "$LIVE_DIR/$theme")"; fi
    return 0
  fi
  loop=$(live_first "$theme") || {
    fail live "$theme: its video is not here and could not be fetched; the still picture stays"
    return 1
  }
  live_build || return 1
  copy_file live "$loop" "$LIVE_DIR/$theme/$(basename "$loop")" || return 1
  [ $ACTIVATE -eq 1 ] || {
    say live "not started. Try it:  \"$LIVE_DIR/hyper-wallpaper\" \"$LIVE_DIR/$theme/$(basename "$loop")\"   (Ctrl+C quits)"
    say live "with --activate it plays now and at every login"
  }
}
live_activate() { # theme
  local loop f=$TMP/state.live old
  [ $DRY -eq 0 ] || return 0
  loop=$(first_file "$LIVE_DIR/$1"/*.mp4) && [ -x "$LIVE_DIR/hyper-wallpaper" ] || return 1 # live_install has said why
  old=$(state_get live theme)
  say live "macOS will say that an item was added that runs in the background: that is the player"
  if ! "${BASH:-/bin/bash}" "$CTL" start "$LIVE_DIR/hyper-wallpaper" "$loop" >"$TMP/ctl.log" 2>&1; then
    fail live "$(tail -n 1 "$TMP/ctl.log")"
    return 1
  fi
  printf 'theme=%s\nvalue=%s\n' "$1" "$loop" >"$f"
  state_put live "$f"
  say live "$(basename "$loop") plays as the desktop picture"
  [ -z "$old" ] || [ "$old" = "$1" ] || live_remove "$old" # one theme's video is up to 30 MB
}
live_stop() { # before anything it needs is deleted, and then its video
  local theme
  theme=$(state_get live theme)
  [ -f "$HOME/Library/LaunchAgents/com.hyper-themes.wallpaper.plist" ] || [ -f "$STATE_DIR/active.live" ] || return 0
  if [ $DRY -eq 1 ]; then would live "stop the player and remove its login item"; return 0; fi
  if "${BASH:-/bin/bash}" "$CTL" remove >"$TMP/ctl.log" 2>&1; then say live "the player is stopped and its login item removed"
  else fail live "$(tail -n 1 "$TMP/ctl.log")"; return 1; fi
  state_drop live
  [ -z "$theme" ] || live_remove "$theme"
}
live_remove() { # theme
  remove_under live "$LIVE_DIR/$1"
}
