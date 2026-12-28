# What only a Mac has: Homebrew and Apple's own versions of the tools. setup/lib.sh loads this.
# Everything here runs under the bash 3.2 that macOS brings.
# shellcheck shell=bash disable=SC2034,SC2154  # used by, and coming from, setup/lib.sh

parts_dir=$here/setup/mac/parts
# themes: after the agents that they are for, before the bar that takes their colours
all_parts=(packages tools shell desktop agents themes bar monitor ai dictation apps)

not_here() { # PART: why a part that Omarchy has does not exist on a Mac, or nothing
  case $1 in
  hardware) echo "it is a rule for Linux's device manager" ;;
  remote) echo "a Mac has its own SSH server (System Settings, Sharing), and the tunnel's client is for Linux" ;;
  library) echo "the community themes are for Omarchy's desktop" ;;
  esac
}

brew_there() { # finds Homebrew also when no shell file has put it on PATH yet
  local brew; brew=$(command -v brew) || brew=/opt/homebrew/bin/brew
  [[ -x $brew ]] || return 1
  eval "$("$brew" shellenv bash)"; PATH=$HOME/.local/bin:$PATH
}
gate() {
  local version
  [[ $(uname -m) == arm64 ]] || die "this needs a Mac with an Apple chip"
  version=$(sw_vers -productVersion 2>/dev/null)
  [[ ${version%%.*} =~ ^[0-9]+$ ]] && ((${version%%.*} >= 27)) || die "this needs macOS 27 or later; this Mac has ${version:-an unknown version}"
  brew_there || [[ $mode == remove ]] || die 'this needs Homebrew. Install it with the line from https://brew.sh, then run this again:
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
}
announce() { :; }
prepare() { # the settings of every part are merged with jq
  have jq || [[ $mode != apply ]] || { echo "Installing jq, which this setup needs itself."; brew install -q jq; }
  have jq || die "this needs jq: brew install jq"
}

# The files in setup/files are written for Linux. What differs on a Mac is put in on the way: the command that reads
# the router's key, the models in the form for Apple's chips, and a shorter context where there is less memory.
router_key=$HOME/.local/share/omarchy-setup/router-key
memory=${SETUP_MEMORY:-$(($(sysctl -n hw.memsize 2>/dev/null || echo 0) / 1073741824))} # in GB; SETUP_MEMORY is for tests
ollama_context=65536; ((memory >= 32)) || ollama_context=32768
for_here() {
  sed -e "s#/usr/bin/secret-tool#$router_key#g" -e "s#secret-tool#$router_key#g" -e 's|^#!/usr/bin/bash$|#!/bin/bash|' \
    -e 's/gemma4:12b-it-q4_K_M/gemma4:12b-mlx/g' -e 's/qwen3\.5:9b-q4_K_M/qwen3.5:9b-mlx/g' -e 's/qwen3\.5:9b-q8_0/qwen3.5:9b-mxfp8/g' \
    -e "s#__HOME__#$HOME#g" -e "s/__CONTEXT__/$ollama_context/" \
    -e 's/desktop keyring/login keychain/' -e 's/^  "\${args\[@\]}"/  ${args[@]+"${args[@]}"}/' \
    -e 's/Check ollama\.service\./Start it with: .\/setup.sh ai/' \
    -e "s/\\(OLLAMA_CONTEXT_LENGTH[>= ]*\\)65536/\\1$ollama_context/" -e "s/\\(\"context\": \\)65536/\\1$ollama_context/" \
    -e "s/\\(PCT_OVERRIDE=\\)48/\\1$((ollama_context * 48 / 65536))/" "$here/setup/files/$1"
}
differs_here() { [[ -f $here/setup/files/$1 ]] && ! for_here "$1" | cmp -s - "$here/setup/files/$1"; }
sum() { shasum -a 256 <"$1" | cut -c1-64; }
# git, but a connection that hangs ends: a Mac has no `timeout`
fetch() { GIT_TERMINAL_PROMPT=0 git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 "$@"; }

# --- packages: a Brewfile in setup/lists/mac -----------------------------------------

export HOMEBREW_NO_ENV_HINTS=1
# An app that you put in /Applications yourself stays: Homebrew would stop at it. "# Name.app" after a cask says which.
own_apps() {
  sed -n 's/^cask "\([^"]*\)".*# \(.*\.app\)$/\1 \2/p' "$here/setup/lists/mac/$1.Brewfile" | while read -r cask app; do
    [[ ! -d ${SETUP_APPS:-/Applications}/$app || -d ${HOMEBREW_PREFIX:-/opt/homebrew}/Caskroom/$cask ]] || printf '%s ' "$cask"
  done
}
bundle() { # check|install LIST
  local skip; skip=$(own_apps "$2")
  HOMEBREW_NO_AUTO_UPDATE=$([[ $1 != check ]] || echo 1) HOMEBREW_BUNDLE_CASK_SKIP="${HOMEBREW_BUNDLE_CASK_SKIP:-} $skip" \
    brew bundle "$1" --no-upgrade --file="$here/setup/lists/mac/$2.Brewfile"
}
packages_has() { bundle check "$1" >/dev/null 2>&1; }
packages_do() { bundle install "$1"; }

# --- settings of macOS, for the `value` kind ------------------------------------------
# step LABEL value KEY "bool true" pref DOMAIN NAME. Reading and writing both go through `defaults`.

unset_in() { # MESSAGE: `defaults` says that nothing is set. macOS 27 has the first two, earlier ones the last.
  case $1 in *"Could not find key"* | *"Domain '"*"' not found"* | *"does not exist"*) ;; *) return 1 ;; esac
}
pref_get() { # DOMAIN NAME -> "TYPE VALUE", or nothing when it is not set. host:DOMAIN: the settings of this Mac only
  local type now host=(); [[ $1 != host:* ]] || { host=(-currentHost); set -- "${1#host:}" "$2"; }
  type=$(LC_ALL=C defaults ${host[@]+"${host[@]}"} read-type "$1" "$2" 2>&1) || { unset_in "$type"; return; }
  type=${type##* }; now=$(defaults ${host[@]+"${host[@]}"} read "$1" "$2") || return 1
  case $type in
  boolean) [[ $now == 1 ]] && echo "bool true" || echo "bool false" ;;
  integer | float | string) printf '%s %s\n' "$type" "$now" ;;
  data) now=$(defaults export "$1" - | plutil -extract "$2" raw -o - -) && printf 'data %s\n' "$now" ;; # in base64; `read` shortens it
  *) return 1 ;; # a list: nothing here writes one this way
  esac
}
pref_set() { # NEW DOMAIN NAME
  local host=() domain=$2 value=${1#* }
  case $domain in host:*) host=(-currentHost); domain=${domain#host:} ;; esac
  [[ $1 != data\ * ]] || value=$(base64 -d <<<"$value" | od -An -v -tx1 | tr -d ' \n')
  if [[ -n $1 ]]; then defaults ${host[@]+"${host[@]}"} write "$domain" "$3" "-${1%% *}" "$value"
  else defaults ${host[@]+"${host[@]}"} delete "$domain" "$3"; fi || return 1
  case $domain in # who has to start again to see it; the rest counts from the next login
  com.apple.dock) killall Dock 2>/dev/null ;;
  com.apple.menuextra.clock | com.apple.controlcenter) killall ControlCenter 2>/dev/null ;;
  eu.exelban.Stats) stats_changed=1 ;;
  *) relogin=1 ;;
  esac
  return 0
}

# A shortcut of macOS by its number, as JSON. They sit in a dictionary and count only with real integers, which
# `defaults write` cannot do there, so the whole list goes out, is changed, and goes in again.
hotkeys=com.apple.symbolichotkeys
hotkey_get() { # NUMBER. No answer is not the same as none.
  local all result=0; all=$(mktemp) || return 1
  if ! defaults export $hotkeys - >"$all" 2>/dev/null; then result=1
  elif ! plutil -extract "AppleSymbolicHotKeys.$1" json -o - "$all" 2>/dev/null | jq -cS . 2>/dev/null && grep -q "<key>$1</key>" "$all"; then result=1; fi
  rm -f "$all"; return $result
}
hotkey_set() { # NEW NUMBER
  local all result=0 copy=$state/before/symbolichotkeys.plist; all=$(mktemp) || return 1
  defaults export $hotkeys - >"$all" || { rm -f "$all"; return 1; }
  [[ -e $copy ]] || { mkdir -p "$(dirname "$copy")" && cp "$all" "$copy"; } || { rm -f "$all"; return 1; }
  if ! plutil -extract AppleSymbolicHotKeys xml1 -o /dev/null "$all" >/dev/null 2>&1; then
    # An empty list only where there is none. One that is there and cannot be read must not be replaced.
    if grep -q "<key>AppleSymbolicHotKeys</key>" "$all"; then result=1; else plutil -replace AppleSymbolicHotKeys -json '{}' "$all" || result=1; fi
  fi
  if ((result == 0)); then
    if [[ -n $1 ]]; then plutil -replace "AppleSymbolicHotKeys.$2" -json "$1" "$all"
    else plutil -remove "AppleSymbolicHotKeys.$2" "$all"; fi && defaults import $hotkeys - <"$all" || result=1
  fi
  rm -f "$all"; relogin=1; return $result
}
key_combo() { printf '{"enabled":true,"value":{"parameters":[%s,%s,%s],"type":"standard"}}' "$@"; } # CHARACTER KEY MODIFIERS

within() { perl -e 'alarm shift; exec @ARGV or exit 127' "$@"; } # SECONDS COMMAND...: a Mac has no `timeout`
start_app() { { within 20 open "$@" </dev/null; } 2>/dev/null; } # `open` waits for as long as an app hangs in its start
app_version() { defaults read "${SETUP_APPS:-/Applications}/$1.app/Contents/Info" CFBundleShortVersionString 2>/dev/null; }

# --- rules in Karabiner-Elements --------------------------------------------------------
# setup/karabiner.jq has the rules for the rules. Karabiner reads the file again by itself.

karabiner_file=$HOME/.config/karabiner/karabiner.json
karabiner_ours=$state/json/karabiner.ours
karabiner() { # EXPRESSION NAME: the file comes in
  local ours=$karabiner_ours; [[ -s $ours ]] || ours=/dev/null
  jq -L "$here/setup" --slurpfile o "$ours" --slurpfile w "$here/setup/files/$2" \
    "include \"karabiner\"; (\$o[0] // {}) as \$ours | \$w[0].rules as \$want | if type != \"object\" then error(\"not an object\") else $1 end"
}
karabiner_has() { # NAME
  [[ -s $karabiner_file ]] && karabiner 'if apply($want; $ours) == . then empty else error("differs") end' "$1" <"$karabiner_file" >/dev/null 2>&1 || return 1
  [[ $(karabiner 'yours($want)' "$1" <"$karabiner_file") == false ]] || yours=yours
}
karabiner_there() { grep -qs '"omarchy-guide: ' "$karabiner_file"; }
karabiner_do() {
  local new=$karabiner_file.new-setup copy
  mkdir -p "$(dirname "$karabiner_file")" "$(dirname "$karabiner_ours")" || return 1
  if [[ -s $karabiner_file ]]; then
    jq -e 'type == "object"' "$karabiner_file" >/dev/null 2>&1 || { note "$(tilde "$karabiner_file") is not plain JSON, left alone"; return 1; }
    copy=$state/kept/$stamp/.config/karabiner/karabiner.json
    mkdir -p "$(dirname "$copy")" && cp -p "$karabiner_file" "$copy" && note "a copy of your rules is in $(tilde "$copy")" || return 1
  else echo '{}' >"$karabiner_file"; fi
  # The record comes last: a rule that is recorded but not in the file counts as deleted by you.
  karabiner 'apply($want; $ours)' "$1" <"$karabiner_file" >"$new" &&
    karabiner '$ours + ($want | ours_by_name)' "$1" <"$karabiner_file" >"$karabiner_ours.new" &&
    cat "$new" >"$karabiner_file" && mv "$karabiner_ours.new" "$karabiner_ours"
  local result=$?; rm -f "$new"; return $result
}
karabiner_undo() {
  local new=$karabiner_file.new-setup result
  [[ -s $karabiner_file ]] && karabiner_there || { rm -f "$karabiner_ours"; leave "no rules of this setup are in Karabiner"; return 0; }
  karabiner 'undo($want; $ours)' "$1" <"$karabiner_file" >"$new" && cat "$new" >"$karabiner_file"
  result=$?; rm -f "$new"; ((result == 0)) || return 1
  ! karabiner_there || note "a rule of this setup that you edited stays in Karabiner"
  rm -f "$karabiner_ours"
}

# --- programs that start at login ---------------------------------------------------------
# step LABEL agent NAME FILE: NAME is the label in the file, which goes to ~/Library/LaunchAgents.

agent_print() { launchctl print "gui/$(id -u)/$1" 2>/dev/null; }
agent_runs() { agent_print "$1" | grep -qE '^[[:space:]]*pid = [0-9]+'; }
agent_stop() { # `bootout` answers before launchd is done, and a start in between fails
  local n=0; agent_print "$1" >/dev/null || return 0
  launchctl bootout "gui/$(id -u)/$1" 2>/dev/null
  while agent_print "$1" >/dev/null; do n=$((n + 1)); ((n < 100)) || return 1; sleep 0.1; done
}
agent_has() { file_has "$2" "Library/LaunchAgents/$1.plist" && agent_runs "$1"; }
agent_there() { [[ -e $HOME/Library/LaunchAgents/$1.plist ]]; }
agent_do() {
  local n=0 at; at=gui/$(id -u); mkdir -p "$HOME/Library/Logs"
  file_do "$2" "Library/LaunchAgents/$1.plist" && agent_stop "$1" || return 1
  launchctl enable "$at/$1" 2>/dev/null
  launchctl bootstrap "$at" "$HOME/Library/LaunchAgents/$1.plist" 2>/dev/null || { sleep 1; launchctl bootstrap "$at" "$HOME/Library/LaunchAgents/$1.plist"; } || return 1
  while ! agent_runs "$1"; do n=$((n + 1)); ((n < 50)) || { note "it ended at once; its log is in ~/Library/Logs"; return 1; }; sleep 0.1; done
  sleep 1; agent_runs "$1" || { note "it ended at once; its log is in ~/Library/Logs"; return 1; }
}
agent_undo() { agent_stop "$1" && file_undo "$2" "Library/LaunchAgents/$1.plist"; }
