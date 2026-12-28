#!/bin/bash
# Build the Hyper desktop-video player: ./build.sh OUTDIR  ->  OUTDIR/hyper-wallpaper
#
# Needs Apple's Command Line Tools (swiftc), which Homebrew needs too. If they are missing the script says so
# and stops; it never installs anything. What is built here never left this Mac, so macOS does not hold it back.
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
build.sh: swiftc was not found. Apple's Command Line Tools are not installed.
  Install them with:   xcode-select --install
  (a dialog opens; wait for it to finish), then run this script again.
  If Xcode is installed but not selected:   sudo xcode-select -s /Applications/Xcode.app
MSG
  exit 1
fi
[ -f "$src" ] || { echo "build.sh: $src is missing" >&2; exit 1; }

mkdir -p "$out"
target="$(uname -m)-apple-macos13.0"
echo "swiftc -O -swift-version 5 -target $target -> $out/hyper-wallpaper"
xcrun swiftc -O -swift-version 5 -target "$target" -o "$out/hyper-wallpaper" "$src"
# Signed for this Mac only. Without a signature an Apple chip does not start it, so a failure counts.
codesign --force --sign - "$out/hyper-wallpaper"
echo "built: $out/hyper-wallpaper"
echo "try it:  $out/hyper-wallpaper /path/to/loop.mp4      (Ctrl-C quits)"
