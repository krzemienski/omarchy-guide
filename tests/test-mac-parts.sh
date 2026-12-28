#!/bin/bash
# The Mac's own parts, on Linux or a Mac, in throwaway homes and with stand-ins for Homebrew and Apple's commands.
# Every part has a home of its own, so they run side by side. Usage: tests/test-mac-parts.sh [PART...]
# shellcheck disable=SC2016
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd); cd "$repo" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export SETUP_OS=mac; unset XDG_STATE_HOME XDG_CONFIG_HOME
python=""; for p in /usr/bin/python3 /opt/homebrew/bin/python3; do [[ ! -x $p ]] || { python=$p; break; }; done
[[ $python ]] || { echo "this needs python3" >&2; exit 2; }
hash -p "$python" python3

failed=0 passed=0
is() { if [[ $2 == "$3" ]]; then passed=$((passed + 1)); else failed=$((failed + 1)); printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi; }
count() { awk '/^== Result/ { exit } { print }' "$T/out" | grep -c "^  $1 "; }
said() { grep -c -- "$1" "$T/out"; }
real() { /bin/bash "$repo/setup.sh" "$@" </dev/null >"$T/out" 2>&1; code=$?; }
swap() { cat "$T/swap" >"$1"; }
stub() { printf '#!/bin/sh\n%s\n' "$2" >"$T/stubs/$1"; chmod +x "$T/stubs/$1"; } # NAME SCRIPT
begin() { # a home, and the commands of a Mac
  T=$W/$1; mkdir -p "$T/stubs" "$T/apps" "$T/home"; export HOME=$T/home SETUP_APPS=$T/apps GIT_CONFIG_GLOBAL=$T/home/.gitconfig PATH=$T/stubs:$PATH
  mkdir -p "$HOME/.config/omarchy-setup"
  stub uname '[ "$1" = -m ] && echo arm64 || echo Darwin'
  stub sw_vers 'echo 27.3.1'
  stub sysctl 'echo 34359738368'
  stub brew 'case $1 in shellenv) exit;; esac; echo "$* skip:$HOMEBREW_BUNDLE_CASK_SKIP" >>"$HOME/brew.log"'
  for f in defaults plutil; do stub $f "exec $python -I -S $repo/tests/mac-stand-ins.py $f \"\$@\""; done
  stub osascript 'echo "osascript $*" >>"$HOME/ran.log"
case "$*" in
*"dark mode to true"*) defaults write NSGlobalDomain AppleInterfaceStyle -string Dark ;;
*"dark mode to false"*) defaults delete NSGlobalDomain AppleInterfaceStyle ;;
esac'
  for f in open killall launchctl security; do stub $f "echo \"$f \$*\" >>\"\$HOME/ran.log\""; done
}
clone_there() { # REPOSITORY DEST: as if it had been cloned
  git init -q "$HOME/$2"; git -C "$HOME/$2" remote add origin "https://github.com/$1.git"
  git -C "$HOME/$2" -c user.name=t -c user.email=t@localhost commit -q --allow-empty -m one
}

test_packages() {
  mkdir -p "$T/apps/Zed.app"
  real --yes packages; is "an app that you installed yourself is skipped" "$code $(grep -c 'editors.Brewfile skip: zed $' "$HOME/brew.log") $(jq -r '.cliPluginsExtraDirs[0]' "$HOME/.docker/config.json")" "0 1 /opt/homebrew/lib/docker/cli-plugins"
  real --list; local n; n=$(grep -c . "$T/out")
  real --dry-run all; is "a preview of every part" "$code $(said '^== ')" "0 $((n + 1))"
}

test_shell() {
  clone_there ohmyzsh/ohmyzsh .oh-my-zsh; clone_there romkatv/powerlevel10k .oh-my-zsh/custom/themes/powerlevel10k
  local other="$HOME/Library/Application Support/com.mitchellh.ghostty" zsh; mkdir -p "$other"
  echo 'omz_loaded=$(( ${omz_loaded:-0} + 1 )); omz() { :; }' >"$HOME/.oh-my-zsh/oh-my-zsh.sh"
  printf 'alias mine=ls\nexport MINE=1\n' >"$HOME/.zshrc"; echo 'mine too' >"$HOME/.p10k.zsh"; cp "$HOME/.zshrc" "$T/zshrc"
  echo 'font-size = 20' >"$other/config"
  real --yes shell; is "shell" "$code $(count FAILED)" "0 0"
  is "your ~/.zshrc keeps its lines and gets one" "$(head -n 2 "$HOME/.zshrc" | cmp - "$T/zshrc" && wc -l <"$HOME/.zshrc" | tr -d ' ')" 3
  is "your prompt stays, and the Ghostty file that wins is named" "$(cat "$HOME/.p10k.zsh") $(said 'yours .*p10k') $(said 'font-size is also set in')" "mine too 1 1"
  echo 'export LATER=1' >>"$HOME/.zshrc"; real --yes shell; is "a second run leaves it alone" "$(count done) $(grep -c 'omarchy-setup/zshrc' "$HOME/.zshrc")" "0 1"
  if zsh=$(command -v zsh); then
    stub python3 'echo "python3 $*"'
    mkdir "$T/few"; ln -s "$(command -v sh)" "$T/few/sh" # as on a Mac, there is no `python`
    try() { (cd "$HOME" && env -u NODE_OPTIONS -u JAVA_HOME -u VIRTUAL_ENV ZDOTDIR="$HOME" PATH="$T/stubs:$T/few" "$zsh" -d -i -c "$1" 2>&1); }
    is "zsh starts without a word, with yours and ours" "$(try 'print $MINE $LATER $NODE_OPTIONS $omz_loaded; python -V; pip3 list')" "1 1 --max-old-space-size=16384 1
python3 -V
python3 -m pip list"
    cp "$HOME/.zshrc" "$T/zshrc2"; { echo 'source ~/.oh-my-zsh/oh-my-zsh.sh'; cat "$T/zshrc2"; } >"$HOME/.zshrc"
    is "oh-my-zsh is not loaded twice" "$(try 'print $omz_loaded')" 1
    cat "$T/zshrc2" >"$HOME/.zshrc"
  fi
  real --yes --remove shell; is "undo takes our line out and leaves yours" "$code $(tail -n 1 "$HOME/.zshrc") $(grep -c omarchy-setup "$HOME/.zshrc") $(cat "$HOME/.p10k.zsh") $(grep -c . "$HOME/.config/ghostty/config")" "0 export LATER=1 0 mine too 0"
}

test_desktop() {
  local rules=setup/files/mac/karabiner-rules.json k=$HOME/.config/karabiner/karabiner.json cli=$T/apps/Karabiner-Elements.app/Contents/Helpers n f
  jq -e 'all(.rules[]; (.description | startswith("omarchy-guide: ")) and (.manipulators | length > 0 and all(.[]; .type == "basic" and (.from.key_code | type == "string") and (.to | length > 0))))' $rules >/dev/null 2>&1; is "every rule is whole" "$?" 0
  is "no two rules have one name" "$(jq -r '.rules[].description' $rules | sort | uniq -d)" ""
  is "programs are started with fixed words only" "$(jq -r '.. | .shell_command? // empty' $rules | grep -vcE "^open -g 'whichspace://(move/(left|right)|switch/1)'\$")" 0
  n=$(jq '.rules | length' $rules)
  mkdir -p "$(dirname "$k")" "$cli"
  jq -n '{global: {x: 1}, profiles: [{name: "A", selected: true, complex_modifications: {rules: [{description: "mine", manipulators: [{type: "basic"}]}]}, devices: [{id: 7}]}, {name: "B"}]}' >"$k"; cp "$k" "$T/k"
  of() { jq -r "$1" "$k"; }
  edit() { jq "$1" "$k" >"$T/swap" && swap "$k"; }
  printf '#!/bin/sh\nprintf "{\\"current_setup\\":\\"%%s\\"}" "$(cat "$HOME/karabiner")"\n' >"$cli/karabiner_cli"; chmod +x "$cli/karabiner_cli"
  echo accessibility >"$HOME/karabiner"
  defaults write com.apple.dock mru-spaces -bool true; defaults write com.apple.AppleMultitouchTrackpad TrackpadThreeFingerHorizSwipeGesture -int 1
  "$python" -I -c 'import plistlib,sys; sys.stdout.buffer.write(plistlib.dumps({"AppleSymbolicHotKeys": {"64": {"enabled": False}, "119": {"enabled": False, "value": {"type": "standard", "parameters": [50, 19, 262144]}}}}))' | defaults import com.apple.symbolichotkeys -
  prefs() { for f in com.apple.dock com.apple.AppleMultitouchTrackpad com.apple.driver.AppleBluetoothMultitouch.trackpad NSGlobalDomain com.apple.symbolichotkeys; do defaults export $f -; done; }
  prefs >"$T/prefs"
  real --yes desktop; is "without the permission the rest is done, and the step says what it waits for" "$code $(count FAILED) $(said '  waiting .*System & App Protection Override')" "0 0 1"
  is "your rule comes first and stays, ours follow, other profiles and devices too" "$(of '.profiles[0].complex_modifications.rules[0].description') $(of '.profiles[0].complex_modifications.rules | length') $(of '.profiles[1] | tostring') $(of '.profiles[0].devices[0].id') $(of .global.x)" "mine $((n + 1)) {\"name\":\"B\"} 7 1"
  is "shortcuts are real numbers, and Spotlight's is not touched" "$(defaults export com.apple.symbolichotkeys - >"$T/hot"; "$python" -I -c 'import plistlib,sys; d=plistlib.load(open(sys.argv[1],"rb"))["AppleSymbolicHotKeys"]; print(d["119"]["value"]["parameters"], d["247"]["value"]["parameters"], d["119"]["enabled"], d["64"], len(d))' "$T/hot")" "[50, 19, 262144] [52, 21, 1835008] True {'enabled': False} 14"
  echo none >"$HOME/karabiner"; real --check desktop; is "with the permission a check is content" "$code $(count yours)" "0 0"
  edit '.profiles[0].complex_modifications.rules[1].manipulators = [] | .profiles[0].selected = false | .profiles[1].selected = true'
  real --yes desktop; is "after a change of profile ours go into the new one, and your edit stays" "$(of '.profiles[0].complex_modifications.rules[1].manipulators | length') $(of '.profiles[1].complex_modifications.rules | length')" "0 $n"
  edit 'del(.profiles[].complex_modifications.rules[]? | select(.description | test("Option\\+F4")))'
  real --yes desktop; is "a rule of ours that you deleted does not come back" "$(grep -c 'Option+F4' "$k") $(count yours)" "0 1"
  real --yes --remove desktop; is "removing takes ours out of every profile, and keeps your edit and your rule" "$code $(jq -c '[.profiles[].complex_modifications.rules[]? | .description | split(" ")[0]]' "$k")" '0 ["mine","omarchy-guide:"]'
  is "and macOS has its earlier values, also none where there was none" "$(prefs | cmp - "$T/prefs" && echo same)" same
  cp "$T/k" "$k"; real --yes desktop; rm -f "$HOME/.local/state/omarchy-setup/json/karabiner.ours"; real --yes --remove desktop
  is "a run that was cut short before its record can be undone too" "$(jq -S . "$k" | cmp - <(jq -S . "$T/k") && echo same)" same
  printf '// a comment\n{}' >"$k"; real --yes desktop; is "a file with comments is left alone" "$(cat "$k") $(count FAILED)" "// a comment
{} 1"
}

test_bar() {
  prefs() { for f in com.apple.menuextra.clock ByHost/com.apple.controlcenter NSGlobalDomain eu.exelban.Stats; do defaults export $f -; done; }
  defaults write com.apple.menuextra.clock ShowAMPM -bool false; defaults write eu.exelban.Stats Clock_state -bool false; defaults write eu.exelban.Stats Clock_list -data 5b5d
  prefs >"$T/prefs"
  real --yes bar monitor; is "menu bar and monitor" "$code $(count FAILED)" "0 0"
  is "Stats has the five cities, as it stores them itself" "$(defaults export eu.exelban.Stats - | plutil -extract Clock_list raw -o - - | base64 -d | jq -r '[length, .[0].name, .[4].tz, (map(.id) | unique | length)] | join(" ")')" "5 New York America/Los_Angeles 5"
  is "in the theme's colours" "$(defaults read eu.exelban.Stats CPU_mini_color) $(defaults read eu.exelban.Stats Network_speed_uploadColor)" "custom:#F81CE5 $(sed -n 's/^second = "\(.*\)"/custom:\1/p' share/hyper-themes/palettes/hyper-black.toml)"
  is "Stats was started again once for each part" "$(grep -c 'open -g -a Stats' "$HOME/ran.log")" 2
  real --check bar monitor; is "a check is content" "$code" 0
  real --yes monitor --theme hyper-ice; is "another theme brings its colours" "$(defaults read eu.exelban.Stats CPU_mini_color)" "$(sed -n 's/^accent = "\(.*\)"/custom:\1/p' share/hyper-themes/palettes/hyper-ice.toml)"
  real --yes --remove bar monitor; is "removing brings every value back" "$code $(prefs | cmp - "$T/prefs" && echo same)" "0 same"
}

# macOS in the colours of a theme, through the theme installer itself
theme() { /bin/bash share/hyper-themes/install-mac.sh "$@" >"$T/out" 2>&1; code=$?; }
global() { defaults export NSGlobalDomain -; }
on() { theme --theme "$1" --only system --activate; }
test_accents() {
  is "each theme has its accent" "$(HERE=share/hyper-themes; source share/hyper-themes/mac/system.sh
    for t in black ember phosphor violet cobalt gold crimson ice mono lagoon; do
      echo "$t $(system_wants hyper-$t AppleAccentColor | cut -d' ' -f2) $(system_wants hyper-$t AppleAquaColorVariant | cut -d' ' -f2)"
    done | paste -sd, -)" "black 6 1,ember 1 1,phosphor 3 1,violet 5 1,cobalt 4 1,gold 2 1,crimson 0 1,ice 4 1,mono -1 6,lagoon 3 1"
  global >"$T/global"; on hyper-black; on hyper-mono
  theme --uninstall; is "after two switches nothing is set, as before the first" "$code $(global | cmp - "$T/global" && echo same)" "0 same"
}
test_system() {
  defaults write NSGlobalDomain AppleAccentColor -int 5; defaults write NSGlobalDomain AppleInterfaceStyleSwitchesAutomatically -bool true
  defaults write NSGlobalDomain Other -string "a=b c"; global >"$T/global"
  theme --theme hyper-black --activate; is "macOS is changed only when it is named" "$(global | cmp - "$T/global" && echo same)" same
  on hyper-ember; is "highlight and folders have the exact colours, and it is dark" "$(defaults read NSGlobalDomain AppleHighlightColor) $(defaults read NSGlobalDomain AppleIconAppearanceCustomTintColor) $(defaults read NSGlobalDomain AppleInterfaceStyle)" "0.301961 0.113725 0.019608 Other 1.000000 0.415686 0.101961 1.000000 Dark"
  theme --uninstall --theme hyper-ice; is "removing another theme changes nothing" "$(defaults read NSGlobalDomain AppleAccentColor)" 1
  theme --uninstall; is "the values from before are back" "$code $(global | cmp - "$T/global" && echo same)" "0 same"
  on hyper-gold; defaults write NSGlobalDomain AppleAccentColor -int 3; theme --uninstall
  is "an accent that you chose since stays" "$(defaults read NSGlobalDomain AppleAccentColor) $(defaults read NSGlobalDomain AppleInterfaceStyle 2>/dev/null) $(said 'you changed these since.*AppleAccentColor')" "3  1"
  stub osascript 'exit 1'; on hyper-gold; is "without the permission for dark mode it says where to give it" "$code $(said 'Privacy & Security, Automation')" "1 1"
}

parts=("$@"); ((${#parts[@]})) || while IFS= read -r p; do parts+=("$p"); done < <(declare -F | sed -n 's/^declare -f test_//p')
for p in "${parts[@]}"; do
  (begin "$p"; "test_$p"; echo "$passed $failed" >"$W/$p.result") >"$W/$p.log" 2>&1 &
done
wait
for p in "${parts[@]}"; do
  sed "s/^/$p: /" "$W/$p.log"
  if read -r a b 2>/dev/null <"$W/$p.result"; then passed=$((passed + a)) failed=$((failed + b)); else echo "$p: stopped before its end"; failed=$((failed + 1)); fi
done
echo "passed: $passed, failed: $failed"; ((failed == 0))
