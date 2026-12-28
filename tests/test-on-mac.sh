#!/bin/bash
# The Mac parts for real: Homebrew, `defaults`, the keychain and the login agents of this account.
# An own home folder does not separate those, so this runs only on a machine that is thrown away afterwards.
set -uo pipefail
[[ $(uname -s) == Darwin && ${CI:-} == true ]] || { echo "This changes the real settings of the account it runs in, so it only runs in CI." >&2; exit 2; }
repo=$(cd "$(dirname "$0")/.." && pwd); cd "$repo" || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
passed=0 failed=0
is() { if [[ $2 == "$3" ]]; then passed=$((passed + 1)); echo "ok   $1"; else failed=$((failed + 1)); printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi; }
# What it says is shown at once, and after ten minutes it is ended with all that it started: then the log says where it hung.
limited() { perl -e '$t = shift; $p = fork; if (!$p) { setpgrp; exec @ARGV or exit 127 } $SIG{ALRM} = sub { print "ENDED: it took more than $t seconds\n"; kill "TERM", -$p; sleep 3; kill "KILL", -$p; exit 124 }; alarm $t; waitpid $p, 0; exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$@"; }
setup() {
  local shown
  echo "\$ ./setup.sh $*"; : >"$T/out"; tail -n +1 -f "$T/out" & shown=$!
  limited 600 /bin/bash ./setup.sh "$@" </dev/null >>"$T/out" 2>&1; code=$?
  sleep 1; { kill $shown; wait $shown; } 2>/dev/null
}
results() { sed -n '/^== Result/,$p' "$T/out" | awk -v w="$1" '$1 == w && $2 ~ /^[0-9]+$/ { print $2 }'; }

# The way to get the repository without its videos, word for word as the README has it.
clone=$(sed -n '/^git clone .*--filter=blob:none/,/^```/p' README.md | grep -v '^```')
is "the README has the clone without videos" "$(grep -c . <<<"$clone")" 4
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
  defaults export com.apple.symbolichotkeys - | plutil -extract AppleSymbolicHotKeys json -o - - 2>/dev/null | jq -S . | grep -vx '{}' # all of them: ours must not cost you the others
}
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1

touch ~/.zshrc; cp ~/.zshrc "$T/zshrc"
setup --yes shell; is "shell: set up" "$code" 0
setup --check shell; is "shell: a check is content" "$code" 0
is "shell: zsh starts, Node has a number, python and pip run" "$(TERM=dumb zsh -i -c '[[ $NODE_OPTIONS == *=<1-> ]] && python3 --version >/dev/null && pip3 --version >/dev/null && echo fine' 2>&1 | tail -n 1)" fine
setup --yes --remove shell; is "shell: removed, ~/.zshrc is the same" "$code $(cmp ~/.zshrc "$T/zshrc" && echo same)" "0 same"

defaults write com.apple.symbolichotkeys AppleSymbolicHotKeys -dict-add 64 '<dict><key>enabled</key><false/></dict>'
prefs >"$T/prefs"
setup --yes desktop; is "desktop: nothing failed" "$code $(results FAILED)" "0 "
is "desktop: the shortcuts are whole numbers" "$(defaults export com.apple.symbolichotkeys - | plutil -extract AppleSymbolicHotKeys.247.value.parameters xml1 -o - - | grep -c '<integer>')" 3
setup --check desktop; is "desktop: macOS gives our own values back" "$(($(grep -cE '^  (ok|yours) ' "$T/out") >= 19)) $(grep -cE '^  (missing|differs|FAILED) ' "$T/out")" "1 0"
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
limited 300 /bin/bash share/hyper-themes/install-mac.sh --theme hyper-ember --only system --activate; is "macOS in the colours of a theme" "$? $(defaults read NSGlobalDomain AppleAccentColor) $(defaults read NSGlobalDomain AppleInterfaceStyle)" "0 1 Dark"
limited 300 /bin/bash share/hyper-themes/install-mac.sh --uninstall --only system; is "and back" "$? $(defaults read NSGlobalDomain AppleAccentColor)" "0 5"
setup --yes --remove bar monitor; look >"$T/look2"; is "menu bar and colours: everything is back" "$code $(diff "$T/look" "$T/look2")" "0 "

# Themes: Terminal imports the profile for real, once, and gives its earlier default back.
open -g -a Terminal; sleep 8 # its first start chooses a default profile by itself
mkdir -p ~/.codex ~/.config/opencode; T1=$(defaults read com.apple.Terminal "Default Window Settings" 2>/dev/null)
profiles() { defaults export com.apple.Terminal - | plutil -extract "Window Settings" xml1 -o - - | grep -cE '<key>Hyper [A-Z][a-z]+( [0-9]+)?</key>'; }
setup --yes themes; is "themes: nothing failed" "$code $(results FAILED)" "0 "
is "themes: Terminal has the profile once, as its default" "$(profiles) $(defaults read com.apple.Terminal "Default Window Settings")" "1 Hyper Black"
if [[ $(profiles) != 1 ]]; then # what Terminal has and shows instead
  names() { defaults export com.apple.Terminal - | python3 -c 'import plistlib,sys; d=plistlib.loads(sys.stdin.buffer.read()); print(sorted(d.get("Window Settings", {})), {k: v for k, v in d.items() if isinstance(v, (str, int))})'; }
  echo "profiles: $(names)"
  limited 60 osascript -e 'tell application "System Events" to get entire contents of every window of process "Terminal"' 2>&1 | tr ',' '\n' | grep -v 'text area' | cut -c1-300 | head -60
  limited 60 osascript -e 'tell application "System Events" to get name of every window of every process whose background only is false' 2>&1
  limited 90 log show --last 1m --style compact --predicate 'process == "Terminal" AND messageType >= 16' 2>&1 | tail -n 30 | cut -c1-300
  killall Terminal; sleep 3
  defaults export com.apple.Terminal - | python3 -c 'import plistlib,sys; d=plistlib.loads(sys.stdin.buffer.read()); d.setdefault("Window Settings", {})["Hyper Test"]=dict(plistlib.load(open(sys.argv[1],"rb")), name="Hyper Test"); sys.stdout.buffer.write(plistlib.dumps(d))' share/hyper-themes/terminal/hyper-black.terminal | defaults import com.apple.Terminal -
  open -g -a Terminal; sleep 8; echo "written by hand, Terminal open: $(names)"; killall Terminal; sleep 3; echo "and closed: $(names)"
fi
setup --check themes; is "themes: a check is content" "$code" 0
setup --yes themes; is "themes: no second profile" "$(profiles)" 1
setup --yes --remove themes; is "themes: the earlier profile and accent are back" "$code $(defaults read com.apple.Terminal "Default Window Settings" 2>/dev/null) $(defaults read NSGlobalDomain AppleAccentColor)" "0 $T1 5"

# The moving wallpaper: built here, on real displays, under the real launchd.
W=share/hyper-themes/mac/wallpaper; live="$HOME/Library/Application Support/hyper-themes/live"
picture() { limited 60 osascript -e 'tell application "System Events" to get picture of desktop 1'; }
odd="$T/a \"b\" & \$(touch pwned).png"; cp share/hyper-themes/backgrounds/hyper-ice/*crystal.png "$odd"
limited 60 osascript -e 'on run argv' -e 'set f to POSIX file (item 1 of argv)' -e 'tell application "System Events" to tell every desktop to set picture to f' -e 'end run' "$odd"; before=$(picture); echo "the earlier picture: $before"
moving() { limited 300 /bin/bash share/hyper-themes/install-mac.sh --theme "$1" --only wallpaper --live-wallpaper --activate; }
videos() { find share -name '*.mp4' | grep -c .; }
git sparse-checkout set --no-cone '/*' '!*.mp4' # an earlier test may have fetched it
had=$(videos); moving hyper-ember; is "wallpaper: built with Apple's tools, its one video fetched, and it plays" "$? $(/bin/bash $W/wallpaper-ctl.sh status | head -n 1) $(($(videos) - had))" "0 playing 1"
xcrun swiftc -o "$T/window-check" $W/window-check.swift; is "wallpaper: the window check compiles" "$?" 0
loop="$live/hyper-ember/01-magma-flow.mp4"; /bin/bash $W/wallpaper-ctl.sh stop
"$live/hyper-wallpaper" "$loop" --play-on-battery --play-when-covered --status --seconds 28 >"$T/status" 2>"$T/status.err" & player=$!
sleep 8; "$T/window-check" $player; is "wallpaper: one window for each display, between the picture and the icons" "$?" 0
wait $player; sed -n '1p;$p' "$T/status"; cat "$T/status.err"
is "wallpaper: every display is ready and plays past the end of the video" "$(tail -n 1 "$T/status" | grep -c 'ready=yes playing=yes loops=[1-9]')" 1
moving hyper-ember && moving hyper-ice && moving hyper-ember; is "wallpaper: switched three times in a row it still plays" "$? $(/bin/bash $W/wallpaper-ctl.sh check "$loop" && echo plays)" "0 plays"
rm "$loop"; launchctl kill TERM "gui/$(id -u)/com.hyper-themes.wallpaper"; sleep 45
is "wallpaper: without its video it does not start over and over" "$(n=$(grep -c 'cannot read' "$HOME/Library/Logs/hyper-themes/hyper-wallpaper.log"); echo $((n >= 1 && n <= 2))) $(/bin/bash $W/wallpaper-ctl.sh check || echo ended)" "1 ended"
limited 300 /bin/bash share/hyper-themes/install-mac.sh --uninstall --only wallpaper; is "wallpaper: gone, with the earlier picture back and no command run" "$? $(picture) $(ls "$live/hyper-wallpaper" ~/Library/LaunchAgents/com.hyper-themes.wallpaper.plist pwned "$T/pwned" 2>/dev/null)" "0 $before "

# The router's key, in a keychain of its own.
chain=$T/test.keychain-db; security create-keychain -p test "$chain"; security unlock-keychain -p test "$chain"
security list-keychains -d user -s "$chain" $(security list-keychains -d user | tr -d '"')
security add-generic-password -U -a router.example -s omniroute -w not-a-real-key "$chain"
is "agents: the key comes from the keychain" "$(/bin/bash setup/files/mac/router-key lookup service omniroute host router.example)" not-a-real-key
is "agents: no key, no answer" "$(/bin/bash setup/files/mac/router-key lookup service omniroute host other.example 2>/dev/null; echo $?)" 44
security delete-keychain "$chain"

# Local AI with one very small model.
printf 'qwen3:0.6b\t0.5 GB\ta test\n' >setup/lists/mac/ollama-models.tsv
printf 'brew "ollama"\n' >setup/lists/mac/ai.Brewfile
export SETUP_MEMORY=16 # the runner has less, and this model needs little
model() { find ~/.ollama/models/manifests -name '0.6b' 2>/dev/null | grep -c .; }
setup --yes ai; is "ai: nothing failed" "$code $(results FAILED)" "0 "
for _ in 1 2 3 4 5 6 7 8 9 10; do curl -fsS --max-time 2 http://127.0.0.1:11434/api/version >/dev/null 2>&1 && break; sleep 1; done
is "ai: the model is there" "$(model)" 1
is "ai: Ollama listens on this Mac only" "$(lsof -nP -iTCP:11434 -sTCP:LISTEN | awk 'NR > 1 { print $9 }' | sort -u)" "127.0.0.1:11434"
setup --check ai; is "ai: a check is content" "$code" 0
is "ai: the model answers" "$(curl -fsS --max-time 240 http://127.0.0.1:11434/api/generate -d '{"model":"qwen3:0.6b","prompt":"Say hi","stream":false,"options":{"num_predict":8}}' | jq -r .done)" true
setup --yes --remove ai; is "ai: stopped, and its model is gone" "$code $(curl -fsS --max-time 2 http://127.0.0.1:11434/api/version 2>/dev/null) $(model)" "0  0"
ollama serve >/dev/null 2>&1 & other=$!; sleep 5; setup --yes ai; is "ai: another Ollama is named and left alone" "$code $(grep -c '^  yours .*an Ollama of your own' "$T/out") $(model)" "0 1 0"
kill $other; setup --yes --remove ai
for f in setup/files/mac/ollama.plist; do plutil -lint "$f" >/dev/null; is "ai: Apple reads $f" "$?" 0; done

echo "passed: $passed, failed: $failed"; ((failed == 0))
