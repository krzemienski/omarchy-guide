about="the bar: 12-hour clock with five cities, solid background, battery in percent"
recommended=yes
# Omarchy's own command makes the change, so a running bar follows at once. Values are JSON.
bar_get() {
  local v file=$HOME/.config/omarchy/shell.json; [[ ! -s $file ]] || jq empty "$file" 2>/dev/null || return 1 # unreadable is not empty
  v=$(omarchy bar get "$1" "$2" 2>/dev/null) && [[ -n $v && $v != null ]] || return 0; jq -cS . <<<"$v" 2>/dev/null || jq -cR . <<<"$v"
}
bar_set() { omarchy bar set "$2" "$3" "${1:-null}" --json >/dev/null; } # there is no command to unset one; null counts as not set
background_get() { omarchy bar background; }
background_set() { [[ -z $1 ]] || omarchy bar background "$1" >/dev/null; }
clock_get() { gsettings get org.gnome.desktop.interface clock-format 2>/dev/null | tr -d "'"; }
clock_set() { if [[ -n $1 ]]; then gsettings set org.gnome.desktop.interface clock-format "$1"; else gsettings reset org.gnome.desktop.interface clock-format; fi; }

steps() {
  step "solid background" value bar-background opaque background
  step "12-hour clock" value bar-clock '"dddd h:mm AP"' bar omarchy.clock format
  step "12-hour clock in programs too" value clock-format 12h clock
  step "clocks for New York, UTC, Dubai, Tokyo and Los Angeles" value bar-cities "$(jq -cS . "$here/setup/files/omarchy/cities.json")" bar omarchy.elsewhen cities
  step "battery in percent" value bar-battery true bar omarchy.power showPercentage
}
