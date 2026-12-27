about="dictation with Superwhisper: hold Ctrl+D to talk, Ctrl+Shift+D to start and stop"
recommended=yes
# Omarchy brings Superwhisper; its account and models are set up in its own window.
backend_has() { [[ $(omarchy default dictation 2>/dev/null) == superwhisper ]] && systemctl --user is-enabled -q superwhisper; }
backend_do() { omarchy install dictation superwhisper --background; }
key_has() { [[ $(superwhisper shortcuts show 2>/dev/null | jq -r --arg k "$1" '.shortcuts[$k]') == "$2" ]]; }
key_do() { remember_was "superwhisper-$1" "$(superwhisper shortcuts show | jq -r --arg k "$1" '.shortcuts[$k]')"; superwhisper shortcuts set "$1" "$2" >/dev/null; }
key_undo() { local was; was=$(the_was "superwhisper-$1"); [[ -z $was ]] || superwhisper shortcuts set "$1" "$was" >/dev/null; }
steps() {
  step "Superwhisper is Omarchy's dictation" backend
  step "start and stop: Ctrl+Shift+D" key toggle "Ctrl+Shift+D"
  step "hold to talk: Ctrl+D" key hold "Ctrl+D"
}
