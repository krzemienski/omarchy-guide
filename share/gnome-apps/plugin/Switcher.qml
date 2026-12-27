import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// GNOME's "Switch applications" popup. It never takes the keyboard: Super is
// still held, and Hyprland reads the keys.
Item {
  id: root

  required property var host

  property bool opened: false
  property real seq: 0 // milliseconds of uptime, which outgrow an int after 24 days
  property string key: ""
  property var apps: []
  property int current: 0
  property int offset: 0 // apps left out before the first one, when there are too many to send
  property int currentWindow: -1
  property bool dwelled: false
  property bool pictures: true

  readonly property var windows: apps[current] ? apps[current].windows : []
  readonly property bool windowsShown: windows.length > 1 && (dwelled || currentWindow >= 0)

  readonly property int iconSize: Math.round(72 * Style.fontScale)
  readonly property int cell: iconSize + Style.space(36)
  readonly property int perRow: Math.max(1, Math.floor((panel.width * 0.9) / cell))

  // A message older than one already drawn is ignored, so a late "show" can't leave the popup up.
  // flags: t = name each entry by its window's title, p = pictures in the row of windows.
  function show(number, index, windowIndex, skipped, flags, list) {
    if (number <= seq) return
    seq = number
    offset = skipped
    pictures = flags.indexOf("p") >= 0
    var titles = flags.indexOf("t") >= 0
    if (flags + list !== key) {
      key = flags + list
      apps = list.split(",").map(function(app) {
        var tops = app.split("+").map(function(a) { return root.host.toplevel(a) }).filter(Boolean)
        var id = root.host.appId(tops[0])
        return { name: titles && tops[0] ? String(tops[0].title || root.host.nameFor(id)).slice(0, 200) : root.host.nameFor(id), icon: root.host.iconFor(id), windows: tops }
      })
    }
    if (index !== current || !opened) {
      dwelled = false
      dwell.restart()
    }
    current = index
    currentWindow = windowIndex
    opened = true
  }

  function hide(number) {
    if (number <= seq) return
    seq = number
    drop()
  }

  function drop() {
    opened = false
    dwelled = false
    dwell.stop()
    key = ""
    apps = []
  }

  // GNOME shows an app's windows after the highlight rests on it this long.
  Timer { id: dwell; interval: 500; onTriggered: root.dwelled = true }

  OverlayWindow {
    id: panel
    shown: root.opened
    shownKeyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "gnome-apps-switcher"

    MouseArea { anchors.fill: parent; onClicked: root.host.lua("o.gnome_apps.cancel()") }

    BorderSurface {
      id: card
      anchors.horizontalCenter: parent.horizontalCenter
      y: Math.round((panel.height - height) / 2)
      width: icons.width + Style.space(32)
      height: icons.height + Style.space(32)
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))

      Grid {
        id: icons
        anchors.centerIn: parent
        columns: Math.min(root.perRow, Math.max(1, root.apps.length))

        Repeater {
          model: root.apps

          Rectangle {
            id: app
            required property int index
            required property var modelData
            readonly property bool selected: index === root.current

            width: root.cell
            height: root.iconSize + Style.space(52)
            radius: Style.cornerRadius
            color: selected ? Commons.Color.menu.selectedBackground : "transparent"

            Image {
              anchors.horizontalCenter: parent.horizontalCenter
              y: Style.space(12)
              width: root.iconSize
              height: root.iconSize
              sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
              source: app.modelData.icon
              fillMode: Image.PreserveAspectFit
              asynchronous: false
              smooth: true
              mipmap: true
            }

            Text {
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(12)
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width - Style.space(10)
              textFormat: Text.PlainText
              text: app.modelData.name
              color: app.selected ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }

            // One dot per window when there is more than one.
            Row {
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(4)
              anchors.horizontalCenter: parent.horizontalCenter
              spacing: Style.space(3)
              Repeater {
                model: app.modelData.windows.length > 1 ? Math.min(4, app.modelData.windows.length) : 0
                Rectangle {
                  width: Style.space(4)
                  height: width
                  radius: width / 2
                  color: app.selected ? Commons.Color.menu.selectedText : Commons.Color.menu.text
                }
              }
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.host.lua("o.gnome_apps.pick(" + (root.offset + app.index + 1) + ")")
            }
          }
        }
      }
    }

    BorderSurface {
      visible: root.windowsShown
      anchors.top: card.bottom
      anchors.topMargin: Style.space(12)
      anchors.horizontalCenter: parent.horizontalCenter
      width: previews.width + Style.space(24)
      height: previews.height + Style.space(24)
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: card.borderSpec

      Row {
        id: previews
        anchors.centerIn: parent
        spacing: Style.space(10)
        readonly property real tile: Math.min(Style.space(230),
          (panel.width * 0.9 - spacing * Math.max(0, root.windows.length - 1)) / Math.max(1, root.windows.length))

        Repeater {
          model: root.windowsShown ? root.windows : []
          WindowTile {
            required property int index
            required property var modelData
            host: root.host
            win: modelData
            picture: root.pictures
            width: previews.tile
            height: width * 0.64 + labelHeight
            selected: index === root.currentWindow
            onPicked: root.host.lua("o.gnome_apps.pick(" + (root.offset + root.current + 1) + ", \"0x" + String(modelData.address).replace(/^0x/, "").replace(/[^0-9a-f]/g, "") + "\")")
          }
        }
      }
    }
  }
}
