about="Omarchy's keys on Cmd: app switcher, tiling, Spaces, carrying a window along, and trackpad swipes"
recommended=yes
# Two tools do what macOS cannot: Karabiner-Elements gives keys another meaning, WhichSpace carries a window to
# another Space. Both need a permission that only you can give. Without it the settings of macOS still apply.

karabiner_state() { # what Karabiner still waits for, from its own command
  local cli=${SETUP_APPS:-/Applications}/Karabiner-Elements.app/Contents/Helpers/karabiner_cli
  [[ -x $cli ]] && within 5 "$cli" --show-settings-window-guidance 2>/dev/null | jq -r '.current_setup // empty' 2>/dev/null
}
override="System Settings, Privacy & Security, System & App Protection Override"
granted_has() {
  case $(karabiner_state) in
  none) return 0 ;;
  services) waits="switch its two background items on under System Settings, General, Login Items & Extensions" ;;
  accessibility | input_monitoring) waits="allow it under $override" ;;
  driver_extension) waits="allow its driver under System Settings, General, Login Items & Extensions, Driver Extensions" ;;
  *) waits="open Karabiner-Elements once and follow its steps; its permission is under $override" ;;
  esac
  return 1
}
granted_do() {
  note "macOS will now ask you to let Karabiner-Elements control this Mac. It reads and changes every key, so it needs"
  note "that; its source is open. WhichSpace needs the same to move windows. Both are under:"
  note "$override. If one is not listed, add it with +."
  open -g -a Karabiner-Elements 2>/dev/null; open -g -a WhichSpace 2>/dev/null
  return 1 # it is done when Karabiner says so
}

steps() {
  local n code relogin=""
  step "Karabiner-Elements and WhichSpace" packages desktop
  [[ $mode == remove ]] || step "Karabiner-Elements has its permissions" granted
  step "the keys, with Cmd in the place of Super" karabiner mac/karabiner-rules.json
  n=0; for code in 18 19 20 21 23 22 26 28 25; do
    n=$((n + 1)); step "Ctrl+$n goes to desktop $n" value "hotkey-$((117 + n))" "$(key_combo $((48 + n)) $code 262144)" hotkey $((117 + n))
  done
  n=0; for code in 18 19 20 21; do # Cmd+Ctrl+Option: 1048576 + 262144 + 524288
    n=$((n + 1)); step "Cmd+Ctrl+Option+$n tiles to a quarter" value "hotkey-$((243 + n))" "$(key_combo $((48 + n)) $code 1835008)" hotkey $((243 + n))
  done
  step "Spaces keep their order" value dock-mru "bool false" pref com.apple.dock mru-spaces
  step "the page follows the fingers" value scroll-direction "bool true" pref NSGlobalDomain com.apple.swipescrolldirection
  for n in com.apple.AppleMultitouchTrackpad com.apple.driver.AppleBluetoothMultitouch.trackpad; do
    step "three fingers sideways change Space (${n##*.})" value "$n-sideways" "integer 2" pref $n TrackpadThreeFingerHorizSwipeGesture
    step "three fingers up open Mission Control (${n##*.})" value "$n-up" "integer 2" pref $n TrackpadThreeFingerVertSwipeGesture
  done
  [[ $mode != apply || -z $relogin ]] || note "Log out and in once: macOS takes new shortcuts and gestures over at login."
  if [[ $mode == check || $mode == apply ]]; then
    note "Karabiner-Elements $(app_version Karabiner-Elements || echo "is not there"), WhichSpace $(app_version WhichSpace || echo "is not there"). Both update themselves."
    note "By hand, once: open Mission Control and add as many desktops as you want to use. macOS has no command for it."
  fi
}
