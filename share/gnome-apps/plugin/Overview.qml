import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// GNOME's overview: one workspace at a time with the next ones at its sides, all of them in small above it,
// and one search over apps, windows, files, settings and the web.
Item {
  id: root

  required property var host
  required property var strings

  property bool opened: false
  property string query: ""
  property int current: 0
  property var windows: []
  // The workspaces in order: { key, id, name, real, windows, spots, first }. `real` ones belong to this monitor.
  property var spaceList: []
  property var keyList: []
  property string shownKey: ""
  // Where the row of workspaces stands; follows the shown one.
  property real position: 0
  property string monitorName: ""
  property url wallpaper: ""
  // Set once the first layout stands, so that nothing flies in from a corner.
  property bool lively: false
  property bool dragging: false
  property string dropKey: ""
  property var files: []
  property var places: []
  // What the arrows and Return act on: { kind, value, row }, and { space } for windows and empty workspaces.
  property var items: []

  readonly property bool searching: query.trim() !== ""
  // The file search has answered, so the list no longer changes and the web row may be chosen.
  property bool settled: true
  property string held: ""
  readonly property int appCell: Math.round(130 * Style.fontScale)
  readonly property int resultWidth: Math.min(panel.width * 0.8, Math.round(980 * Style.fontScale))
  readonly property real shape: panel.height > 0 ? panel.width / panel.height : 1.6
  readonly property real cardHeight: Math.max(1, Math.min(stage.height, panel.width * 0.8 / shape))
  readonly property real cardWidth: cardHeight * shape
  readonly property real cardStep: cardWidth * 0.97 + Style.space(44)
  readonly property int columns: Math.max(1, Math.floor(resultWidth / appCell))

  function open() {
    if (opened) return
    if (host.appLibrary) host.appLibrary.refreshIcons()
    Hyprland.refreshToplevels()
    query = ""
    files = []
    current = 0
    held = ""
    settled = true
    lively = false
    dragging = false
    dropKey = ""
    going = ""
    unsure = false
    var focused = Hyprland.focusedWorkspace
    monitorName = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    shownKey = focused ? Model.spaceKey(focused.id, focused.name) : ""
    cameFrom = shownKey
    picture.running = true
    opened = true
    rebuild()
    changed.restart()
    settle.restart()
    Qt.callLater(function() { keys.forceActiveFocus() })
  }

  // Leaves for the workspace that is shown, as in GNOME, and for the window used last there. Without a window named,
  // Hyprland gives the focus back to the last one of all, and goes along to its workspace.
  property string cameFrom: ""
  function close() {
    var space = opened && shownKey !== cameFrom ? spaceOf(shownKey) : null, last = null
    if (space && space.id > 0) space.windows.forEach(function(top) {
      if (last === null || usedAt(top) < usedAt(last)) last = top
    })
    if (opened && goSoon.running) go(shownKey)
    leave()
    if (last) host.focusWindow(last)
  }
  function usedAt(top) {
    var info = top.lastIpcObject
    return info && info.focusHistoryID >= 0 ? info.focusHistoryID : 1e6
  }

  function leave() {
    if (!opened) return
    opened = false
    goSoon.stop()
    changed.stop()
    reread.stop()
    settle.stop()
    going = ""
    finder.running = false
    debounce.stop()
    items = []
    windows = []
    spaceList = []
    keyList = []
    if (host.shell && host.manifest) host.shell.hide(host.manifest.id)
  }

  function spaceOf(key) { return spaceList.find(function(space) { return space.key === key }) || null }
  function placeOf(key) { return keyList.indexOf(key) }
  function isMinimized(space) { return space.name === "special:minimized" }

  function nameOfSpace(space) {
    return space.id > 0 ? space.name : host.place({ workspace: { name: space.name } })
  }

  // See WindowTile: a picture of a flat window ends the shell. A host that does not name the flat ones gets
  // no pictures from a workspace that may hold some.
  function pictured(space) { return typeof host.drawable === "function" || space.windows.length <= 12 }

  function drawable(top) {
    var size = top.lastIpcObject ? top.lastIpcObject.size : null
    if (size && (size[0] < 40 || size[1] < 40)) return false
    return typeof host.drawable === "function" ? host.drawable(top) : !!size
  }

  // Windows just came or moved. Tiling may have pressed some flat, and their new sizes and workspaces are not known
  // yet, so no new picture of any window is asked for until they are.
  property bool unsure: false

  // A window's place on its monitor, in parts of the monitor.
  function areaOf(top) {
    var info = top.lastIpcObject || {}, at = info.at, size = info.size, monitor = top.monitor
    if (!at || !size || !monitor || !monitor.scale) return { x: 0.1, y: 0.1, w: 0.8, h: 0.8 }
    var turned = (monitor.lastIpcObject && monitor.lastIpcObject.transform || 0) % 2 === 1
    var wide = (turned ? monitor.height : monitor.width) / monitor.scale, high = (turned ? monitor.width : monitor.height) / monitor.scale
    return { x: (at[0] - monitor.x) / wide, y: (at[1] - monitor.y) / high, w: size[0] / wide, h: size[1] / high }
  }

  // The windows by workspace, each with its place on the card.
  function sortSpaces(all) {
    var focused = Hyprland.focusedWorkspace, used = [], by = {}
    all.forEach(function(top) {
      var key = top.workspace ? Model.spaceKey(top.workspace.id, top.workspace.name) : ""
      if (!by[key]) { by[key] = []; used.push(key) }
      by[key].push(top)
    })
    var known = Hyprland.workspaces.values.map(function(w) { return { id: w.id, name: w.name, monitor: w.monitor ? w.monitor.name : "" } })
    var edge = Style.space(34), label = Style.space(32)
    return Model.spaces(known, used, monitorName, focused ? focused.id : 1).map(function(space) {
      var tops = by[space.key] || []
      var places = Model.layout(tops.map(function(top) {
        var area = root.areaOf(top), size = top.lastIpcObject ? top.lastIpcObject.size : null
        var aspect = size && size[1] > 0 ? size[0] / size[1] : 1.6
        return { aspect: Math.max(0.6, Math.min(2.4, aspect)), cx: area.x + area.w / 2, cy: area.y + area.h / 2, high: area.h }
      }), root.cardWidth - 2 * edge, root.cardHeight - 2 * edge, Style.space(28), label, Math.min(0.88, 1.2 * tops.reduce(function(top, w) { return Math.max(top, root.areaOf(w).h) }, 0.3)))
      space.spots = {}
      space.windows = places.map(function(spot) {
        spot.x += edge
        spot.y += edge
        space.spots[String(tops[spot.i].address)] = spot
        return tops[spot.i]
      })
      // Windows that no longer fit on the card are still windows of this workspace.
      if (!places.length) space.windows = tops
      return space
    })
  }

  // --- Going to another workspace. The real one changes along, as in GNOME, so leaving ends where one looks.
  property string going: ""

  function go(key) {
    var space = spaceOf(key)
    if (space && space.id > 0) host.lua("hl.dispatch(hl.dsp.focus({ workspace = '" + space.id + "' }))")
  }

  function show(key, already) {
    if (key === shownKey || placeOf(key) < 0) return
    shownKey = key
    var space = spaceOf(key)
    if (already) goSoon.stop()
    else if (space.real) {
      going = key
      goSoon.restart()
      arrived.restart()
    }
  }

  // The window used last on a workspace.
  function favourite(space) {
    var best = space.first, rank = 1e9
    space.windows.forEach(function(top) {
      var spot = space.spots[String(top.address)], at = usedAt(top)
      if (spot && at < rank) { rank = at; best = spot.item }
    })
    return best
  }

  function visit(key, already) {
    var space = spaceOf(key)
    if (!space) return
    pointer.reset()
    show(key, already)
    current = favourite(space)
  }

  function step(delta) {
    if (searching || !keyList.length) return
    visit(keyList[Math.max(0, Math.min(keyList.length - 1, placeOf(shownKey) + delta))], false)
  }

  // A click on a workspace: shows it, or leaves for it when it is the shown one.
  function enter(key) {
    var space = spaceOf(key)
    if (!space) return
    if (key !== shownKey) return visit(key, false)
    if (!space.real) go(key)
    close()
  }

  function followFocus() {
    var focused = Hyprland.focusedWorkspace
    if (!opened || !focused) return
    var key = Model.spaceKey(focused.id, focused.name)
    if (going !== "" && going !== key) return
    going = ""
    if (key === shownKey) return
    if (searching) return show(key, true) // the highlight stays on the results
    rebuild()
    visit(key, true)
  }

  onShownKeyChanged: slide()
  function slide() { if (placeOf(shownKey) >= 0) position = placeOf(shownKey) }
  Behavior on position {
    id: sliding
    enabled: root.lively
    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
  }

  Timer { id: goSoon; interval: 60; onTriggered: root.go(root.shownKey) }
  // In case the workspace was never reached.
  Timer { id: arrived; interval: 700; onTriggered: { root.going = ""; root.followFocus() } }
  Timer { id: settle; interval: 200; onTriggered: root.lively = true }

  Connections {
    target: Hyprland
    enabled: root.opened
    function onFocusedWorkspaceChanged() { Qt.callLater(root.followFocus) }
    function onRawEvent(event) {
      if (!/^(open|close|move|createw|destroyw|fullscreen|changefloating)/.test(event.name)) return
      root.unsure = true
      changed.restart()
    }
  }
  Timer {
    id: changed
    interval: 40
    onTriggered: { Hyprland.refreshToplevels(); reread.late = false; reread.restart() }
  }
  // Hyprland's answer has no signal of its own; a busy machine gets a second look.
  Timer {
    id: reread
    property bool late: false
    interval: late ? 300 : 60
    onTriggered: { root.rebuild(); if (!late) { late = true; restart() } else root.unsure = false }
  }

  // --- Moving and closing windows.
  function endDrag() { dragging = false; dropKey = "" }

  function keyAt(item, x, y, from) {
    var key = strip.visible ? strip.keyAt(item, x, y) : ""
    for (var i = 0; !key && i < cards.count; i++) {
      var card = cards.itemAt(i)
      if (card && card.visible && card.contains(card.mapFromItem(item, x, y))) key = card.key
    }
    var space = spaceOf(key)
    return key !== from && space && space.id > 0 ? key : ""
  }

  function selector(top) { return "address:0x" + String(top.address).replace(/^0x/, "").replace(/[^0-9a-f]/g, "") }

  function drop(top, key) {
    dragging = false
    dropKey = ""
    var space = spaceOf(key)
    if (!space) return
    unsure = true
    changed.restart() // also ends the doubt when the window does not move
    host.lua("hl.dispatch(hl.dsp.window.move({ workspace = '" + space.id + "', follow = false, window = '" + selector(top) + "' }))")
  }

  function closeWindow(top) {
    host.lua("hl.dispatch(hl.dsp.window.close({ window = '" + selector(top) + "' }))")
  }

  // The desktop picture. A theme can put another file under the same name, so the date is part of the address.
  Process {
    id: picture
    command: ["bash", "-c", 'f=$(readlink -f -- "$1") && printf "%s\n%s" "$(stat -c %Y -- "$f")" "$f"', "_", root.host.home + "/.local/state/omarchy/current/background"]
    stdout: StdioCollector {
      onStreamFinished: {
        var cut = text.indexOf("\n"), path = text.slice(cut + 1)
        root.wallpaper = cut > 0 && !Util.isVideoPath(path) ? Util.fileUrl(path) + "?v=" + text.slice(0, cut) : ""
      }
    }
  }
  Component.onCompleted: picture.running = true

  // The shown workspace's windows first, then the other workspaces in order.
  function openWindows() {
    var focused = Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 0
    function order(top) {
      var id = top.workspace ? top.workspace.id : 0
      return id === focused ? -1 : id < 0 ? 100000 : id
    }
    return Hyprland.toplevels.values.filter(function(top) { return root.host.appId(top) !== "" })
      .map(function(top, i) { return { top: top, i: i } })
      .sort(function(a, b) { return order(a.top) - order(b.top) || a.i - b.i })
      .map(function(row) { return row.top })
  }

  function appRows(text) {
    return host.appLibrary ? host.appLibrary.sortedEntries(text).map(function(row) { return row.entry }) : []
  }

  // Which item is highlighted, so a list that grows keeps the highlight on it and Return opens what was shown.
  function nameOf(item) {
    if (!item) return ""
    var value = item.value
    return item.kind + ":" + (item.kind === "window" ? value.address : item.kind === "file" ? value.path
      : item.kind === "workspace" ? value.key : item.kind === "app" ? value.id : item.kind === "setting" ? (value.panel || value.route) + value.label : "")
  }

  onCurrentChanged: {
    held = nameOf(items[current])
    if (!searching && items[current] && items[current].space) show(items[current].space, false)
  }

  function rebuild() {
    if (!opened) return
    pointer.reset()
    var out = [], row = 0
    var all = openWindows()
    function add(list, kind, perRow) {
      list.forEach(function(value, i) { out.push({ kind: kind, value: value, row: row + Math.floor(i / perRow) }) })
      if (list.length) row += Math.ceil(list.length / perRow)
    }
    if (searching) {
      add(appRows(query).slice(0, columns), "app", columns)
      all = all.filter(function(top) {
        return Model.matches(top.title + " " + root.host.nameFor(root.host.appId(top)), root.query)
      }).slice(0, 4)
      add(all, "window", 4)
      add(files.slice(0, 5), "file", 1)
      add(places.filter(function(p) { return Model.matches(p.search, root.query) }).slice(0, 3), "setting", 1)
      // Until the file search has answered, a quick Return must not send the text to a web search.
      if (settled) add([query.trim()], "web", 1)
    } else if (all.length) {
      var list = sortSpaces(all)
      list.forEach(function(space, at) {
        space.first = out.length
        space.windows.forEach(function(top) {
          var spot = space.spots[String(top.address)]
          if (spot) spot.item = out.length
          out.push({ kind: "window", value: top, row: at * 1000 + (spot ? spot.row : 0), space: space.key })
        })
        if (!space.windows.length) out.push({ kind: "workspace", value: space, row: at * 1000, space: space.key })
      })
      return present(all, out, list)
    } else {
      spaceList = []
      keyList = []
      add(appRows("").slice(0, columns * 4), "app", columns)
    }
    var name = held, same = out.findIndex(function(item) { return root.nameOf(item) === name })
    windows = all
    items = out
    current = same >= 0 ? same : Math.max(0, Math.min(current, out.length - 1))
    held = nameOf(out[current])
  }

  // The same for the workspaces: the shown one stays shown, also when others before it come or go.
  function present(all, out, list) {
    var keysNow = list.map(function(space) { return space.key }), here = placeOf(shownKey)
    var moved = keysNow.join() !== keyList.join(), was = lively
    if (moved) lively = false
    spaceList = list
    keyList = keysNow
    if (placeOf(shownKey) < 0) shownKey = keysNow[Math.max(0, Math.min(keysNow.length - 1, here))]
    slide()
    lively = was
    windows = all
    items = out
    var space = spaceOf(shownKey)
    var same = out.findIndex(function(item) { return item.space === root.shownKey && root.nameOf(item) === root.held })
    current = same >= 0 ? same : favourite(space)
    held = nameOf(out[current])
  }

  function pick(kind) {
    return items.filter(function(item) { return item.kind === kind }).map(function(item) { return item.value })
  }

  function offset(kind) {
    for (var i = 0; i < items.length; i++) if (items[i].kind === kind) return i
    return 0
  }

  function setQuery(text) {
    query = text.slice(0, 200)
    current = 0
    held = ""
    files = []
    finder.query = ""
    finder.running = false
    unseen.stop()
    settled = query.trim().length < 2
    if (settled) debounce.stop()
    else debounce.restart()
    rebuild()
  }

  function move(delta) {
    if (!items.length) return
    pointer.reset()
    // Walks the windows of the shown workspace and on into the next one.
    current = (current + delta + items.length) % items.length
  }

  // Up and down keep roughly the same place across the row.
  function moveRow(delta) {
    if (!items.length) return
    pointer.reset()
    var row = items[current].row
    var here = items.filter(function(item) { return item.row === row })
    var there = items.filter(function(item) { return item.row === row + delta })
    if (!there.length) return
    var at = here.length > 1 ? here.indexOf(items[current]) / (here.length - 1) : 0
    current = items.indexOf(there[Math.round(at * (there.length - 1))])
  }

  function activate(index) {
    var item = items[index]
    if (!item) return
    var value = item.value
    if (item.kind === "app") {
      // An app that is already open comes forward, as in GNOME.
      var running = openWindows().filter(function(top) {
        var entry = root.host.entryFor(root.host.appId(top))
        return entry && entry.id === value.id
      })[0]
      leave()
      if (running) host.focusWindow(running)
      else if (host.appLibrary) host.appLibrary.launch(value.id, host.appLibrary.entryName(value))
      return
    }
    leave()
    if (item.kind === "workspace") host.lua("hl.dispatch(hl.dsp.focus({ workspace = '" + value.id + "' }))")
    else if (item.kind === "window") host.focusWindow(value)
    else if (item.kind === "file") Quickshell.execDetached(["uwsm-app", "--", "xdg-open", value.path])
    else if (item.kind === "setting" && value.panel) Quickshell.execDetached(["omarchy-shell", "shell", "toggle", value.panel, "{}"])
    else if (item.kind === "setting") Quickshell.execDetached(["omarchy-menu", "toggle", value.route])
    else if (item.kind === "web")
      Quickshell.execDetached(["uwsm-app", "--", "xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(value)])
  }

  function hover(area, mouse, index) {
    if (pointer.moved(area, mouse) && index >= 0) current = index
  }

  PointerMoveGate { id: pointer; referenceItem: keys }

  Connections {
    target: Hyprland.toplevels
    enabled: root.opened
    function onValuesChanged() { Qt.callLater(root.rebuild) }
  }

  FileView {
    path: root.host.omarchyPath + "/default/omarchy/omarchy-menu.jsonc"
    onLoaded: root.places = Model.settings(text())
  }

  Timer { id: unseen; interval: 300 }
  // An input method sends a held key as a release and a press in the same instant, not marked as a repeat.
  Timer { id: justReleased; interval: 15 }

  Timer {
    id: debounce
    interval: 120
    onTriggered: {
      if (finder.running) return restart() // the search before this one is still ending
      finder.query = root.query
      // fd skips hidden and ignored files; the query is one plain argument, never a shell string.
      finder.command = ["timeout", "3", "fd", "--absolute-path", "--ignore-case", "--fixed-strings", "--max-depth", "7",
        "--max-results", "200", "--type", "f", "--type", "d", "--print0", "--", root.query.trim(), root.host.home]
      finder.running = true
    }
  }

  Process {
    id: finder
    property string query: ""
    stdout: StdioCollector {
      onStreamFinished: {
        if (!root.opened || finder.query !== root.query) return
        root.files = Model.rankFiles(text.split("\0"), finder.query, root.host.home)
        root.settled = true
        root.rebuild()
        if (root.items[root.current] && root.items[root.current].kind === "web") unseen.restart()
      }
    }
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "gnome-apps-overview"

    Rectangle { anchors.fill: parent; color: Qt.rgba(Commons.Color.menu.background.r, Commons.Color.menu.background.g, Commons.Color.menu.background.b, 0.98) }
    MouseArea {
      id: ground
      anchors.fill: parent
      property real turned: 0
      onClicked: root.close()
      // The wheel and two fingers go through the workspaces, one at a time.
      onWheel: function(wheel) {
        var delta = Math.abs(wheel.angleDelta.x) > Math.abs(wheel.angleDelta.y) ? wheel.angleDelta.x : wheel.angleDelta.y
        if (root.searching || rest.running) return
        turned = turned * delta < 0 ? delta : turned + delta
        if (Math.abs(turned) < 120) return
        root.step(turned < 0 ? 1 : -1)
        turned = 0
        rest.restart()
      }
      Timer { id: rest; interval: 250; onTriggered: ground.turned = 0 }
    }

    Item {
      id: keys
      anchors.fill: parent
      focus: true
      Keys.priority: Keys.BeforeItem
      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          if (root.query) root.setQuery("")
          else root.close()
        } else if (Util.editsFilter(event, root.query)) root.setQuery(Util.editedFilter(event, root.query))
        else if (event.key === Qt.Key_Tab) root.move(1)
        else if (event.key === Qt.Key_Backtab) root.move(-1)
        else if (Util.readingKey(event) === Qt.Key_Left) root.move(-1)
        else if (Util.readingKey(event) === Qt.Key_Right) root.move(1)
        else if (event.key === Qt.Key_Up) root.moveRow(-1)
        else if (event.key === Qt.Key_Down) root.moveRow(1)
        else if (event.key === Qt.Key_PageUp) root.step(-1)
        else if (event.key === Qt.Key_PageDown) root.step(1)
        else if (event.key === Qt.Key_Home) root.step(-1000)
        else if (event.key === Qt.Key_End) root.step(1000)
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          // Not for a key that is still held, nor for a web row that only just took the highlight by itself.
          if (!event.isAutoRepeat && !justReleased.running && !unseen.running) root.activate(root.current)
        }
        else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127
          && !(event.modifiers & (Qt.MetaModifier | Qt.ControlModifier | Qt.AltModifier))) root.setQuery(root.query + event.text)
        else return
        event.accepted = true
      }
      Keys.onReleased: function(event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) justReleased.restart()
      }
    }

    BorderSurface {
      id: entry
      anchors.horizontalCenter: parent.horizontalCenter
      y: Style.space(56)
      width: Math.min(panel.width * 0.6, Math.round(460 * Style.fontScale))
      height: Style.space(46)
      radius: Style.cornerRadius
      color: Util.alpha(Commons.Color.menu.text, 0.07)
      borderSpec: Border.surfaceSpec("menu", "border", root.searching ? Commons.Color.accent : Commons.Color.menu.border, Math.max(1, Style.space(2)))

      Text {
        id: glass
        anchors.left: parent.left
        anchors.leftMargin: Style.space(16)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: "󰍉"
        color: Commons.Color.menu.text
        font.family: Style.font.family
        font.pixelSize: Style.font.heading
      }
      Text {
        anchors.left: glass.right
        anchors.leftMargin: Style.space(12)
        anchors.right: parent.right
        anchors.rightMargin: Style.space(16)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.query || root.strings.t("search")
        opacity: root.query ? 1 : 0.58
        color: Commons.Color.menu.text
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.heading
        elide: Text.ElideLeft
      }
    }

    // Nothing typed: the workspaces. As in GNOME, the small ones show from the second used workspace on.
    WorkspaceStrip {
      id: strip
      overview: root
      visible: !root.searching && root.keyList.length > 2
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.top: entry.bottom
      anchors.topMargin: Style.space(20)
      thumbHeight: Math.min(panel.height * 0.09, (panel.width - Style.space(80) - spacing * (root.keyList.length - 1)) / Math.max(1, root.keyList.length) / root.shape)
      thumbWidth: thumbHeight * root.shape
    }

    Item {
      id: stage
      visible: !root.searching && root.keyList.length > 0
      z: root.dragging ? 1 : 0
      anchors.top: root.keyList.length > 2 ? strip.bottom : entry.bottom
      anchors.topMargin: Style.space(20)
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(36)
      width: parent.width
      onWidthChanged: Qt.callLater(root.rebuild)
      onHeightChanged: Qt.callLater(root.rebuild)

      Repeater {
        id: cards
        model: ScriptModel { values: root.keyList }
        WorkspaceCard {
          required property string modelData
          overview: root
          key: modelData
          width: root.cardWidth
          height: root.cardHeight
          x: (stage.width - width) / 2 + (place - root.position) * root.cardStep
          y: (stage.height - height) / 2
        }
      }
    }

    // Typed text, or no windows at all: results.
    Column {
      visible: root.searching || root.keyList.length === 0
      anchors.top: entry.bottom
      anchors.topMargin: Style.space(28)
      anchors.horizontalCenter: parent.horizontalCenter
      width: root.resultWidth
      spacing: Style.space(10)

      Heading { text: root.strings.t("apps"); visible: appRepeater.count > 0 }
      Grid {
        columns: root.columns
        Repeater {
          id: appRepeater
          model: root.pick("app")
          Rectangle {
            id: appTile
            required property int index
            required property var modelData
            readonly property int at: root.offset("app") + index
            readonly property bool selected: at === root.current
            width: root.appCell
            height: Style.space(126)
            radius: Style.cornerRadius
            color: selected ? Commons.Color.menu.selectedBackground : "transparent"
            Image {
              anchors.horizontalCenter: parent.horizontalCenter
              y: Style.space(12)
              width: Style.space(64)
              height: width
              sourceSize: Qt.size(Style.space(128), Style.space(128))
              source: root.host.appLibrary ? root.host.appLibrary.iconSource(appTile.modelData.icon) : ""
              fillMode: Image.PreserveAspectFit
              mipmap: true
            }
            Text {
              y: Style.space(84)
              x: Style.space(6)
              width: parent.width - Style.space(12)
              textFormat: Text.PlainText
              text: root.host.appLibrary ? root.host.appLibrary.entryName(appTile.modelData) : ""
              color: appTile.selected ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.Wrap
              maximumLineCount: 2
              elide: Text.ElideRight
            }
            MouseArea {
              id: appArea
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: function(mouse) { root.hover(appArea, mouse, appTile.at) }
              onClicked: root.activate(appTile.at)
            }
          }
        }
      }

      Heading { text: root.strings.t("windows"); visible: hits.count > 0 }
      Row {
        spacing: Style.space(14)
        Repeater {
          id: hits
          model: root.searching ? root.pick("window") : []
          WindowTile {
            required property int index
            required property var modelData
            readonly property int at: root.offset("window") + index
            host: root.host
            win: modelData
            subtext: root.host.place(modelData)
            width: (root.resultWidth - Style.space(14) * 3) / 4
            height: width * 0.6 + labelHeight
            selected: at === root.current
            onHovered: function(area, mouse) { root.hover(area, mouse, at) }
            onPicked: root.activate(at)
          }
        }
      }

      Heading { text: root.strings.t("files"); visible: fileRows.count > 0 }
      Repeater {
        id: fileRows
        model: root.pick("file")
        ResultRow {
          required property int index
          required property var modelData
          at: root.offset("file") + index
          title: modelData.name.replace(/\s+/g, " ")
          detail: modelData.where
          picture: modelData.image ? Util.fileUrl(modelData.path)
            : root.host.appLibrary ? root.host.appLibrary.iconSource(Model.fileIcon(modelData)) : ""
        }
      }

      Heading { text: root.strings.t("settings"); visible: settingRows.count > 0 }
      Repeater {
        id: settingRows
        model: root.pick("setting")
        ResultRow {
          required property int index
          required property var modelData
          at: root.offset("setting") + index
          title: modelData.label
          detail: modelData.path
          glyph: modelData.icon
          glyphFont: modelData.iconFont
        }
      }

      Repeater {
        model: root.searching ? [root.query.trim()] : []
        ResultRow {
          required property var modelData
          at: root.settled ? root.offset("web") : -1
          opacity: root.settled ? 1 : 0.5
          title: root.strings.t("web").arg(modelData)
          detail: root.settled ? "" : root.strings.t("searching")
          glyph: "󰖟"
        }
      }
    }
  }

  component Heading: Text {
    textFormat: Text.PlainText
    color: Commons.Color.menu.text
    opacity: 0.6
    font.family: Style.font.menuFamily
    font.pixelSize: Style.font.caption
  }

  component ResultRow: Rectangle {
    id: line
    property int at: 0
    property string title: ""
    property string detail: ""
    property string picture: ""
    property string glyph: ""
    property string glyphFont: ""
    readonly property bool selected: at === root.current

    width: root.resultWidth
    height: Style.space(44)
    radius: Style.cornerRadius
    color: selected ? Commons.Color.menu.selectedBackground : Util.alpha(Commons.Color.menu.text, 0.05)

    Image {
      visible: line.picture !== ""
      x: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(34)
      height: width
      sourceSize: Qt.size(Style.space(68), Style.space(68))
      source: line.picture
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      mipmap: true
    }
    Text {
      visible: line.picture === ""
      x: Style.space(12)
      width: Style.space(34)
      anchors.verticalCenter: parent.verticalCenter
      horizontalAlignment: Text.AlignHCenter
      textFormat: Text.PlainText
      text: line.glyph
      color: titleText.color
      font.family: line.glyphFont || Style.font.family
      font.pixelSize: Style.font.heading
    }
    Text {
      id: titleText
      anchors.left: parent.left
      anchors.leftMargin: Style.space(60)
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, line.width * 0.55)
      textFormat: Text.PlainText
      text: line.title
      color: line.selected ? Commons.Color.menu.selectedText : Commons.Color.menu.text
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideMiddle
    }
    Text {
      anchors.left: titleText.right
      anchors.leftMargin: Style.space(14)
      anchors.right: parent.right
      anchors.rightMargin: Style.space(12)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: line.detail
      color: titleText.color
      opacity: 0.6
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.caption
      elide: Text.ElideMiddle
    }
    MouseArea {
      id: lineArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onPositionChanged: function(mouse) { root.hover(lineArea, mouse, line.at) }
      onClicked: root.activate(line.at)
    }
  }
}
