# The bar button that keeps the screen and the system awake.
# shellcheck shell=bash
plugin=nick.keep-awake
plugin_dir=$HOME/.config/omarchy/plugins/$plugin
shell_json=$HOME/.config/omarchy/shell.json

on_bar() { jq -e --arg id "$plugin" '[.bar.layout[]?[]? | .id?] | index($id) != null' "$shell_json"; }
stay_awake() { [[ -f $HOME/.local/state/omarchy/indicators/stay-awake ]]; }
sleep_blocked() { systemd-inhibit --list --no-pager --no-legend | grep -qE '^Keep Awake .* sleep '; }

setup_keep_awake() {
  if diff -rq "$KIT/plugin/$plugin" "$plugin_dir" >/dev/null 2>&1; then ok "plugin"; else
    omarchy plugin validate "$KIT/plugin/$plugin" >/dev/null || return 1
    mkdir -p "$plugin_dir" && cp -rT "$KIT/plugin/$plugin" "$plugin_dir" || return 1
    changed "plugin"
  fi
  if on_bar >/dev/null; then ok "on the bar"; else
    [[ -e $STATE_DIR/before/shell.json ]] || cp "$shell_json" "$STATE_DIR/before/shell.json"
    for _ in {1..15}; do omarchy bar put "$plugin" --section right >/dev/null 2>&1 && break; sleep 1; done # the shell needs a moment to see it
    on_bar >/dev/null || return 1
    changed "on the bar"
  fi
  if [[ -e $STATE_DIR/keep-awake-started ]]; then ok "on or off is your choice"; else
    omarchy toggle idle stay-awake >/dev/null && touch "$STATE_DIR/keep-awake-started" || return 1
    changed "turned on, this once"
  fi
  # A running shell does not see files added to a folder it knows; it does after a restart.
  stay_awake || return 0
  for _ in {1..8}; do sleep_blocked && return; sleep 1; done
  if [[ $(omarchy-shell lock isLocked 2>/dev/null) == false ]]; then omarchy restart shell; sleep 5; fi
  sleep_blocked || skipped "the block on sleep starts after: omarchy restart shell"
}
verify_keep_awake() {
  check "plugin" diff -rq "$KIT/plugin/$plugin" "$plugin_dir"
  check "on the bar" on_bar
  if stay_awake; then check "on: sleep is blocked" sleep_blocked
  else check "off: sleep is not blocked" refused sleep_blocked; fi
}
remove_keep_awake() {
  omarchy toggle idle allow-idle >/dev/null
  if [[ -d $plugin_dir ]]; then omarchy plugin remove "$plugin" --yes && changed "plugin removed"; fi
  rm -f "$STATE_DIR/keep-awake-started" "$STATE_DIR/before/shell.json"
}
