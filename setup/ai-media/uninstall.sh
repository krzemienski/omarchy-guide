#!/bin/bash
# Take parts out again, last one first. Models, chats and made files stay unless you type yes.
#   uninstall.sh PART...|all
set -uo pipefail
source "$(dirname "$(readlink -f "$0")")/lib/common.sh"
(($#)) || { usage "$0"; exit 2; }
if [[ $* == all ]]; then set -- access sdwebui video image lmstudio webui ollama keep-awake ssh; fi
for part in "$@"; do [[ -f $KIT/parts/$part.sh ]] || die "unknown part: $part"; done
for part in "$@"; do
  say "== $part"
  source "$KIT/parts/$part.sh"
  "remove_${part//-/_}"
done
say "changes: $changes, failures: $failures"
((failures == 0))
