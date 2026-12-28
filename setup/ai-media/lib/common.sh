# Shared by setup.sh, verify.sh, uninstall.sh and the parts. Source it; do not run it.
# shellcheck shell=bash

KIT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
CONF_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/ai-media
STATE_DIR=${XDG_STATE_HOME:-$HOME/.local/state}/ai-media
export KIT CONF_DIR STATE_DIR
changes=0 failures=0

say() { printf '%s\n' "$*"; }
ok() { printf '  ok       %s\n' "$*"; }
changed() { printf '  changed  %s\n' "$*"; changes=$((changes + 1)); }
skipped() { printf '  skipped  %s\n' "$*"; }
fail() { printf '  FAILED   %s\n' "$*"; failures=$((failures + 1)); }
die() { printf 'ai-media: %s\n' "$*" >&2; exit 2; }
have() { command -v "$1" >/dev/null 2>&1; }

# Root steps are always a visible sudo. Nothing here stores a password.
root() {
  if sudo -n true 2>/dev/null || [[ -t 0 ]]; then sudo "$@"
  else die "this step needs your password: run it in a terminal, or first run: omarchy sudo passwordless 480"; fi
}

private_dirs() {
  mkdir -p "$CONF_DIR" "$STATE_DIR/before" "$STATE_DIR/reports"
  chmod 700 "$CONF_DIR"
}

# Keep the first version of a system file, once, before it changes.
keep_before() {
  local kept=$STATE_DIR/before$1
  [[ -e $kept || -e $kept.absent ]] && return
  mkdir -p "$(dirname "$kept")"
  if root test -e "$1"; then (umask 077; root cat "$1" >"$kept"); else : >"$kept.absent"; fi
}

# Are two files the same? Asks for root only when the second one cannot be read without it.
same_file() {
  if [[ -r $2 ]]; then cmp -s "$1" "$2"
  elif [[ -e $2 ]]; then root cmp -s "$1" "$2"
  else return 1; fi
}

# root_file SOURCE DEST [MODE]: returns 0 when it changed something, 1 when it was already right.
root_file() {
  if same_file "$1" "$2"; then ok "$2"; return 1; fi
  keep_before "$2"
  root install -D -m "${3:-644}" "$1" "$2" || die "could not write $2"
  changed "$2"
}

# Put back what was there before, or remove the file when there was nothing.
restore_root_file() {
  local kept=$STATE_DIR/before$1
  if [[ -e $kept ]]; then root install -m 644 "$kept" "$1" && rm -f "$kept" && changed "put back $1"
  elif root test -e "$1"; then root rm -f "$1" && changed "removed $1"; fi
  rm -f "$kept.absent"
}

confirm() { # QUESTION: only a typed yes counts; without a terminal the answer is no
  [[ -t 0 ]] || return 1
  local answer; read -r -p "$1 [y/N] " answer; [[ $answer == [yY]* ]]
}

# shellcheck disable=SC2034  # used by the scripts that load this
all_parts=(baseline ssh keep-awake ollama webui lmstudio image video sdwebui access)
usage() { awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$1"; }

# check LABEL COMMAND...: the command decides
check() { local label=$1; shift; if "$@" >/dev/null 2>&1; then ok "$label"; else fail "$label"; fi; }
refused() { ! "$@"; }
