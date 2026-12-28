#!/bin/bash
# The Mac's own parts, on Linux or a Mac, in throwaway homes and with stand-ins for Homebrew and Apple's commands.
# Every part has a home of its own, so they run side by side. Usage: tests/test-mac-parts.sh [PART...]
# shellcheck disable=SC2016
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd); cd "$repo" || exit 1
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
export SETUP_OS=mac; for x in $(env | sed -n "s/^\(XDG_[A-Z_]*\)=.*/\1/p"); do unset "$x"; done # they lead out of a throwaway home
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
  T=$W/$1; mkdir -p "$T/stubs" "$T/apps" "$T/home"; export HOME=$T/home SETUP_APPS=$T/apps SETUP_SYSTEM_APPS=$T/apps GIT_CONFIG_GLOBAL=$T/home/.gitconfig PATH=$T/stubs:$PATH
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
  # Programs of this machine that a test must never reach.
  for f in claude opencode codex qwen hermes aider kitty; do stub $f 'exit 1'; done
  cat >"$T/stubs/omp" <<'S'
#!/bin/sh
f=$HOME/omp.json; [ -s "$f" ] || echo '{}' >"$f"
case "$1 $2" in
"config list") if [ "$4$3" = --json--scope=global ]; then cat "$f"; else jq -r 'to_entries[] | "  \(.key) = \(.value.value) (string)"' "$f"; fi ;;
"config set") jq --arg k "$3" --arg v "$4" '.[$k] = {value: ($v | try fromjson catch $v)}' "$f" >"$f.n" && mv "$f.n" "$f" ;;
"config reset") jq --arg k "$3" 'del(.[$k])' "$f" >"$f.n" && mv "$f.n" "$f" ;;
esac
S
  cat >"$T/stubs/code" <<'S'
#!/bin/sh
l=$HOME/code-extensions
case "$1 $2" in
"--list-extensions --show-versions") cat "$l" 2>/dev/null ;;
--list-extensions*) sed 's/@.*//' "$l" 2>/dev/null ;;
--install-extension*) echo "local.hyper-themes@$(sed -n 's/.*"version": "\(.*\)".*/\1/p' "$(dirname "$2")/hyper-themes/package.json")" >"$l" ;;
--uninstall-extension*) rm "$l" ;;
esac
S
  chmod +x "$T/stubs/omp" "$T/stubs/code"
  stub npm 'exit 0'
  stub ghostty 'echo "Ghostty ${GHOSTTY:-1.4.0}"'
  for f in open killall pkill launchctl security; do stub $f "echo \"$f \$*\" >>\"\$HOME/ran.log\""; done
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

test_themes() {
  local g=$HOME/.config/ghostty/config k=$HOME/.config/kitty/kitty.conf t=com.apple.Terminal codex=$HOME/.codex/config.toml qwen=$HOME/.qwen/settings.json n
  mkdir -p "$T/apps/iTerm.app" "$T/apps/Terminal.app" "$HOME/.config/kitty" "$HOME/.config/ghostty" "$HOME/.codex" "$HOME/.qwen"
  cat >"$T/import.py" <<'P'
import os, plistlib, sys
f = os.path.expanduser("~/Library/Preferences/com.apple.Terminal.plist")
d, p = plistlib.load(open(f, "rb")), plistlib.load(open(sys.argv[1], "rb"))
d["Window Settings"][p["name"]] = p
plistlib.dump(d, open(f, "wb"))
P
  stub open "echo \"open \$*\" >>\"\$HOME/ran.log\"; case \"\$1\" in *.terminal) $python -I -S $T/import.py \"\$1\" ;; esac"
  "$python" -I -c 'import plistlib,sys; sys.stdout.buffer.write(plistlib.dumps({"Default Window Settings": "Basic", "Window Settings": {"Basic": {"name": "Basic"}}}))' | defaults import $t -
  echo 'font_size 12' >"$k"; echo 'theme = Nord' >"$g"; echo '{"model":"x","ui":{"mine":1}}' >"$qwen"; printf '[tui]\ntheme = "mine"\n' >"$codex"
  state_of() { cat "$k" "$g" "$codex"; jq -cS . "$qwen"; defaults export $t -; global; }
  state_of >"$T/before"
  real --yes themes --plain; is "themes" "$code $(count FAILED)" "0 0"; [[ $code == 0 ]] || cat "$T/out"
  is "every terminal is in the theme" "$(tail -n 1 "$k"); $(cat "$g"); $(defaults read $t "Default Window Settings"); $(find "$HOME/Library/Application Support/iTerm2/DynamicProfiles" -name '*.json' | grep -c .)" "include themes/hyper-black.conf; theme = hyper-black-plain; Hyper Black; 10"
  is "and every agent" "$(sed -n 2p "$codex") $(jq -r .ui.theme "$qwen") $(find "$HOME/.codex/themes" -type f | grep -c .)" "theme = \"hyper-black\" $HOME/.qwen/themes/hyper-black.json 10"
  is "open terminals are told" "$(grep -c 'pkill -USR2 -x ghostty' "$HOME/ran.log") $(grep -c 'pkill -USR1 -x kitty' "$HOME/ran.log")" "1 1"
  real --check themes; is "a check is content" "$code" 0
  real --yes themes; is "a second run opens no second profile" "$(grep -c '\.terminal' "$HOME/ran.log") $(count 'done')" "1 0"
  real --yes themes --theme hyper-ice; is "another theme" "$code $(defaults read $t "Default Window Settings") $(sed -n 2p "$codex")" '0 Hyper Ice theme = "hyper-ice"'
  sed 's/hyper-ice/mine-now/' "$codex" >"$T/swap"; swap "$codex"
  real --yes themes; is "a theme that you chose since, in one agent, stays" "$(sed -n 2p "$codex")" 'theme = "mine-now"'
  sed 's/mine-now/hyper-ice/' "$codex" >"$T/swap"; swap "$codex"
  real --yes --remove themes; [[ $code == 0 ]] || cat "$T/out"
  is "removing brings back what was there before the first theme" "$code $(state_of | diff - "$T/before" && echo same)" "0 same"
  is "and leaves no file" "$(find "$HOME" -name '*hyper-*' -type f ! -name '*backup*' ! -path '*/.local/state/*')" ""
  n=$(grep -c USR2 "$HOME/ran.log"); GHOSTTY=1.1.3 theme --theme hyper-gold --only ghostty --activate; is "an old Ghostty, which the signal would end, gets none" "$(grep -c USR2 "$HOME/ran.log")" "$n"
}

test_agents() {
  local key=not-a-real-key settings=$HOME/.claude/settings.json models=$HOME/.omp/agent/models.yml
  echo "OMNIROUTE_URL='https://router.example:8443/x'" >"$HOME/.config/omarchy-setup/private.conf"
  cat >"$T/stubs/security" <<S
#!/bin/sh
echo "security \$*" >>"\$HOME/ran.log"
[ "\$*" = "find-generic-password -s omniroute -a router.example -w" ] && [ -f "$T/keychain" ] && cat "$T/keychain"
S
  cat >"$T/stubs/claude" <<'S'
#!/bin/sh
p=$HOME/.claude/plugins; s=$HOME/.claude/settings.json; mkdir -p "$p"
put() { [ -s "$1" ] || echo '{}' >"$1"; jq --arg x "$3" "$2" "$1" >"$1.n" && mv "$1.n" "$1"; }
case "$2 $3" in
"install --scope") put "$p/installed_plugins.json" '.plugins[$x] = 1' "$5"; put "$s" '.enabledPlugins[$x] = true' "$5" ;;
"uninstall --scope") put "$p/installed_plugins.json" 'del(.plugins[$x])' "$5"; put "$s" 'del(.enabledPlugins[$x]) | if .enabledPlugins == {} then del(.enabledPlugins) else . end' "$5" ;;
"marketplace add") put "$p/known_marketplaces.json" '.[$x] = 1' claude-plugins-official ;;
"marketplace remove") put "$p/known_marketplaces.json" 'del(.[$x])' "$4" ;;
esac
S
  mkdir -p "$HOME/.claude"; echo '{"theme":"dark","env":{"MINE":"1"}}' >"$settings"
  real --yes agents; is "without the key one step fails, and says how to store it" "$code $(count FAILED) $(said 'security add-generic-password -U -a router.example -s omniroute -w$')" "1 1 1"
  echo $key >"$T/keychain"; real --yes agents; is "with the key all is well" "$code $(count FAILED)" "0 0"; [[ $code == 0 ]] || cat "$T/out"
  is "Claude Code gets the key" "$(sh -c "$(jq -r .apiKeyHelper "$settings")")" $key
  is "Oh My Pi gets the key" "$(sh -c "$(grep apiKey "$models" | cut -d"'" -f2 | tr -d '!')")" $key
  is "OpenCode gets the key" "$(jq -r '.identities.omniroute.command | @sh' "$HOME/.config/opencode/opencode.json" | sh)" $key
  stub curl 'while [ $# -gt 0 ]; do case $1 in --header) cat "${2#@}" ;; http*) echo "$1" ;; esac; shift; done'
  is "omniroute asks the router with the key" "$(/bin/bash "$HOME/.local/bin/omniroute" models | paste -sd' ' -)" "Authorization: Bearer $key https://router.example:8443/x/v1/models"
  is "the key is in no file and in no command" "$(grep -rlF $key "$HOME")" ""
  is "local models have the names for Apple's chips" "$(jq -r '.modelPresets.value.local.modelRoles.default // empty' "$HOME/omp.json") $(grep -c 'q4_K_M' "$HOME/.config/opencode/opencode.json")" "ollama/gemma4:12b-mlx 0"
  real --check agents; is "a check is content" "$code" 0
  real --yes --remove agents; is "removing gives Claude Code your settings back" "$code $(jq -cS . "$settings") $([[ -e $models || -e $HOME/.local/bin/omniroute ]] && echo left)" '0 {"env":{"MINE":"1"},"theme":"dark"} '
}

test_library() { # your own skills, packed on Linux
  local sum; mkdir -p "$HOME/.local/share/my-skills/one" "$HOME/.claude/skills"; echo hello >"$HOME/.local/share/my-skills/one/SKILL.md"; ln -s "$HOME/.local/share/my-skills/one" "$HOME/.claude/skills/one"
  if tar --version 2>/dev/null | grep -q GNU && command -v zstd >/dev/null; then
    rm "$T/stubs/uname"; tools/agent-library.sh pack "$HOME/.local/share/my-skills" "$T/lib.tar.zst" >/dev/null; sum=$(sha256sum <"$T/lib.tar.zst")
    rm -r "$HOME/.claude/skills"; stub uname 'echo Darwin'
    tools/agent-library.sh unpack "$T/lib.tar.zst" >/dev/null; is "unpacked on a Mac, with the record in today's form" "$(cat "$HOME/.claude/skills/one/SKILL.md") $(cat "$HOME/.local/share/agent-library/from")" "hello $sum"
    tools/agent-library.sh check "$T/lib.tar.zst"; is "and a check is content" "$?" 0
  fi
  stub uname 'echo Darwin'; is "a Mac does not pack" "$(tools/agent-library.sh pack x 2>&1 | grep -c 'runs on Linux')" 1
}

parts=("$@"); ((${#parts[@]})) || while IFS= read -r p; do parts+=("$p"); done < <(declare -F | sed -n 's/^declare -f test_//p')
for p in "${parts[@]}"; do
  (begin "$p"; "test_$p"; echo "$passed $failed $SECONDS" >"$W/$p.result") >"$W/$p.log" 2>&1 &
done
wait
for p in "${parts[@]}"; do
  sed "s/^/$p: /" "$W/$p.log"
  if read -r a b c 2>/dev/null <"$W/$p.result"; then passed=$((passed + a)) failed=$((failed + b)); echo "$p: $a passed, $b failed, ${c}s"; else echo "$p: stopped before its end"; failed=$((failed + 1)); fi
done
echo "passed: $passed, failed: $failed"; ((failed == 0))
