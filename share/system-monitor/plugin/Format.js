.pragma library

// `write` is Omarchy's formatNumber(value, decimals), so numbers follow the language.
function scaled(value, base, units, write) {
  var v = Math.max(0, Number(value) || 0), i = 0
  while (v >= base * 0.9995 && i < units.length - 1) { v /= base; i++ }
  return write(v, i === 0 || v >= 99.95 ? 0 : 1) + " " + units[i]
}

function bytes(value, write) { return scaled(value, 1024, ["B", "KB", "MB", "GB", "TB", "PB"], write) }

function rate(value, bits, write) {
  return bits ? scaled(value * 8, 1000, ["bit/s", "kbit/s", "Mbit/s", "Gbit/s"], write) : scaled(value, 1024, ["B/s", "KB/s", "MB/s", "GB/s"], write)
}

// For the bar: always at most four characters and a letter.
function short(value, bits, write) {
  var v = Math.max(0, Number(value) || 0) * (bits ? 8 : 1), base = bits ? 1000 : 1024, units = ["K", "M", "G", "T"], i = 0
  v /= base
  while (v >= 999.5 && i < units.length - 1) { v /= base; i++ }
  return write(v, v < 9.95 && i > 0 ? 1 : 0) + units[i]
}

function heat(celsius, fahrenheit, write) {
  if (celsius === null || celsius === undefined) return ""
  return write(fahrenheit ? celsius * 9 / 5 + 32 : celsius, 0) + "°"
}

function duration(seconds, strings, write) {
  var m = Math.floor((Number(seconds) || 0) / 60), h = Math.floor(m / 60), d = Math.floor(h / 24)
  if (d > 0) return strings.t("days").arg(write(d, 0)).arg(write(h % 24, 0))
  if (h > 0) return strings.t("hours").arg(write(h, 0)).arg(write(m % 60, 0))
  return strings.t("minutes").arg(write(m, 0))
}

// One sample as a point of the graphs.
function point(data) {
  var gpu = (data.gpus || []).filter(function(g) { return g.use !== undefined })[0]
  var c = data.cpu, m = data.memory
  return {
    use: c.use, user: c.user, system: c.system, nice: c.nice, iowait: c.iowait, other: c.other, mhz: c.mhz ? c.mhz.now : 0,
    memory: m.use, cache: m.total ? Math.min(100 - m.use, 100 * (m.cache + m.buffers) / m.total) : 0, swap: m.swapUse,
    down: data.network.down, up: data.network.up, read: data.disk.read, write: data.disk.write,
    heat: data.sensors.cpu || 0, fan: data.sensors.fans.length ? data.sensors.fans[0] : 0, gpu: gpu ? gpu.use : 0,
    battery: data.batteries.length ? data.batteries[0].level : 0
  }
}

function average(points) {
  var out = {}
  for (var key in points[0]) out[key] = points.reduce(function(sum, p) { return sum + p[key] }, 0) / points.length
  return out
}

// Which warnings are due: { name: value }. `held` counts how long each has been over its limit, in seconds.
function warnings(data, limits, held, seconds) {
  var now = { cpu: data.cpu.use, memory: data.memory.use, temperature: data.sensors.cpu || 0, disk: data.disk.use }
  var wait = { cpu: 60, memory: 30, temperature: 30, disk: 0 }, due = {}
  for (var name in now) {
    var limit = Number(limits[name]) || 0
    if (limit > 0 && now[name] >= limit) {
      held[name] = (held[name] || 0) + seconds
      if (held[name] > wait[name] && !held[name + ".told"]) { held[name + ".told"] = true; due[name] = now[name] }
    } else if (!limit || now[name] < limit - 5) {
      // Only a clear fall counts as over, so a value at the edge does not warn again and again.
      held[name] = 0
      held[name + ".told"] = false
    }
  }
  return due
}
