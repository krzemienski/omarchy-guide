import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons as Commons
import "Format.js" as Format

// One collector for all bars. It reads the cheap numbers all the time and the dear ones only while a card is open.
Item {
  id: root

  property var shell: null
  property var data_: null
  property var detail: null
  // The last four minutes by sample, and up to a day by minute. Kept in memory only.
  property var recent: []
  property var minutes: []
  property int revision: 0
  property var limits: ({})
  property real interval: 2
  property bool wantGpu: false
  property var viewers: []
  readonly property bool watched: viewers.length > 0
  property string publicAddress: ""
  property bool failed: false

  property var pendingMinute: []
  property var held: ({})
  property int restarts: 0

  // Every bar hands over the same settings.
  function configure(settings) {
    var items = settings.items || [], alerts = settings.alerts || {}
    interval = Math.max(1, Math.min(30, Number(settings.interval) || 2))
    wantGpu = items.indexOf("gpu") >= 0
    limits = alerts
  }

  function watch(owner, on) {
    var rest = viewers.filter(function(v) { return v !== owner })
    if (on) rest.push(owner)
    viewers = rest
  }

  function tell(line) { if (collector.running) collector.write(line + "\n") }
  onWatchedChanged: { if (!watched) detail = null; tell("detail " + (watched ? 1 : 0)) }
  onWantGpuChanged: tell("gpu " + (wantGpu ? 1 : 0))
  onIntervalChanged: tell("interval " + interval)

  function points(range) {
    if (range === "now") return recent
    return range === "hour" ? minutes.slice(-60) : minutes
  }

  function take(line) {
    var parsed
    try { parsed = JSON.parse(line) } catch (e) { return }
    failed = false
    restarts = 0
    data_ = parsed
    if (parsed.detail && watched) detail = parsed.detail
    var one = Format.point(parsed)
    recent = recent.concat([one]).slice(-120)
    pendingMinute.push(one)
    if (pendingMinute.length * interval >= 60) {
      minutes = minutes.concat([Format.average(pendingMinute)]).slice(-1440)
      pendingMinute = []
    }
    revision++
    var due = Format.warnings(parsed, limits, held, interval)
    for (var name in due) {
      var value = name === "temperature" ? Format.heat(due[name], false, Commons.I18n.formatNumber) + "C" : Commons.I18n.formatNumber(due[name], 0)
      Quickshell.execDetached(["omarchy-notification-send", strings.t("alert"), strings.t("alert." + name).arg(value)])
    }
  }

  function askAddress() { if (!asker.running) { publicAddress = "…"; asker.running = true } }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  Process {
    id: collector
    running: true
    stdinEnabled: true
    command: ["python3", "-I", Qt.resolvedUrl("stats.py").toString().replace(/^file:\/\//, "")]
    stdout: SplitParser { onRead: function(line) { root.take(line) } }
    onStarted: {
      root.tell("interval " + root.interval)
      root.tell("gpu " + (root.wantGpu ? 1 : 0))
      root.tell("detail " + (root.watched ? 1 : 0))
    }
    // Old numbers must not pass for new ones.
    onExited: { root.failed = true; root.data_ = null; root.detail = null; root.revision++; again.restart() }
  }
  // Slower each time, so a collector that cannot run does not keep the machine busy.
  Timer { id: again; interval: Math.min(60000, 1000 * Math.pow(2, root.restarts)); onTriggered: { root.restarts++; collector.running = true } }

  // The only thing here that uses the network, and only after a click.
  Process {
    id: asker
    command: ["curl", "-fsS", "--proto", "=https", "--max-time", "6", "--max-filesize", "100", "https://api.ipify.org"]
    stdout: StdioCollector {
      onStreamFinished: root.publicAddress = /^[0-9a-fA-F.:]{3,45}$/.test(text.trim()) ? text.trim() : "?"
    }
  }
}
