# Shared by setup.sh and its parts. A part lists steps; `mode` decides what a step does:
# apply, check, dry (say only) or remove. So one line is the install, the check and the undo.
# shellcheck shell=bash disable=SC2154  # here, mode and yes come from setup.sh

# themes come after packages and agents: they are for the terminals, editors and agents that are there by then
all_parts=(packages tools shell hardware desktop bar monitor ai agents themes dictation apps remote library)
state=${XDG_STATE_HOME:-$HOME/.local/state}/omarchy-setup
private_conf=${XDG_CONFIG_HOME:-$HOME/.config}/omarchy-setup/private.conf
stamp=$(date +%Y%m%dT%H%M%S)
results=$(mktemp); trap 'rm -f "$results" "$results.src" "$results.added" "$results.behind" "$results.updated"' EXIT
case ${SETUP_OS:-$(uname -s)} in Darwin | mac) os=mac ;; *) os=linux ;; esac # SETUP_OS is for tests
export here state stamp results private_conf os

die() { echo "setup: $*" >&2; exit 2; }
have() { command -v "$1" >/dev/null 2>&1; }
tilde() { local short='~'; printf '%s' "${1/#"$HOME"/$short}"; } # the variable: bash 3.2 would print \~
note() { printf '    %s\n' "$*"; }
line() { # RESULT TEXT
  printf '  %-8s %s\n' "$1" "$2"
  printf '%s\t%s\t%s\n' "$part" "$1" "$2" >>"$results"
}
read_about() { # PART -> about, recommended
  about=$(sed -n 's/^about="\(.*\)"$/\1/p' "$parts_dir/$1.sh")
  recommended=$(sed -n 's/^recommended=//p' "$parts_dir/$1.sh")
}
was_applied() { grep -qx "$1" "$state/parts" 2>/dev/null; }

run_part() { # PART, in a shell of its own, so a mistake in one never stops the others
  part=$1
  printf '\n== %s\n' "$part"
  # Recorded first, so that a run that is cut short can still be removed.
  if [[ $mode == apply ]]; then mkdir -p "$state"; was_applied "$part" || echo "$part" >>"$state/parts"; fi
  (
    undo=(); source "$parts_dir/$part.sh"; steps
    for ((n = ${#undo[@]} - 1; n >= 0; n--)); do eval "undo_step ${undo[n]}"; done # what came last goes first
  )
  (($? != 130)) || { note "Stopped with Ctrl+C."; exit 130; } # also when a step put its own things back first
  if [[ $mode == remove && -f $state/parts ]] && ! P=$part awk -F'\t' '$1 == ENVIRON["P"] && $2 == "FAILED" { f = 1 } END { exit !f }' "$results"; then
    grep -vx "$part" "$state/parts" >"$state/parts.new"; mv "$state/parts.new" "$state/parts"
  fi
}

summary() {
  local bad waiting; bad=$(awk -F'\t' '$2 == "FAILED" || $2 == "missing" || $2 == "differs"' "$results")
  waiting=$(awk -F'\t' '$2 == "waiting" { printf "  %s: waiting  %s\n", $1, $3 }' "$results")
  printf '\n== Result\n'
  awk -F'\t' '{ n[$2]++ } END { for (r in n) printf "  %-8s %d\n", r, n[r] }' "$results" | sort
  [[ -z $waiting ]] || printf '\n%s\n' "$waiting"
  if [[ -n $bad ]]; then
    printf '\n'; awk -F'\t' '{ printf "  %s: %s  %s\n", $1, $2, $3 }' <<<"$bad"
    exit 1
  fi
  case $mode in
  check) [[ -z $waiting ]] || exit 1; echo "  This machine has everything these parts describe." ;;
  apply) echo "  Done${waiting:+, apart from what is waiting}. ./setup.sh --check compares the machine with the setup at any time." ;;
  esac
}

quoted() { # WORD...: for eval. bash 3.2 leaves a ~ in front as it is, and eval would make a path of it.
  local word q
  for word; do printf -v q %q "$word"; [[ $q != '~'* ]] || q="\\$q"; printf '%s ' "$q"; done
}
# step LABEL KIND [ARGS...]: KIND_has tests, KIND_do makes it so, KIND_undo takes it back. With
# KIND_there a check can tell an older or changed one ("differs") from one that is not there.
# A step counts as done only when its own test passes afterwards. A test that finds something of
# yours, which this setup leaves alone, passes too and sets `yours`. One that counts only after a
# logout or a dialog sets `waits` to what it waits for.
step() {
  local _label=$1 _kind=$2 yours="" waits=""; shift 2
  if [[ $mode == remove ]]; then undo+=("$(quoted "$_label" "$_kind" "$@")"); return; fi
  if "${_kind}_has" "$@"; then line "${yours:-ok}" "$_label"; return; fi
  case $mode in
  check)
    if [[ $waits ]]; then line waiting "$_label: $waits"
    elif declare -F "${_kind}_there" >/dev/null && "${_kind}_there" "$@"; then line differs "$_label"
    else line missing "$_label"; fi ;;
  dry) line would "$_label" ;;
  apply)
    if "${_kind}_do" "$@" && "${_kind}_has" "$@"; then line done "$_label"
    elif [[ $waits ]]; then line waiting "$_label: $waits"
    else line FAILED "$_label"; fi ;;
  esac
}
undo_step() { # LABEL KIND [ARGS...]. An undo that leaves something alone says why and sets `yours`.
  local _label=$1 _kind=$2 yours="" waits=""; shift 2
  if ! declare -F "${_kind}_undo" >/dev/null; then line stays "$_label"
  elif "${_kind}_undo" "$@"; then if [[ $yours ]]; then line stays "$_label"; else line removed "$_label"; fi
  else line FAILED "$_label"; fi
}
leave() { note "$*"; yours=yours; } # for an undo: it stays, and this is why
later() { # LABEL WHAT: this needs something that is not there yet
  case $mode in dry) line would "$1, once $2 is installed" ;; remove) ;; *) line missing "$1: needs $2 first" ;; esac
}
skip() { line skipped "$*"; }

# --- private values ---------------------------------------------------------------

private() { # NAME -> its value, empty when not set. The file is read as text, never run.
  if [[ $1 == OMNIROUTE_HOST ]]; then private OMNIROUTE_URL | sed -E 's#^https?://##; s#[:/].*##'; return; fi
  sed -n "s/^[[:space:]]*$1=//p" "$private_conf" 2>/dev/null | tail -n 1 | sed -e 's/^"\(.*\)"$/\1/' -e "s/^'\(.*\)'\$/\1/"
}
url_ok() { local re='^https?://[A-Za-z0-9.-]+(:[0-9]+)?(/[A-Za-z0-9._~%/-]*)?$'; [[ $1 =~ $re ]]; }
needs() { # LABEL NAME...: false, and says so, when a value is missing
  local label=$1 name missing=(); shift
  [[ $mode != remove ]] || return 0 # undoing goes by what was recorded, not by the values of today
  for name in "$@"; do
    [[ -n $(private "$name") ]] || { missing+=("$name"); continue; }
    # The address ends up inside commands that agents run, and in shell files.
    [[ $name != OMNIROUTE_URL ]] || url_ok "$(private "$name")" || { line FAILED "$label: OMNIROUTE_URL must be an address like https://router.example:8443/path; its host may only have letters, digits, dots and dashes"; return 1; }
  done
  ((${#missing[@]} == 0)) && return
  skip "$label: set ${missing[*]} in $(tilde "$private_conf")"
  return 1
}

# --- values -----------------------------------------------------------------------
# step LABEL value KEY WANT NAME [ARGS...]: NAME_get ARGS prints the value of today, NAME_set NEW ARGS
# changes it, and an empty NEW means none. A NAME_get that fails means "no answer", never "no value". What it was before and what this setup wrote are kept, so
# a value that you changed later stays yours, in an update and in an undo.
value_has() {
  local key=$1 want=$2 name=$3 now; shift 3
  now=$("${name}_get" "$@") || return 1
  if [[ $now == "$want" ]]; then
    [[ $mode != apply || ! -e $state/waiting/$key ]] || { mkdir -p "$state/ours"; printf '%s\n' "$want" >"$state/ours/$key"; rm -f "$state/waiting/$key"; }
    # an earlier run may have been cut short between setting it and noting that
    [[ $mode != apply || ! -e $state/was/$key || -e $state/ours/$key ]] || { mkdir -p "$state/ours"; printf '%s\n' "$want" >"$state/ours/$key"; }
    return 0
  fi
  if [[ -e $state/waiting/$key && $now != "$(cat "$state/was/$key" 2>/dev/null)" ]]; then yours=yours; return 0; fi # neither the earlier one nor ours
  if [[ -e $state/waiting/$key ]]; then waits=$(<"$state/waiting/$key"); return 1; fi # set, but not in force yet: not a choice of yours
  [[ -e $state/ours/$key && $now != "$(<"$state/ours/$key")" ]] && yours=yours
}
value_there() { local name=$3; shift 3; [[ -n $("${name}_get" "$@") ]]; }
value_do() {
  local key=$1 want=$2 name=$3 now; shift 3
  now=$("${name}_get" "$@") || { note "no answer about its value of today, so nothing was changed"; return 1; }
  mkdir -p "$state/was" "$state/ours"
  [[ -e $state/was/$key ]] || printf '%s\n' "$now" >"$state/was/$key"
  "${name}_set" "$want" "$@" || return 1
  if [[ $waits && $("${name}_get" "$@") != "$want" ]]; then mkdir -p "$state/waiting"; printf '%s\n' "$waits" >"$state/waiting/$key"; return 1; fi
  waits=""; rm -f "$state/waiting/$key"; printf '%s\n' "$want" >"$state/ours/$key"
}
value_undo() {
  local key=$1 want=$2 name=$3 now was; shift 3
  [[ -e $state/was/$key && (-e $state/ours/$key || -e $state/waiting/$key) ]] || { leave "it was like this before this setup"; return 0; }
  now=$("${name}_get" "$@") || { note "no answer about its value of today; try again later"; return 1; }
  was=$(<"$state/was/$key")
  if [[ -e $state/waiting/$key && $now != "$was" && $now != "$want" ]] || [[ ! -e $state/waiting/$key && $now != "$(<"$state/ours/$key")" ]]; then leave "you changed it since"
  else
    waits=""; "${name}_set" "$was" "$@" || return 1
    if [[ $("${name}_get" "$@") != "$was" ]]; then [[ $waits ]] || return 1; leave "$waits"; fi
  fi
  rm -f "$state/was/$key" "$state/ours/$key" "$state/waiting/$key"
}

# What this setup installed itself, so that removing never takes something you had before.
mark() { mkdir -p "$state"; grep -Fxqs -- "$1" "$state/made" || printf '%s\n' "$1" >>"$state/made"; }
made() { grep -Fxqs -- "$1" "$state/made"; }
marked() { made "$1" || { leave "was here before this setup: ${1#* }"; return 1; }; }
unmark() { K=$1 awk '$0 != ENVIRON["K"]' "$state/made" >"$state/made.new" && mv "$state/made.new" "$state/made"; }

# --- packages ---------------------------------------------------------------------

read_list() { sed -e 's/[[:space:]]*#.*//' -e '/^[[:space:]]*$/d' "$here/setup/lists/$1"; }
# --- files ------------------------------------------------------------------------
# A file of ours carries a checksum in the record. One that was there before is kept once in
# `before`, to be put back; one that you changed since is kept in `kept` before it is replaced.

record=$state/files
size() { wc -c <"$1" | tr -d ' '; }
recorded() { [[ -f $record ]] && P=$1 awk -F'\t' '$2 == ENVIRON["P"] { print $1; exit }' "$record"; }
forget() { [[ -f $record ]] || return 0; P=$1 awk -F'\t' '$2 != ENVIRON["P"]' "$record" >"$record.new" && mv "$record.new" "$record"; }
source_of() { # NAME: the file as it should be. @@NAME@@ is a private value; a line whose value is not set is left out.
  local text name value out=$results.src
  if ! grep -qE "@@[A-Z_]*@@" "$here/setup/files/$1" 2>/dev/null && ! differs_here "$1"; then echo "$here/setup/files/$1"; return; fi
  text=$(for_here "$1")
  while [[ $text =~ @@([A-Z_]+)@@ ]]; do
    name=${BASH_REMATCH[1]} value=$(private "${BASH_REMATCH[1]}")
    # This one ends up in shell files, where $(...) in it would run.
    if [[ $name == OMNIROUTE_URL && -n $value ]] && ! url_ok "$value"; then value=""; note "OMNIROUTE_URL has characters that no address needs, so it is left out" >&2; fi
    if [[ -n $value ]]; then text=${text//"@@$name@@"/"$value"}; else text=$(grep -vF "@@$name@@" <<<"$text"); fi
  done
  (umask 077; printf '%s\n' "$text" >"$out"); echo "$out"
}
begins() { [[ -f $1 && -f $2 ]] && { [[ ! -s $1 ]] || head -c "$(size "$1")" -- "$2" | cmp -s -- "$1" -; }; } # does file 2 begin with all of file 1?
file_has() { # lines added at the end are fine: many installers put theirs into .zshrc
  local src; src=$(source_of "$1"); begins "$src" "$HOME/$2" || return 1
  cmp -s "$src" "$HOME/$2" || yours=yours
}
file_there() { [[ -e $HOME/$2 ]]; }
file_do() { file_from "$(source_of "$1")" "$2" "${3:-644}"; } # NAME DEST-IN-HOME [MODE]
file_from() { # FILE DEST-IN-HOME MODE
  local dest=$HOME/$2 src=$1 wrote=$state/wrote/$2 added=""
  mkdir -p "$(dirname "$dest")" "$state" || return 1
  if [[ -e $dest || -L $dest ]]; then
    local known; known=$(recorded "$dest")
    if [[ -z $known && ! -e $state/before/$2 && ! -L $state/before/$2 ]]; then
      mkdir -p "$(dirname "$state/before/$2")" && cp -P -- "$dest" "$state/before/$2" || return 1
      note "your $(tilde "$dest") is kept in $(tilde "$state/before/$2")"
    elif [[ $known != "$(sum "$dest")" ]]; then
      if begins "$wrote" "$dest"; then added=$results.added; (umask 077; tail -c "+$(($(size "$wrote") + 1))" "$dest" >"$added"); fi
      mkdir -p "$(dirname "$state/kept/$stamp/$2")" && cp -P -- "$dest" "$state/kept/$stamp/$2" || return 1
      note "you had changed $(tilde "$dest"); your version is in $(tilde "$state/kept/$stamp/$2")${added:+, and what was added at the end stays}"
    fi
  fi
  install -m "$3" -- "$src" "$dest.new-setup" && mv -f -- "$dest.new-setup" "$dest" || return 1
  forget "$dest"; printf '%s\t%s\n' "$(sum "$dest")" "$dest" >>"$record"
  mkdir -p "$(dirname "$wrote")" && (umask 077; cat "$dest" >"$wrote")
  [[ -z $added ]] || { cat "$added" >>"$dest"; rm -f "$added"; }
}
file_undo() {
  local dest=$HOME/$2 known; known=$(recorded "$dest")
  [[ -n $known ]] || { leave "not from this setup: $(tilde "$dest")"; return 0; }
  if [[ -f $dest && $known != "$(sum "$dest")" ]]; then leave "you changed it since: $(tilde "$dest")"; return 0; fi
  if [[ -e $state/before/$2 || -L $state/before/$2 ]]; then mv -f -- "$state/before/$2" "$dest" || return 1; else rm -f -- "$dest"; fi
  forget "$dest"
}
# One setting on a line of its own, in a file that is otherwise yours: FILE PATTERN LINE.
# Where a line stands more than once the last one counts, except with WHICH = first: Ghostty's first font is the main one.
line_get() { [[ ! -e $HOME/$1 ]] || awk 1 "$HOME/$1" | { grep -E -- "$2" || true; } | if [[ ${3:-} == first ]]; then sed -n 1p; else tail -n 1; fi; }
line_set() { # NEW FILE PATTERN [WHICH]
  local file=$HOME/$2 at; mkdir -p "$(dirname "$file")"; [[ -e $file ]] || : >"$file"
  at=$(grep -nE -- "$3" "$file" | if [[ ${4:-} == first ]]; then sed -n 1p; else tail -n 1; fi | cut -d: -f1)
  if [[ -n $at ]]; then N=$at L=$1 awk 'NR == ENVIRON["N"] { if (ENVIRON["L"] != "") print ENVIRON["L"]; next } { print }' "$file"
  else cat "$file"; [[ -z $(tail -c 1 "$file") ]] || echo; [[ -z $1 ]] || printf '%s\n' "$1"; fi >"$file.new-setup" && cat "$file.new-setup" >"$file" || return 1
  rm -f "$file.new-setup"
}
setting_key() { printf 'line-%s' "$(printf '%s %s' "$1" "$2" | tr -c 'A-Za-z0-9\n' _)"; }
setting_has() { value_has "$(setting_key "$1" "$2")" "$3" line "$1" "$2" "${4:-}"; }
setting_there() { value_there - - line "$1" "$2" "${4:-}"; }
setting_do() { value_do "$(setting_key "$1" "$2")" "$3" line "$1" "$2" "${4:-}"; }
setting_undo() { value_undo "$(setting_key "$1" "$2")" "$3" line "$1" "$2" "${4:-}"; }

# Settings in a JSON object that is otherwise yours; setup/merge.jq has the rules. The object of today
# comes in, KEY names our record of it, and DEEP is true when settings sit inside objects.
merge() { # EXPRESSION KEY DEEP [WANT]
  local ours=$state/json/$2.ours was=$state/json/$2.was
  [[ -s $ours ]] || ours=/dev/null; [[ -s $was ]] || was=/dev/null
  jq -L "$here/setup" --slurpfile o "$ours" --slurpfile w "$was" --slurpfile t "${4:-$ours}" --argjson deep "$3" \
    "include \"merge\"; if type != \"object\" then error(\"not an object\") else $1 end"
}
json_has() { [[ -f $HOME/$2 ]] && merge 'if apply($t[0]; $o[0]; $deep) == . then empty else error("differs") end' "$2/${1##*/}" true "$(source_of "$1")" <"$HOME/$2" >/dev/null 2>&1; } # NAME DEST
json_there() { [[ -f $HOME/$2 ]]; }
json_do() {
  local dest=$HOME/$2 key=$2/${1##*/} want; want=$(source_of "$1")
  mkdir -p "$(dirname "$dest")" "$(dirname "$state/json/$key")" || return 1
  [[ -s $dest ]] || (umask 077; echo '{}' >"$dest")
  jq -e 'type == "object"' "$dest" >/dev/null 2>&1 || { note "$(tilde "$dest") is not plain JSON, left alone"; return 1; }
  (
    umask 077
    merge 'remember($t[0]; $o[0]; $w[0]; $deep)' "$key" true "$want" <"$dest" >"$state/json/$key.was.new" &&
      merge 'apply($t[0]; $o[0]; $deep)' "$key" true "$want" <"$dest" >"$dest.new-setup" &&
      mv "$state/json/$key.was.new" "$state/json/$key.was" && json_record "$key" "$want" true
  ) && cat "$dest.new-setup" >"$dest"; local result=$?; rm -f "$dest.new-setup"; return $result
}
json_record() { # KEY WANT DEEP: what we wrote, with what an earlier version of ours wrote and this one does not
  local ours=$state/json/$1.ours old=/dev/null; [[ ! -s $ours ]] || old=$ours
  jq -n --slurpfile o "$old" --slurpfile t "$2" --argjson deep "$3" '($o[0] // {}) | if $deep then . * $t[0] else . + $t[0] end' >"$ours.new" && mv "$ours.new" "$ours"
}
json_undo() {
  local dest=$HOME/$2 key=$2/${1##*/}
  [[ -s $state/json/$key.ours && -f $dest ]] || { leave "not from this setup: $(tilde "$dest")"; return 0; }
  (umask 077; merge 'undo($o[0]; $w[0]; $deep)' "$key" true <"$dest" >"$dest.new-setup") && cat "$dest.new-setup" >"$dest" &&
    rm -f "$state/json/$key.ours" "$state/json/$key.was"; local result=$?; rm -f "$dest.new-setup"; return $result
}

# --- git repositories --------------------------------------------------------------

clone_has() { [[ $(git -C "$HOME/$2" config --get remote.origin.url 2>/dev/null) == "$1" ]] && git -C "$HOME/$2" rev-parse -q --verify HEAD >/dev/null; } # URL DEST-IN-HOME
clone_there() { [[ -e $HOME/$2 ]]; }
clone_do() {
  [[ ! -e $HOME/$2 ]] || { note "there is another $(tilde "$HOME/$2") already"; return 1; }
  local part=$state/clone.part # moved into place only when it is whole
  mkdir -p "$state" "$(dirname "$HOME/$2")" && rm -rf -- "${state:?}/clone.part"
  if ! fetch clone -q --depth 1 -- "$1" "$part"; then # a connection that dropped gets a second try
    rm -rf -- "${state:?}/clone.part"; sleep 3; fetch clone -q --depth 1 -- "$1" "$part" || return 1
  fi
  mv -- "$part" "$HOME/$2" && mark "clone $2"
}
clone_undo() { # only a clone of ours without anything of yours in it, also not in what git ignores
  clone_there "$@" || return 0
  marked "clone $2" || return 0
  local extra; extra=$(git -C "$HOME/$2" status --porcelain --ignored --untracked-files=all) || return 1
  extra=$(grep -vE '^!! ((cache|log)/|.*\.zwc$)' <<<"$extra"; # zsh compiles what it loads into .zwc files beside it
    git -C "$HOME/$2" log HEAD --branches --tags --not --remotes --oneline; git -C "$HOME/$2" stash list)
  [[ -z $extra ]] || { leave "you have files or commits of your own in $(tilde "$HOME/$2")"; return 0; }
  rm -rf -- "${HOME:?}/${2:?}" && unmark "clone $2"
}

# shellcheck disable=SC1090
source "$here/setup/os/$os.sh"
