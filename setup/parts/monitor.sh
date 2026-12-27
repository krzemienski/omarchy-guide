about="processor, memory, network, disk, sensors and battery in the bar, with details on hover"
recommended=yes
id=gnomeways.system-monitor

monitor_has() { diff -rq -x __pycache__ "$here/share/system-monitor/plugin" "$HOME/.config/omarchy/plugins/$id" >/dev/null 2>&1 && jq -e --arg id "$id" 'any(.. | objects; .id? == $id)' "$HOME/.config/omarchy/shell.json" >/dev/null; }
monitor_there() { [[ -d $HOME/.config/omarchy/plugins/$id ]]; }
monitor_do() { "$here/share/system-monitor/install.sh"; }
monitor_undo() { "$here/share/system-monitor/install.sh" --uninstall; }

steps() { step "system monitor on the bar" monitor; }
