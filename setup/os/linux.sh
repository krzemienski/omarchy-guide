# What only Linux with Omarchy has: its paths, pacman, root's files, systemd. setup/lib.sh loads this.
# shellcheck shell=bash disable=SC2154  # here, state, record and the rest come from setup/lib.sh

# A login over SSH or a text console may lack these, and Omarchy's commands need them.
export OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy}
[[ :$PATH: == *":$OMARCHY_PATH/bin:"* ]] || PATH=$PATH:$OMARCHY_PATH/bin
parts_dir=$here/setup/parts

gate() { [[ -d /usr/share/omarchy && -d $HOME/.config/hypr ]] || die "this needs Omarchy 4, and one login to its desktop"; }
prepare() { :; }
not_here() { :; } # every part is for Omarchy
for_here() { cat "$here/setup/files/$1"; } # the files are written for this system
differs_here() { false; }
sum() { sha256sum <"$1" | cut -c1-64; }
fetch() { GIT_TERMINAL_PROMPT=0 timeout 600 git "$@"; } # git, but a connection that hangs ends

root() { # a command as root; asks for the password at most once in a while
  can_root && sudo "$@"
}
can_root() { sudo -n true 2>/dev/null || [[ -t 0 ]] || { note "needs your password: run this in a terminal"; return 1; }; }

# --- packages ---------------------------------------------------------------------

packages_list() { want=(); local p; while IFS= read -r p; do want+=("$p"); done < <(read_list "$1"); }
packages_has() { local want; packages_list "$1"; pacman -Qq "${want[@]}" >/dev/null 2>&1; }
packages_do() { local want; packages_list "$1"; can_root && up_to_date && omarchy pkg add "${want[@]}"; }

# A new machine still has the package list of its installer, and `omarchy pkg add` installs from that. Then a program
# comes months old, or does not fit the others. So Omarchy is updated first, at most once in a run.
behind() { # how many packages; nothing when there is no answer
  [[ -e $results.behind ]] || { have checkupdates && checkupdates 2>/dev/null | grep -c . >"$results.behind"; }
  local n; n=$(cat "$results.behind" 2>/dev/null); ((${n:-0})) && echo "$n"
}
up_to_date() {
  local n; n=$(behind) || return 0
  if [[ ! -e $results.updated ]]; then
    note "Omarchy has $n newer packages. It is updated first, so that everything fits together."
    note "It has a terminal of its own, so your password is asked for twice, and then not again for a while."
    sudo true || return 1
    (while sleep 50 && kill -0 $$ 2>/dev/null; do sudo -n true 2>/dev/null || exit; done) & local awake=$!
    omarchy update -y; echo $? >"$results.updated"
    kill $awake 2>/dev/null; wait $awake 2>/dev/null
  fi
  [[ $(cat "$results.updated") == 0 ]] || { note "Omarchy's own update did not end well: run \`omarchy update\`, then this again"; return 1; }
}
announce() { local n; ! n=$(behind) || echo "Omarchy has $n newer packages; it is updated before the first package is installed."; }

# --- a file outside the home folder --------------------------------------------------

rootfile_has() { [[ -f $2 ]] && root_cmp "$(source_of "$1")" "$2"; }
rootfile_there() { [[ -e $2 ]]; }
root_cmp() { if [[ -r $2 ]]; then cmp -s "$1" "$2"; else sudo -n cmp -s "$1" "$2" 2>/dev/null; fi; }
root_sum() { if [[ -r $1 ]]; then sum "$1"; else root cat "$1" | sha256sum | cut -c1-64; fi; }
rootfile_do() { # NAME DEST [MODE]
  local known keep=""; known=$(recorded "$2")
  if [[ -e $2 && -z $known && ! -e $state/before$2 ]]; then keep=$state/before$2
  elif [[ -e $2 && -n $known && $known != "$(root_sum "$2")" ]]; then keep=$state/kept/$stamp$2; fi
  if [[ -n $keep ]]; then # whole or not at all
    mkdir -p "$(dirname "$keep")" && (umask 077; root cat "$2" >"$keep.part") && mv -- "$keep.part" "$keep" || { rm -f -- "$keep.part"; return 1; }
    note "the earlier $2 is kept in $(tilde "$keep")"
  fi
  root install -D -m "${3:-644}" -- "$(source_of "$1")" "$2" || return 1
  mkdir -p "$state"; forget "$2"; printf '%s\t%s\n' "$(sum "$(source_of "$1")")" "$2" >>"$record"
}
rootfile_undo() {
  local known; known=$(recorded "$2")
  [[ -n $known ]] || { leave "not from this setup: $2"; return 0; }
  if [[ -e $2 && $known != "$(root_sum "$2")" ]]; then leave "you changed it since: $2"; return 0; fi
  if [[ -e $state/before$2 ]]; then root install -m "${3:-644}" -- "$state/before$2" "$2" && rm -f -- "$state/before$2"; else root rm -f -- "$2"; fi && forget "$2"
}

# --- services ---------------------------------------------------------------------

service_has() { systemctl is-enabled -q "$1" 2>/dev/null && systemctl is-active -q "$1"; }
service_do() {
  local had=""; ! systemctl is-enabled -q "$1" 2>/dev/null || had=1
  root systemctl enable --now "$1" && { [[ $had ]] || mark "service $1"; }
}
service_undo() { ! systemctl is-enabled -q "$1" 2>/dev/null || { marked "service $1" || return 0; root systemctl disable --now "$1" && unmark "service $1"; }; }
