import QtQuick
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons

// A live picture of one window, with its app icon and title.
Item {
  id: tile

  property var host: null
  property var win: null
  property bool selected: false
  property bool picture: true
  // Moving pictures; false takes one picture and keeps it. With `pace`, a new one every so many milliseconds instead:
  // a live picture draws the whole screen anew at full speed even when nothing in the window changes.
  property bool live: true
  property int pace: 0
  // While paused the picture stays as it is, and a tile without one waits.
  property bool paused: false
  readonly property bool wanted: picture && !renew && !!win && drawable(win)
  property bool granted: false
  function grant() { if (!wanted) granted = false; else if (!paused) granted = true }
  onWantedChanged: grant()
  onPausedChanged: grant()
  Component.onCompleted: grant()
  // Several windows can arrive before the new sizes are known, so a window that is small already is not asked again
  // and again: the next one may leave it with no height.
  readonly property bool roomy: !!win && !!win.lastIpcObject && !!win.lastIpcObject.size && win.lastIpcObject.size[0] >= 200 && win.lastIpcObject.size[1] >= 200
  Timer { running: tile.pace > 0 && tile.roomy && !tile.renew && !tile.paused && view.hasContent; interval: Math.max(16, tile.pace); repeat: true; onTriggered: view.captureFrame() }
  property bool labelled: true
  // A window can be closed from its picture and dragged away, where the overview allows it.
  property bool closable: false
  property bool draggable: false
  // Asks for the picture anew when the window gets another size, which Hyprland does not do by itself.
  property bool resizes: false
  readonly property string measure: resizes && win && win.lastIpcObject && win.lastIpcObject.size ? win.lastIpcObject.size.join("x") : ""
  property bool renew: false
  onMeasureChanged: if (view.hasContent) renew = true
  Timer { running: tile.renew && !tile.paused; interval: 60; onTriggered: tile.renew = false }
  readonly property bool dragged: area.drag.active
  property string subtext: ""
  readonly property int labelHeight: !labelled ? 0 : Style.space(subtext ? 46 : 32)
  readonly property string appId: host ? host.appId(win) : ""
  signal picked()
  signal hovered(var area, var mouse)
  signal closed()
  signal dropped(real x, real y)
  signal draggedTo(real x, real y)
  signal dragLost()

  // Asking for a picture of a window that tiling has pressed flat ends the whole shell. The host knows which ones
  // were flat; the last known size counts as well.
  function drawable(top) {
    if (!host) return false
    var size = top.lastIpcObject ? top.lastIpcObject.size : null
    if (size && (size[0] < 40 || size[1] < 40)) return false
    return typeof host.drawable === "function" ? host.drawable(top) : !!size
  }

  Rectangle {
    id: frame
    width: parent.width
    height: parent.height - tile.labelHeight
    radius: Style.cornerRadius
    color: Commons.Color.menu.background
    border.width: tile.selected ? Math.max(2, Style.space(3)) : 1
    border.color: tile.selected ? Commons.Color.accent : Util.alpha(Commons.Color.menu.text, 0.18)

    ScreencopyView {
      id: view
      anchors.centerIn: parent
      captureSource: tile.granted && tile.win ? tile.win.wayland : null
      live: tile.live
      constraintSize: Qt.size(Math.max(1, frame.width - 6), Math.max(1, frame.height - 6))
    }

    // The icon alone until the picture arrives, then small on its lower edge.
    Image {
      readonly property int size: view.hasContent ? Style.space(36) : Style.space(56)
      width: size
      height: size
      anchors.horizontalCenter: parent.horizontalCenter
      y: view.hasContent ? parent.height - height * 0.75 : (parent.height - height) / 2
      sourceSize: Qt.size(size * 2, size * 2)
      source: tile.host ? tile.host.iconFor(tile.appId) : ""
      fillMode: Image.PreserveAspectFit
      mipmap: true
    }
  }

  Column {
    visible: tile.labelled
    anchors.bottom: parent.bottom
    width: parent.width
    Text {
      id: title
      width: parent.width
      // Readable on any desktop picture.
      Rectangle {
        z: -1
        anchors.centerIn: parent
        width: Math.min(title.implicitWidth, title.width) + Style.space(16)
        height: parent.height + Style.space(4)
        radius: Math.min(Style.cornerRadius, height / 2)
        visible: title.text !== ""
        color: Util.alpha(Commons.Color.menu.background, 0.85)
      }
      textFormat: Text.PlainText
      text: tile.win ? String(tile.win.title || "").slice(0, 200) : ""
      color: Commons.Color.menu.text
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.body
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
    }
    Text {
      visible: tile.subtext !== ""
      width: parent.width
      textFormat: Text.PlainText
      text: tile.subtext
      color: Commons.Color.menu.text
      opacity: 0.6
      font.family: Style.font.menuFamily
      font.pixelSize: Style.font.caption
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
    }
  }

  MouseArea {
    id: area
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor
    property bool moved: false
    drag.target: tile.draggable ? ghost : undefined
    drag.threshold: Style.space(12)
    drag.smoothed: false
    drag.onActiveChanged: if (drag.active) moved = true
    onPressed: function(mouse) {
      moved = false
      ghost.x = mouse.x - ghost.width / 2
      ghost.y = mouse.y - ghost.height / 2
    }
    onPositionChanged: function(mouse) {
      if (drag.active) tile.draggedTo(mouse.x, mouse.y)
      else tile.hovered(area, mouse)
    }
    onCanceled: if (moved) tile.dragLost()
    onReleased: function(mouse) { if (moved) tile.dropped(mouse.x, mouse.y) }
    onClicked: if (!moved) tile.picked()
  }

  // What follows the pointer while the window is dragged.
  Rectangle {
    id: ghost
    visible: area.drag.active
    width: Style.space(76)
    height: width
    radius: Style.cornerRadius
    color: Commons.Color.menu.background
    border.width: Math.max(2, Style.space(2))
    border.color: Commons.Color.accent
    Image {
      anchors.centerIn: parent
      width: Style.space(48)
      height: width
      sourceSize: Qt.size(Style.space(96), Style.space(96))
      source: tile.host && tile.draggable ? tile.host.iconFor(tile.appId) : ""
      fillMode: Image.PreserveAspectFit
      mipmap: true
    }
  }

  Rectangle {
    visible: tile.closable && !area.drag.active && (area.containsMouse || closeArea.containsMouse)
    anchors.horizontalCenter: frame.right
    anchors.verticalCenter: frame.top
    width: Style.space(30)
    height: width
    radius: width / 2
    color: closeArea.containsMouse ? Commons.Color.accent : Commons.Color.menu.background
    border.width: 1
    border.color: Util.alpha(Commons.Color.menu.text, 0.35)
    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: "󰅖"
      color: closeArea.containsMouse ? Commons.Color.menu.background : Commons.Color.menu.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }
    MouseArea {
      id: closeArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: tile.closed()
    }
  }
}
