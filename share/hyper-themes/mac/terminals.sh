# Terminals that only the Mac installer looks after: kitty, iTerm2 and the Terminal of macOS. And the agents that
# have a theme of their own in agents/, which share/hyper-black/agents/install.sh puts in place.
# shellcheck shell=bash disable=SC2086,SC2154  # shared with install.sh

APPS=${SETUP_APPS:-/Applications}
KITTY_DIR=${KITTY_CONFIG_DIRECTORY:-${XDG_CONFIG_HOME:-$HOME/.config}/kitty}
ITERM_DIR="$HOME/Library/Application Support/iTerm2/DynamicProfiles"
AGENTS="opencode codex qwen hermes aider"

mac_present() { # component
  case $1 in
  kitty) have kitty || [ -d "$APPS/kitty.app" ] ;;
  iterm2) [ -d "$APPS/iTerm.app" ] ;;
  terminal) [ -d "${SETUP_SYSTEM_APPS:-/System/Applications/Utilities}/Terminal.app" ] ;;
  opencode) have opencode || [ -d "${XDG_CONFIG_HOME:-$HOME/.config}/opencode" ] ;;
  codex) have codex || [ -d "${CODEX_HOME:-$HOME/.codex}" ] ;;
  qwen) have qwen || [ -d "$HOME/.qwen" ] ;;
  hermes) [ -f "${HERMES_HOME:-$HOME/.hermes}/config.yaml" ] ;; # not before its first start: it has no settings then
  aider) have yq && { have aider || [ -f "$HOME/.aider.conf.yml" ]; } ;; # its settings are YAML, and yq edits them
  *) return 1 ;;
  esac
}

# ---- kitty: one include line at the end of kitty.conf, where it wins ----

kitty_line() { grep -E '^include themes/hyper-[a-z]+\.conf$' "$KITTY_DIR/kitty.conf" 2>/dev/null | tail -n 1; }
kitty_rewrite() { # line, or nothing: ours out, and the new one at the end
  local conf=$KITTY_DIR/kitty.conf
  backup_file kitty "$conf" || return 1
  mkdir -p "$KITTY_DIR"
  { [ ! -f "$conf" ] || awk '!/^include themes\/hyper-[a-z]+\.conf$/' "$conf"; [ -z "$1" ] || echo "$1"; } >"$TMP/kitty.conf" && cat "$TMP/kitty.conf" >"$conf"
}
kitty_reload() { pkill -USR1 -x kitty 2>/dev/null; return 0; }
kitty_install() { copy_file kitty "$HERE/omarchy/$1/kitty.conf" "$KITTY_DIR/themes/$1.conf"; }
kitty_activate() { # theme
  local want="include themes/$1.conf"
  if [ "$(kitty_line)" = "$want" ]; then say kitty "$1 is already on"; return 0; fi
  if [ $DRY -eq 1 ]; then would kitty "add \"$want\" to $(tilde "$KITTY_DIR/kitty.conf")"; return 0; fi
  kitty_rewrite "$want" || { fail kitty "could not write $(tilde "$KITTY_DIR/kitty.conf")"; return 1; }
  kitty_reload
  say kitty "$want in $(tilde "$KITTY_DIR/kitty.conf")"
}
kitty_restore() { # themes
  local now
  now=$(kitty_line)
  now=${now#include themes/}
  [ -n "$now" ] && in_list "${now%.conf}" "$1" || return 0
  if [ $DRY -eq 1 ]; then would kitty "take the include line out of $(tilde "$KITTY_DIR/kitty.conf")"; return 0; fi
  kitty_rewrite "" && kitty_reload && say kitty "the include line is out of $(tilde "$KITTY_DIR/kitty.conf")"
}

# ---- iTerm2: it reads the folder by itself ----

iterm2_install() { copy_file iterm2 "$HERE/iterm2/$1.json" "$ITERM_DIR/hyper-themes-$1.json"; }
iterm2_activate() { say iterm2 "choose it once by hand: Settings, Profiles, $(vscode_label "$1"), Other Actions, Set as Default"; }

# ---- Terminal of macOS ----

T_KEYS="Default Startup" # "... Window Settings": the profile for new windows, and for the first one
terminal_has() { defaults export com.apple.Terminal - 2>/dev/null | plutil -extract "Window Settings.$1" xml1 -o /dev/null - >/dev/null 2>&1; } # title
terminal_sum() { defaults export com.apple.Terminal - 2>/dev/null | plutil -extract "Window Settings.$1" xml1 -o - - 2>/dev/null | cksum; } # title
terminal_now() { defaults read com.apple.Terminal "$1 Window Settings" 2>/dev/null; } # Default|Startup
terminal_put() { # Default|Startup title, or nothing
  if [ -n "$2" ]; then defaults write com.apple.Terminal "$1 Window Settings" -string "$2"
  elif [ -n "$(terminal_now "$1")" ]; then defaults delete com.apple.Terminal "$1 Window Settings"; fi
}
terminal_activate() { # theme
  local title key prior imported n=0 f=$TMP/state.terminal
  title=$(vscode_label "$1")
  if terminal_has "$title" && [ "$(terminal_now Default)" = "$title" ] && [ "$(terminal_now Startup)" = "$title" ]; then
    say terminal "\"$title\" is already the default profile"
    return 0
  fi
  if [ $DRY -eq 1 ]; then would terminal "import the profile \"$title\" and make it the default"; return 0; fi
  imported=$(state_get terminal imported)
  if ! terminal_has "$title"; then # opening the file again would make a second one, "Hyper Black 1"
    cp "$HERE/terminal/$1.terminal" "$TMP/$title.terminal" # macOS 27 names a profile after its file, not after the name in it
    { perl -e 'alarm 20; exec @ARGV' open "$TMP/$title.terminal" </dev/null; } 2>/dev/null # it waits for as long as Terminal hangs in its start
    while ! terminal_has "$title"; do
      n=$((n + 1))
      [ $n -le 20 ] || { fail terminal "macOS did not import $(tilde "$HERE/terminal/$1.terminal"); run this again while Terminal is open"; return 1; }
      sleep 0.5
    done
    imported="$imported|$title|"
  fi
  printf 'value=%s\nimported=%s\n' "$title" "$imported" >"$f"
  grep '^sum_' "$STATE_DIR/active.terminal" 2>/dev/null | grep -v "^sum_$title=" >>"$f"
  prior=$(state_get terminal "sum_$title")
  case $(state_get terminal imported) in *"|$title|"*) ;; *) prior="" ;; esac
  case $imported in *"|$title|"*) echo "sum_$title=${prior:-$(terminal_sum "$title")}" >>"$f" ;; esac
  for key in $T_KEYS; do
    prior=$(terminal_now "$key")
    [ -z "$prior" ] || [ "$prior" != "$(state_get terminal value)" ] || prior=$(state_get terminal "prior_$key")
    printf 'prior_%s=%s\n' "$key" "$prior" >>"$f"
  done
  state_put terminal "$f"
  for key in $T_KEYS; do terminal_put "$key" "$title"; done
  say terminal "\"$title\" is the default profile; new windows show it"
}
terminal_restore() { # titles, one on a line
  local value key title all=$TMP/terminal.plist left changed=0
  value=$(state_get terminal value)
  [ -n "$value" ] && in_list_labels "$value" "$1" || return 0
  if [ $DRY -eq 1 ]; then would terminal "put the earlier default profile back"; return 0; fi
  for key in $T_KEYS; do
    if [ "$(terminal_now "$key")" = "$value" ]; then terminal_put "$key" "$(state_get terminal "prior_$key")"
    else say terminal "you chose another profile since; leaving it"; fi
  done
  # The profiles that were imported go as well.
  left=$(state_get terminal imported)
  defaults export com.apple.Terminal - >"$all" 2>/dev/null
  while IFS= read -r title; do
    case $left in
    *"|$title|"*)
      if [ "$(terminal_sum "$title")" != "$(state_get terminal "sum_$title")" ]; then
        ! terminal_has "$title" || say terminal "you changed the profile \"$title\" since, so it stays"
      else plutil -remove "Window Settings.$title" "$all" >/dev/null 2>&1 && changed=1; fi
      ;;
    esac
  done <<EOF
$1
EOF
  [ $changed -eq 0 ] || defaults import com.apple.Terminal - <"$all"
  state_drop terminal
  say terminal "the earlier default profile is back. If Terminal is open, it may write its own list again when it closes"
}

# ---- the agents ----

agent_kit() { # agents theme [options]
  local agent=$1 theme=$2
  shift 2
  [ $DRY -eq 1 ] && set -- "$@" --dry-run
  "${BASH:-/bin/bash}" "$HERE/../hyper-black/agents/install.sh" --theme "$theme" --only "$agent" "$@" >"$TMP/agent.log" 2>&1 || FAILED=1
  grep -vE '^$|^No setting was changed|to activate:|^dry run' "$TMP/agent.log" | sed 's/^/  /'
}
