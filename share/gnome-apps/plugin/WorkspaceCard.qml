import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons

// One workspace in the overview: the desktop picture with its windows laid out on it.
Item {
  id: card

  required property var overview
  required property string key
  readonly property var space: overview.spaceOf(key) || { key: key, id: 0, name: "", real: false, windows: [], spots: {}, first: 0 }
  readonly property int place: overview.placeOf(key)
  readonly property bool shown: overview.shownKey === key
  readonly property real away: Math.abs(place - overview.position)
  // The workspaces beside the shown one are drawn too, so that they slide in with their windows.
  readonly property bool near: away < 1.9
  readonly property bool chosen: shown && space.windows.length === 0 && overview.current === space.first

  visible: near && place >= 0
  scale: 1 - 0.06 * Math.min(1, away)
  z: shown ? 1 : 0

  ClippingRectangle {
    anchors.fill: parent
    radius: Math.max(Style.cornerRadius, Style.space(6))
    color: Commons.Color.menu.background
    border.width: card.chosen || card.overview.dropKey === card.key ? Math.max(2, Style.space(3)) : 1
    border.color: card.chosen || card.overview.dropKey === card.key ? Commons.Color.accent : Util.alpha(Commons.Color.menu.text, 0.16)

    Image {
      anchors.fill: parent
      source: card.overview.wallpaper
      sourceSize: Qt.size(Math.round(card.overview.cardWidth), Math.round(card.overview.cardHeight))
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
    }
  }

  MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: card.overview.enter(card.key)
  }

  Repeater {
    model: ScriptModel { values: card.near ? card.space.windows : [] }
    WindowTile {
      id: tile
      required property var modelData
      readonly property string address: String(modelData.address)
      readonly property var spot: card.space.spots[address] || { x: 0, y: 0, w: 0, h: 0, item: -1 }
      host: card.overview.host
      win: modelData
      picture: card.overview.pictured(card.space)
      live: false
      pace: card.shown && !card.overview.searching ? 66 : 0
      paused: card.overview.unsure
      resizes: true
      closable: card.shown
      draggable: card.shown && !card.overview.isMinimized(card.space)
      x: spot.x
      y: spot.y
      z: dragged ? 2 : 0
      width: spot.w
      height: spot.h > 0 ? spot.h + labelHeight : 0
      visible: spot.h > 0
      selected: spot.item === card.overview.current
      onHovered: function(area, mouse) { if (card.shown) card.overview.hover(area, mouse, spot.item) }
      onPicked: card.overview.activate(spot.item)
      onClosed: card.overview.closeWindow(modelData)
      onDraggedTo: function(x, y) { card.overview.dragging = true; card.overview.dropKey = card.overview.keyAt(tile, x, y, card.key) }
      onDropped: function(x, y) { card.overview.drop(modelData, card.overview.keyAt(tile, x, y, card.key)) }
      onDragLost: card.overview.endDrag()
      Component.onDestruction: if (dragged) card.overview.endDrag()
      Behavior on x { enabled: card.overview.lively; NumberAnimation { duration: 200; easing.type: Easing.OutQuad } }
      Behavior on y { enabled: card.overview.lively; NumberAnimation { duration: 200; easing.type: Easing.OutQuad } }
    }
  }

  // A click beside the shown workspace goes there first; its windows are not targets yet.
  MouseArea {
    anchors.fill: parent
    visible: !card.shown
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: card.overview.enter(card.key)
  }
}
