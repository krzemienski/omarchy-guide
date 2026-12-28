# macOS itself in the colours of a theme. install.sh loads this on a Mac; it runs only when `system` is named.
# Dark mode goes through System Events, everything else through `defaults`. No private calls, no other permission.
# shellcheck shell=bash disable=SC2034,SC2086,SC2154  # shared with install.sh

SYSTEM_KEYS="AppleInterfaceStyleSwitchesAutomatically AppleInterfaceStyle AppleAccentColor AppleAquaColorVariant AppleHighlightColor AppleIconAppearanceTintColor AppleIconAppearanceCustomTintColor AppleIconAppearanceTheme"

palette_value() { # theme name -> its value
  sed -n "s/^$2[[:space:]]*=[[:space:]]*\"\{0,1\}\([^\"]*\)\"\{0,1\}[[:space:]]*\$/\1/p" "$HERE/palettes/$1.toml" | head -n 1
}
rgb_of() { # "#RRGGBB" -> "0.1 0.2 0.3"
  local h=${1#\#}
  LC_ALL=C awk -v r=$((16#${h:0:2})) -v g=$((16#${h:2:2})) -v b=$((16#${h:4:2})) 'BEGIN { printf "%.6f %.6f %.6f", r / 255, g / 255, b / 255 }'
}

system_get() { # key -> "TYPE VALUE", nothing when it is not set; fails when macOS gives no answer
  local kind now
  kind=$(LC_ALL=C defaults read-type NSGlobalDomain "$1" 2>&1) || {
    # macOS 27 has the first two messages, earlier ones the last.
    case $kind in *"Could not find key"* | *"Domain '"*"' not found"* | *"does not exist"*) return 0 ;; esac
    return 1
  }
  now=$(defaults read NSGlobalDomain "$1") || return 1
  kind=${kind##* }
  if [ "$kind" = boolean ]; then
    if [ "$now" = 1 ]; then echo "bool true"; else echo "bool false"; fi
  else echo "$kind $now"; fi
}
system_put() { # key "TYPE VALUE", or nothing to unset it
  [ "$(system_get "$1")" = "$2" ] && return 0
  case $1 in
  AppleInterfaceStyle) # live only this way; macOS asks once whether this terminal may do it
    if [ "$2" = "string Dark" ]; then set -- "$1" "$2" true; else set -- "$1" "$2" false; fi
    osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $3" >/dev/null 2>&1
    ;;
  *) if [ -n "$2" ]; then defaults write NSGlobalDomain "$1" "-${2%% *}" "${2#* }"; else defaults delete NSGlobalDomain "$1"; fi ;;
  esac
}
system_wants() { # theme key -> what the theme sets it to
  local accent
  case $2 in
  AppleInterfaceStyleSwitchesAutomatically) ;;
  AppleInterfaceStyle) echo "string Dark" ;;
  AppleAccentColor) echo "integer $(palette_value "$1" mac_accent)" ;;
  AppleAquaColorVariant) if [ "$(palette_value "$1" mac_accent)" = -1 ]; then echo "integer 6"; else echo "integer 1"; fi ;;
  AppleHighlightColor) echo "string $(rgb_of "$(palette_value "$1" selection)") Other" ;;
  AppleIconAppearanceTintColor) echo "string Other" ;;
  AppleIconAppearanceCustomTintColor) echo "string $(rgb_of "$(palette_value "$1" accent)") 1.000000" ;;
  AppleIconAppearanceTheme) echo "string TintedDark" ;;
  esac
}
system_tell() { # running programs take the colours over, as far as macOS lets them
  local n
  for n in AppleColorPreferencesChangedNotification AppleAquaColorVariantChanged; do
    osascript -l JavaScript -e "ObjC.import('Foundation'); \$.NSDistributedNotificationCenter.defaultCenter.postNotificationNameObjectUserInfoDeliverImmediately('$n', \$(), \$(), true)" >/dev/null 2>&1
  done
  killall Dock >/dev/null 2>&1 # not Finder: that would break off a copy that is running
  say system "folders, icons and some open programs may need a restart or a new login to show the colours"
}

system_activate() { # theme
  local key now want prior f=$TMP/state.system bad=""
  if [ "$(state_get system value)" = "$1" ]; then
    for key in $SYSTEM_KEYS; do [ "$(system_get "$key")" = "$(system_wants "$1" "$key")" ] || bad=1; done
    if [ -z "$bad" ]; then say system "already in the colours of $1"; return 0; fi
    bad=""
  fi
  if [ $DRY -eq 1 ]; then
    would system "set dark mode, accent, highlight and folder colours for $1"
    return 0
  fi
  have defaults && have osascript || {
    fail system "defaults and osascript were not found"
    return 1
  }
  say system "macOS may ask whether this terminal may control System Events: that is for dark mode"
  # What was there before the first of our themes is written down first, all of it at once.
  echo "value=$1" >"$f"
  for key in $SYSTEM_KEYS; do
    now=$(system_get "$key") || {
      fail system "no answer about $key, so nothing was changed"
      return 1
    }
    prior=$now
    # still as our last theme set it: then what counts is what was there before that
    if [ -f "$STATE_DIR/active.system" ] && [ "$now" = "$(state_get system "set_$key")" ]; then prior=$(state_get system "prior_$key"); fi
    printf 'prior_%s=%s\nset_%s=%s\n' "$key" "$prior" "$key" "$(system_wants "$1" "$key")" >>"$f"
  done
  state_put system "$f"
  for key in $SYSTEM_KEYS; do
    want=$(system_wants "$1" "$key")
    system_put "$key" "$want" && [ "$(system_get "$key")" = "$want" ] || bad="$bad $key"
  done
  system_tell
  if [ -n "$bad" ]; then
    fail system "macOS did not take over:$bad"
    case $bad in *AppleInterfaceStyle*) warn system "for dark mode, allow this terminal under System Settings, Privacy & Security, Automation" ;; esac
    return 1
  fi
  say system "dark, with the colours of $1"
}

system_restore() { # themes
  local key now changed="" bad=""
  in_list "$(state_get system value)" "$1" || return 0
  if [ $DRY -eq 1 ]; then
    would system "put your earlier colours back"
    return 0
  fi
  for key in $SYSTEM_KEYS; do
    now=$(system_get "$key") || { bad="$bad $key"; continue; }
    if [ "$now" != "$(state_get system "set_$key")" ]; then
      [ "$now" = "$(state_get system "prior_$key")" ] || changed="$changed $key"
      continue
    fi
    system_put "$key" "$(state_get system "prior_$key")" && [ "$(system_get "$key")" = "$(state_get system "prior_$key")" ] || bad="$bad $key"
  done
  system_tell
  [ -z "$changed" ] || say system "you changed these since, so they stay:$changed"
  if [ -n "$bad" ]; then
    fail system "could not put back:$bad; try again, or set them in System Settings, Appearance"
    return 1
  fi
  state_drop system
  say system "your earlier colours are back"
}
