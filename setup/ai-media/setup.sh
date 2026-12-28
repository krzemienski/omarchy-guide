#!/bin/bash
# Local AI on this laptop: chat, images and video, remote control and a keep-awake button.
#   setup.sh PART...    set up these parts, in this order
#   setup.sh all        every part
# Parts: baseline ssh keep-awake ollama webui lmstudio image video sdwebui access
# Safe to run again: what is already right is left alone. It asks for your password when it needs it.
set -uo pipefail
source "$(dirname "$(readlink -f "$0")")/lib/common.sh"

((EUID != 0)) || die "run this as your normal user, not with sudo"
(($#)) || { usage "$0"; exit 2; }
if [[ $* == all ]]; then set -- "${all_parts[@]}"; fi
for part in "$@"; do [[ -f $KIT/parts/$part.sh ]] || die "unknown part: $part"; done

private_dirs
for part in "$@"; do
  say "== $part"
  source "$KIT/parts/$part.sh"
  "setup_${part//-/_}" || { fail "$part stopped before the end"; break; }
done
say
say "changes: $changes, failures: $failures"
((failures == 0))
