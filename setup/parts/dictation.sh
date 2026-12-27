about="dictation with Superwhisper: hold Ctrl+D to talk, Ctrl+Shift+D to start and stop"
recommended=yes
# Omarchy brings Superwhisper; its account and models are set up in its own window.
backend_has() { [[ $(omarchy default dictation 2>/dev/null) == superwhisper ]] && systemctl --user is-enabled -q superwhisper; }
backend_do() { omarchy install dictation superwhisper --background; }
key_get() { superwhisper shortcuts show 2>/dev/null | jq -r --arg k "$1" '.shortcuts[$k] // ""'; }
key_set() { superwhisper shortcuts set "$2" "$1" >/dev/null; }
steps() {
  step "Superwhisper is Omarchy's dictation" backend
  step "start and stop: Ctrl+Shift+D" value superwhisper-toggle "Ctrl+Shift+D" key toggle
  step "hold to talk: Ctrl+D" value superwhisper-hold "Ctrl+D" key hold
}
