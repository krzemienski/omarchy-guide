import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.Commons as Commons

// Draws what ~/.config/hypr/gnome_apps.lua decides. Hyprland's own event
// stream carries the messages, so they arrive at once and in order.
Item {
  id: root

  property var shell: null
  property var manifest: null
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  readonly property string home: Quickshell.env("HOME")
  readonly property var appLibrary: shell ? shell.appLibrary : null
  readonly property bool opened: overview.opened

  // The shell's own ways in, such as `omarchy-shell shell toggle`, go through the same check as the Super key.
  function open(payload) { root.lua("o.gnome_apps.overview()") }
  function close() { overview.close() }

  Commons.Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  function toplevel(address) {
    var id = String(address).replace(/^0x/, "")
    var all = Hyprland.toplevels.values
    for (var i = 0; i < all.length; i++)
      if (String(all[i].address).replace(/^0x/, "") === id) return all[i]
    return null
  }

  property string flat: ""

  // False for a window too flat for a picture; see tell_flat in gnome_apps.lua.
  function drawable(top) {
    return flat !== "all" && flat.split(",").indexOf(String(top.address).replace(/^0x/, "")) < 0
  }

  function appId(top) {
    return top && top.wayland ? String(top.wayland.appId || "") : ""
  }

  function entryFor(id) {
    return id ? DesktopEntries.heuristicLookup(id) : null
  }

  function iconFor(id) {
    var entry = root.entryFor(id)
    // A program chooses its own id. One that looks like a path would be loaded as a file, and could hang the shell.
    var plain = /^[A-Za-z0-9][A-Za-z0-9._ -]*$/.test(id) ? id : "application-x-executable"
    var names = entry && entry.icon ? [String(entry.icon)] : [plain]
    if (id.indexOf("org.omarchy.") === 0) names.push(id.slice(12), "omarchy")
    return root.appLibrary ? root.appLibrary.iconSource(names) : Quickshell.iconPath(names[0], "application-x-executable")
  }

  function nameFor(id) {
    var entry = root.entryFor(id)
    if (entry && entry.name) return String(entry.name)
    var last = id.split(".").pop().replace(/[-_]+/g, " ")
    return last.charAt(0).toUpperCase() + last.slice(1)
  }

  function place(top) {
    var workspace = top ? top.workspace : null
    var name = workspace ? String(workspace.name) : ""
    if (name === "special:minimized") return catalog.t("minimized")
    if (name.indexOf("special") === 0) return catalog.t("scratchpad")
    return name ? catalog.t("workspace").arg(name) : ""
  }

  // Lua owns focusing: it waits for overlays to close and keeps the app order right.
  function lua(code) {
    Quickshell.execDetached(["hyprctl", "eval", code])
  }

  function focusWindow(top) {
    if (top) root.lua('o.gnome_apps.focus("0x' + String(top.address).replace(/^0x/, "").replace(/[^0-9a-f]/g, "") + '")')
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "configreloaded") {
        // The Lua side has just started afresh, so no switch is open any more.
        switcher.drop()
        return
      }
      if (event.name !== "custom" || String(event.data).indexOf("gnome-apps:") !== 0) return
      var parts = String(event.data).split(":")
      if (parts[1] === "flat") root.flat = parts[2]
      else if (parts[1] === "toggle") {
        if (overview.opened) overview.close()
        else overview.open()
      } else if (parts[1] === "close") overview.close()
      else if (parts[1] === "hide") switcher.hide(Number(parts[2]))
      else if (parts[1] === "show") switcher.show(Number(parts[2]), Number(parts[3]), Number(parts[4]), Number(parts[5]), parts[6], parts[7])
    }
  }

  Switcher { id: switcher; host: root }
  Overview { id: overview; host: root; strings: catalog }
}
