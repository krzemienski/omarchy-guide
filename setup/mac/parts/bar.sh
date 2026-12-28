about="the menu bar: 12-hour clock with weekday, five cities, solid background, battery in percent"
recommended=yes

source "$here/setup/kinds/stats.sh"

steps() {
  local relogin="" stats_changed="" cities
  step "12-hour clock" value clock-24 "bool false" pref com.apple.menuextra.clock Show24Hour
  step "clock with AM and PM" value clock-ampm "bool true" pref com.apple.menuextra.clock ShowAMPM
  step "clock with the weekday" value clock-weekday "bool true" pref com.apple.menuextra.clock ShowDayOfWeek
  step "battery in percent" value battery-percent "bool true" pref host:com.apple.controlcenter BatteryShowPercentage
  step "solid background" value menubar-solid "bool true" pref NSGlobalDomain SLSMenuBarUseBlurredAppearance
  step "Stats, for the cities" packages monitor
  cities=$(jq -cj 'map({id: ("omarchy-guide-" + (.name | ascii_downcase | gsub(" "; "-"))), enabled: true, name: .name, format: "h:mm a", tz: .zone, calendar: "gregorian"})' "$here/setup/files/omarchy/cities.json" | base64 | tr -d '\n')
  stat_step "clocks for New York, UTC, Dubai, Tokyo and Los Angeles" Clock_list "data $cities"
  stat_step "the clocks are on" Clock_state "bool true"
  stats_again
  [[ $mode != apply || -z $relogin ]] || note "The solid background shows after you log out and in."
}
