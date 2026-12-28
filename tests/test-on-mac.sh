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

# Apply, check, remove, and everything is as it was. What macOS writes by itself meanwhile is left out of the comparison.
prefs() { # the settings that the parts change, as JSON
  local d k
  for d in com.apple.dock:mru-spaces NSGlobalDomain:com.apple.swipescrolldirection \
    com.apple.AppleMultitouchTrackpad:TrackpadThreeFinger{Horiz,Vert}SwipeGesture com.apple.driver.AppleBluetoothMultitouch.trackpad:TrackpadThreeFinger{Horiz,Vert}SwipeGesture; do
    k=${d#*:}; printf '%s %s %s\n' "$d" "$(defaults read-type "${d%%:*}" "$k" 2>/dev/null)" "$(defaults read "${d%%:*}" "$k" 2>/dev/null)"
  done
  defaults export com.apple.symbolichotkeys - | plutil -extract AppleSymbolicHotKeys json -o - - 2>/dev/null | jq -S 'with_entries(select(.key | tonumber | (. >= 118 and . <= 126) or (. >= 244 and . <= 247)))'
}
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1

touch ~/.zshrc; cp ~/.zshrc "$T/zshrc"
setup --yes shell; is "shell: set up" "$code" 0
setup --check shell; is "shell: a check is content" "$code" 0
is "shell: zsh starts, Node has a number, python and pip run" "$(TERM=dumb zsh -i -c '[[ $NODE_OPTIONS == *=<1-> ]] && python3 --version >/dev/null && pip3 --version >/dev/null && echo fine' 2>&1 | tail -n 1)" fine
setup --yes --remove shell; is "shell: removed, ~/.zshrc is the same" "$code $(cmp ~/.zshrc "$T/zshrc" && echo same)" "0 same"

prefs >"$T/prefs"
setup --yes desktop; is "desktop: nothing failed" "$code $(results FAILED)" "0 "
is "desktop: the shortcuts are whole numbers" "$(defaults export com.apple.symbolichotkeys - | plutil -extract AppleSymbolicHotKeys.247.value.parameters xml1 -o - - | grep -c '<integer>')" 3
is "desktop: macOS gives our own values back" "$(/bin/bash ./setup.sh --check desktop </dev/null | grep -E '^  (missing|differs|FAILED) ' | grep -vc 'keys, with Cmd')" 0
is "desktop: Karabiner accepts the rules" "$(/Applications/Karabiner-Elements.app/Contents/Helpers/karabiner_cli --lint-complex-modifications setup/files/mac/karabiner-rules.json >/dev/null 2>&1; echo $?)" 0
setup --yes --remove desktop; prefs >"$T/prefs2"; is "desktop: every setting is back" "$code $(diff "$T/prefs" "$T/prefs2")" "0 "

look() { # everything that the menu bar parts and the colours of a theme change
  local k
  for k in ShowAMPM ShowDayOfWeek Show24Hour; do echo "$k $(defaults read com.apple.menuextra.clock $k 2>/dev/null)"; done
  echo "battery $(defaults -currentHost read com.apple.controlcenter BatteryShowPercentage 2>/dev/null)"
  for k in SLSMenuBarUseBlurredAppearance AppleInterfaceStyle AppleAccentColor AppleAquaColorVariant AppleHighlightColor AppleIconAppearanceTintColor AppleIconAppearanceCustomTintColor AppleIconAppearanceTheme; do
    echo "$k $(defaults read-type NSGlobalDomain $k 2>/dev/null) $(defaults read NSGlobalDomain $k 2>/dev/null)"
  done
  for k in Clock_state Clock_list CPU_mini_color Sensors_state; do echo "$k $(defaults read eu.exelban.Stats $k 2>/dev/null)"; done
}
defaults write NSGlobalDomain AppleAccentColor -int 5
look >"$T/look"
setup --yes bar monitor; is "menu bar: nothing failed" "$code $(results FAILED)" "0 "
setup --check bar monitor; is "menu bar: a check is content" "$code" 0
is "menu bar: Stats kept the clocks while it ran" "$(sleep 5; pgrep -x Stats >/dev/null && defaults export eu.exelban.Stats - | plutil -extract Clock_list raw -o - - | base64 -d | jq length)" 5
/bin/bash share/hyper-themes/install-mac.sh --theme hyper-ember --only system --activate; is "macOS in the colours of a theme" "$? $(defaults read NSGlobalDomain AppleAccentColor) $(defaults read NSGlobalDomain AppleInterfaceStyle)" "0 1 Dark"
/bin/bash share/hyper-themes/install-mac.sh --uninstall --only system; is "and back" "$? $(defaults read NSGlobalDomain AppleAccentColor)" "0 5"
setup --yes --remove bar monitor; look >"$T/look2"; is "menu bar and colours: everything is back" "$code $(diff "$T/look" "$T/look2")" "0 "

echo "passed: $passed, failed: $failed"; ((failed == 0))
