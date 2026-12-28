about="processor, memory, network, disk, sensors and battery in the menu bar, with details on a click"
recommended=yes
# Stats, https://github.com/exelban/stats. Bluetooth and the name of the Wi-Fi stay off: macOS wants your location for them.

source "$here/setup/kinds/stats.sh"

steps() {
  local stats_changed="" module
  step "Stats" packages monitor
  for module in CPU RAM Network Disk Battery Sensors; do stat_step "Stats: $module" ${module}_state "bool true"; done
  stats_colours
  stats_again
}
