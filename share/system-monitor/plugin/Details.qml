import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Format.js" as Format

// The card: a row of sections, and the chosen one below it.
Column {
  id: root

  required property var host
  readonly property var service: host.service
  readonly property var now: service ? service.data_ : null
  readonly property var more: service ? service.detail : null
  readonly property var leaders: more && more.measured ? more.top : null
  readonly property string section: host.section
  property string range: "now"
  readonly property var points: { service ? service.revision : 0; return service ? service.points(range) : [] }
  readonly property int slots: range === "now" ? 120 : range === "hour" ? 60 : 1440

  readonly property color ink: Commons.Color.popups.text
  readonly property color main: Commons.Color.accent
  readonly property color second: Util.mix(main, ink, 0.9)
  readonly property color third: Util.alpha(ink, 0.45)

  spacing: Style.space(10)

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  function t(key) { return strings.t(key) }
  function n(value, decimals) { return Commons.I18n.formatNumber(value, decimals || 0) }
  function bytes(value) { return Format.bytes(value, n) }
  function rate(value) { return Format.rate(value, host.bits, n) }
  function diskRate(value) { return Format.rate(value, false, n) }
  function heat(value) { return Format.heat(value, host.fahrenheit, n) }
  function part(value, total) { return t("of").arg(bytes(value)).arg(bytes(total)) }

  readonly property var sections: [
    { name: "overview", icon: "󰕮" }, { name: "cpu", icon: "󰍛" }, { name: "memory", icon: "" }, { name: "network", icon: "󰛳" },
    { name: "disk", icon: "󰋊" }, { name: "gpu", icon: "󰢮" }, { name: "sensors", icon: "󰔏" }, { name: "battery", icon: "󰁹" }
  ].filter(function(s) { return s.name !== "battery" || (root.now && root.now.batteries.length > 0) })

  component Label: Text {
    textFormat: Text.PlainText
    color: root.ink
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    elide: Text.ElideRight
  }

  component Heading: Label {
    width: root.width
    topPadding: Style.space(4)
    font.pixelSize: Style.font.caption
    font.bold: true
    opacity: 0.65
  }

  component Meter: Rectangle {
    property real use: 0
    property color fill: use >= 90 ? Commons.Color.urgent : root.main
    height: Math.max(3, Style.space(5))
    radius: Math.min(Style.cornerRadius, height / 2)
    color: Util.alpha(root.ink, 0.12)
    Rectangle {
      width: parent.width * Math.max(0, Math.min(1, parent.use / 100))
      height: parent.height
      radius: parent.radius
      color: parent.fill
    }
  }

  // A name on the left, what it is on the right, and a coloured mark when it belongs to a graph.
  component Fact: Item {
    id: fact
    property string name: ""
    property string value: ""
    property color mark: "transparent"
    property string copies: ""
    visible: value !== ""
    width: root.width
    height: right.implicitHeight + Style.space(2)
    Rectangle { visible: fact.mark.a > 0; width: Style.space(8); height: width; radius: Math.min(Style.cornerRadius, width / 2); anchors.verticalCenter: parent.verticalCenter; color: fact.mark }
    Label {
      x: fact.mark.a > 0 ? Style.space(15) : 0
      width: Math.max(0, parent.width - right.width - x - Style.space(8))
      text: fact.name
      opacity: 0.75
    }
    Label { id: right; anchors.right: parent.right; width: Math.min(implicitWidth, root.width * 0.68); text: told.running ? root.t("copied") : fact.value; elide: Text.ElideMiddle }
    Timer { id: told; interval: 1200 }
    MouseArea {
      anchors.fill: parent
      enabled: fact.copies !== ""
      cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: { Quickshell.clipboardText = fact.copies; told.restart() }
    }
  }

  component Plot: Column {
    property alias series: graph.series
    property alias peak: graph.peak
    property alias least: graph.least
    property alias mirrored: graph.mirrored
    property string scale: ""
    width: root.width
    spacing: Style.space(6)
    Graph {
      id: graph
      width: parent.width
      height: Style.space(84)
      ground: Util.alpha(root.ink, 0.06)
      points: root.points
      slots: root.slots
      Label { visible: text !== ""; anchors.right: parent.right; anchors.rightMargin: Style.space(5); y: Style.space(3); text: parent.parent.scale; font.pixelSize: Style.font.caption; opacity: 0.65 }
    }
    Row {
      spacing: Style.space(4)
      Repeater {
        model: ["now", "hour", "day"]
        Choice { required property string modelData; text: root.t("range." + modelData); chosen: root.range === modelData; onPicked: root.range = modelData }
      }
    }
  }

  component Choice: Rectangle {
    id: choice
    property string text: ""
    property bool chosen: false
    signal picked()
    width: word.implicitWidth + Style.space(14)
    height: word.implicitHeight + Style.space(6)
    radius: Style.cornerRadius
    color: chosen ? Util.alpha(root.main, 0.22) : over.containsMouse ? Util.alpha(root.ink, 0.1) : Util.alpha(root.ink, 0.05)
    Label { id: word; anchors.centerIn: parent; text: choice.text; font.pixelSize: Style.font.caption; color: choice.chosen ? root.main : root.ink }
    MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: choice.picked() }
  }

  // Always five lines high, so the card does not jump while programs come and go.
  component Programs: Column {
    id: programs
    property string title: ""
    property var rows: null
    property var write
    width: root.width
    spacing: Style.space(1)
    Heading { text: programs.title }
    Repeater {
      model: 5
      Fact {
        required property int index
        readonly property var row: programs.rows ? programs.rows[index] || null : null
        name: row ? row.name + (row.count > 1 ? "  ×" + root.n(row.count) : "") : ""
        value: row ? programs.write(row) : index === 0 ? root.t(programs.rows ? "quiet" : "measuring") : " "
      }
    }
  }

  Row {
    width: parent.width
    Repeater {
      model: root.sections
      Rectangle {
        id: tab
        required property var modelData
        readonly property bool chosen: root.section === modelData.name
        width: root.width / root.sections.length
        height: Style.space(32)
        radius: Style.cornerRadius
        color: chosen ? Util.alpha(root.main, 0.2) : pointer.containsMouse ? Util.alpha(root.ink, 0.08) : "transparent"
        Label { anchors.centerIn: parent; text: tab.modelData.icon; font.pixelSize: Style.font.title; color: tab.chosen ? root.main : root.ink }
        MouseArea { id: pointer; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.host.section = tab.modelData.name }
      }
    }
  }

  Item {
    width: parent.width
    height: title.implicitHeight
    Label { id: title; text: root.t(root.section); font.pixelSize: Style.font.subtitle; font.bold: true }
    Choice { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: root.t("btop"); onPicked: { root.host.close(); if (root.host.bar) root.host.bar.run("omarchy-launch-or-focus-tui btop") } }
  }

  Label { visible: !root.now; text: root.t(root.service && root.service.failed ? "stopped" : "measuring"); opacity: 0.7 }

  Loader {
    width: parent.width
    active: !!root.now
    sourceComponent: ({ overview: overview, cpu: cpu, memory: memory, network: network, disk: disk, gpu: gpu, sensors: sensors, battery: battery })[root.section] || overview
  }

  Component {
    id: overview
    Column {
      spacing: Style.space(4)
      readonly property var card: root.now.gpus ? root.now.gpus.filter(function(g) { return g.use !== undefined })[0] : null
      Repeater {
        model: [
          { to: "cpu", text: root.n(root.now.cpu.use) + "%" + (root.now.sensors.cpu ? "   " + root.heat(root.now.sensors.cpu) : ""), use: root.now.cpu.use },
          { to: "memory", text: root.part(root.now.memory.used, root.now.memory.total), use: root.now.memory.use },
          { to: "network", text: "↓ " + root.rate(root.now.network.down) + "   ↑ " + root.rate(root.now.network.up), use: -1 },
          { to: "disk", text: root.t("free").arg(root.bytes(root.now.disk.free)), use: root.now.disk.use },
          { to: "gpu", text: card ? root.n(card.use) + "%" + (card.temperature ? "   " + root.heat(card.temperature) : "") : "", use: card ? card.use : -1 },
          { to: "battery", text: root.now.batteries.length ? root.n(root.now.batteries[0].level) + "%   " + root.t(root.now.batteries[0].status) : "", use: root.now.batteries.length ? root.now.batteries[0].level : -1, calm: true }
        ].filter(function(row) { return row.text !== "" })
        Rectangle {
          id: line
          required property var modelData
          width: root.width
          height: Style.space(42)
          radius: Style.cornerRadius
          color: touch.containsMouse ? Util.alpha(root.ink, 0.08) : "transparent"
          Label { x: Style.space(6); y: Style.space(6); text: root.t(line.modelData.to) }
          Label { anchors.right: parent.right; anchors.rightMargin: Style.space(6); y: Style.space(6); text: line.modelData.text }
          Meter { visible: line.modelData.use >= 0; x: Style.space(6); y: Style.space(29); width: parent.width - 2 * x; use: Math.max(0, line.modelData.use); fill: line.modelData.calm || use < 90 ? root.main : Commons.Color.urgent }
          MouseArea { id: touch; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.host.section = line.modelData.to }
        }
      }
      Fact { name: root.t("uptime"); value: Format.duration(root.now.cpu.uptime, strings, root.n) }
    }
  }

  Component {
    id: cpu
    Column {
      spacing: Style.space(3)
      readonly property var c: root.now.cpu
      Plot {
        series: [{ key: "user", color: root.main }, { key: "system", color: root.second }, { key: "nice", color: root.third }, { key: "iowait", color: root.third }, { key: "other", color: root.third }]
        scale: root.n(root.now.cpu.use) + "%"
      }
      Fact { name: root.t("user"); value: root.n(c.user, 1) + "%"; mark: root.main }
      Fact { name: root.t("system"); value: root.n(c.system, 1) + "%"; mark: root.second }
      Fact { name: root.t("nice"); value: root.n(c.nice, 1) + "%"; mark: root.third }
      Fact { name: root.t("iowait"); value: root.n(c.iowait, 1) + "%"; mark: root.third }
      Heading { text: root.t("cores") }
      Row {
        id: cores
        readonly property int count: Math.max(1, c.cores.length)
        width: root.width
        height: Style.space(34)
        spacing: Math.max(1, Math.min(Style.space(3), width / count / 5))
        Repeater {
          model: cores.count
          Rectangle {
            required property int index
            readonly property real use: c.cores[index] || 0
            width: (cores.width - cores.spacing * (cores.count - 1)) / cores.count
            height: cores.height
            color: Util.alpha(root.ink, 0.08)
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: parent.height * parent.use / 100; color: parent.use >= 90 ? Commons.Color.urgent : root.main }
          }
        }
      }
      Fact { name: root.t("load"); value: c.load.map(function(x) { return root.n(x, 2) }).join("  ") }
      Fact { name: root.t("frequency"); value: c.mhz ? root.n(c.mhz.now / 1000, 2) + " GHz  (" + root.n(c.mhz.top / 1000, 2) + ")" : "" }
      Fact { name: root.t("temperature"); value: root.heat(root.now.sensors.cpu) }
      Fact { name: root.t("processes"); value: root.more ? root.n(root.more.processes) : " " }
      Fact { name: root.t("uptime"); value: Format.duration(c.uptime, strings, root.n) }
      Programs { title: root.t("programs"); rows: root.leaders ? root.leaders.cpu : null; write: function(row) { return root.n(row.cpu, 1) + "%" } }
    }
  }

  Component {
    id: memory
    Column {
      spacing: Style.space(3)
      readonly property var m: root.now.memory
      Plot { series: [{ key: "memory", color: root.main }, { key: "cache", color: root.third }]; scale: root.n(root.now.memory.use) + "%" }
      Fact { name: root.t("used"); value: root.part(m.used, m.total); mark: root.main }
      Fact { name: root.t("cache"); value: root.bytes(m.cache + m.buffers); mark: root.third }
      Fact { name: root.t("available"); value: root.bytes(m.available) }
      Fact { name: root.t("pressure"); value: m.pressure === null ? "" : root.n(m.pressure, 1) + "%" }
      Fact { name: root.t("swap"); value: m.swapTotal ? root.part(m.swapUsed, m.swapTotal) : "" }
      Fact { name: root.t("squeezed"); value: m.squeezed && m.squeezed.from > 1048576 ? root.bytes(m.squeezed.from) + " → " + root.bytes(m.squeezed.to) : "" }
      Programs { title: root.t("programs.memory"); rows: root.leaders ? root.leaders.memory : null; write: function(row) { return root.bytes(row.memory) } }
    }
  }

  Component {
    id: network
    Column {
      spacing: Style.space(3)
      readonly property var w: root.now.network
      Plot { id: flow; series: [{ key: "down", color: root.main }, { key: "up", color: root.second }]; peak: 0; least: 20480; mirrored: true }
      Fact { name: root.t("down"); value: root.rate(w.down); mark: root.main }
      Fact { name: root.t("up"); value: root.rate(w.up); mark: root.second }
      Fact { name: root.t("total"); value: "↓ " + root.bytes(w.downTotal) + "   ↑ " + root.bytes(w.upTotal) }
      Repeater {
        model: root.more ? root.more.interfaces : []
        Column {
          required property var modelData
          width: root.width
          Heading { text: modelData.name + (modelData.speed ? "  " + root.n(modelData.speed) + " Mbit/s" : "") }
          Fact { name: "↓ " + root.rate(modelData.down); value: "↑ " + root.rate(modelData.up) }
          Fact { name: root.t("signal"); value: modelData.signal ? root.n(modelData.signal) + " dBm" : "" }
          Repeater { model: modelData.addresses; Fact { required property string modelData; name: root.t("address"); value: modelData; copies: modelData } }
          Fact { name: root.t("errors"); value: modelData.errors + modelData.drops > 0 ? root.n(modelData.errors + modelData.drops) : "" }
        }
      }
      Fact { name: root.t("gateway"); value: w.gateway; copies: w.gateway }
      Item {
        width: root.width
        height: ask.height + Style.space(4)
        readonly property string known: root.service.publicAddress
        Label { anchors.verticalCenter: parent.verticalCenter; text: root.t("public"); opacity: 0.75 }
        Choice {
          id: ask
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: parent.known === "" ? root.t("public.ask") : parent.known === "…" ? root.t("public.asking") : parent.known === "?" ? root.t("public.failed") : parent.known
          onPicked: root.service.askAddress()
        }
      }
      Programs { title: root.t("programs.network"); rows: root.leaders ? root.leaders.network : null; write: function(row) { return "↓ " + root.rate(row.down) + "  ↑ " + root.rate(row.up) } }
    }
  }

  Component {
    id: disk
    Column {
      spacing: Style.space(3)
      Plot { series: [{ key: "read", color: root.main }, { key: "write", color: root.second }]; peak: 0; least: 20480; mirrored: true }
      Fact { name: root.t("read"); value: root.diskRate(root.now.disk.read); mark: root.main }
      Fact { name: root.t("write"); value: root.diskRate(root.now.disk.write); mark: root.second }
      Repeater {
        model: root.more ? root.more.volumes : []
        Column {
          required property var modelData
          width: root.width
          topPadding: Style.space(5)
          spacing: Style.space(3)
          Fact { name: modelData.point; value: root.t("free").arg(root.bytes(modelData.free)) + "  (" + root.n(modelData.use) + "%)" }
          Meter { width: root.width; use: modelData.use }
        }
      }
      Repeater {
        model: root.now.disk.drives.length
        Fact {
          required property int index
          readonly property var d: root.now.disk.drives[index] || null
          name: d ? d.name : ""
          value: d ? root.t("busy") + " " + root.n(d.busy) + "%" : ""
        }
      }
      Programs { title: root.t("programs.disk"); rows: root.leaders ? root.leaders.disk : null; write: function(row) { return root.t("read") + " " + root.diskRate(row.read) + "  " + root.t("write") + " " + root.diskRate(row.write) } }
    }
  }

  Component {
    id: gpu
    Column {
      spacing: Style.space(3)
      Label { visible: !root.now.gpus || !root.now.gpus.length; text: root.t(root.now.gpus ? "nothing" : "measuring"); opacity: 0.7 }
      Plot { visible: !!root.now.gpus && root.now.gpus.some(function(g) { return g.use !== undefined }); series: [{ key: "gpu", color: root.main }] }
      Repeater {
        model: root.now.gpus ? root.now.gpus.length : 0
        Column {
          required property int index
          readonly property var g: root.now.gpus && root.now.gpus[index] || ({ name: "" })
          width: root.width
          spacing: Style.space(3)
          Heading { text: g.name }
          Label { visible: g.asleep === true; text: root.t("asleep"); opacity: 0.7 }
          Fact { name: root.t("load.gpu"); value: g.use !== undefined ? root.n(g.use) + "%" : ""; mark: root.main }
          Fact { name: root.t("vram"); value: g.memTotal ? root.part(g.memUsed, g.memTotal) : "" }
          Meter { visible: !!g.memTotal; width: root.width; use: g.memTotal ? 100 * g.memUsed / g.memTotal : 0 }
          Fact { name: root.t("temperature"); value: root.heat(g.temperature) }
          Fact { name: root.t("power"); value: g.power !== undefined ? root.n(g.power, 1) + " W" : "" }
          Fact { name: root.t("frequency"); value: g.mhz ? root.n(g.mhz) + " MHz" : "" }
        }
      }
    }
  }

  Component {
    id: sensors
    Column {
      spacing: Style.space(3)
      Plot { visible: !!root.now.sensors.cpu; series: [{ key: "heat", color: root.main }]; scale: root.heat(root.now.sensors.cpu) }
      Flickable {
        width: root.width
        height: Math.min(contentHeight, Style.space(420))
        contentHeight: list.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
          id: list
          width: parent.width
          Repeater {
            model: ["temperature", "fan", "power", "voltage", "current"]
            Column {
              id: kind
              required property string modelData
              readonly property var rows: root.more ? root.more.sensors.filter(function(s) { return s.kind === modelData }) : []
              visible: rows.length > 0
              width: root.width
              Heading { text: root.t(kind.modelData) }
              Repeater {
                model: kind.rows.length
                Fact {
                  required property int index
                  readonly property var s: kind.rows[index] || null
                  name: s ? s.chip + "  " + (s.label || root.n(s.index)) : ""
                  value: !s ? "" : s.kind === "temperature" ? root.heat(s.value) : s.kind === "fan" ? root.n(s.value) + " rpm"
                    : root.n(s.value, 2) + ({ power: " W", voltage: " V", current: " A" })[s.kind]
                }
              }
            }
          }
        }
      }
      Label { visible: !root.more || !root.more.sensors.length; text: root.t(root.more ? "nothing" : "measuring"); opacity: 0.7 }
    }
  }

  Component {
    id: battery
    Column {
      spacing: Style.space(3)
      Plot { series: [{ key: "battery", color: root.main }] }
      Repeater {
        model: root.now.batteries.length
        Column {
          required property int index
          readonly property var b: root.now.batteries[index] || ({ name: "", level: 0, status: "" })
          width: root.width
          spacing: Style.space(3)
          Heading { text: b.name }
          Fact { name: root.t(b.status || "Unknown"); value: root.n(b.level) + "%" }
          Meter { width: root.width; use: b.level; fill: b.level <= 10 ? Commons.Color.urgent : root.main }
          Fact { name: root.t(b.status === "Charging" ? "untilfull" : "remaining"); value: b.minutes ? Format.duration(b.minutes * 60, strings, root.n) : "" }
          Fact { name: root.t("power"); value: b.watts !== undefined ? root.n(b.watts, 1) + " W" : "" }
          Fact { name: root.t("health"); value: b.health ? root.n(b.health) + "%" : "" }
          Fact { name: root.t("cycles"); value: b.cycles ? root.n(b.cycles) : "" }
        }
      }
    }
  }
}
