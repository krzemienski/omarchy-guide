import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.Commons
import qs.Commons as Commons

// Every workspace in small, with its windows where they really are.
Row {
  id: strip

  required property var overview
  property real thumbWidth: 0
  property real thumbHeight: 0
  spacing: Style.space(14)

  function keyAt(item, x, y) {
    for (var i = 0; i < thumbs.count; i++) {
      var thumb = thumbs.itemAt(i), point = thumb.mapFromItem(item, x, y)
      if (thumb.contains(point)) return thumb.modelData
    }
    return ""
  }

  Repeater {
    id: thumbs
    model: ScriptModel { values: strip.overview.keyList }
    Item {
      id: thumb
      required property string modelData
      readonly property var space: strip.overview.spaceOf(modelData) || { windows: [], name: "" }
      readonly property bool shown: strip.overview.shownKey === modelData
      readonly property bool marked: shown || strip.overview.dropKey === modelData
      width: strip.thumbWidth
      height: strip.thumbHeight + name.height + Style.space(4)

      ClippingRectangle {
        id: face
        width: strip.thumbWidth
        height: strip.thumbHeight
        radius: Math.max(Style.cornerRadius, Style.space(3))
        color: Util.alpha(Commons.Color.menu.text, 0.08)
        border.width: thumb.marked ? Math.max(2, Style.space(3)) : 1
        border.color: thumb.marked ? Commons.Color.accent : Util.alpha(Commons.Color.menu.text, 0.2)

        Repeater {
          model: ScriptModel { values: thumb.space.windows }
          Rectangle {
            id: small
            required property var modelData
            readonly property var area: strip.overview.areaOf(modelData)
            x: area.x * face.width
            y: area.y * face.height
            width: Math.max(Style.space(6), area.w * face.width)
            height: Math.max(Style.space(6), area.h * face.height)
            color: Commons.Color.menu.background
            readonly property string measure: Math.round(area.w * 1000) + "x" + Math.round(area.h * 1000)
            property bool renew: false
            onMeasureChanged: if (view.hasContent) renew = true
            Timer { running: small.renew && !small.paused; interval: 60; onTriggered: small.renew = false }
            readonly property bool paused: strip.overview.unsure
            readonly property bool wanted: !renew && strip.overview.pictured(thumb.space) && strip.overview.drawable(modelData)
            property bool granted: false
            function grant() { if (!wanted) granted = false; else if (!paused) granted = true }
            onWantedChanged: grant()
            onPausedChanged: grant()
            Component.onCompleted: grant()
            border.width: 1
            border.color: Util.alpha(Commons.Color.menu.text, 0.3)

            ScreencopyView {
              id: view
              anchors.fill: parent
              anchors.margins: 1
              live: false
              captureSource: small.granted ? small.modelData.wayland : null
            }
            Image {
              anchors.centerIn: parent
              width: Math.min(Style.space(26), parent.width * 0.7, parent.height * 0.7)
              height: width
              sourceSize: Qt.size(Style.space(52), Style.space(52))
              source: strip.overview.host.iconFor(strip.overview.host.appId(small.modelData))
              fillMode: Image.PreserveAspectFit
              mipmap: true
            }
          }
        }
      }

      Text {
        id: name
        anchors.top: face.bottom
        anchors.topMargin: Style.space(4)
        width: parent.width
        textFormat: Text.PlainText
        text: strip.overview.nameOfSpace(thumb.space)
        color: thumb.marked ? Commons.Color.accent : Commons.Color.menu.text
        opacity: thumb.marked ? 1 : 0.65
        font.family: Style.font.menuFamily
        font.pixelSize: Style.font.caption
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
      }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: strip.overview.enter(thumb.modelData)
      }
    }
  }
}
