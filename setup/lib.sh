# Shared by setup.sh and its parts. A part lists steps; `mode` decides what a step does:
# apply, check, dry (say only) or remove. So one line is the install, the check and the undo.
# shellcheck shell=bash disable=SC2154  # here, mode and yes come from setup.sh

all_parts=(packages tools shell hardware desktop bar monitor themes ai agents dictation apps remote library)
state=${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-setup
private_conf=${XDG_CONFIG_HOME:-$HOME/.config}/omarchy-setup/private.conf
stamp=$(date +%Y%m%dT%H%M%S)
results=$(mktemp); trap 'rm -f "$results"' EXIT
export here state stamp results private_conf

die() { echo "setup: $*" >&2; exit 2; }
have() { command -v "$1" >/dev/null 2>&1; }
tilde() { printf '%s' "${1/#"$HOME"/\~}"; }
note() { printf '    %s\n' "$*"; }
line() { # RESULT TEXT
  printf '  %-8s %s\n' "$1" "$2"
  printf '%s\t%s\t%s\n' "$part" "$1" "$2" >>"$results"
}
root() { # a command as root; asks for the password at most once in a while
  can_root && sudo "$@"
}
can_root() { sudo -n true 2>/dev/null || [[ -t 0 ]] || { note "needs your password: run this in a terminal"; return 1; }; }

read_about() { # PART -> about, recommended
  about=$(sed -n 's/^about="\(.*\)"$/\1/p' "$here/setup/parts/$1.sh")
  recommended=$(sed -n 's/^recommended=//p' "$here/setup/parts/$1.sh")
}
was_applied() { grep -qx "$1" "$state/parts" 2>/dev/null; }

run_part() { # PART, in a shell of its own, so a mistake in one never stops the others
  part=$1
  printf '\n== %s\n' "$part"
  # Recorded first, so that a run that is cut short can still be removed.
  if [[ $mode == apply ]]; then mkdir -p "$state"; was_applied "$part" || echo "$part" >>"$state/parts"; fi
  ( source "$here/setup/parts/$part.sh"; steps )
  if [[ $mode == remove && -f $state/parts ]]; then grep -vx "$part" "$state/parts" >"$state/parts.new"; mv "$state/parts.new" "$state/parts"; fi
}

summary() {
  local bad; bad=$(awk -F'\t' '$2 == "FAILED" || $2 == "missing" || $2 == "differs"' "$results")
  printf '\n== Result\n'
  awk -F'\t' '{ n[$2]++ } END { for (r in n) printf "  %-8s %d\n", r, n[r] }' "$results" | sort
  if [[ -n $bad ]]; then
    printf '\n'; awk -F'\t' '{ printf "  %s: %s  %s\n", $1, $2, $3 }' <<<"$bad"
    exit 1
  fi
  case $mode in
  check) echo "  This machine has everything these parts describe." ;;
  apply) echo "  Done. ./setup.sh --check compares the machine with the setup at any time." ;;
  esac
}

# step LABEL KIND [ARGS...]: KIND_has tests, KIND_do makes it so, KIND_undo takes it back. With
# KIND_there a check can tell an older or changed one ("differs") from one that is not there.
# A step counts as done only when its own test passes afterwards.
step() {
  local _label=$1 _kind=$2; shift 2
  case $mode in
  check)
    if "${_kind}_has" "$@"; then line ok "$_label"
    elif declare -F "${_kind}_there" >/dev/null && "${_kind}_there" "$@"; then line differs "$_label"
    else line missing "$_label"; fi ;;
  dry) if "${_kind}_has" "$@"; then line ok "$_label"; else line would "$_label"; fi ;;
  apply)
    if "${_kind}_has" "$@"; then line ok "$_label"
    elif "${_kind}_do" "$@" && "${_kind}_has" "$@"; then line done "$_label"
    else line FAILED "$_label"; fi ;;
  remove)
    if ! declare -F "${_kind}_undo" >/dev/null; then line stays "$_label"
    elif "${_kind}_undo" "$@"; then line removed "$_label"
    else line FAILED "$_label"; fi ;;
  esac
}
later() { # LABEL WHAT: this needs something that is not there yet
  case $mode in dry) line would "$1, once $2 is installed" ;; remove) ;; *) line missing "$1: needs $2 first" ;; esac
}
skip() { line skipped "$*"; }

# --- private values ---------------------------------------------------------------

private() { # NAME -> its value, empty when not set. The file is read as text, never run.
  if [[ $1 == OMNIROUTE_HOST ]]; then private OMNIROUTE_URL | sed -E 's#^https?://##; s#[:/].*##'; return; fi
  sed -n "s/^[[:space:]]*$1=//p" "$private_conf" 2>/dev/null | tail -n 1 | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'\$/\1/"
}
needs() { # LABEL NAME...: false, and says so, when a value is missing
  local label=$1 name missing=(); shift
  for name in "$@"; do [[ -n $(private "$name") ]] || missing+=("$name"); done
  ((${#missing[@]} == 0)) && return
  skip "$label: set ${missing[*]} in $(tilde "$private_conf")"
  return 1
}

# The value a setting had before this setup changed it, kept once.
remember_was() { mkdir -p "$state/was"; [[ -e $state/was/$1 ]] || printf '%s\n' "$2" >"$state/was/$1"; }
the_was() { cat "$state/was/$1" 2>/dev/null; rm -f "$state/was/$1"; } # read once, when it is put back

# What this setup installed itself, so that removing never takes something you had before.
mark() { mkdir -p "$state"; grep -Fxqs -- "$1" "$state/made" || printf '%s\n' "$1" >>"$state/made"; }
marked() { grep -Fxqs -- "$1" "$state/made" || { note "was here before this setup, left alone: ${1#* }"; return 1; }; }
unmark() { K=$1 awk '$0 != ENVIRON["K"]' "$state/made" >"$state/made.new" && mv "$state/made.new" "$state/made"; }

# --- packages ---------------------------------------------------------------------

read_list() { sed -e 's/[[:space:]]*#.*//' -e '/^[[:space:]]*$/d' "$here/setup/lists/$1"; }
packages_has() { local want; mapfile -t want < <(read_list "$1"); pacman -Qq "${want[@]}" >/dev/null 2>&1; }
packages_do() { local want; mapfile -t want < <(read_list "$1"); can_root && omarchy pkg add "${want[@]}"; }

# --- files ------------------------------------------------------------------------
# A file of ours carries a checksum in the record. One that was there before is kept once in
# `before`, to be put back; one that you changed since is kept in `kept` before it is replaced.

record=$state/files
sum() { sha256sum <"$1" | cut -c1-64; }
recorded() { [[ -f $record ]] && P=$1 awk -F'\t' '$2 == ENVIRON["P"] { print $1; exit }' "$record"; }
forget() { [[ -f $record ]] || return 0; P=$1 awk -F'\t' '$2 != ENVIRON["P"]' "$record" >"$record.new" && mv "$record.new" "$record"; }
source_of() { # NAME: the file as it should be. @@NAME@@ is a private value; a line whose value is not set is left out.
  local text name value out=$results.src
  if ! grep -q '@@[A-Z_]*@@' "$here/setup/files/$1" 2>/dev/null; then echo "$here/setup/files/$1"; return; fi
  text=$(<"$here/setup/files/$1")
  while [[ $text =~ @@([A-Z_]+)@@ ]]; do
    name=${BASH_REMATCH[1]} value=$(private "${BASH_REMATCH[1]}")
    if [[ -n $value ]]; then text=${text//"@@$name@@"/"$value"}; else text=$(grep -vF "@@$name@@" <<<"$text"); fi
  done
  (umask 077; printf '%s\n' "$text" >"$out"); echo "$out"
}
file_has() { [[ -f $HOME/$2 ]] && cmp -s "$(source_of "$1")" "$HOME/$2"; }
file_there() { [[ -e $HOME/$2 ]]; }
file_do() { file_from "$(source_of "$1")" "$2" "${3:-644}"; } # NAME DEST-IN-HOME [MODE]
file_from() { # FILE DEST-IN-HOME MODE
  local dest=$HOME/$2 src=$1
  mkdir -p "$(dirname "$dest")" "$state" || return 1
  if [[ -e $dest || -L $dest ]]; then
    local known; known=$(recorded "$dest")
    if [[ -z $known && ! -e $state/before/$2 ]]; then
      mkdir -p "$(dirname "$state/before/$2")" && cp -P -- "$dest" "$state/before/$2" || return 1
      note "your $(tilde "$dest") is kept in $(tilde "$state/before/$2")"
    elif [[ $known != "$(sum "$dest")" ]]; then
      mkdir -p "$(dirname "$state/kept/$stamp/$2")" && cp -P -- "$dest" "$state/kept/$stamp/$2" || return 1
      note "you had changed $(tilde "$dest"); your version is in $(tilde "$state/kept/$stamp/$2")"
    fi
  fi
  install -m "$3" -- "$src" "$dest.new-setup" && mv -f -- "$dest.new-setup" "$dest" || return 1
  forget "$dest"; printf '%s\t%s\n' "$(sum "$dest")" "$dest" >>"$record"
}
file_undo() {
  local dest=$HOME/$2 known; known=$(recorded "$dest")
  [[ -n $known ]] || { note "not from this setup, left alone: $(tilde "$dest")"; return 0; }
  if [[ -f $dest && $known != "$(sum "$dest")" ]]; then note "changed since, left alone: $(tilde "$dest")"; return 0; fi
  if [[ -e $state/before/$2 ]]; then mv -f -- "$state/before/$2" "$dest" || return 1; else rm -f -- "$dest"; fi
  forget "$dest"
}
# The same for a file outside the home folder.
rootfile_has() { [[ -f $2 ]] && root_cmp "$(source_of "$1")" "$2"; }
rootfile_there() { [[ -e $2 ]]; }
root_cmp() { if [[ -r $2 ]]; then cmp -s "$1" "$2"; else sudo -n cmp -s "$1" "$2" 2>/dev/null; fi; }
rootfile_do() { # NAME DEST [MODE]
  if [[ -e $2 && -z $(recorded "$2") && ! -e $state/before$2 ]]; then
    mkdir -p "$(dirname "$state/before$2")" && root cat "$2" >"$state/before$2" || return 1
    note "the earlier $2 is kept in $(tilde "$state/before$2")"
  fi
  root install -D -m "${3:-644}" -- "$(source_of "$1")" "$2" || return 1
  mkdir -p "$state"; forget "$2"; printf '%s\t%s\n' "root" "$2" >>"$record"
}
rootfile_undo() {
  [[ -n $(recorded "$2") ]] || { note "not from this setup, left alone: $2"; return 0; }
  if [[ -e $state/before$2 ]]; then root install -m "${3:-644}" -- "$state/before$2" "$2" && rm -f -- "$state/before$2"; else root rm -f -- "$2"; fi && forget "$2"
}

# One setting on a line of its own, in a file that is otherwise yours. The earlier line comes back.
setting_line() { grep -nE -- "$1" "$2" 2>/dev/null | tail -n 1; }
setting_has() { [[ -f $HOME/$1 ]] && grep -Fxq -- "$3" "$HOME/$1"; } # FILE PATTERN LINE
setting_there() { [[ -n $(setting_line "$2" "$HOME/$1") ]]; }
setting_do() {
  local file=$HOME/$1 found old key; found=$(setting_line "$2" "$file"); key=$state/lines/$1/$(sum <(printf '%s' "$2"))
  mkdir -p "$(dirname "$key")" "$(dirname "$file")"; [[ -e $file ]] || : >"$file"
  if [[ -n $found ]]; then
    old=${found#*:}; [[ -e $key ]] || printf '%s\n' "$old" >"$key"
    N=${found%%:*} L=$3 awk 'NR == ENVIRON["N"] { print ENVIRON["L"]; next } { print }' "$file" >"$file.new-setup"
  else
    [[ -e $key ]] || : >"$key"
    { cat "$file"; [[ -z $(tail -c 1 "$file") ]] || echo; printf '%s\n' "$3"; } >"$file.new-setup"
  fi && cat "$file.new-setup" >"$file"; rm -f "$file.new-setup"
}
setting_undo() {
  local file=$HOME/$1 key; key=$state/lines/$1/$(sum <(printf '%s' "$2"))
  [[ -e $key ]] && setting_has "$@" || { note "changed since, or not from this setup: $(tilde "$file")"; return 0; }
  O=$(<"$key") L=$3 awk '$0 == ENVIRON["L"] && !done { done = 1; if (ENVIRON["O"] != "") print ENVIRON["O"]; next } { print }' "$file" >"$file.new-setup" &&
    cat "$file.new-setup" >"$file"; rm -f "$file.new-setup" "$key"
}

# Settings in a JSON file that is otherwise yours: ours are merged in, and undoing puts back the
# earlier value of each one that is still ours.
json_has() { [[ -f $HOME/$2 ]] && jq -e --slurpfile t "$(source_of "$1")" '(. * $t[0]) == .' "$HOME/$2" >/dev/null 2>&1; } # NAME DEST
json_there() { [[ -f $HOME/$2 ]]; }
json_do() {
  local dest=$HOME/$2 was=$state/json/$2/${1##*/} other
  mkdir -p "$(dirname "$dest")" "$(dirname "$was")" || return 1
  [[ -s $dest ]] || (umask 077; echo '{}' >"$dest")
  jq -e 'type == "object"' "$dest" >/dev/null 2>&1 || { note "$(tilde "$dest") is not plain JSON, left alone"; return 1; }
  for other in "$(dirname "$was")"/*.json "$dest"; do [[ ! -f $other ]] || break; done # as it was before any of ours
  [[ -e $was ]] || (umask 077; cat "$other" >"$was")
  (umask 077; jq --slurpfile t "$(source_of "$1")" '. * $t[0]' "$dest" >"$dest.new-setup") && cat "$dest.new-setup" >"$dest"; rm -f "$dest.new-setup"
}
json_undo() {
  local dest=$HOME/$2 was=$state/json/$2/${1##*/}
  [[ -f $was && -f $dest ]] || { note "not from this setup, left alone: $(tilde "$dest")"; return 0; }
  (umask 077; jq --slurpfile t "$(source_of "$1")" --slurpfile w "$was" '
    . as $now | reduce ($t[0] | paths(type != "object")) as $p (.;
      if ($now | getpath($p)) != ($t[0] | getpath($p)) then .
      elif ($w[0] | try getpath($p) catch null) != null then setpath($p; $w[0] | getpath($p))
      else delpaths([$p]) end)
    | reduce ([$t[0] | paths(type == "object")] | sort_by(-length))[] as $p (.;
      if getpath($p) == {} and ($w[0] | try getpath($p) catch null) == null then delpaths([$p]) else . end)' "$dest" >"$dest.new-setup") &&
    cat "$dest.new-setup" >"$dest" && rm -f "$was"; rm -f "$dest.new-setup"
}

# --- git repositories --------------------------------------------------------------

clone_has() { [[ $(git -C "$HOME/$2" config --get remote.origin.url 2>/dev/null) == "$1" ]]; } # URL DEST-IN-HOME
clone_do() { [[ ! -e $HOME/$2 ]] && GIT_TERMINAL_PROMPT=0 git clone -q --depth 1 -- "$1" "$HOME/$2"; }
clone_undo() {
  clone_has "$@" || return 0
  [[ -z $(git -C "$HOME/$2" status --porcelain) ]] || { note "you changed something in $2, left alone"; return 0; }
  rm -rf -- "${HOME:?}/$2"
}

# --- services ---------------------------------------------------------------------

service_has() { systemctl is-enabled -q "$1" 2>/dev/null && systemctl is-active -q "$1"; }
service_do() { root systemctl enable --now "$1"; }
service_undo() { ! systemctl is-enabled -q "$1" 2>/dev/null || root systemctl disable --now "$1"; }
