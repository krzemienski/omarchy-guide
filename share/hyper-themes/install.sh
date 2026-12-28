#!/bin/bash
# Install the Hyper theme family: Omarchy desktop, Ghostty, Oh My Pi (omp), Claude Code and VS Code.
# The same script serves a Mac (see install-mac.sh); it needs only bash 3.2 and the usual tools.
#
# Usage: install.sh [options]
#   --theme NAME|all   hyper-black, hyper-ember, hyper-phosphor, hyper-violet, hyper-cobalt, hyper-gold,
#                      hyper-crimson, hyper-ice, hyper-mono, hyper-lagoon (default: all)
#   --only LIST        comma list of omarchy,ghostty,omp,claude,vscode (default: whatever is installed here)
#   --with LIST        these parts as well as the default ones
#   --animated         the animated themes: video loops and the Ghostty shader (default)
#   --plain            the plain themes: stills only, no video; both flags install both
#   --activate         also switch to the theme, one theme and one of --animated/--plain only.
#                      Each settings file is backed up first and only the theme setting changes.
#   --dry-run          print what would happen, change nothing
#   --uninstall        remove what this script installed and put the earlier settings back
#   --force            replace a theme folder or file this script did not install
#   -h, --help         this text
#
# Without --activate only theme files are copied; no setting is changed.
# What was installed is remembered in ${XDG_STATE_HOME:-~/.local/state}/hyper-themes.
# Honoured: XDG_CONFIG_HOME, PI_CODING_AGENT_DIR, CLAUDE_CONFIG_DIR, VSCODE_CLI, VSCODE_ARGS, VSCODE_SETTINGS,
# OMARCHY_THEMES_DIR, HYPER_BLACK_BACKGROUNDS.

# shellcheck disable=SC2086  # word splitting of our own space-separated lists is intended
set -u

HERE=$(cd "$(dirname "$0")" && pwd)
case "${HYPER_PLATFORM:-$(uname -s)}" in
mac | Darwin) PLATFORM=mac ;;
*) PLATFORM=linux ;;
esac

ALL_THEMES="hyper-black hyper-ember hyper-phosphor hyper-violet hyper-cobalt hyper-gold hyper-crimson hyper-ice hyper-mono hyper-lagoon"
NAMED_COMPONENTS=""
if [ "$PLATFORM" = mac ]; then
  ALL_COMPONENTS="ghostty kitty iterm2 terminal omp claude vscode opencode codex qwen hermes aider wallpaper"
  NAMED_COMPONENTS="system" # changes macOS itself, so only when it is named
else
  ALL_COMPONENTS="omarchy ghostty omp claude vscode"
fi

THEME_ARG=all
ONLY=""
WITH=""
ANIMATED=0
PLAIN=0
ACTIVATE=0
DRY=0
UNINSTALL=0
FORCE=0
LIVE=0

STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/hyper-themes
MANIFEST=$STATE_DIR/files.list
STAMP=$(date +%Y%m%d-%H%M%S)
FAILED=0
TMP=""
BACKED_UP=" "

usage() {
  sed -n '2,/^$/p' "$0" | sed -e '/^$/d' -e 's/^# \{0,1\}//'
  if [ "$PLATFORM" = mac ]; then
    echo
    echo "On a Mac the parts are the terminals ghostty, kitty, iterm2 and terminal; the agents omp, claude, opencode,"
    echo "codex, qwen, hermes and aider; vscode; and wallpaper (the still as the desktop picture)."
    echo "  Only when named with --only: system (dark mode, accent, highlight and folder colours of macOS)."
    echo "  --live-wallpaper   also build and install the Swift player that plays a loop as the desktop"
    echo "                     picture; it is never part of the default and is not started for you"
  fi
}

die() {
  echo "install: $*" >&2
  exit 2
}

# ---- output ----

say() { printf '  %-9s %s\n' "$1" "$2"; }
warn() { printf '  %-9s %s\n' "$1" "$2" >&2; }
fail() {
  FAILED=1
  printf '  %-9s FAILED: %s\n' "$1" "$2" >&2
}
# shellcheck disable=SC2088  # a literal "~" is printed on purpose
tilde() {
  case "$1" in
  "$HOME"/*) printf '%s%s' '~/' "${1#"$HOME"/}" ;;
  *) printf '%s' "$1" ;;
  esac
}
would() { say "$1" "would $2"; }

# ---- arguments ----

while [ $# -gt 0 ]; do
  case "$1" in
  --theme)
    [ $# -ge 2 ] || die "--theme needs a name"
    THEME_ARG=$2
    shift
    ;;
  --only)
    [ $# -ge 2 ] || die "--only needs a list"
    ONLY=$2
    shift
    ;;
  --with)
    [ $# -ge 2 ] || die "--with needs a list"
    WITH=$2
    shift
    ;;
  --animated) ANIMATED=1 ;;
  --plain) PLAIN=1 ;;
  --activate) ACTIVATE=1 ;;
  --dry-run) DRY=1 ;;
  --uninstall) UNINSTALL=1 ;;
  --force) FORCE=1 ;;
  --live-wallpaper)
    [ "$PLATFORM" = mac ] || die "--live-wallpaper is for the Mac script"
    LIVE=1
    ;;
  -h | --help)
    usage
    exit 0
    ;;
  *) die "unknown option: $1 (try --help)" ;;
  esac
  shift
done

[ $ANIMATED -eq 0 ] && [ $PLAIN -eq 0 ] && ANIMATED=1

in_list() { # item list
  case " $2 " in *" $1 "*) return 0 ;; esac
  return 1
}

if [ "$THEME_ARG" = all ]; then
  THEMES=$ALL_THEMES
else
  in_list "$THEME_ARG" "$ALL_THEMES" || die "unknown theme: $THEME_ARG (one of: $ALL_THEMES, or all)"
  THEMES=$THEME_ARG
fi

VARIANT_KINDS=""
[ $ANIMATED -eq 1 ] && VARIANT_KINDS="animated"
[ $PLAIN -eq 1 ] && VARIANT_KINDS="$VARIANT_KINDS plain"

variants_of() { # theme -> its variant names
  local k out=""
  for k in $VARIANT_KINDS; do
    if [ "$k" = animated ]; then out="$out $1"; else out="$out $1-plain"; fi
  done
  echo $out
}

if [ $ACTIVATE -eq 1 ]; then
  set -- $THEMES
  [ $# -eq 1 ] || die "--activate needs one theme: add --theme NAME"
  set -- $VARIANT_KINDS
  [ $# -eq 1 ] || die "--activate needs one of --animated or --plain, not both"
fi

# ---- the app parts ----

have() { command -v "$1" >/dev/null 2>&1; }

first_file() { # the first of the arguments that exists
  local f
  for f in "$@"; do
    if [ -e "$f" ]; then
      echo "$f"
      return 0
    fi
  done
  return 1
}
count_files() {
  local f n=0
  for f in "$@"; do [ -e "$f" ] && n=$((n + 1)); done
  echo $n
}

GDIR=${XDG_CONFIG_HOME:-$HOME/.config}/ghostty
MAC_GDIR="$HOME/Library/Application Support/com.mitchellh.ghostty"
OMP_DIR=${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}
CLAUDE_DIR=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
CLAUDE_SETTINGS=$CLAUDE_DIR/settings.json
OMARCHY_THEMES=${OMARCHY_THEMES_DIR:-$HOME/.config/omarchy/themes}
if [ "$PLATFORM" = mac ]; then
  VSCODE_SETTINGS=${VSCODE_SETTINGS:-$HOME/Library/Application Support/Code/User/settings.json}
else
  VSCODE_SETTINGS=${VSCODE_SETTINGS:-${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json}
fi
WALL_DIR="$HOME/Library/Application Support/hyper-themes"
EXT_ID=local.hyper-themes

find_code() {
  local c
  if [ -n "${VSCODE_CLI:-}" ]; then
    CODE=$VSCODE_CLI
    return 0
  fi
  if have code; then
    CODE=code
    return 0
  fi
  for c in "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" \
    "$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code"; do
    if [ -x "$c" ]; then
      CODE=$c
      return 0
    fi
  done
  return 1
}

[ "$PLATFORM" != mac ] || . "$HERE/mac/terminals.sh"

component_present() {
  case "$1" in
  omarchy) [ -d "$HOME/.config/omarchy" ] || have omarchy ;;
  ghostty)
    have ghostty || [ -d /Applications/Ghostty.app ] || [ -d "$GDIR" ] || [ -d "$MAC_GDIR" ]
    ;;
  omp) have omp || [ -d "$HOME/.omp" ] || [ -d "$OMP_DIR" ] ;;
  claude) have claude || [ -d "$CLAUDE_DIR" ] ;;
  vscode) find_code ;;
  wallpaper) return 0 ;;
  *) [ "$PLATFORM" = mac ] && mac_present "$1" ;;
  esac
}

if [ -n "$ONLY" ]; then
  COMPONENTS=""
  for c in $(echo "$ONLY" | tr ',' ' '); do
    in_list "$c" "$ALL_COMPONENTS $NAMED_COMPONENTS" || die "unknown part: $c (one of: $ALL_COMPONENTS${NAMED_COMPONENTS:+ $NAMED_COMPONENTS})"
    COMPONENTS="$COMPONENTS $c"
  done
else
  COMPONENTS=""
  for c in $ALL_COMPONENTS; do
    if component_present "$c"; then
      COMPONENTS="$COMPONENTS $c"
    else
      say "$c" "not found on this machine, skipped (name it with --only $c to install anyway)"
    fi
  done
fi
for c in $(echo "$WITH" | tr ',' ' '); do
  in_list "$c" "$ALL_COMPONENTS $NAMED_COMPONENTS" || die "unknown part: $c (one of: $ALL_COMPONENTS${NAMED_COMPONENTS:+ $NAMED_COMPONENTS})"
  in_list "$c" "$COMPONENTS" || COMPONENTS="$COMPONENTS $c"
done
if [ $UNINSTALL -eq 1 ] && [ -z "$ONLY" ]; then # what was switched by name is put back without it
  for c in $NAMED_COMPONENTS; do [ -f "$STATE_DIR/active.$c" ] && COMPONENTS="$COMPONENTS $c"; done
fi
if [ $LIVE -eq 1 ] && ! in_list wallpaper "$COMPONENTS"; then
  COMPONENTS="$COMPONENTS wallpaper"
fi

TMP=$(mktemp -d "${TMPDIR:-/tmp}/hyper-themes.XXXXXX") || die "cannot make a temporary folder"
trap 'rm -rf "$TMP"' EXIT

# ---- the record of what we installed ----

crc_of() { # file -> "crc size"
  local out
  out=$(cksum <"$1") || return 1
  set -- $out
  echo "$1 $2"
}

manifest_crc() { # path -> recorded "crc size", empty when not ours
  [ -f "$MANIFEST" ] || return 0
  awk -F'\t' -v p="$1" '$2 == p { print $1; exit }' "$MANIFEST"
}

manifest_under() { # folder -> every recorded path inside it
  [ -f "$MANIFEST" ] || return 0
  awk -F'\t' -v p="$1/" 'index($2, p) == 1 { print $2 }' "$MANIFEST"
}

remove_under() { # label folder: remove what we installed in a folder, even when its source is gone
  local f list
  list=$(manifest_under "$2")
  [ -n "$list" ] || return 0
  while IFS= read -r f; do remove_file "$1" "$f"; done <<EOF
$list
EOF
}

manifest_drop() {
  [ -f "$MANIFEST" ] || return 0
  awk -F'\t' -v p="$1" '$2 != p' "$MANIFEST" >"$TMP/manifest.new" && cat "$TMP/manifest.new" >"$MANIFEST"
}

manifest_add() {
  local crc
  [ $DRY -eq 1 ] && return 0
  mkdir -p "$STATE_DIR"
  crc=$(crc_of "$1") || return 1
  manifest_drop "$1"
  printf '%s\t%s\n' "$crc" "$1" >>"$MANIFEST"
}

# state files: key=value lines per activated app
state_get() { # app key
  [ -f "$STATE_DIR/active.$1" ] || return 0
  sed -n "s/^$2=//p" "$STATE_DIR/active.$1" | tail -n 1
}
state_put() { # app file-with-lines
  [ $DRY -eq 1 ] && return 0
  mkdir -p "$STATE_DIR"
  cat "$2" >"$STATE_DIR/active.$1"
}
state_drop() {
  [ $DRY -eq 1 ] && return 0
  rm -f "$STATE_DIR/active.$1"
}

is_ours() { # app value: one of these themes, put there by this script
  [ -n "$2" ] || return 1
  case $1 in
  omarchy) [ -f "$OMARCHY_THEMES/$2/.hyper-themes-installed" ] ;;
  ghostty) [ -n "$(manifest_crc "$GDIR/themes/$2")" ] ;;
  omp) [ -n "$(manifest_crc "$OMP_DIR/themes/$2.json")" ] ;;
  claude) [ -n "$(manifest_crc "$CLAUDE_DIR/themes/${2#custom:}.json")" ] ;;
  vscode) in_list_labels "$2" "$(for t in $ALL_THEMES; do vscode_label "$t"; done)" && grep -q '^had=0' "$STATE_DIR/vscode-extension" 2>/dev/null ;;
  esac
}

# What was set before the first of our themes. Sets `had` and `prior`; one of our own is never the earlier one.
earlier() { # app current-value
  had=0
  prior=$2
  [ -n "$2" ] && had=1
  is_ours "$1" "$2" || { [ -n "$2" ] && [ "$(state_get "$1" value)" = "$2" ]; } || return 0
  prior=$(state_get "$1" prior)
  had=$(state_get "$1" had)
  had=${had:-0}
}

# True when the current value has to change because its theme is about to be removed. Sets `value`.
leaving() { # app current-value variants
  [ -n "$2" ] && in_list "$2" "$3" || return 1
  value=$2
  [ "$(state_get "$1" value)" = "$2" ] || is_ours "$1" "$2"
}

backup_file() { # label file
  [ -f "$2" ] || return 0
  case "$BACKED_UP" in *" $2 "*) return 0 ;; esac
  [ $DRY -eq 1 ] && return 0
  cp -p "$2" "$2.hyper-themes-backup-$STAMP" || {
    fail "$1" "could not back up $(tilde "$2")"
    return 1
  }
  BACKED_UP="$BACKED_UP$2 "
  say "$1" "backup: $(tilde "$2").hyper-themes-backup-$STAMP"
}

# ---- copying one file ----

copy_file() { # label src dst
  local label=$1 src=$2 dst=$3 recorded kept
  if [ ! -f "$src" ]; then
    fail "$label" "missing $(tilde "$src")"
    return 1
  fi
  recorded=$(manifest_crc "$dst")
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    say "$label" "up to date: $(tilde "$dst")"
    return 0
  fi
  if [ -e "$dst" ] && [ -z "$recorded" ] && [ $FORCE -eq 0 ]; then
    fail "$label" "$(tilde "$dst") exists and was not installed by this script; use --force to replace it"
    return 1
  fi
  if [ $DRY -eq 1 ]; then
    would "$label" "copy to $(tilde "$dst")"
    return 0
  fi
  if [ -f "$dst" ] && [ "$(crc_of "$dst")" != "$recorded" ]; then
    # with its path, because two apps use the same file name for a theme
    kept=$STATE_DIR/kept/files-$STAMP/${dst#"$HOME"/}
    if [ -e "$kept" ] || ! { mkdir -p "$(dirname "$kept")" && cp -p "$dst" "$kept"; } 2>/dev/null; then
      fail "$label" "could not save your changed $(tilde "$dst"), so it was left as it is"
      return 1
    fi
    say "$label" "you had changed $(tilde "$dst"); your version is kept as $(tilde "$kept")"
  fi
  if ! { mkdir -p "$(dirname "$dst")" && cp "$src" "$dst"; }; then
    fail "$label" "could not write $(tilde "$dst")"
    return 1
  fi
  manifest_add "$dst"
  say "$label" "installed $(tilde "$dst")"
}

remove_file() { # label dst
  local label=$1 dst=$2 recorded now
  recorded=$(manifest_crc "$dst")
  if [ -z "$recorded" ]; then
    [ -e "$dst" ] && say "$label" "left alone, not installed by this script: $(tilde "$dst")"
    return 0
  fi
  if [ ! -f "$dst" ]; then
    manifest_drop "$dst"
    return 0
  fi
  now=$(crc_of "$dst")
  if [ "$now" != "$recorded" ]; then
    say "$label" "changed since it was installed, left in place: $(tilde "$dst")"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would "$label" "remove $(tilde "$dst")"
    return 0
  fi
  rm -f "$dst" && manifest_drop "$dst" && say "$label" "removed $(tilde "$dst")"
}

# ---- background pictures and loops ----

bg_dir() { # theme -> the folder holding its stills, if any
  local d
  for d in "$HERE/backgrounds/$1" ${HYPER_BLACK_BACKGROUNDS:+"$HYPER_BLACK_BACKGROUNDS"} "$HERE/../hyper-black/backgrounds"; do
    [ "$d" = "$HERE/../hyper-black/backgrounds" ] && [ "$1" != hyper-black ] && continue
    if first_file "$d"/*.png >/dev/null; then
      echo "$d"
      return 0
    fi
  done
  return 1
}

# ---- Omarchy ----

OM_MARK=.hyper-themes-installed

keep_added() { # label theme-folder variant [into]: save every file that is not ours, or no longer as we put it
  # Added files go into the new folder when there is one; everything else goes into the state folder.
  # Fails when a file could not be saved, and then the old folder must stay.
  local name src bg base=${3%-plain} kept=$STATE_DIR/kept/$3-$STAMP to
  [ -d "$2" ] || return 0
  bg=$(bg_dir "$base") || bg=""
  (cd "$2" && find . -name .git -prune -o \( -type f -o -type l \) -print) >"$TMP/added" 2>/dev/null || {
    fail "$1" "could not read everything in $(tilde "$2"), so it was left as it is"
    return 1
  }
  # The history of a cloned theme never moves into the new folder: Omarchy ignores the terminal files of a clone.
  if [ -e "$2/.git" ] && [ $DRY -eq 0 ]; then
    if ! { mkdir -p "$kept" && cp -Rp "$2/.git" "$kept/"; } 2>/dev/null; then
      fail "$1" "could not save the git history in $(tilde "$2"), so it was left as it is"
      return 1
    fi
    say "$1" "the git history of the earlier copy is kept in $(tilde "$kept")"
  fi
  while IFS= read -r name; do
    name=${name#./}
    [ "$name" = "$OM_MARK" ] && continue
    if [ ! -L "$2/$name" ]; then
      # one we put there, and nobody changed since
      [ -f "$2/$OM_MARK" ] && grep -Fqx "$(crc_of "$2/$name") $name" "$2/$OM_MARK" && continue
      src=$HERE/omarchy/$3/$name
      case "$name" in backgrounds/*) [ -e "$src" ] || src=${bg:-/nonexistent}/${name#backgrounds/} ;; esac
      cmp -s "$2/$name" "$src" && continue
    fi
    to=$kept
    [ -n "${4:-}" ] && [ ! -e "$4/$name" ] && [ ! -L "$4/$name" ] && to=$4
    if [ $DRY -eq 1 ]; then
      would "$1" "keep your own $name in $(tilde "$kept")"
      continue
    fi
    if ! { mkdir -p "$(dirname "$to/$name")" && cp -pP "$2/$name" "$to/$name"; } 2>/dev/null; then
      fail "$1" "could not save your own $name, so $(tilde "$2") was left as it is"
      return 1
    fi
    if [ "$to" = "$kept" ]; then say "$1" "your own $name is kept in $(tilde "$kept")"; else say "$1" "your own $name stays"; fi
  done <"$TMP/added"
}

omarchy_install() { # theme variant
  local theme=$1 variant=$2 src dest bg stills loops tmp n f
  src=$HERE/omarchy/$variant
  dest=$OMARCHY_THEMES/$variant
  if [ ! -f "$src/colors.toml" ]; then
    fail omarchy "$variant: $(tilde "$src") is missing; run tools/hyper-themes/generate.py"
    return 1
  fi
  bg=$(bg_dir "$theme") || bg=""
  stills=0
  loops=0
  if [ -n "$bg" ]; then
    stills=$(count_files "$bg"/*.png)
    loops=$(count_files "$bg"/loops/*.mp4)
  fi
  case "$variant" in
  *-plain) loops=0 ;;
  *)
    if [ "$loops" -eq 0 ]; then
      fail omarchy "$variant: no loops found (looked in $(tilde "${bg:-$HERE/backgrounds/$theme}")/loops). Render them first, or install the plain theme with --plain"
      return 1
    fi
    ;;
  esac
  if [ -e "$dest" ] && [ ! -f "$dest/$OM_MARK" ] && [ $FORCE -eq 0 ]; then
    fail omarchy "$variant: $(tilde "$dest") exists and was not installed by this script (a hand-made copy?). Move it away or use --force"
    return 1
  fi
  if [ $DRY -eq 1 ]; then
    would omarchy "install $variant to $(tilde "$dest") ($stills stills, $loops loops)"
    return 0
  fi
  tmp="$dest.new.$$"
  rm -rf "$tmp"
  mkdir -p "$tmp/backgrounds" || {
    fail omarchy "cannot write in $(tilde "$(dirname "$dest")")"
    return 1
  }
  cp -R "$src/." "$tmp/" || {
    rm -rf "$tmp"
    fail omarchy "$variant: copy failed"
    return 1
  }
  n=0
  if [ "$stills" -gt 0 ]; then
    for f in "$bg"/*.png; do cp "$f" "$tmp/backgrounds/" && n=$((n + 1)); done
  fi
  if [ "$loops" -gt 0 ]; then
    mkdir -p "$tmp/backgrounds/loops"
    for f in "$bg"/loops/*.mp4; do cp "$f" "$tmp/backgrounds/loops/" || {
      rm -rf "$tmp"
      fail omarchy "$variant: copying $(basename "$f") failed (disk full?)"
      return 1
    }; done
  fi
  { # the mark, with a checksum of every file, so that a later version knows its own files
    printf 'installed by hyper-themes install.sh on %s\n' "$STAMP"
    (cd "$tmp" && find . -type f) | while IFS= read -r f; do echo "$(crc_of "$tmp/$f") ${f#./}"; done
  } >"$TMP/mark" && cat "$TMP/mark" >"$tmp/$OM_MARK"
  keep_added omarchy "$dest" "$variant" "$tmp" || {
    rm -rf "$tmp"
    return 1
  }
  if [ -e "$dest" ] && ! mv "$dest" "$tmp.old"; then
    rm -rf "$tmp"
    fail omarchy "$variant: could not replace $(tilde "$dest")"
    return 1
  fi
  mv "$tmp" "$dest" || {
    [ -e "$tmp.old" ] && mv "$tmp.old" "$dest"
    fail omarchy "$variant: could not move into place"
    return 1
  }
  rm -rf "$tmp.old"
  say omarchy "installed $(tilde "$dest") ($n stills, $loops loops)"
}

omarchy_remove() { # variant
  local dest=$OMARCHY_THEMES/$1
  if [ ! -e "$dest" ]; then return 0; fi
  if [ ! -f "$dest/$OM_MARK" ]; then
    say omarchy "left alone, not installed by this script: $(tilde "$dest")"
    return 0
  fi
  if [ "$(omarchy_current)" = "$1" ] && ! { [ $DRY -eq 1 ] && [ -n "$(state_get omarchy prior)" ]; }; then
    say omarchy "kept $1, because it is the theme you have on. Switch first: omarchy theme set <name>, then uninstall again"
    return 0
  fi
  keep_added omarchy "$dest" "$1" || return 1
  if [ $DRY -eq 1 ]; then
    would omarchy "remove $(tilde "$dest")"
    return 0
  fi
  rm -rf "$dest" && say omarchy "removed $(tilde "$dest")"
}

omarchy_current() { # slug of the current theme
  cat "$HOME/.local/state/omarchy/current/theme.name" 2>/dev/null || true
}

omarchy_set() { # slug
  if have omarchy; then
    omarchy theme set "$1"
  elif have omarchy-theme-set; then
    omarchy-theme-set "$1"
  else
    return 127
  fi
}

omarchy_activate() { # variant
  local variant=$1 prior had f
  prior=$(omarchy_current)
  if [ "$prior" = "$variant" ]; then
    # Omarchy works from a copy it made when the theme was switched to.
    if [ $DRY -eq 1 ]; then
      would omarchy "load $variant again, which is already the current theme"
    elif omarchy theme refresh >/dev/null 2>&1 || omarchy_set "$variant"; then # a refresh keeps the background
      say omarchy "already the current theme; loaded again"
    else
      fail omarchy "omarchy theme set $variant failed"
    fi
    return 0
  fi
  if ! have omarchy && ! have omarchy-theme-set; then
    fail omarchy "the omarchy command was not found, so the theme was not switched"
    return 1
  fi
  if [ $DRY -eq 1 ]; then
    would omarchy "run: omarchy theme set $variant (now: ${prior:-none})"
    return 0
  fi
  earlier omarchy "$prior"
  f=$TMP/state.omarchy
  printf 'prior=%s\nvalue=%s\n' "$prior" "$variant" >"$f"
  if omarchy_set "$variant"; then
    state_put omarchy "$f"
    say omarchy "switched to $variant (was: ${prior:-unknown})"
  else
    fail omarchy "omarchy theme set $variant failed"
  fi
}

omarchy_restore() { # variants
  local value prior
  value=$(state_get omarchy value)
  if ! leaving omarchy "$(omarchy_current)" "$1"; then
    [ -n "$value" ] && in_list "$value" "$1" && {
      say omarchy "another theme is on now; leaving it"
      state_drop omarchy
    }
    return 0
  fi
  prior=$(state_get omarchy prior)
  [ -n "$prior" ] || return 0 # omarchy_remove keeps the theme that is on
  if [ $DRY -eq 1 ]; then
    would omarchy "run: omarchy theme set $prior"
    return 0
  fi
  if omarchy_set "$prior"; then
    say omarchy "switched back to $prior"
    state_drop omarchy
  else
    fail omarchy "omarchy theme set $prior failed"
  fi
}

# ---- Ghostty ----

ghostty_theme_install() { # theme variant
  local theme=$1 variant=$2 src shader out
  src=$HERE/ghostty/themes/$variant
  [ -f "$src" ] || {
    fail ghostty "missing $(tilde "$src"); run tools/hyper-themes/generate.py"
    return 1
  }
  out=$TMP/ghostty-$variant
  case "$variant" in
  *-plain) cp "$src" "$out" ;;
  *)
    shader=$HERE/ghostty/shaders/$theme.glsl
    if [ ! -f "$shader" ]; then
      fail ghostty "$variant: the shader $(tilde "$shader") is missing, so the animated theme was not installed. Build it first, or use --plain"
      return 1
    fi
    copy_file ghostty "$shader" "$GDIR/shaders/$theme.glsl" || return 1
    if [ "$GDIR" = "$HOME/.config/ghostty" ]; then
      cp "$src" "$out"
    else
      sed "s|~/.config/ghostty|$GDIR|g" "$src" >"$out"
    fi
    ;;
  esac
  copy_file ghostty "$out" "$GDIR/themes/$variant"
}

ghostty_theme_remove() { # theme variant
  remove_file ghostty "$GDIR/themes/$2"
  case "$2" in *-plain) ;; *) remove_file ghostty "$GDIR/shaders/$1.glsl" ;; esac
}

ghostty_candidates() { # highest priority first
  if [ "$PLATFORM" = mac ]; then
    printf '%s\n' "$MAC_GDIR/config.ghostty" "$MAC_GDIR/config"
  fi
  printf '%s\n' "$GDIR/config.ghostty" "$GDIR/config"
}

THEME_LINE='^[[:space:]]*theme[[:space:]]*='

ghostty_config_file() { # the file whose theme line wins, else the first that exists, else a new one
  local f first=""
  while IFS= read -r f; do
    [ -f "$f" ] || continue
    [ -z "$first" ] && first=$f
    if grep -q "$THEME_LINE" "$f"; then
      echo "$f"
      return 0
    fi
  done <<EOF
$(ghostty_candidates)
EOF
  if [ -n "$first" ]; then echo "$first"; else echo "$GDIR/config"; fi
}

ghostty_last_theme_line() { # file -> line number, empty if none
  grep -n "$THEME_LINE" "$1" 2>/dev/null | tail -n 1 | cut -d: -f1
}

ghostty_value_at() { # file line
  sed -n "${2}p" "$1" | sed -e 's/^[[:space:]]*theme[[:space:]]*=[[:space:]]*//' -e 's/[[:space:]]*$//'
}

ghostty_activate() { # variant
  local variant=$1 file n prior had=0 f
  file=$(ghostty_config_file)
  n=""
  [ -f "$file" ] && n=$(ghostty_last_theme_line "$file")
  prior=""
  [ -n "$n" ] && {
    prior=$(ghostty_value_at "$file" "$n")
    had=1
  }
  if [ "$prior" = "$variant" ]; then
    say ghostty "theme = $variant is already set in $(tilde "$file")"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would ghostty "set theme = $variant in $(tilde "$file") (now: ${prior:-not set})"
    return 0
  fi
  earlier ghostty "$prior"
  backup_file ghostty "$file" || return 1
  mkdir -p "$(dirname "$file")"
  if [ -n "$n" ]; then
    awk -v n="$n" -v v="theme = $variant" 'NR == n { print v; next } { print }' "$file" >"$TMP/ghostty.config" || {
      fail ghostty "could not edit $(tilde "$file")"
      return 1
    }
    cat "$TMP/ghostty.config" >"$file"
  else
    if [ -s "$file" ] && [ -n "$(tail -c 1 "$file")" ]; then echo >>"$file"; fi
    echo "theme = $variant" >>"$file"
  fi
  f=$TMP/state.ghostty
  printf 'file=%s\nprior=%s\nhad=%s\nvalue=%s\n' "$file" "$prior" "$had" "$variant" >"$f"
  state_put ghostty "$f"
  ghostty_reload
  say ghostty "theme = $variant in $(tilde "$file")"
}

ghostty_reload() { # open windows take the new theme over. Before 1.2 the signal would end Ghostty; on Omarchy, Omarchy does it.
  local g version
  [ "$PLATFORM" = mac ] || return 0
  g=$(command -v ghostty) || g=$APPS/Ghostty.app/Contents/MacOS/ghostty
  version=$("$g" +version 2>/dev/null | sed -n 's/^Ghostty \([0-9]*\)\.\([0-9]*\).*/\1 \2/p' | head -n 1)
  set -- $version
  [ $# -eq 2 ] || return 0
  if [ "$1" -gt 1 ] || { [ "$1" -eq 1 ] && [ "$2" -ge 2 ]; }; then pkill -USR2 -x ghostty 2>/dev/null; fi
  return 0
}

ghostty_restore() { # variants
  local value file prior had n now
  value=$(state_get ghostty value)
  file=$(state_get ghostty file)
  file=${file:-$(ghostty_config_file)}
  prior=$(state_get ghostty prior)
  had=$(state_get ghostty had)
  n=""
  [ -f "$file" ] && n=$(ghostty_last_theme_line "$file")
  now=""
  [ -n "$n" ] && now=$(ghostty_value_at "$file" "$n")
  if ! leaving ghostty "$now" "$1"; then
    [ -n "$value" ] && in_list "$value" "$1" && {
      say ghostty "the theme setting was changed since; leaving $(tilde "$file") alone"
      state_drop ghostty
    }
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would ghostty "put theme back to ${prior:-nothing} in $(tilde "$file")"
    return 0
  fi
  backup_file ghostty "$file" || return 1
  if [ "$had" = 1 ]; then
    P="theme = $prior" awk -v n="$n" 'NR == n { print ENVIRON["P"]; next } { print }' "$file" >"$TMP/ghostty.config"
  else
    awk -v n="$n" 'NR != n { print }' "$file" >"$TMP/ghostty.config"
  fi || {
    fail ghostty "could not put the theme back in $(tilde "$file")"
    return 1
  }
  cat "$TMP/ghostty.config" >"$file" || {
    fail ghostty "could not write $(tilde "$file"); the copy from before is next to it"
    return 1
  }
  state_drop ghostty
  ghostty_reload
  say ghostty "theme setting put back${prior:+ to $prior} in $(tilde "$file")"
}

# ---- Oh My Pi ----

omp_install() { # theme
  copy_file omp "$HERE/omp/$1.json" "$OMP_DIR/themes/$1.json"
}

omp_explicit() { # the value set in the global layer, empty if none
  omp config list --scope global 2>/dev/null | sed -n 's/^[[:space:]]*theme\.dark = \(.*\) (string)$/\1/p' | tail -n 1
}

omp_activate() { # theme
  local theme=$1 prior had=0 f
  if ! have omp; then
    fail omp "the omp command was not found, so the theme was not switched"
    return 1
  fi
  prior=$(omp_explicit)
  [ -n "$prior" ] && had=1
  if [ "$prior" = "$theme" ]; then
    say omp "theme.dark is already $theme"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would omp "run: omp config set theme.dark $theme (now: ${prior:-the default})"
    return 0
  fi
  earlier omp "$prior"
  backup_file omp "$OMP_DIR/config.yml" || return 1
  if omp config set theme.dark "$theme" >/dev/null; then
    f=$TMP/state.omp
    printf 'prior=%s\nhad=%s\nvalue=%s\n' "$prior" "$had" "$theme" >"$f"
    state_put omp "$f"
    say omp "theme.dark = $theme"
  else
    fail omp "omp config set theme.dark failed"
  fi
}

omp_restore() { # themes
  local value prior had
  value=$(state_get omp value)
  have omp || {
    [ -n "$value" ] && warn omp "the omp command was not found; run: omp config reset theme.dark"
    return 0
  }
  if ! leaving omp "$(omp_explicit)" "$1"; then
    [ -n "$value" ] && in_list "$value" "$1" && {
      say omp "theme.dark was changed since; leaving it"
      state_drop omp
    }
    return 0
  fi
  prior=$(state_get omp prior)
  had=$(state_get omp had)
  if [ $DRY -eq 1 ]; then
    would omp "put theme.dark back to ${prior:-the default}"
    return 0
  fi
  backup_file omp "$OMP_DIR/config.yml" || return 1
  if [ "$had" = 1 ]; then
    if omp config set theme.dark "$prior" >/dev/null; then
      say omp "theme.dark = $prior"
      state_drop omp
    else
      fail omp "could not put theme.dark back"
    fi
  elif omp config reset theme.dark >/dev/null; then
    say omp "theme.dark reset to the default"
    state_drop omp
  else
    fail omp "could not put theme.dark back"
  fi
}

# ---- Claude Code ----

CLAUDE_KEEP=0 # 1 when the settings may still name a theme, so its file has to stay

claude_install() { # theme
  copy_file claude "$HERE/claude/$1.json" "$CLAUDE_DIR/themes/$1.json"
}

# Claude's settings are strict JSON with nested objects, so a JSON tool edits them, never sed.
claude_json() { # get | set VALUE | drop : prints the theme, or the whole edited file
  if have jq; then
    case $1 in
    get) jq -r '.theme // empty | strings' "$CLAUDE_SETTINGS" ;;
    set) jq --arg t "$2" 'if type == "object" then .theme = $t else error("not an object") end' "$CLAUDE_SETTINGS" ;;
    drop) jq 'del(.theme)' "$CLAUDE_SETTINGS" ;;
    esac
  elif have python3; then
    python3 -I - "$CLAUDE_SETTINGS" "$@" <<'EOF'
import json, sys
path, what = sys.argv[1:3]
with open(path, encoding="utf-8") as f:
    d = json.load(f)
if not isinstance(d, dict):
    sys.exit("not an object")
if what == "get":
    if isinstance(d.get("theme"), str):
        print(d["theme"])
    sys.exit()
if what == "set":
    d["theme"] = sys.argv[3]
else:
    d.pop("theme", None)
sys.stdout.reconfigure(encoding="utf-8")
print(json.dumps(d, indent=2, ensure_ascii=False))
EOF
  else
    return 3
  fi
}

claude_current() {
  [ -s "$CLAUDE_SETTINGS" ] || return 0
  claude_json get 2>/dev/null
}

claude_write() { # set VALUE | drop
  if claude_json "$@" >"$TMP/claude.json" 2>/dev/null && [ -s "$TMP/claude.json" ]; then
    cat "$TMP/claude.json" >"$CLAUDE_SETTINGS"
  else
    return 1
  fi
}

claude_activate() { # theme
  local want=custom:$1 prior had=0 f
  prior=$(claude_current) || {
    fail claude "$(tilde "$CLAUDE_SETTINGS") could not be read (it needs jq or python3, and valid JSON); choose the theme with /theme in Claude Code"
    return 1
  }
  if [ "$prior" = "$want" ]; then
    say claude "the theme is already $1"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would claude "set \"theme\": \"$want\" in $(tilde "$CLAUDE_SETTINGS") (now: ${prior:-not set})"
    return 0
  fi
  earlier claude "$prior"
  backup_file claude "$CLAUDE_SETTINGS" || return 1
  if [ -s "$CLAUDE_SETTINGS" ]; then
    claude_write set "$want" || {
      fail claude "could not edit $(tilde "$CLAUDE_SETTINGS"); choose the theme with /theme in Claude Code"
      return 1
    }
  else
    mkdir -p "$CLAUDE_DIR"
    printf '{\n  "theme": "%s"\n}\n' "$want" >"$CLAUDE_SETTINGS"
  fi
  f=$TMP/state.claude
  printf 'prior=%s\nhad=%s\nvalue=%s\n' "$prior" "$had" "$want" >"$f"
  state_put claude "$f"
  say claude "\"theme\": \"$want\" in $(tilde "$CLAUDE_SETTINGS")"
}

claude_restore() { # themes
  local value prior had now list="" t
  for t in $1; do list="$list custom:$t"; done
  value=$(state_get claude value)
  now=$(claude_current) || {
    if [ -n "$value" ] || grep -q '"custom:hyper-' "$CLAUDE_SETTINGS" 2>/dev/null; then
      CLAUDE_KEEP=1
      fail claude "$(tilde "$CLAUDE_SETTINGS") could not be read (it needs jq or python3, and valid JSON); correct it and uninstall again. The theme files stay until then"
      return 1
    fi
    now=""
  }
  if ! leaving claude "$now" "$list"; then
    [ -n "$value" ] && in_list "$value" "$list" && {
      say claude "the theme was changed since; leaving it"
      state_drop claude
    }
    return 0
  fi
  prior=$(state_get claude prior)
  had=$(state_get claude had)
  if [ $DRY -eq 1 ]; then
    would claude "put the theme back to ${prior:-the default}"
    return 0
  fi
  backup_file claude "$CLAUDE_SETTINGS" || return 1
  if if [ "$had" = 1 ]; then claude_write set "$prior"; else claude_write drop; fi; then
    say claude "theme put back${prior:+ to $prior}"
    state_drop claude
  else
    fail claude "could not put the theme back in $(tilde "$CLAUDE_SETTINGS")"
  fi
}

# ---- VS Code ----

code_run() { "$CODE" ${VSCODE_ARGS:-} "$@"; }

vscode_version() {
  sed -n 's/.*"version": "\([^"]*\)".*/\1/p' "$HERE/vscode/hyper-themes/package.json" | head -n 1
}

vscode_label() { # theme -> the label in the extension
  sed -n 's/^title[[:space:]]*=[[:space:]]*"\(.*\)"/\1/p' "$HERE/palettes/$1.toml" | head -n 1
}

vscode_install() {
  local vsix=$HERE/vscode/hyper-themes.vsix version listed f
  if [ ! -f "$vsix" ]; then
    fail vscode "missing $(tilde "$vsix"); run tools/hyper-themes/generate.py"
    return 1
  fi
  if ! find_code; then
    fail vscode "the VS Code command was not found (put code on PATH, or set VSCODE_CLI)"
    return 1
  fi
  version=$(vscode_version)
  listed=$(code_run --list-extensions --show-versions 2>/dev/null | grep -i "^$EXT_ID@" | head -n 1)
  if [ "$listed" = "$EXT_ID@$version" ]; then
    say vscode "up to date: $EXT_ID@$version (all ten themes)"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would vscode "run: $(basename "$CODE") --install-extension $(tilde "$vsix") --force"
    return 0
  fi
  if [ ! -f "$STATE_DIR/vscode-extension" ]; then
    f=$TMP/state.ext
    if [ -n "$listed" ]; then echo "had=1" >"$f"; else echo "had=0" >"$f"; fi
    mkdir -p "$STATE_DIR"
    cat "$f" >"$STATE_DIR/vscode-extension"
  fi
  if code_run --install-extension "$vsix" --force >/dev/null 2>&1; then
    say vscode "installed $EXT_ID@$version (all ten themes)"
  else
    fail vscode "$(basename "$CODE") --install-extension failed"
  fi
}

vscode_remove() { # only when every theme is being removed
  local had
  find_code || return 0
  if ! code_run --list-extensions 2>/dev/null | grep -qi "^$EXT_ID$"; then return 0; fi
  had=$(sed -n 's/^had=//p' "$STATE_DIR/vscode-extension" 2>/dev/null)
  if [ "$had" != 0 ]; then
    say vscode "left $EXT_ID installed: it was there before or was not installed by this script"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would vscode "run: $(basename "$CODE") --uninstall-extension $EXT_ID"
    return 0
  fi
  if code_run --uninstall-extension "$EXT_ID" >/dev/null 2>&1; then
    rm -f "$STATE_DIR/vscode-extension"
    say vscode "uninstalled $EXT_ID"
  else
    fail vscode "--uninstall-extension failed"
  fi
}

vscode_current() { # label set in the settings file, empty if none
  [ -f "$VSCODE_SETTINGS" ] || return 0
  sed -n -e '/^[[:space:]]*\/\//d' -e 's/.*"workbench\.colorTheme"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$VSCODE_SETTINGS" | tail -n 1
}

vscode_replace() { # label: change the setting where it is, on lines that are not a comment
  local new
  new=$(printf '%s' "$1" | sed 's/[\\&|]/\\&/g')
  sed "/^[[:space:]]*\\/\\//!s|\(\"workbench\.colorTheme\"[[:space:]]*:[[:space:]]*\"\)[^\"]*\(\"\)|\1$new\2|" "$VSCODE_SETTINGS" >"$TMP/settings.json" &&
    [ -s "$TMP/settings.json" ] && cat "$TMP/settings.json" >"$VSCODE_SETTINGS"
}

vscode_activate() { # theme
  local label prior had=0 f compact
  label=$(vscode_label "$1")
  [ -n "$label" ] || {
    fail vscode "no title found in palettes/$1.toml"
    return 1
  }
  prior=$(vscode_current)
  [ -n "$prior" ] && had=1
  if [ "$prior" = "$label" ]; then
    say vscode "workbench.colorTheme is already $label"
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would vscode "set workbench.colorTheme to \"$label\" in $(tilde "$VSCODE_SETTINGS") (now: ${prior:-not set})"
    return 0
  fi
  earlier vscode "$prior"
  backup_file vscode "$VSCODE_SETTINGS" || return 1
  mkdir -p "$(dirname "$VSCODE_SETTINGS")"
  compact=""
  [ -f "$VSCODE_SETTINGS" ] && compact=$(tr -d ' \t\r\n' <"$VSCODE_SETTINGS")
  if [ ! -f "$VSCODE_SETTINGS" ] || [ -z "$compact" ] || [ "$compact" = "{}" ]; then
    printf '{\n  "workbench.colorTheme": "%s"\n}\n' "$label" >"$VSCODE_SETTINGS"
  elif [ -n "$(vscode_current)" ]; then
    vscode_replace "$label"
  else
    awk -v ins="  \"workbench.colorTheme\": \"$label\"," '
      done == 0 && index($0, "{") > 0 {
        i = index($0, "{"); print substr($0, 1, i); print ins
        rest = substr($0, i + 1); if (rest ~ /[^ \t]/) print rest
        done = 1; next }
      { print }' "$VSCODE_SETTINGS" >"$TMP/settings.json" && cat "$TMP/settings.json" >"$VSCODE_SETTINGS"
  fi
  if [ "$(vscode_current)" != "$label" ]; then
    fail vscode "could not set workbench.colorTheme in $(tilde "$VSCODE_SETTINGS"); set it by hand to \"$label\""
    return 1
  fi
  f=$TMP/state.vscode
  printf 'prior=%s\nhad=%s\nvalue=%s\n' "$prior" "$had" "$label" >"$f"
  state_put vscode "$f"
  say vscode "workbench.colorTheme = \"$label\""
}

vscode_restore() { # labels
  local value prior had now
  value=$(state_get vscode value)
  now=$(vscode_current)
  if [ -n "$now" ] && in_list_labels "$now" "$1" && { [ "$now" = "$value" ] || is_ours vscode "$now"; }; then
    value=$now
  else
    [ -n "$value" ] && in_list_labels "$value" "$1" && {
      say vscode "workbench.colorTheme was changed since; leaving it"
      state_drop vscode
    }
    return 0
  fi
  prior=$(state_get vscode prior)
  had=$(state_get vscode had)
  if [ $DRY -eq 1 ]; then
    would vscode "put workbench.colorTheme back to ${prior:-nothing}"
    return 0
  fi
  backup_file vscode "$VSCODE_SETTINGS" || return 1
  if [ "$had" = 1 ]; then
    vscode_replace "$prior"
  else
    grep -v "^[[:space:]]*\"workbench\.colorTheme\": \"$value\",\{0,1\}$" "$VSCODE_SETTINGS" >"$TMP/settings.json"
    [ -s "$TMP/settings.json" ] && cat "$TMP/settings.json" >"$VSCODE_SETTINGS"
  fi
  if [ "$(vscode_current)" != "$prior" ]; then
    fail vscode "could not put workbench.colorTheme back${prior:+ to \"$prior\"} in $(tilde "$VSCODE_SETTINGS"); the copy from before is next to it"
    return 1
  fi
  state_drop vscode
  say vscode "workbench.colorTheme put back${prior:+ to \"$prior\"}"
}

in_list_labels() { # label, newline-separated labels
  local l
  while IFS= read -r l; do [ "$l" = "$1" ] && return 0; done <<EOF
$2
EOF
  return 1
}

# ---- Mac: the desktop picture ----

wallpaper_install() { # theme
  local theme=$1 bg f n=0 dir
  bg=$(bg_dir "$theme") || bg=""
  if [ -z "$bg" ]; then
    fail wallpaper "$theme: no still pictures found (looked in $(tilde "$HERE/backgrounds/$theme")). Render them first"
    return 1
  fi
  dir=$WALL_DIR/$theme
  for f in "$bg"/*.png; do
    copy_file wallpaper "$f" "$dir/$(basename "$f")" && n=$((n + 1))
  done
}

wallpaper_remove() { # theme
  remove_under wallpaper "$WALL_DIR/$1"
}

first_still() { # theme
  first_file "$WALL_DIR/$1"/*.png || true
}

wallpaper_activate() { # theme
  local theme=$1 pic prior f
  pic=$(first_still "$theme")
  if [ $DRY -eq 1 ]; then
    pic=${pic:-$WALL_DIR/$theme/<first still>}
    would wallpaper "set the desktop picture to $(tilde "$pic") with osascript"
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
  prior=$(osascript -e 'tell application "System Events" to get picture of desktop 1' 2>/dev/null || true)
  # one of ours, as a path or as a Mac alias, is never the earlier picture
  case "$prior" in *"Application Support"?hyper-themes?*) prior=$(state_get wallpaper prior) ;; esac
  if osascript -e "tell application \"System Events\" to tell every desktop to set picture to POSIX file \"$pic\"" >/dev/null 2>&1; then
    f=$TMP/state.wallpaper
    printf 'prior=%s\nvalue=%s\n' "$prior" "$pic" >"$f"
    state_put wallpaper "$f"
    say wallpaper "desktop picture set to $(tilde "$pic")"
  else
    fail wallpaper "osascript could not set the picture (macOS may need to allow it in Privacy settings)"
  fi
}

wallpaper_restore() { # theme
  local value prior
  value=$(state_get wallpaper value)
  case "$value" in "$WALL_DIR/$1"/*) ;; *) return 0 ;; esac
  prior=$(state_get wallpaper prior)
  if [ -z "$prior" ]; then
    say wallpaper "the earlier picture was not recorded; choose one in System Settings"
    state_drop wallpaper
    return 0
  fi
  if [ $DRY -eq 1 ]; then
    would wallpaper "put the earlier desktop picture back"
    return 0
  fi
  case "$prior" in
  /*) osascript -e "tell application \"System Events\" to tell every desktop to set picture to POSIX file \"$prior\"" >/dev/null 2>&1 ;;
  *) osascript -e "tell application \"System Events\" to tell every desktop to set picture to alias \"$prior\"" >/dev/null 2>&1 ;;
  esac
  # shellcheck disable=SC2181
  if [ $? -eq 0 ]; then
    say wallpaper "earlier desktop picture put back"
    state_drop wallpaper
  else
    fail wallpaper "could not put the earlier picture back; choose one in System Settings (it was: $prior)"
  fi
}

# ---- Mac: the live player, only when asked for ----

LIVE_DIR="$HOME/Library/Application Support/hyper-themes/live"

live_install() { # theme
  local theme=$1 bg f build out
  build=$HERE/mac/wallpaper/build.sh
  if [ ! -f "$build" ]; then
    fail live "missing $(tilde "$build"), so the live wallpaper cannot be built"
    return 1
  fi
  bg=$(bg_dir "$theme") || bg=""
  if [ -z "$bg" ] || ! first_file "$bg"/loops/*.mp4 >/dev/null; then
    fail live "$theme: no loops found to play"
    return 1
  fi
  if [ $DRY -eq 1 ]; then
    would live "build the player with $(tilde "$build") and copy the $theme loops to $(tilde "$LIVE_DIR/$theme")"
    return 0
  fi
  out=$TMP/live-build
  mkdir -p "$out"
  if [ ! -x "$LIVE_DIR/hyper-wallpaper" ] || [ $FORCE -eq 1 ]; then
    if ! "${BASH:-/bin/bash}" "$build" "$out" >"$TMP/live-build.log" 2>&1; then
      sed 's/^/    /' "$TMP/live-build.log" >&2
      fail live "building the player failed"
      return 1
    fi
    if ! { mkdir -p "$LIVE_DIR" && cp "$out/hyper-wallpaper" "$LIVE_DIR/hyper-wallpaper"; }; then
      fail live "the build left no hyper-wallpaper file in its output folder"
      return 1
    fi
    manifest_add "$LIVE_DIR/hyper-wallpaper"
  fi
  for f in "$bg"/loops/*.mp4; do copy_file live "$f" "$LIVE_DIR/$theme/$(basename "$f")"; done
  say live "not started. Try one loop:  \"$LIVE_DIR/hyper-wallpaper\" \"$LIVE_DIR/$theme/<loop>.mp4\"   (Ctrl+C quits)"
  say live "to keep it running at every login:  $(tilde "$HERE/mac/wallpaper/wallpaper-ctl.sh") start \"$LIVE_DIR/hyper-wallpaper\" \"$LIVE_DIR/$theme/<loop>.mp4\""
}

live_remove() { # theme
  remove_under live "$LIVE_DIR/$1"
}

[ "$PLATFORM" != mac ] || . "$HERE/mac/system.sh"

# ---- run ----

echo "Hyper themes: $PLATFORM, themes: $THEMES, kinds: $VARIANT_KINDS$([ $DRY -eq 1 ] && echo ', dry run')"
echo "  parts:$COMPONENTS"

AGENT_LIST="" # those of agents/ go in one call for each theme
for c in ${AGENTS:-}; do in_list "$c" "$COMPONENTS" && AGENT_LIST="$AGENT_LIST${AGENT_LIST:+,}$c"; done
LABELS=""
for t in $THEMES; do LABELS="$LABELS$(vscode_label "$t")
"; done
LABELS=${LABELS%?}

if [ $UNINSTALL -eq 1 ]; then
  ALLV=""
  for t in $THEMES; do ALLV="$ALLV $(variants_of "$t")"; done
  # Restore settings first (the settings point at files about to go), then remove files.
  for c in $COMPONENTS; do
    case $c in
    omarchy) omarchy_restore "$ALLV $(for t in $THEMES; do echo "$t $t-plain"; done | tr '\n' ' ')" ;;
    ghostty) ghostty_restore "$(for t in $THEMES; do echo "$t $t-plain"; done | tr '\n' ' ')" ;;
    omp) omp_restore "$THEMES" ;;
    claude) claude_restore "$THEMES" ;;
    vscode) vscode_restore "$LABELS" ;;
    wallpaper) for t in $THEMES; do wallpaper_restore "$t"; done ;;
    system) system_restore "$THEMES" ;;
    kitty) kitty_restore "$THEMES" ;;
    terminal) terminal_restore "$LABELS" ;;
    esac
  done
  for t in $THEMES; do
    for c in $COMPONENTS; do
      case $c in
      omarchy) omarchy_remove "$t"; omarchy_remove "$t-plain" ;;
      ghostty) ghostty_theme_remove "$t" "$t"; ghostty_theme_remove "$t" "$t-plain" ;;
      omp) remove_file omp "$OMP_DIR/themes/$t.json" ;;
      claude) [ $CLAUDE_KEEP -eq 1 ] || remove_file claude "$CLAUDE_DIR/themes/$t.json" ;;
      kitty) remove_file kitty "$KITTY_DIR/themes/$t.conf" ;;
      iterm2) remove_file iterm2 "$ITERM_DIR/hyper-themes-$t.json" ;;
      wallpaper) wallpaper_remove "$t"; live_remove "$t" ;;
      esac
    done
  done
  [ -z "$AGENT_LIST" ] || for t in $THEMES; do agent_kit "$AGENT_LIST" "$t" --uninstall --activate; done
  if in_list vscode "$COMPONENTS"; then
    if [ "$THEME_ARG" = all ]; then
      vscode_remove
    else
      say vscode "the extension holds all ten themes and was left; remove it with --theme all --uninstall"
    fi
  fi
  if [ "$THEME_ARG" = all ] && in_list wallpaper "$COMPONENTS"; then
    remove_file live "$LIVE_DIR/hyper-wallpaper"
  fi
  if in_list wallpaper "$COMPONENTS" && [ -f "$HOME/Library/LaunchAgents/com.hyper-themes.wallpaper.plist" ]; then
    say live "a live wallpaper login agent is still set up; remove it with: $(tilde "$HERE/mac/wallpaper/wallpaper-ctl.sh") remove"
  fi
else
  for c in $COMPONENTS; do
    case $c in
    vscode) vscode_install ;;
    esac
  done
  for t in $THEMES; do
    for v in $(variants_of "$t"); do
      for c in $COMPONENTS; do
        case $c in
        omarchy) omarchy_install "$t" "$v" ;;
        ghostty) ghostty_theme_install "$t" "$v" ;;
        esac
      done
    done
    for c in $COMPONENTS; do
      case $c in
      omp) omp_install "$t" ;;
      claude) claude_install "$t" ;;
      kitty | iterm2) ${c}_install "$t" ;;
      wallpaper)
        wallpaper_install "$t"
        [ $LIVE -eq 1 ] && live_install "$t"
        ;;
      esac
    done
  done
  l=$(echo ",$AGENT_LIST," | sed -e 's/,aider,/,/' -e 's/^,//' -e 's/,$//') # aider has no file of its own, only settings
  [ -z "$l" ] || for t in $THEMES; do agent_kit "$l" "$t"; done
  if [ $ACTIVATE -eq 1 ]; then
    t=$THEMES
    [ -z "$AGENT_LIST" ] || agent_kit "$AGENT_LIST" "$t" --activate
    v=$(variants_of "$t")
    for c in $COMPONENTS; do
      case $c in
      omarchy) omarchy_activate "$v" ;;
      ghostty) ghostty_activate "$v" ;;
      omp) omp_activate "$t" ;;
      claude) claude_activate "$t" ;;
      vscode) vscode_activate "$t" ;;
      wallpaper) wallpaper_activate "$t" ;;
      system) system_activate "$t" ;;
      kitty | iterm2 | terminal) ${c}_activate "$t" ;;
      esac
    done
  else
    echo "No settings were changed. Add --activate to switch to the theme."
  fi
fi

exit $FAILED
