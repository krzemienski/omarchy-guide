#!/bin/bash
# Check the parts and change nothing. Leaves with an error when something is missing or wrong.
#   verify.sh PART...|all [--generate]
# --generate also makes a chat reply, images and clips, which takes minutes and uses the GPU.
set -uo pipefail
source "$(dirname "$(readlink -f "$0")")/lib/common.sh"
generate=false chosen=()
for arg in "$@"; do
  case $arg in --generate) generate=true ;; all) chosen=("${all_parts[@]}") ;; *) chosen+=("$arg") ;; esac
done
export generate
((${#chosen[@]})) || { usage "$0"; exit 2; }
for part in "${chosen[@]}"; do [[ -f $KIT/parts/$part.sh ]] || die "unknown part: $part"; done

run() {
  for part in "${chosen[@]}"; do
    say "== $part"
    source "$KIT/parts/$part.sh"
    "verify_${part//-/_}"
  done
  say
  say "failures: $failures"
  ((failures == 0))
}
mkdir -p "$STATE_DIR/reports"
report=$STATE_DIR/reports/$(date +%Y%m%dT%H%M%S).txt
run | tee "$report"
rc=${PIPESTATUS[0]}
say "report: $report"
exit "$rc"
