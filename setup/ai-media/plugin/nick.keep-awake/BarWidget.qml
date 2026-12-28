import QtQuick
import qs.Commons
import qs.Ui

// Shows what Service.qml holds. Left click: keep awake. Right click: also with the lid closed.
BarWidget {
  id: root
  moduleName: "nick.keep-awake"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property var service: bar?.shell?.firstPartyServiceFor(moduleName) ?? null
  property bool awake: service?.awake ?? false
  property bool lidOverride: service?.lidOverride ?? false

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.lidOverride ? "󰌢" : root.awake ? "󰒳" : "󰒲"
    dimmed: !root.awake
    active: root.lidOverride
    tooltipText: root.lidOverride ? strings.t("lid") : root.awake ? strings.t("on") : strings.t("off")
    onPressed: function(mouseButton) {
      if (!root.service) return
      if (mouseButton === Qt.RightButton) root.service.toggleLid()
      else root.service.toggle()
    }
  }
}
