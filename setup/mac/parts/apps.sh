about="Chrome as the browser"
recommended=yes

chrome=com.google.chrome
browser_get() { # the program for https links, or nothing when none was ever chosen: then it is Safari
  local file=$HOME/Library/Preferences/com.apple.LaunchServices/com.apple.launchservices.secure.plist
  [[ -e $file ]] || return 0
  plutil -extract LSHandlers json -o - "$file" 2>/dev/null | jq -r 'map(select(.LSHandlerURLScheme? == "https") | .LSHandlerRoleAll // empty) | last // empty | ascii_downcase'
}
browser_set() { # macOS asks before it changes this, and lets only the browser itself ask
  if [[ $1 != "$chrome" ]]; then
    waits="your earlier browser was ${1:-Safari}; choose it under System Settings, Desktop & Dock, Default web browser. macOS has no command for that"
  elif pgrep -xq "Google Chrome"; then waits="close Chrome, then run this part again: it only asks while it starts"
  else
    waits="accept the dialog of macOS that asks about your default browser"
    start_app -a "Google Chrome" --args --make-default-browser
  fi
}

steps() {
  step "Google Chrome" packages apps
  step "Chrome is the default browser" value browser "$chrome" browser
}
