import QtQuick
import Quickshell
import Quickshell.Io

// Omarchy's own stay-awake file is the only on/off state: this plugin, the mug in the bar and
// `omarchy toggle idle` all read and set the same one. It stops the screensaver and the lock. It
// does not stop sleep, so this service holds a block on that while the file is there. A service,
// not the button, because the bar is gone while the screen is locked.
Item {
  id: root

  property var shell: null
  property bool awake: false
  // Starts off with every shell start, so a closed lid on battery sleeps unless asked otherwise.
  property bool lidOverride: false

  readonly property string folder: Quickshell.env("HOME") + "/.local/state/omarchy/indicators"

  function toggle() { Quickshell.execDetached(["omarchy", "toggle", "idle", root.awake ? "allow-idle" : "stay-awake"]) }
  function toggleLid() { if (root.awake) root.lidOverride = !root.lidOverride }

  onAwakeChanged: if (!awake) lidOverride = false

  function look() { if (probe.running) again.restart(); else probe.running = true }
  Component.onCompleted: look()

  Process {
    id: probe
    command: ["bash", "-c", "mkdir -p \"$1\"; [[ -f $1/stay-awake ]] && echo yes || echo no", "look", root.folder]
    stdout: SplitParser { onRead: function(line) { root.awake = line.trim() === "yes" } }
    onExited: watcher.reload()
  }
  Timer { id: again; interval: 100; onTriggered: root.look() }
  FileView {
    id: watcher
    path: root.folder
    watchChanges: true
    printErrors: false
    onFileChanged: root.look()
  }

  // `cat` waits on a pipe from the shell. When the shell ends, even by force, the pipe closes and
  // the block goes with it.
  function block(what, why) {
    return ["systemd-inhibit", "--no-ask-password", "--mode=block", "--what=" + what,
      "--who=Keep Awake", "--why=" + why, "cat"]
  }
  Process {
    command: root.block("sleep", "Keep Awake is on in the bar")
    stdinEnabled: true
    running: root.awake
  }
  Process {
    command: root.block("handle-lid-switch", "Keep Awake is on with the lid closed")
    stdinEnabled: true
    running: root.awake && root.lidOverride
  }
}
