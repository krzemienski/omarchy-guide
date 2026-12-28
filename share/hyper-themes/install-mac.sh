#!/bin/bash
# Install the Hyper themes on a Mac: its terminals, the coding agents, VS Code, the desktop picture and macOS's colours.
# Same options as install.sh; run with --help. Works with the bash 3.2 that macOS ships.
HERE=$(cd "$(dirname "$0")" && pwd)
HYPER_PLATFORM=mac exec "${BASH:-/bin/bash}" "$HERE/install.sh" "$@"
