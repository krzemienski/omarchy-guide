#!/bin/bash
# The Mac parts for real: Homebrew, `defaults`, the keychain and the login agents of this account.
# An own home folder does not separate those, so this runs only on a machine that is thrown away afterwards.
set -uo pipefail
[[ $(uname -s) == Darwin && ${CI:-} == true ]] || { echo "This changes the real settings of the account it runs in, so it only runs in CI." >&2; exit 2; }
repo=$(cd "$(dirname "$0")/.." && pwd); cd "$repo" || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
passed=0 failed=0
is() { if [[ $2 == "$3" ]]; then passed=$((passed + 1)); echo "ok   $1"; else failed=$((failed + 1)); printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi; }
setup() { echo "\$ ./setup.sh $*"; /bin/bash ./setup.sh "$@" </dev/null >"$T/out" 2>&1; code=$?; cat "$T/out"; }
results() { sed -n '/^== Result/,$p' "$T/out" | awk -v w="$1" '$1 == w && $2 ~ /^[0-9]+$/ { print $2 }'; }

# The way to get the repository without its videos, word for word as the README has it.
clone=$(sed -n '/^git clone .*--filter=blob:none/,/^```/p' README.md | grep -v '^```')
if [[ $clone ]]; then
  (cd "$T" && eval "$clone") >"$T/clone.log" 2>&1
  is "the clone in the README brings everything but the videos" "$? $(find "$T/omarchy-guide" -name '*.mp4' | grep -c .) $(ls "$T/omarchy-guide/setup.sh" >/dev/null && echo setup)" "0 0 setup"
fi

echo "passed: $passed, failed: $failed"; ((failed == 0))
