#!/bin/bash
# Turn a fresh Omarchy 4 into this setup, or compare, update or undo it.
#
#   ./setup.sh                      the recommended parts; shows them and asks once
#   ./setup.sh all                  every part, also the large ones
#   ./setup.sh PART...              only these parts, for example: ./setup.sh shell themes
#   ./setup.sh --list               every part, what it does, and which are recommended
#   ./setup.sh --check [PART...]    compare this machine with the setup; changes nothing
#   ./setup.sh --dry-run [PART...]  say what would be done; changes nothing
#   ./setup.sh --remove PART...     take parts out again and put your earlier files back
#
#   --yes            do not ask
#   --theme NAME     the theme to switch to (default: hyper-black); --keep-theme stays with yours
#   --plain          themes without moving backgrounds; --animated goes back to them
#
# In the result, "yours" means: something of yours is there, or you changed it since. It stays.
# Safe to run again: what is already right is left alone. Files of yours that change are kept in
# ~/.local/state/omarchy-setup. Personal values go in ~/.config/omarchy-setup/private.conf.
set -uo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# A login over SSH or a text console may lack these, and Omarchy's commands need them.
export OMARCHY_PATH=${OMARCHY_PATH:-/usr/share/omarchy} PATH=$HOME/.local/bin:$PATH
[[ :$PATH: == *":$OMARCHY_PATH/bin:"* ]] || PATH=$PATH:$OMARCHY_PATH/bin
source "$here/setup/lib.sh"

usage() { sed -n '2,/^set /p' "$0" | sed -e '/^set /d' -e 's/^# \{0,1\}//'; }
mode=apply yes=false list=false everything=false chosen=()
while (($#)); do
  case $1 in
  --list) list=true ;;
  --check) mode=check ;;
  --dry-run) mode=dry ;;
  --remove) mode=remove ;;
  -y | --yes) yes=true ;;
  --theme) [[ -n ${2:-} ]] || die "--theme needs a name"; export SETUP_THEME=$2; shift ;;
  --keep-theme) export SETUP_KEEP_THEME=1 ;;
  --plain) export SETUP_MOVING=no ;;
  --animated) export SETUP_MOVING=yes ;;
  -h | --help) usage; exit ;;
  -*) die "unknown option: $1 (try --help)" ;;
  all) everything=true ;;
  *) [[ -f $here/setup/parts/$1.sh ]] || die "unknown part: $1 (try --list)"; chosen+=("$1") ;;
  esac
  shift
done
export mode yes

if $list; then
  for part in "${all_parts[@]}"; do
    read_about "$part"
    printf '  %-10s %-12s %s\n' "$part" "$([[ $recommended == yes ]] && echo recommended)" "$about"
  done
  exit
fi

((EUID != 0)) || die "run this as your normal user, not with sudo; it asks for your password when it needs it"
[[ -d /usr/share/omarchy && -d $HOME/.config/hypr ]] || die "this needs Omarchy 4, and one login to its desktop"

if $everything; then
  chosen=()
  for part in "${all_parts[@]}"; do [[ $mode == remove ]] && ! was_applied "$part" || chosen+=("$part"); done
  ((${#chosen[@]})) || { echo "Nothing from this setup is on this machine."; exit; }
elif ((${#chosen[@]} == 0)); then
  [[ $mode != remove ]] || die "name the parts to remove, for example: ./setup.sh --remove shell (or: --remove all)"
  for part in "${all_parts[@]}"; do
    read_about "$part"
    if [[ $recommended == yes ]] || { [[ $mode == check ]] && was_applied "$part"; }; then chosen+=("$part"); fi
  done
fi
if [[ $mode == remove ]]; then # what came last goes first
  reversed=(); for part in "${chosen[@]}"; do reversed=("$part" "${reversed[@]}"); done; chosen=("${reversed[@]}")
fi

if [[ $mode == apply || $mode == remove ]] && ! $yes; then
  echo "This will ${mode/apply/set up}:"
  for part in "${chosen[@]}"; do read_about "$part"; printf '  %-10s %s\n' "$part" "$about"; done
  [[ -t 0 ]] || die "there is no terminal to ask in; add --yes, or look first with --dry-run"
  read -r -p "Go on? [y/N] " answer
  [[ $answer == [yY]* ]] || { echo "Nothing changed."; exit 1; }
fi

: >"$results"
for part in "${chosen[@]}"; do run_part "$part"; done
summary
