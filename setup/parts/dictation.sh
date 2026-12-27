about="dictation with Superwhisper: hold Ctrl+D to talk, Ctrl+Shift+D to start and stop"
recommended=yes
# Omarchy brings Superwhisper; its account and models are set up in its own window.
backend_has() { [[ $(omarchy default dictation 2>/dev/null) == superwhisper ]] && systemctl --user is-enabled -q superwhisper; }
backend_do() { omarchy install dictation superwhisper --background; }
key_has() { [[ $(superwhisper shortcuts show 2>/dev/null | jq -r --arg k "$1" '.shortcuts[$k]') == "$2" ]]; }
key_do() { remember_was "superwhisper-$1" "$(superwhisper shortcuts show | jq -r --arg k "$1" '.shortcuts[$k]')"; superwhisper shortcuts set "$1" "$2" >/dev/null; }
key_undo() { # no key at all is a value too
  [[ -e $state/was/superwhisper-$1 ]] || return 0
  if key_has "$@"; then superwhisper shortcuts set "$1" "$(the_was "superwhisper-$1")" >/dev/null; else note "you changed $1 since, left alone"; the_was "superwhisper-$1" >/dev/null; fi
}
steps() {
  step "Superwhisper is Omarchy's dictation" backend
  step "start and stop: Ctrl+Shift+D" key toggle "Ctrl+Shift+D"
  step "hold to talk: Ctrl+D" key hold "Ctrl+D"
}
