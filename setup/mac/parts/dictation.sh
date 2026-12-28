about="dictation with Superwhisper: hold Ctrl+D to talk, Ctrl+Shift+D to start and stop"
recommended=yes
# Its account and models are set up in its own window. On a Mac the two keys are too: it has no command for them.
steps() {
  step "Superwhisper" packages dictation
  [[ $mode != remove ]] || return 0
  skip "the two keys, once by hand: in Superwhisper, Settings, Shortcuts, set Push to Talk to Ctrl+D and Toggle Recording to Ctrl+Shift+D. No script can set or check them"
  note "In a terminal Ctrl+D then no longer closes the shell; type exit."
}
