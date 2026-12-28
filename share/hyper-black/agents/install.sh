#!/usr/bin/env bash
# hyper-black theme installer for coding agents.
#
# Copies each agent's hyper-black theme file into that agent's user theme folder. No agent setting
# changes unless you pass --activate. Then each agent is switched to hyper-black with its own
# command (omp, hermes, code) or a checked edit of its settings file: jq for JSON, yq for YAML,
# and a tomllib-verified edit for Codex's TOML. Every settings file is backed up before it changes.
#
# With --theme NAME it does the same for another of the ten Hyper themes, for the agents that have a file in
# share/hyper-themes/agents/NAME. It never writes any file but the theme's own in a theme folder, and never touches Omarchy's
# generated themes (omarchy.json, omarchy-system.json, omarchy.yaml).
#
# Usage: install.sh [--theme NAME] [--only LIST] [--activate] [--dry-run] [--uninstall] [--help]

# shellcheck disable=SC2016 # jq filters and awk programs are single-quoted on purpose
set -euo pipefail

THEME=hyper-black
KIT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
FAMILY="hyper-black hyper-ember hyper-phosphor hyper-violet hyper-cobalt hyper-gold hyper-crimson hyper-ice hyper-mono hyper-lagoon"
ALL_AGENTS="omp pi claude opencode gemini qwen hermes codex aider vscode"
# VS Code is an editor, not an agent, and installs through its own CLI, so it is opt-in.
DEFAULT_AGENTS="omp pi claude opencode gemini qwen hermes codex aider"
STAMP=$(date -u +%Y%m%dT%H%M%SZ)

# Where each agent looks, honoring the overrides the agents themselves read.
OMP_DIR=${PI_CODING_AGENT_DIR:-$HOME/.omp/agent}
PI_DIR=${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}
CLAUDE_DIR=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
OPENCODE_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/opencode
GEMINI_DIR=${GEMINI_CLI_HOME:-$HOME}/.gemini
QWEN_DIR=$HOME/.qwen
HERMES_DIR=${HERMES_HOME:-$HOME/.hermes}
CODEX_DIR=${CODEX_HOME:-$HOME/.codex}
AIDER_CONF=$HOME/.aider.conf.yml
VSCODE_CLI=${VSCODE_CLI:-code}
if [[ $(uname -s) == Darwin ]]; then
  VSCODE_SETTINGS=${VSCODE_SETTINGS:-$HOME/Library/Application Support/Code/User/settings.json}
else
  VSCODE_SETTINGS=${VSCODE_SETTINGS:-${XDG_CONFIG_HOME:-$HOME/.config}/Code/User/settings.json}
fi

OWN_KIT=$KIT_DIR
ACTIVATE=false
DRY_RUN=false
UNINSTALL=false
ONLY=""
problems=0

usage() {
  cat <<EOF
Install the hyper-black theme for your coding agents.

Usage: $(basename "$0") [options]

  --theme NAME  one of the ten Hyper themes (default: hyper-black); the others cover opencode, codex,
                qwen, hermes and aider
  --only LIST   comma-separated agents (default: every one found on this machine)
                agents: ${ALL_AGENTS// /, }
                vscode is only installed when named here
  --activate    also switch each agent's theme setting to hyper-black (backs up each
                settings file first); with --uninstall, put back the setting each
                agent had before
  --dry-run     print what would happen and change nothing
  --uninstall   remove the hyper-black theme files this script installs
  -h, --help    show this help

Without --activate no setting changes; the script prints how to pick the theme instead.
Environment: PI_CODING_AGENT_DIR, CLAUDE_CONFIG_DIR, XDG_CONFIG_HOME, GEMINI_CLI_HOME,
HERMES_HOME and CODEX_HOME are honored; VSCODE_CLI (default code) and VSCODE_SETTINGS
select another VS Code build such as cursor or codium.
EOF
}

log() { printf '%-9s %s\n' "$1:" "$2"; }
warn() { printf '%-9s %s\n' "$1:" "$2" >&2; }
fail() {
  warn "$1" "error: $2"
  problems=$((problems + 1))
}
have() { command -v "$1" >/dev/null 2>&1; }

# Print a path with $HOME shown as ~.
tilde() {
  case $1 in
    "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
    *) printf '%s' "$1" ;;
  esac
}

# Follow symlinks, so an edit lands in the real file when a dotfile manager links the config.
resolve_link() {
  local path=$1 link hops=0
  while [[ -L $path ]] && ((hops < 40)); do
    link=$(readlink "$path")
    case $link in
      /*) path=$link ;;
      *) path=$(dirname "$path")/$link ;;
    esac
    hops=$((hops + 1))
  done
  printf '%s\n' "$path"
}

kit_of() { if [[ $1 == hyper-black ]]; then printf '%s\n' "$OWN_KIT"; else printf '%s\n' "$OWN_KIT/../../hyper-themes/agents/$1"; fi; } # THEME

is_kit_file() { [[ $(basename "$1") == "$THEME".* ]]; }

backup_file() { # agent file
  local backup
  [[ -f $2 ]] || return 0
  if ! backup=$(mktemp "$2.$THEME-backup-$STAMP.XXXXXX") || ! cp -p "$2" "$backup"; then
    fail "$1" "could not back up $(tilde "$2"); left unchanged"
    return 1
  fi
  log "$1" "backed up $(tilde "$2") to $(tilde "$backup")"
}

# The setting each agent had before --activate, so --uninstall --activate can put it back.
prior_file() { printf '%s/hyper-black/%s.prior\n' "${XDG_STATE_HOME:-$HOME/.local/state}" "$1"; }
is_family() { # agent value: one of our themes, as a name, a path or a setting of its own
  local t
  for t in $FAMILY; do
    case $2 in "$t" | "\"$t\"" | *"/themes/$t.json"* | *"custom:$t\""* | *"\"name\":\"$t\""*) return 0 ;; esac
  done
  [[ $1 == aider ]] && aider_of_family
}
save_prior() { # agent value. One of our own is never the earlier one.
  local file
  if [[ -f $(prior_file "$1") ]] && is_family "$1" "$2"; then return 0; fi
  file=$(prior_file "$1")
  if ! mkdir -p "$(dirname "$file")" || ! printf '%s\n' "$2" >"$file"; then
    fail "$1" "could not record its current setting; left unchanged"
    return 1
  fi
}
read_prior() { cat "$(prior_file "$1")" 2>/dev/null; } # fails when nothing was recorded
forget_prior() { rm -f "$(prior_file "$1")"; }

# The files this script put in place, with a checksum: only those are replaced or removed without asking.
RECORD=${XDG_STATE_HOME:-$HOME/.local/state}/hyper-black/agents.installed
sum_of() { cksum <"$1" | tr '\t' ' ' | cut -d' ' -f1,2; }
is_recorded() { [[ -f $1 && -f $RECORD ]] && grep -Fqx "$(sum_of "$1") $1" "$RECORD"; }
unrecord() { # file
  [[ -f $RECORD ]] || return 0
  P=$1 awk '{ line = $0; sub(/^[0-9]+ [0-9]+ /, "", line) } line != ENVIRON["P"]' "$RECORD" >"$RECORD.new" && mv -f "$RECORD.new" "$RECORD"
}
record() { # file
  mkdir -p "$(dirname "$RECORD")" && unrecord "$1" && printf '%s %s\n' "$(sum_of "$1")" "$1" >>"$RECORD"
}

copy_theme() { # agent source destination
  local agent=$1 src=$2 dest=$3 tmp
  if ! is_kit_file "$dest"; then
    fail "$agent" "refusing to write $(tilde "$dest"): not a $THEME file"
    return 1
  fi
  if [[ ! -f $src ]]; then
    fail "$agent" "kit file missing: $src"
    return 1
  fi
  if [[ -L $dest ]]; then
    fail "$agent" "$(tilde "$dest") is a symlink; leaving it alone"
    return 1
  fi
  if [[ -f $dest ]] && cmp -s "$src" "$dest"; then
    log "$agent" "up to date: $(tilde "$dest")"
    return 0
  fi
  if $DRY_RUN; then
    log "$agent" "would install $(tilde "$dest")"
    return 0
  fi
  mkdir -p "$(dirname "$dest")"
  if [[ -f $dest ]] && ! is_recorded "$dest"; then backup_file "$agent" "$dest" || return 1; fi
  tmp=$(mktemp "$dest.XXXXXX")
  if cp "$src" "$tmp" && chmod 644 "$tmp" && mv -f "$tmp" "$dest" && record "$dest"; then
    log "$agent" "installed $(tilde "$dest")"
  else
    rm -f "$tmp"
    fail "$agent" "could not write $(tilde "$dest")"
    return 1
  fi
}

of_the_themes() { grep -Fq -- "$(printf '\t')$1" "${XDG_STATE_HOME:-$HOME/.local/state}/hyper-themes/files.list" 2>/dev/null; }

remove_theme() { # agent destination source
  local agent=$1 dest=$2
  if ! is_kit_file "$dest"; then
    fail "$agent" "refusing to remove $(tilde "$dest"): not a $THEME file"
    return 1
  fi
  if [[ ! -e $dest && ! -L $dest ]]; then
    log "$agent" "not installed: $(tilde "$dest")"
    return 0
  fi
  if [[ -L $dest ]]; then
    warn "$agent" "$(tilde "$dest") is a symlink; leaving it alone"
    return 0
  fi
  # An earlier version kept no record; what it installed is the same as the source.
  if ! is_recorded "$dest" && { of_the_themes "$dest" || ! cmp -s "$3" "$dest"; }; then
    log "$agent" "left alone, not installed by this script or changed since: $(tilde "$dest")"
    return 0
  fi
  if $DRY_RUN; then
    log "$agent" "would remove $(tilde "$dest")"
    return 0
  fi
  if rm -f "$dest" && unrecord "$dest"; then
    log "$agent" "removed $(tilde "$dest")"
  else
    fail "$agent" "could not remove $(tilde "$dest")"
    return 1
  fi
}

theme_step() { # agent source destination
  if $UNINSTALL; then remove_theme "$1" "$3" "$2"; else copy_theme "$1" "$2" "$3"; fi
}

# setting_step AGENT IS_ACTIVE SET UNSET HINT: the shared --activate logic. IS_ACTIVE returns
# 0 when the agent's setting selects hyper-black, 1 when it does not, 2 when that can't be read.
setting_step() {
  local agent=$1 is_active=$2 set_fn=$3 unset_fn=$4 hint=$5 state=0
  "$is_active" || state=$?
  if $UNINSTALL; then
    ((state == 0)) || return 0
    if $ACTIVATE; then
      "$unset_fn" || true
    else
      warn "$agent" "its settings still select $THEME; rerun with --uninstall --activate to clear that"
    fi
    return 0
  fi
  if ((state == 0)); then
    log "$agent" "already active"
  elif $ACTIVATE; then
    "$set_fn" || true
  else
    log "$agent" "to activate: $hint"
  fi
}

# ---- JSON settings (jq) ----

# json_query FILE FILTER [jq args]: 0 when FILTER is true for FILE ({} when FILE is missing),
# 1 when false, 2 when it can't be told (no jq, or FILE is not a plain JSON object, e.g. JSONC).
json_query() {
  local file filter=$2
  file=$(resolve_link "$1")
  shift 2
  have jq || return 2
  if [[ ! -e $file ]]; then
    jq -e -n "$@" "{} | $filter" >/dev/null 2>&1 && return 0
    return 1
  fi
  jq -e 'type == "object"' "$file" >/dev/null 2>&1 || return 2
  jq -e "$@" "$filter" "$file" >/dev/null 2>&1 && return 0
  return 1
}

# json_edit AGENT FILE DONE SET [jq args]: unless DONE is already true, back FILE up and rewrite it
# with the jq filter SET. A missing FILE starts as {}.
json_edit() {
  local agent=$1 file target done_filter=$3 set_filter=$4 state=0 tmp
  file=$2
  target=$(resolve_link "$file")
  shift 4
  json_query "$target" "$done_filter" "$@" || state=$?
  if ((state == 0)); then
    log "$agent" "nothing to change in $(tilde "$file")"
    return 0
  fi
  if ((state == 2)); then
    if have jq; then
      fail "$agent" "$(tilde "$file") is not plain JSON (comments?); edit it by hand"
    else
      fail "$agent" "jq is needed to edit $(tilde "$file")"
    fi
    return 1
  fi
  if $DRY_RUN; then
    log "$agent" "would update $(tilde "$file")"
    return 0
  fi
  mkdir -p "$(dirname "$target")"
  tmp=$(mktemp "$target.XXXXXX")
  if [[ -f $target ]]; then
    backup_file "$agent" "$target" || {
      rm -f "$tmp"
      return 1
    }
    cp -p "$target" "$tmp" # keeps the file's permissions on the rewrite
    jq "$@" "$set_filter" "$target" >"$tmp" || {
      rm -f "$tmp"
      fail "$agent" "jq could not update $(tilde "$file")"
      return 1
    }
  else
    jq -n "$@" "{} | $set_filter" >"$tmp"
  fi
  if mv -f "$tmp" "$target"; then
    log "$agent" "updated $(tilde "$file")"
  else
    rm -f "$tmp"
    fail "$agent" "could not write $(tilde "$file")"
    return 1
  fi
}

# json_setting AGENT FILE ON_CHECK ON_SET OFF_CHECK OFF_SET HINT [jq args]: setting_step for JSON.
json_setting() {
  local agent=$1 file=$2 on_check=$3 on_set=$4 off_check=$5 off_set=$6 hint=$7 state=0 key prior
  shift 7
  key=${off_set#'del('} # del(.ui.theme) names the key
  key=${key%')'}
  json_query "$file" "$on_check" "$@" || state=$?
  if $UNINSTALL; then
    ((state == 0)) || return 0
    if $ACTIVATE; then
      if prior=$(read_prior "$agent") && [[ -n $prior && $prior != null ]] && jq -e . <<<"$prior" >/dev/null 2>&1; then
        json_edit "$agent" "$file" "$off_check" "$key = \$prior" "$@" --argjson prior "$prior" || return 0
        $DRY_RUN || log "$agent" "put back its earlier theme"
      else
        json_edit "$agent" "$file" "$off_check" "$off_set" "$@" || return 0
      fi
      $DRY_RUN || forget_prior "$agent"
    else
      warn "$agent" "$(tilde "$file") still selects $THEME; rerun with --uninstall --activate to clear it"
    fi
    return 0
  fi
  if ((state == 0)); then
    log "$agent" "already active in $(tilde "$file")"
  elif $ACTIVATE; then
    if ! $DRY_RUN && ((state == 1)); then
      prior=null
      [[ ! -f $file ]] || prior=$(jq -c "$key" "$file") || prior=null
      save_prior "$agent" "$prior" || return 0
    fi
    json_edit "$agent" "$file" "$on_check" "$on_set" "$@" || true
  else
    log "$agent" "to activate: $hint"
  fi
}

# ---- agents ----

agent_omp() {
  theme_step omp "$KIT_DIR/omp/$THEME.json" "$OMP_DIR/themes/$THEME.json" || return 0
  setting_step omp omp_active omp_set omp_unset "omp config set theme.dark $THEME (or Settings > Appearance > Dark Theme)"
}
omp_active() {
  have omp || return 2
  [[ $(omp config get theme.dark 2>/dev/null) == "$THEME" ]]
}
omp_set() {
  if ! have omp; then
    fail omp "the omp command is needed to change its setting"
    return 1
  fi
  if $DRY_RUN; then
    log omp "would run: omp config set theme.dark $THEME"
    return 0
  fi
  save_prior omp "$(omp config get theme.dark 2>/dev/null || true)" || return 1
  backup_file omp "$OMP_DIR/config.yml" || return 1
  if omp config set theme.dark "$THEME" >/dev/null; then
    log omp "theme.dark = $THEME"
  else
    fail omp "omp config set theme.dark failed"
  fi
}
omp_unset() {
  local prior
  prior=$(read_prior omp || true)
  if $DRY_RUN; then
    log omp "would put theme.dark back to ${prior:-the default}"
    return 0
  fi
  backup_file omp "$OMP_DIR/config.yml" || return 1
  if [[ $prior =~ ^[A-Za-z0-9._-]+$ ]]; then
    if omp config set theme.dark "$prior" >/dev/null; then
      log omp "theme.dark = $prior"
      forget_prior omp
    else
      fail omp "omp config set theme.dark failed"
    fi
    return 0
  fi
  if omp config reset theme.dark >/dev/null; then
    log omp "theme.dark reset to the default"
  else
    fail omp "omp config reset theme.dark failed"
  fi
}

agent_pi() {
  theme_step pi "$KIT_DIR/pi/$THEME.json" "$PI_DIR/themes/$THEME.json" || return 0
  json_setting pi "$PI_DIR/settings.json" '.theme == $t' '.theme = $t' '(.theme // "") != $t' 'del(.theme)' \
    "set \"theme\": \"$THEME\" in $(tilde "$PI_DIR/settings.json") (or use /settings)" --arg t "$THEME"
}

agent_claude() {
  theme_step claude "$KIT_DIR/claude/$THEME.json" "$CLAUDE_DIR/themes/$THEME.json" || return 0
  json_setting claude "$CLAUDE_DIR/settings.json" '.theme == $t' '.theme = $t' '(.theme // "") != $t' 'del(.theme)' \
    "/theme and pick $THEME, or set \"theme\": \"custom:$THEME\" in $(tilde "$CLAUDE_DIR/settings.json")" \
    --arg t "custom:$THEME"
}

agent_opencode() {
  theme_step opencode "$KIT_DIR/opencode/$THEME.json" "$OPENCODE_DIR/themes/$THEME.json" || return 0
  json_setting opencode "$OPENCODE_DIR/cli.json" \
    '((.theme | objects | .name) // "") == $t' \
    '.theme = ((.theme | objects) // {}) + {name: $t, mode: "dark"}' \
    '((.theme | objects | .name) // "") != $t' 'del(.theme)' \
    "/theme and pick $THEME, or set \"theme\": {\"name\": \"$THEME\", \"mode\": \"dark\"} in $(tilde "$OPENCODE_DIR/cli.json")" \
    --arg t "$THEME"
}

# Gemini CLI and Qwen Code load a theme file by absolute path, and only from inside the home dir.
agent_gemini_like() { # agent dir
  local agent=$1 dir=$2 file="$2/themes/$THEME.json"
  theme_step "$agent" "$KIT_DIR/$agent/$THEME.json" "$file" || return 0
  json_setting "$agent" "$dir/settings.json" '.ui.theme? == $p' '.ui = ((.ui | objects) // {}) + {theme: $p}' \
    '(.ui.theme? // "") != $p' 'del(.ui.theme)' \
    "set \"ui\": {\"theme\": \"$file\"} in $(tilde "$dir/settings.json")" --arg p "$file"
}
agent_gemini() { agent_gemini_like gemini "$GEMINI_DIR"; }
agent_qwen() { agent_gemini_like qwen "$QWEN_DIR"; }

agent_hermes() {
  local profile
  theme_step hermes "$KIT_DIR/hermes/$THEME.yaml" "$HERMES_DIR/skins/$THEME.yaml" || return 0
  # A Hermes profile is a home of its own; existing profiles get the skin too, none are made.
  for profile in "$HERMES_DIR"/profiles/*/; do
    [[ -d $profile ]] || continue
    theme_step hermes "$KIT_DIR/hermes/$THEME.yaml" "${profile%/}/skins/$THEME.yaml" || true
  done
  setting_step hermes hermes_active hermes_set hermes_unset "hermes config set display.skin $THEME"
}
hermes_config() { # the config of the active profile, as Hermes reads it
  local profile
  profile=$(tr '[:upper:]' '[:lower:]' 2>/dev/null <"$HERMES_DIR/active_profile" || true)
  if [[ -n $profile && $profile != default && -d $HERMES_DIR/profiles/$profile ]]; then
    printf '%s\n' "$HERMES_DIR/profiles/$profile/config.yaml"
  else
    printf '%s\n' "$HERMES_DIR/config.yaml"
  fi
}
hermes_active() {
  have hermes && [[ -f $(hermes_config) ]] || return 2
  [[ $(HERMES_HOME=$HERMES_DIR hermes config get display.skin 2>/dev/null) == "$THEME" ]]
}
hermes_set() {
  if ! have hermes || [[ ! -f $(hermes_config) ]]; then
    fail hermes "Hermes is not set up yet; run it once, then: hermes config set display.skin $THEME"
    return 1
  fi
  if $DRY_RUN; then
    log hermes "would run: hermes config set display.skin $THEME"
    return 0
  fi
  save_prior hermes "$(HERMES_HOME=$HERMES_DIR hermes config get display.skin 2>/dev/null || true)" || return 1
  backup_file hermes "$(hermes_config)" || return 1
  if HERMES_HOME=$HERMES_DIR hermes config set display.skin "$THEME" >/dev/null; then
    log hermes "display.skin = $THEME"
  else
    fail hermes "hermes config set display.skin failed"
  fi
}
hermes_unset() {
  local prior
  prior=$(read_prior hermes || true)
  [[ $prior =~ ^[A-Za-z0-9._-]+$ ]] || prior=default
  if $DRY_RUN; then
    log hermes "would run: hermes config set display.skin $prior"
    return 0
  fi
  backup_file hermes "$(hermes_config)" || return 1
  if HERMES_HOME=$HERMES_DIR hermes config set display.skin "$prior" >/dev/null; then
    log hermes "display.skin = $prior"
    forget_prior hermes
  else
    fail hermes "hermes config set display.skin $prior failed"
  fi
}

# ---- Codex: TOML, edited with awk and verified with Python's tomllib before it replaces the file ----

CODEX_CONFIG=$CODEX_DIR/config.toml
TOML_HEADER_FN='function header(line) { sub(/#.*/, "", line); gsub(/[ \t]/, "", line); return line }'

agent_codex() {
  theme_step codex "$KIT_DIR/codex/$THEME.tmTheme" "$CODEX_DIR/themes/$THEME.tmTheme" || return 0
  setting_step codex codex_active codex_set codex_unset \
    "/theme and pick $THEME, or add [tui] theme = \"$THEME\" to $(tilde "$CODEX_CONFIG")"
}
has_tomllib() { have python3 && python3 -I -c 'import tomllib' >/dev/null 2>&1; }
toml_tui_theme() { # file: print [tui].theme ("" when unset); fail when the file is not valid TOML
  python3 -I -c '
import sys, tomllib
with open(sys.argv[1], "rb") as handle:
    data = tomllib.load(handle)
tui = data.get("tui", {})
print(tui.get("theme", "") if isinstance(tui, dict) else "")' "$1" 2>/dev/null
}
codex_active() {
  local target current
  target=$(resolve_link "$CODEX_CONFIG")
  [[ -f $target ]] || return 1
  has_tomllib || return 2
  current=$(toml_tui_theme "$target") || return 2
  [[ $current == "$THEME" ]]
}
codex_rewrite() { # description awk-program: rewrite config.toml, keep it only if tomllib agrees
  local what=$1 program=$2 prior=${3:-} target tmp current
  if ! has_tomllib; then
    fail codex "needs python3 3.11+ (tomllib) to edit $(tilde "$CODEX_CONFIG") safely; do it by hand"
    return 1
  fi
  target=$(resolve_link "$CODEX_CONFIG")
  if [[ -f $target ]] && ! toml_tui_theme "$target" >/dev/null; then
    fail codex "$(tilde "$CODEX_CONFIG") is not valid TOML; left alone"
    return 1
  fi
  if $DRY_RUN; then
    log codex "would $what in $(tilde "$CODEX_CONFIG")"
    return 0
  fi
  mkdir -p "$(dirname "$target")"
  tmp=$(mktemp "$target.XXXXXX")
  if [[ -f $target ]]; then
    cp -p "$target" "$tmp"
    awk -v value="$THEME" -v prior="$prior" "$TOML_HEADER_FN $program" "$target" >"$tmp"
  else
    awk -v value="$THEME" -v prior="$prior" "$TOML_HEADER_FN $program" /dev/null >"$tmp"
  fi
  local verified=false
  if current=$(toml_tui_theme "$tmp"); then
    case $what in
      set*) [[ $current == "$THEME" ]] && verified=true ;;
      *) [[ $current != "$THEME" ]] && verified=true ;;
    esac
  fi
  if ! $verified; then
    rm -f "$tmp"
    fail codex "the edit of $(tilde "$CODEX_CONFIG") did not verify (dotted or inline tui keys?); left alone"
    return 1
  fi
  backup_file codex "$target" || {
    rm -f "$tmp"
    return 1
  }
  if mv -f "$tmp" "$target"; then
    log codex "${what} in $(tilde "$CODEX_CONFIG")"
  else
    rm -f "$tmp"
    fail codex "could not write $(tilde "$CODEX_CONFIG")"
    return 1
  fi
}
codex_set() {
  local target prior=""
  target=$(resolve_link "$CODEX_CONFIG")
  if ! $DRY_RUN; then
    [[ ! -f $target ]] || prior=$(toml_tui_theme "$target") || prior=""
    save_prior codex "$prior" || return 1
  fi
  # Put theme first in [tui] (dropping an older theme line there), or append a [tui] table.
  codex_rewrite "set [tui] theme = \"$THEME\"" '
    /^[ \t]*\[/ {
      in_tui = (header($0) == "[tui]"); print
      if (in_tui && !done) { printf "theme = \"%s\"\n", value; done = 1 }
      next
    }
    in_tui && /^[ \t]*theme[ \t]*=/ { next }
    { print }
    END { if (!done) { if (NR > 0) print ""; print "[tui]"; printf "theme = \"%s\"\n", value } }'
}
codex_unset() {
  local prior
  prior=$(read_prior codex || true)
  [[ $prior =~ ^[A-Za-z0-9\ ._-]+$ ]] || prior=""
  codex_rewrite "$([[ -n $prior ]] && echo "put back" || echo "clear") [tui] theme" '
    /^[ \t]*\[/ { in_tui = (header($0) == "[tui]"); print; next }
    in_tui && $0 ~ ("^[ \t]*theme[ \t]*=[ \t]*\"" value "\"[ \t]*(#.*)?$") { if (prior != "") printf "theme = \"%s\"\n", prior; next }
    { print }' "$prior" || return 1
  $DRY_RUN || forget_prior codex
}

# ---- aider: YAML, edited with yq (mikefarah's Go yq keeps comments; the Python jq wrapper does not) ----

AIDER_SNIPPET=$KIT_DIR/aider/$THEME.aider.conf.yml

agent_aider() {
  if [[ ! -f $AIDER_SNIPPET ]]; then
    fail aider "kit file missing: $AIDER_SNIPPET"
    return 0
  fi
  if ! $UNINSTALL; then
    log aider "no theme folder; the kit's keys live in $(tilde "$AIDER_SNIPPET")"
  fi
  setting_step aider aider_active aider_set aider_unset \
    "merge $(tilde "$AIDER_SNIPPET") into $(tilde "$AIDER_CONF")"
}
yq_flavor() { # go | python | none
  have yq || {
    echo none
    return
  }
  if yq --version 2>&1 | grep -q mikefarah; then
    echo go
  elif yq --help 2>&1 | grep -q 'jq wrapper'; then
    echo python
  else
    echo none
  fi
}
# The kit's keys as "key<TAB>yq-literal" lines: true/false bare, everything else a quoted string.
aider_pairs() {
  local line key value
  while IFS= read -r line; do
    case $line in '#'* | '') continue ;; esac
    key=${line%%:*}
    value=${line#*: }
    value=${value#\"}
    value=${value%\"}
    case $key in *[!a-z-]*) continue ;; esac
    case $value in
      true | false) printf '%s\t%s\n' "$key" "$value" ;;
      *[!A-Za-z0-9#_-]*) continue ;;
      *) printf '%s\t"%s"\n' "$key" "$value" ;;
    esac
  done <"$AIDER_SNIPPET"
}
yq_read() { # file key: print the scalar value ("" when absent)
  local out
  case $(yq_flavor) in
    go) out=$(yq eval ".[\"$2\"]" "$1" 2>/dev/null) || return 1 ;;
    python) out=$(yq -r ".[\"$2\"]" "$1" 2>/dev/null) || return 1 ;;
    *) return 1 ;;
  esac
  [[ $out == null ]] && out=""
  printf '%s\n' "$out"
}
yq_table() { # file: every setting at the top as "key<TAB>value", in one start of yq
  case $(yq_flavor) in
    go) yq eval -o=props "$1" 2>/dev/null | awk '{ i = index($0, " = "); if (i) print substr($0, 1, i - 1) "\t" substr($0, i + 3) }' ;;
    python) yq -r 'to_entries[] | "\(.key)\t\(.value)"' "$1" 2>/dev/null ;;
    *) return 1 ;;
  esac
}
# Values that still hold the kit's color; dark-mode is left out of "the kit's" on uninstall.
aider_matching_keys() {
  local key literal table
  table=$(yq_table "$1") || return 1
  while IFS=$'\t' read -r key literal; do
    grep -Fxq -- "$key"$'\t'"${literal//\"/}" <<<"$table" && printf '%s\n' "$key"
  done < <(aider_pairs)
  return 0
}
aider_active() {
  local target matched total
  target=$(resolve_link "$AIDER_CONF")
  [[ -f $target ]] || return 1
  [[ $(yq_flavor) != none ]] || return 2
  matched=$(aider_matching_keys "$target" | wc -l) || return 2
  total=$(aider_pairs | wc -l)
  # Installed means every kit key holds the kit's value; for uninstall, any key that still does.
  if $UNINSTALL; then ((matched > 0)); else ((matched == total)); fi
}
aider_apply() { # description yq-expression
  local what=$1 expr=$2 target tmp flavor
  flavor=$(yq_flavor)
  if [[ $flavor == none ]]; then
    fail aider "yq is needed to edit $(tilde "$AIDER_CONF"); merge $(tilde "$AIDER_SNIPPET") by hand"
    return 1
  fi
  if $DRY_RUN; then
    log aider "would $what in $(tilde "$AIDER_CONF")"
    return 0
  fi
  target=$(resolve_link "$AIDER_CONF")
  tmp=$(mktemp "${target}.XXXXXX")
  [[ -f $target ]] && cp -p "$target" "$tmp"
  if [[ -s $target ]]; then
    if [[ $flavor == go ]]; then yq eval "$expr" "$target" >"$tmp"; else yq -y "$expr" "$target" >"$tmp"; fi
  else
    if [[ $flavor == go ]]; then yq eval -n "$expr" >"$tmp"; else yq -y -n "null | $expr" >"$tmp"; fi
  fi || {
    rm -f "$tmp"
    fail aider "yq could not update $(tilde "$AIDER_CONF")"
    return 1
  }
  [[ $flavor == python ]] && warn aider "the Python yq drops comments from $(tilde "$AIDER_CONF"); the backup keeps them"
  backup_file aider "$target" || {
    rm -f "$tmp"
    return 1
  }
  if mv -f "$tmp" "$target"; then
    log aider "$what in $(tilde "$AIDER_CONF")"
  else
    rm -f "$tmp"
    fail aider "could not write $(tilde "$AIDER_CONF")"
    return 1
  fi
}
aider_of_family() { # does ~/.aider.conf.yml hold the colours of any of the ten?
  local target table t snippet keep=$AIDER_SNIPPET
  target=$(resolve_link "$AIDER_CONF")
  [[ -s $target ]] || return 1
  table=$(yq_table "$target") || return 1
  for t in $FAMILY; do
    snippet=$(kit_of "$t")/aider/$t.aider.conf.yml
    [[ -f $snippet ]] || continue
    AIDER_SNIPPET=$snippet
    if ! aider_pairs | tr -d '"' | grep -Fxvq -f <(printf '%s\n' "$table"); then AIDER_SNIPPET=$keep; return 0; fi
  done
  AIDER_SNIPPET=$keep
  return 1
}
aider_set() {
  local key literal expr="" prior="" target
  target=$(resolve_link "$AIDER_CONF")
  while IFS=$'\t' read -r key literal; do
    expr+="${expr:+ | }.[\"$key\"] = $literal"
    prior+="$key"$'\t'"$([[ ! -s $target ]] || yq_read "$target" "$key")"$'\n'
  done < <(aider_pairs)
  if ! $DRY_RUN && [[ $(yq_flavor) != none ]]; then save_prior aider "$prior" || return 1; fi
  aider_apply "set the $THEME keys" "$expr" || return 1
  if ! $DRY_RUN && ! aider_active; then
    fail aider "the keys did not read back as set in $(tilde "$AIDER_CONF")"
  fi
}
aider_unset() {
  local key expr="" prior="" value
  prior=$(read_prior aider || true)
  while IFS= read -r key; do
    value=$(awk -F'\t' -v k="$key" '$1 == k { print $2 }' <<<"$prior")
    if [[ $value == true || $value == false ]]; then
      expr+="${expr:+ | }.[\"$key\"] = $value"
    elif [[ $value =~ ^[A-Za-z0-9#\ ._-]+$ ]]; then
      expr+="${expr:+ | }.[\"$key\"] = \"$value\""
    elif [[ $key != dark-mode || -n $prior ]]; then
      expr+="${expr:+ | }del(.[\"$key\"])"
    fi # dark-mode stays when nothing shows that this script added it
  done < <(aider_matching_keys "$(resolve_link "$AIDER_CONF")")
  [[ -n $expr ]] || return 0
  aider_apply "remove the $THEME keys" "$expr" || return 1
  $DRY_RUN || forget_prior aider
}

# ---- VS Code: installed with its own CLI from the kit's .vsix ----

agent_vscode() {
  local version
  version=$(sed -n 's/.*"version": "\([^"]*\)".*/\1/p' "$KIT_DIR/vscode/$THEME/package.json")
  if ! have "$VSCODE_CLI"; then
    fail vscode "the $VSCODE_CLI command was not found (set VSCODE_CLI for another build)"
    return 0
  fi
  if $UNINSTALL; then
    if ! "$VSCODE_CLI" --list-extensions 2>/dev/null | grep -qx "local.$THEME"; then
      log vscode "not installed"
    elif $DRY_RUN; then
      log vscode "would run: $VSCODE_CLI --uninstall-extension local.$THEME"
    else
      if "$VSCODE_CLI" --uninstall-extension "local.$THEME" >/dev/null; then
        log vscode "uninstalled local.$THEME"
      else
        fail vscode "$VSCODE_CLI --uninstall-extension failed"
      fi
    fi
  elif "$VSCODE_CLI" --list-extensions --show-versions 2>/dev/null | grep -qx "local.$THEME@$version"; then
    log vscode "up to date: local.$THEME@$version"
  elif $DRY_RUN; then
    log vscode "would run: $VSCODE_CLI --install-extension $(tilde "$KIT_DIR/vscode/$THEME.vsix") --force"
  else
    if "$VSCODE_CLI" --install-extension "$KIT_DIR/vscode/$THEME.vsix" --force >/dev/null; then
      log vscode "installed local.$THEME@$version"
    else
      fail vscode "$VSCODE_CLI --install-extension failed"
    fi
  fi
  json_setting vscode "$VSCODE_SETTINGS" '.["workbench.colorTheme"] == $t' '.["workbench.colorTheme"] = $t' \
    '(.["workbench.colorTheme"] // "") != $t' 'del(.["workbench.colorTheme"])' \
    "Ctrl+K Ctrl+T (Cmd+K Cmd+T on macOS) and pick $THEME" --arg t "$THEME"
}

agent_found() {
  case $1 in
    omp) have omp || [[ -d $OMP_DIR ]] ;;
    pi) have pi || [[ -d $PI_DIR ]] ;;
    claude) have claude || [[ -d $CLAUDE_DIR ]] ;;
    opencode) have opencode || [[ -d $OPENCODE_DIR ]] ;;
    gemini) have gemini || [[ -d $GEMINI_DIR ]] ;;
    qwen) have qwen || [[ -d $QWEN_DIR ]] ;;
    hermes) have hermes || [[ -d $HERMES_DIR ]] ;;
    codex) have codex || [[ -d $CODEX_DIR ]] ;;
    aider) have aider || [[ -f $AIDER_CONF ]] ;;
    vscode) have "$VSCODE_CLI" ;;
    *) return 1 ;;
  esac
}

main() {
  while (($# > 0)); do
    case $1 in
      --theme)
        case " $FAMILY " in *" ${2:-} "*) ;; *) echo "unknown theme: ${2:-} (one of: $FAMILY)" >&2; exit 2 ;; esac
        THEME=$2
        KIT_DIR=$(kit_of "$THEME")
        AIDER_SNIPPET=$KIT_DIR/aider/$THEME.aider.conf.yml
        shift
        ;;
      --only)
        [[ $# -ge 2 && -n $2 ]] || {
          echo "--only needs a list" >&2
          exit 2
        }
        ONLY=$2
        shift
        ;;
      --only=*)
        [[ -n ${1#--only=} ]] || {
          echo "--only needs a list" >&2
          exit 2
        }
        ONLY=${1#--only=}
        ;;
      --activate) ACTIVATE=true ;;
      --dry-run) DRY_RUN=true ;;
      --uninstall) UNINSTALL=true ;;
      -h | --help)
        usage
        exit 0
        ;;
      *)
        echo "unknown option: $1 (see --help)" >&2
        exit 2
        ;;
    esac
    shift
  done

  local agents agent explicit=false
  if [[ -n $ONLY ]]; then
    agents=${ONLY//,/ }
    explicit=true
    for agent in $agents; do
      case " $ALL_AGENTS " in
        *" $agent "*) ;;
        *)
          echo "unknown agent: $agent (choose from: $ALL_AGENTS)" >&2
          exit 2
          ;;
      esac
    done
  else
    agents=$DEFAULT_AGENTS
    [[ $THEME == hyper-black ]] || agents="opencode qwen hermes codex aider"
  fi
  for agent in $agents; do
    [[ -d $KIT_DIR/$agent ]] || { echo "$THEME has no file for $agent" >&2; exit 2; }
  done

  # pi and OMP read the same folder when PI_CODING_AGENT_DIR is set, and each rejects the other's file.
  if [[ $OMP_DIR == "$PI_DIR" && " $agents " == *" omp "* && " $agents " == *" pi "* ]]; then
    warn omp "PI_CODING_AGENT_DIR makes omp and pi share $(tilde "$OMP_DIR"); their theme files differ."
    warn omp "skipping both; rerun with --only omp or --only pi for the one that uses that folder"
    local kept=""
    for agent in $agents; do
      case $agent in omp | pi) ;; *) kept+="$agent " ;; esac
    done
    agents=$kept
    problems=$((problems + 1))
  fi

  $DRY_RUN && echo "dry run: nothing will change"
  for agent in $agents; do
    if ! $explicit && ! agent_found "$agent"; then
      log "$agent" "not found, skipped (name it in --only to install anyway)"
      continue
    fi
    "agent_$agent"
  done

  if ! $ACTIVATE && ! $UNINSTALL; then
    echo
    echo "No setting was changed. Rerun with --activate to switch the agents above to $THEME."
  fi
  if ((problems > 0)); then
    echo "finished with $problems problem(s)" >&2
    exit 1
  fi
}

main "$@"
