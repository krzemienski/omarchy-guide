# What the bar, monitor and themes parts of a Mac share: Stats, the system monitor in the menu bar.
# Its settings are in the domain eu.exelban.Stats, with names from its source: MODULE_state, MODULE_widget, MODULE_WIDGET_color.
# shellcheck shell=bash disable=SC2154

stats=eu.exelban.Stats
stat_step() { step "$1" value "stats-$2" "$3" pref $stats "$2"; } # LABEL NAME "TYPE VALUE"

stats_colours() { # in the colours of the theme that is on, or that this run switches to
  local theme palette accent second
  theme=${SETUP_THEME:-$(sed -n 's/^value=//p' "${XDG_STATE_HOME:-$HOME/.local/state}/hyper-themes/active.system" 2>/dev/null)}
  palette=$here/share/hyper-themes/palettes/${theme:-hyper-black}.toml
  [[ -f $palette ]] || palette=$here/share/hyper-themes/palettes/hyper-black.toml
  accent=$(sed -n 's/^accent = "\(.*\)"/\1/p' "$palette"); second=$(sed -n 's/^second = "\(.*\)"/\1/p' "$palette")
  stat_step "Stats: processor in the theme's colour" CPU_mini_color "string custom:$accent"
  stat_step "Stats: memory in the theme's colour" RAM_mini_color "string custom:$accent"
  stat_step "Stats: disk in the theme's colour" Disk_mini_color "string custom:$accent"
  stat_step "Stats: download in the theme's colour" Network_speed_downloadColor "string custom:$accent"
  stat_step "Stats: upload in its second colour" Network_speed_uploadColor "string custom:$second"
}
stats_again() { # it reads its settings when it starts
  [[ $mode == apply && -n ${stats_changed:-} ]] || return 0
  local n=0
  killall Stats 2>/dev/null
  while pgrep -x Stats >/dev/null && ((n < 50)); do n=$((n + 1)); sleep 0.1; done # `open` would only find the one that ends
  open -g -a Stats 2>/dev/null || { note "Stats did not start; open it by hand"; return 0; }
  note "Stats has started. If it does not show: System Settings, Menu Bar, allow Stats. In its own settings, switch on Start at login."
}
