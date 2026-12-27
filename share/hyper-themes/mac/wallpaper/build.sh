#!/bin/bash
# Build the Hyper desktop-video player: ./build.sh OUTDIR  ->  OUTDIR/hyper-wallpaper
#
# NOT RUN on a Mac. Written on Linux and checked there with `bash -n` only (bash 3.2
# syntax, as macOS ships); the Swift file has never been compiled. See README.md.
#
# Needs the Xcode command line tools (swiftc). If they are missing the script says so
# and stops; it never installs anything.
set -eu

usage() { echo "usage: $0 OUTDIR" >&2; exit 2; }
[ $# -eq 1 ] || usage
out=$1
here=$(cd "$(dirname "$0")" && pwd)
src="$here/HyperWallpaper.swift"

if [ "$(uname -s)" != "Darwin" ]; then
  echo "build.sh: this builds a macOS program and only runs on a Mac (this is $(uname -s))." >&2
  exit 1
fi
if ! xcode-select -p >/dev/null 2>&1 || ! xcrun --find swiftc >/dev/null 2>&1; then
  cat >&2 <<'MSG'
build.sh: swiftc was not found. The Xcode command line tools are not installed.
  Install them with:   xcode-select --install
  (a dialog opens; wait for it to finish), then run this script again.
  If Xcode is installed but not selected:   sudo xcode-select -s /Applications/Xcode.app
MSG
  exit 1
fi
[ -f "$src" ] || { echo "build.sh: $src is missing" >&2; exit 1; }

mkdir -p "$out"
arch=$(uname -m)                      # arm64 or x86_64
target="$arch-apple-macos12.0"        # the newest API used is macOS 12 (isLowPowerModeEnabled)
echo "swiftc -O -target $target -> $out/hyper-wallpaper"
xcrun swiftc -O -target "$target" -o "$out/hyper-wallpaper" "$src"
# swiftc signs arm64 output ad hoc already; make sure the file is signed either way
codesign --force --sign - "$out/hyper-wallpaper" >/dev/null 2>&1 || true
echo "built: $out/hyper-wallpaper"
echo "try it:  $out/hyper-wallpaper /path/to/loop.mp4      (Ctrl-C quits)"
