#!/bin/bash
# Install only hyper-black, with the installer of the whole family in ../hyper-themes.
#
#   ./install.sh            copy the theme into ~/.config/omarchy/themes/hyper-black
#   ./install.sh --apply    copy it, then switch to it
#   ./install.sh --agents   also install the theme files for other coding agents
#   ./install.sh --force    replace a hyper-black folder made by hand; your own files in it are kept
set -euo pipefail

here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
agents=false args=()
for arg in "$@"; do
  case $arg in
  --apply) args+=(--activate) ;;
  --force) args+=(--force) ;;
  --agents) agents=true ;;
  -h | --help) sed -n '2,7s/^# \{0,1\}//p' "$0"; exit ;;
  *) echo "Unknown option: $arg" >&2; exit 1 ;;
  esac
done
bash "$here/../hyper-themes/install.sh" --theme hyper-black --only omarchy "${args[@]}"
if $agents; then "$here/agents/install.sh"; fi
