about="the bar: 12-hour clock with five cities, solid background, battery in percent, larger text"
recommended=yes
# WIDGET KEY JSON. Omarchy's own command makes the change, so a running bar follows at once.
value() { local v; v=$(omarchy bar get "$1" "$2" 2>/dev/null) && [[ -n $v ]] || return 0; jq -cS . <<<"$v" 2>/dev/null || jq -cR . <<<"$v"; } # as JSON, empty when not set
bar_has() { [[ $(value "$1" "$2") == "$(jq -cS . <<<"$3")" ]]; }
bar_do() {
  local key=$state/bar/$1.$2; mkdir -p "$state/bar"
  [[ -e $key ]] || value "$1" "$2" >"$key"
  omarchy bar set "$1" "$2" "$3" --json >/dev/null
}
bar_undo() {
  local key=$state/bar/$1.$2; [[ -e $key ]] || return 0
  # Omarchy has no command to unset a value; null counts as not set.
  if bar_has "$@"; then omarchy bar set "$1" "$2" "$(if [[ -s $key ]]; then cat "$key"; else echo null; fi)" --json >/dev/null; fi
  rm -f "$key"
}
background_has() { [[ $(omarchy bar background) == "$1" ]]; }
background_do() { mkdir -p "$state/bar"; [[ -e $state/bar/background ]] || omarchy bar background >"$state/bar/background"; omarchy bar background "$1" >/dev/null; }
background_undo() { [[ ! -s $state/bar/background ]] || { omarchy bar background "$(<"$state/bar/background")" >/dev/null; rm -f "$state/bar/background"; }; }

steps() {
  step "solid background" background opaque
  step "12-hour clock" bar omarchy.clock format '"dddd h:mm AP"'
  step "clocks for New York, UTC, Dubai, Tokyo and Los Angeles" bar omarchy.elsewhen cities "$(<"$here/setup/files/omarchy/cities.json")"
  step "battery in percent" bar omarchy.power showPercentage true
  step "text size 14" file omarchy/shell.toml .config/omarchy/shell.toml
}
