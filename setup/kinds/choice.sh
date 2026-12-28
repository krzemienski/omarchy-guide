# What you chose with an option is remembered for the next update: NAME VALUE-OF-NOW.
# shellcheck shell=bash disable=SC2154
choice() { if [[ -n $2 ]]; then [[ $mode != apply ]] || { mkdir -p "$state/choice"; echo "$2" >"$state/choice/$1"; }; echo "$2"; else cat "$state/choice/$1" 2>/dev/null; fi; }
