import QtQuick
import qs.Commons

// Stacked areas, or one line up and one down from the middle when `mirrored`.
Canvas {
  id: graph

  property var points: []
  // [{ key, color }], the lowest first.
  property var series: []
  // The top of the graph; 0 follows the highest value.
  property real peak: 100
  property real least: 1
  property int slots: 120
  property bool mirrored: false
  property color ground: "transparent"
  readonly property real highest: {
    if (peak > 0) return peak
    var best = least
    for (var i = 0; i < points.length; i++) {
      var sum = 0
      for (var s = 0; s < series.length; s++) sum = mirrored ? Math.max(sum, points[i][series[s].key] || 0) : sum + (points[i][series[s].key] || 0)
      best = Math.max(best, sum)
    }
    return best
  }

  onPointsChanged: requestPaint()
  onSeriesChanged: requestPaint()
  onWidthChanged: requestPaint()
  onHeightChanged: requestPaint()

  onPaint: {
    var ctx = getContext("2d"), n = points.length, step = width / Math.max(1, slots - 1)
    ctx.reset()
    ctx.fillStyle = ground
    ctx.fillRect(0, 0, width, height)
    if (!n) return
    var half = height / 2, base = []
    for (var i = 0; i < n; i++) base.push(0)
    for (var s = 0; s < series.length; s++) {
      var up = mirrored && s === 0, scale = (mirrored ? half - 1 : height - 1) / highest, key = series[s].key
      function y(value) { return mirrored ? (up ? half - value * scale : half + value * scale) : height - value * scale }
      var tops = points.map(function(p, i) { return Math.min(highest, (mirrored ? 0 : base[i]) + Math.max(0, p[key] || 0)) })
      ctx.beginPath()
      var x0 = width - (n - 1) * step
      if (n === 1) x0 = width - step
      for (var a = 0; a < n; a++) ctx.lineTo(x0 + a * step, y(tops[a]))
      if (n === 1) ctx.lineTo(width, y(tops[0]))
      for (var b = n - 1; b >= 0; b--) ctx.lineTo((n === 1 ? width : x0 + b * step), y(mirrored ? 0 : base[b]))
      if (n === 1) ctx.lineTo(x0, y(mirrored ? 0 : base[0]))
      ctx.closePath()
      ctx.fillStyle = Util.alpha(series[s].color, 0.55)
      ctx.fill()
      ctx.beginPath()
      for (var c = 0; c < n; c++) ctx.lineTo(x0 + c * step, y(tops[c]))
      ctx.strokeStyle = series[s].color
      ctx.lineWidth = 1
      ctx.stroke()
      if (!mirrored) base = tops
    }
  }
}
