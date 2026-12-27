import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format

// The numbers in the bar. Resting the pointer on one opens its card; a click keeps the card open.
//
// Settings (omarchy bar set gnomeways.system-monitor KEY VALUE --json):
//   items      any of cpu memory swap network disk gpu temperature fan frequency battery, in order
//   style      "both" (graph and number), "graph" or "digits"
//   interval   seconds between two looks, 1 to 30
//   hover      false opens the card on click only;  hoverDelay  milliseconds
//   bits       network speed in bits;  fahrenheit
//   alerts     { "cpu": 90, "memory": 90, "temperature": 95, "disk": 90 }, each only when set
BarWidget {
  id: root
  moduleName: "gnomeways.system-monitor"

  readonly property var known: ["cpu", "memory", "swap", "network", "disk", "gpu", "temperature", "fan", "frequency", "battery"]
  readonly property var items: {
    var wanted = setting("items", ["cpu", "memory", "network"])
    if (typeof wanted === "string") wanted = wanted.split(/[\s,]+/)
    var list = Array.isArray(wanted) ? wanted.filter(function(name, i) { return root.known.indexOf(name) >= 0 && wanted.indexOf(name) === i }) : []
    return list.length ? list : ["cpu"]
  }
  readonly property string style: String(setting("style", "both"))
  readonly property bool bits: setting("bits", false) === true
  readonly property bool fahrenheit: setting("fahrenheit", false) === true

  // Omarchy hands out this plugin's own service a moment after the widget. Without one, as in a preview, the widget runs its own.
  readonly property var shared: bar && bar.shell && typeof bar.shell.firstPartyServiceFor === "function" ? bar.shell.firstPartyServiceFor(moduleName) : null
  readonly property var service: shared || own.item
  readonly property var now: service ? service.data_ : null
  property bool patient: true
  Timer { running: !root.shared && root.patient; interval: 1500; onTriggered: root.patient = false }
  Loader { id: own; active: !root.shared && !root.patient; source: "Service.qml" }

  property bool popupOpen: false
  property bool pinned: false
  property string section: "overview"

  onServiceChanged: { sync(); if (service && popupOpen) service.watch(root, true) }
  onSettingsChanged: sync()
  function sync() { if (service) service.configure({ items: items, interval: setting("interval", 2), alerts: setting("alerts", {}) }) }
  onPopupOpenChanged: if (service) service.watch(root, popupOpen)
  Component.onDestruction: if (service) service.watch(root, false)

  function close() { popupOpen = false; pinned = false; opening.stop() }

  // Which section of the card belongs to an item of the bar.
  function sectionFor(name) {
    return { swap: "memory", temperature: "sensors", fan: "sensors", frequency: "cpu" }[name] || name
  }

  property string hovered: ""
  function hover(name, on) {
    if (on) {
      hovered = name
      if (popupOpen) { if (!pinned) section = sectionFor(name) }
      else if (setting("hover", true) !== false && !(bar && bar.activePopout)) opening.restart()
    } else if (hovered === name) {
      hovered = ""
      opening.stop()
    }
  }

  function press(name, button) {
    if (button === Qt.RightButton) { close(); if (bar) bar.run("omarchy-launch-or-focus-tui btop"); return }
    var wanted = sectionFor(name)
    opening.stop()
    if (popupOpen && pinned && section === wanted) return close()
    section = wanted
    pinned = true
    popupOpen = true
  }

  Timer {
    id: opening
    interval: Math.max(0, Number(root.setting("hoverDelay", 250)) || 0)
    onTriggered: if (root.hovered) { root.section = root.sectionFor(root.hovered); root.pinned = false; root.popupOpen = true }
  }
  // The pointer may cross the gap between the bar and the card.
  Timer {
    running: root.popupOpen && !root.pinned && root.hovered === "" && !popup.containsMouse
    interval: 350
    onTriggered: root.close()
  }

  implicitWidth: strip.implicitWidth
  implicitHeight: strip.implicitHeight

  function number(value, decimals) { return Commons.I18n.formatNumber(value, decimals || 0) }

  // What an item shows: text, the widest text it can have, its graph, and whether it is high.
  function look(name) {
    var d = now, accent = Commons.Color.accent, light = Util.mix(accent, foreground, 0.9), dim = Util.alpha(foreground, 0.5)
    var out = { text: "–", widest: "100%", series: null, top: 100, high: false, icon: "" }
    var gpu = d && d.gpus ? d.gpus.filter(function(g) { return g.use !== undefined })[0] : null
    var cell = d ? d.batteries.filter(function(b) { return !b.device })[0] : null
    switch (name) {
    case "cpu":
      out.icon = "󰍛"
      out.series = [{ key: "user", color: accent }, { key: "system", color: light }, { key: "nice", color: dim }, { key: "iowait", color: dim }, { key: "other", color: dim }]
      if (d) { out.text = number(d.cpu.use) + "%"; out.high = d.cpu.use >= 90 }
      break
    case "memory":
      out.icon = ""
      out.series = [{ key: "memory", color: accent }, { key: "cache", color: dim }]
      if (d) { out.text = number(d.memory.use) + "%"; out.high = d.memory.use >= 90 }
      break
    case "swap":
      out.icon = "󰓡"
      out.series = [{ key: "swap", color: accent }]
      if (d) out.text = number(d.memory.swapUse) + "%"
      break
    case "network":
      out.widest = "↓999M"
      out.series = [{ key: "down", color: accent }, { key: "up", color: light }]
      out.top = 0
      if (d) { out.text = "↓" + Format.short(d.network.down, bits, number); out.second = "↑" + Format.short(d.network.up, bits, number) }
      break
    case "disk":
      out.icon = "󰋊"
      out.series = [{ key: "read", color: accent }, { key: "write", color: light }]
      out.top = 0
      if (d) { out.text = number(d.disk.use) + "%"; out.high = d.disk.use >= 90 }
      break
    case "gpu":
      out.icon = "󰢮"
      out.series = [{ key: "gpu", color: accent }]
      if (gpu) out.text = number(gpu.use) + "%"
      break
    case "temperature":
      out.icon = "󰔏"
      out.widest = "100°"
      out.series = [{ key: "heat", color: accent }]
      if (d && d.sensors.cpu) { out.text = Format.heat(d.sensors.cpu, fahrenheit, number); out.high = d.sensors.cpu >= 95 }
      break
    case "fan":
      out.icon = "󰈐"
      out.widest = "9999"
      out.series = [{ key: "fan", color: accent }]
      out.top = 0
      if (d && d.sensors.fans.length) out.text = String(Math.round(Math.max.apply(null, d.sensors.fans)))
      break
    case "frequency":
      out.icon = "󰓅"
      out.widest = "9.9G"
      out.series = [{ key: "mhz", color: accent }]
      out.top = 0
      if (d && d.cpu.mhz) out.text = number(d.cpu.mhz.now / 1000, 1) + "G"
      break
    case "battery":
      out.icon = cell && cell.status === "Charging" ? "󰂄" : "󰁹"
      out.series = [{ key: "battery", color: accent }]
      if (cell) { out.text = number(cell.level) + "%"; out.high = cell.level <= 10 && cell.status === "Discharging" }
      break
    }
    return out
  }
  readonly property color foreground: bar ? bar.barForeground : Commons.Color.foreground

  Grid {
    id: strip
    columns: root.vertical ? 1 : root.items.length
    Repeater {
      model: root.items
      WidgetButton {
        id: segment
        required property string modelData
        readonly property var view: { root.service ? root.service.revision : 0; return root.look(modelData) }
        readonly property bool graphed: root.style !== "digits" && !root.vertical && !!view.series
        readonly property bool written: root.style !== "graph" || root.vertical
        readonly property bool twoLines: modelData === "network"
        bar: root.bar
        labelVisible: false
        // Hidden when this machine has no such thing.
        hasVisualContent: !root.now || view.text !== "–"
        fixedWidth: root.vertical ? -1 : Math.ceil(content.implicitWidth + Style.space(12))
        fixedHeight: root.vertical ? Math.ceil(content.implicitHeight + Style.space(8)) : -1
        onTooltipHoveredChanged: root.hover(modelData, tooltipHovered)
        onPressed: function(button) { root.press(modelData, button) }

        TextMetrics { id: widest; font: value.font; text: segment.view.widest }

        Grid {
          id: content
          anchors.centerIn: parent
          columns: root.vertical ? 1 : 3
          spacing: root.vertical ? 1 : Style.space(5)
          verticalItemAlignment: Grid.AlignVCenter
          horizontalItemAlignment: Grid.AlignHCenter

          Text {
            visible: segment.view.icon !== ""
            textFormat: Text.PlainText
            text: segment.view.icon
            color: value.color
            font.family: root.bar ? root.bar.fontFamily : Style.font.family
            font.pixelSize: Style.bar.iconSize * 1.15
          }
          Graph {
            visible: segment.graphed
            width: Style.space(30)
            height: Math.round(root.barSize * 0.54)
            ground: Util.alpha(root.foreground, 0.1)
            slots: 30
            peak: segment.view.top
            least: segment.modelData === "network" || segment.modelData === "disk" ? 20480 : 1
            mirrored: segment.twoLines
            series: segment.view.series || []
            points: root.service ? root.service.recent.slice(-30) : []
          }
          Column {
            visible: segment.written
            width: root.vertical ? root.barSize - 2 : Math.ceil(widest.advanceWidth)
            Text {
              id: value
              width: parent.width
              textFormat: Text.PlainText
              text: root.vertical ? segment.view.text.replace(/[%↓]/, "") : segment.view.text
              color: segment.view.high ? (root.bar ? root.bar.urgent : Commons.Color.urgent) : root.foreground
              horizontalAlignment: root.vertical ? Text.AlignHCenter : Text.AlignRight
              font.family: root.bar ? root.bar.fontFamily : Style.font.family
              font.pixelSize: segment.twoLines ? Math.round(Math.min(Style.font.caption, root.barSize * 0.36)) : root.vertical ? Style.font.caption : Style.font.body
              lineHeight: segment.twoLines ? 0.9 : 1
              renderType: Text.NativeRendering
            }
            Text {
              visible: segment.twoLines
              width: value.width
              textFormat: Text.PlainText
              text: root.vertical ? (segment.view.second || "").replace("↑", "") : segment.view.second || "–"
              color: value.color
              horizontalAlignment: root.vertical ? Text.AlignHCenter : Text.AlignRight
              font: value.font
              lineHeight: 0.9
              renderType: Text.NativeRendering
            }
          }
        }
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    triggerMode: root.pinned ? "click" : "hover"
    contentWidth: popup.fittedContentWidth(Style.space(400))
    contentHeight: popup.fittedContentHeight(details.item ? details.item.implicitHeight : Style.space(300))

    Loader {
      id: details
      anchors.fill: parent
      // Built on the first opening, not when the bar starts.
      property bool wanted: root.popupOpen
      active: false
      onWantedChanged: if (wanted) active = true
      sourceComponent: Details { host: root }
    }
  }
}
