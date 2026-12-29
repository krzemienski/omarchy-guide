import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The card behind Super + Y. It gets the workspace, the window in focus, the layout that is on and the number of
// windows from layouts.lua, and hands the choice back to it.
Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  property int current: 0
  property int workspace: 0
  property string address: ""
  property int count: 0

  readonly property var names: ["columns", "rows", "main"]
  readonly property var letters: [Qt.Key_S, Qt.Key_R, Qt.Key_F]
  readonly property int drawn: count < 2 ? 3 : Math.min(count, 6)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function open(payloadJson) {
    var sent = {}
    try { sent = JSON.parse(payloadJson) || {} } catch (error) {}
    workspace = Number.isInteger(sent.id) && sent.id > 0 ? sent.id : 0
    address = /^0x[0-9a-f]+$/.test(sent.window) ? sent.window : ""
    count = Number.isInteger(sent.count) ? sent.count : 0
    current = Math.max(0, names.indexOf(sent.current))
    pointerGate.reset()
    opened = true
    Qt.callLater(function() { keys.forceActiveFocus() })
  }

  function close() { opened = false }

  function dismiss() {
    opened = false
    if (shell && typeof shell.hide === "function") shell.hide((manifest && manifest.id) || "gnomeways.layouts")
  }

  function pick(index) {
    if (!opened) return
    var words = ['"' + names[index] + '"']
    if (workspace > 0) words.push(String(workspace))
    if (workspace > 0 && address) words.push('"' + address + '"')
    dismiss()
    Quickshell.execDetached(["hyprctl", "eval", "o.gnome_ways.layouts.pick(" + words.join(", ") + ")"])
  }

  function mark(index) {
    pointerGate.reset()
    current = (index + names.length) % names.length
  }

  // Where window `index` of `n` goes in the drawing, as parts of it.
  function part(name, index, n) {
    if (name === "columns") return Qt.rect(index / n, 0, 1 / n, 1)
    if (name === "rows") return Qt.rect(0, index / n, 1, 1 / n)
    if (index === 0) return Qt.rect(0, 0, 0.6, 1)
    return Qt.rect(0.6, (index - 1) / (n - 1), 0.4, 1 / (n - 1))
  }

  PointerMoveGate { id: pointerGate; referenceItem: card }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "gnomeways-layouts"

    MouseArea { anchors.fill: parent; onClicked: root.dismiss() }

    BorderSurface {
      id: card
      anchors.centerIn: parent
      width: choices.width + Style.space(32)
      height: choices.height + Style.space(32)
      radius: Style.cornerRadius
      color: Commons.Color.menu.background
      borderSpec: Border.surfaceSpec("menu", "border", Commons.Color.menu.border, Math.max(1, Style.space(2)))

      MouseArea { anchors.fill: parent } // a click beside the pictures is not one outside the card

      Item {
        id: keys
        anchors.fill: parent
        focus: true
        Keys.onPressed: function(event) {
          var key = Util.readingKey(event)
          var letter = root.letters.indexOf(event.key)
          if (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) return
          if (key === Qt.Key_Escape) root.dismiss()
          else if (key === Qt.Key_Return || key === Qt.Key_Enter) root.pick(root.current)
          else if (key === Qt.Key_Right || key === Qt.Key_Tab) root.mark(root.current + 1)
          else if (key === Qt.Key_Left || key === Qt.Key_Backtab) root.mark(root.current - 1)
          else if (letter >= 0) root.mark(letter)
          else return
          event.accepted = true
        }
      }

      Row {
        id: choices
        anchors.centerIn: parent
        spacing: Style.space(8)

        Repeater {
          model: root.names

          Rectangle {
            id: choice
            required property int index
            required property string modelData
            readonly property bool marked: index === root.current

            width: Math.min(Style.space(200), Math.floor(panel.width * 0.28))
            height: drawing.height + label.height + Style.space(36)
            radius: Style.cornerRadius
            color: marked ? Commons.Color.menu.selectedBackground : "transparent"

            Item {
              id: drawing
              x: Style.space(12)
              y: Style.space(12)
              width: parent.width - 2 * x
              height: Math.round(width * 0.625)
              readonly property int space: Style.space(4)

              Repeater {
                model: root.drawn

                Rectangle {
                  required property int index
                  readonly property rect box: root.part(choice.modelData, index, root.drawn)
                  readonly property bool large: choice.modelData === "main" && index === 0
                  // Outer edges touch the drawing's own, so that all three are equally large.
                  x: Math.round(box.x * (drawing.width + drawing.space))
                  y: Math.round(box.y * (drawing.height + drawing.space))
                  width: Math.round((box.x + box.width) * (drawing.width + drawing.space)) - drawing.space - x
                  height: Math.round((box.y + box.height) * (drawing.height + drawing.space)) - drawing.space - y
                  radius: Math.min(Style.cornerRadius, Style.space(4))
                  color: large ? Commons.Color.accent : Commons.Color.menu.text
                  opacity: large ? 1 : choice.marked ? 0.55 : 0.3
                }
              }
            }

            Text {
              id: label
              anchors.bottom: parent.bottom
              anchors.bottomMargin: Style.space(12)
              anchors.horizontalCenter: parent.horizontalCenter
              width: parent.width - Style.space(12)
              textFormat: Text.PlainText
              text: strings.t(choice.modelData)
              color: choice.marked ? Commons.Color.menu.selectedText : Commons.Color.menu.text
              font.family: Style.font.menuFamily
              font.pixelSize: Style.font.body
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }

            MouseArea {
              id: pointer
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onPositionChanged: function(mouse) { if (pointerGate.moved(pointer, mouse)) root.current = choice.index }
              onClicked: root.pick(choice.index)
            }
          }
        }
      }
    }
  }
}
