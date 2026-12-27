.pragma library

// Hyprland's numbers for special workspaces are not to be relied on, so those go by name.
function spaceKey(id, name) { return id > 0 ? String(id) : String(name) }

// The workspaces to show, in order: the ones of this monitor by number with one empty one after the last used,
// then other monitors' workspaces, then the scratchpad and minimized windows.
// `workspaces` is [{ id, name, monitor }], `used` the keys of those that hold a window.
function spaces(workspaces, used, monitor, focused) {
  var own = [], guests = [], special = []
  workspaces.forEach(function(w) {
    var row = { key: spaceKey(w.id, w.name), id: w.id, name: String(w.name), real: false }
    if (w.id < 0 && row.name.indexOf("special") === 0) {
      if (used.indexOf(row.key) >= 0) special.push(row)
    } else if (w.monitor && w.monitor !== monitor) {
      if (used.indexOf(row.key) >= 0) guests.push(row)
    } else {
      row.real = true
      own.push(row)
    }
  })
  function byId(a, b) { return a.id - b.id }
  function empty(row) { return used.indexOf(row.key) < 0 }
  // Omarchy gives every monitor a block of ten numbers.
  var numbers = own.filter(function(row) { return row.id > 0 })
  var base = Math.floor((Math.max(1, focused) - 1) / 10) * 10
  var block = numbers.filter(function(row) { return row.id > base && row.id <= base + 10 })
  var last = block.reduce(function(top, row) { return empty(row) ? top : Math.max(top, row.id) }, base)
  var taken = workspaces.some(function(w) { return w.id === last + 1 })
  if (!numbers.some(empty) && last < base + 10 && !taken)
    own.push({ key: String(last + 1), id: last + 1, name: String(last + 1), real: true })
  return own.sort(byId).concat(guests.sort(byId), special.sort(function(a, b) { return a.name < b.name ? 1 : -1 }))
}

// Largest previews that fit: try every row count, keep the largest result. As in GNOME, windows keep about the place
// they have on the screen (rows from top to bottom, each from left to right) and about their sizes beside each other,
// with small ones somewhat enlarged. `list` is [{ aspect, cx, cy, high }], `high` in parts of the monitor's height;
// the answer is in reading order, `i` is the place in `list`. `most` limits the height of the largest.
function layout(list, width, height, gap, label, most) {
  var order = list.map(function(item, i) {
    var high = Math.max(0.05, Math.min(1, item.high || 1))
    return { i: i, aspect: item.aspect, cx: item.cx, cy: item.cy, size: high * (1.5 - 0.5 * high) }
  }).sort(function(a, b) { return a.cy - b.cy || a.cx - b.cx || a.i - b.i })
  var n = order.length, best = null
  var largest = order.reduce(function(top, item) { return Math.max(top, item.size) }, 0)
  // Never so small that it cannot be recognised beside a large one.
  order.forEach(function(item) { item.size = Math.max(0.4, item.size / largest); item.wide = item.aspect * item.size })
  for (var rows = 1; rows <= n; rows++) {
    var per = Math.ceil(n / rows), h = (height - gap * (rows - 1)) / rows - label
    if (h <= 0) break
    for (var s = 0; s < n; s += per) {
      var part = order.slice(s, s + per)
      var sum = part.reduce(function(a, b) { return a + b.wide }, 0)
      h = Math.min(h, (width - gap * (part.length - 1)) / sum)
    }
    if (h > 0 && (!best || h > best.h)) best = { h: h, per: per }
  }
  var out = []
  if (!best) return out
  var tall = Math.min(best.h, height * most), used = Math.ceil(n / best.per)
  var y = Math.max(0, (height - used * (tall + label) - gap * (used - 1)) / 2)
  for (var i = 0; i < n; i += best.per) {
    var row = order.slice(i, i + best.per).sort(function(a, b) { return a.cx - b.cx || a.cy - b.cy || a.i - b.i })
    var total = row.reduce(function(a, b) { return a + b.wide * tall }, 0) + gap * (row.length - 1)
    var x = (width - total) / 2
    for (var j = 0; j < row.length; j++) {
      var high = row[j].size * tall
      out.push({ i: row[j].i, x: x, y: y + tall - high, w: row[j].wide * tall, h: high, row: i / best.per })
      x += row[j].wide * tall + gap
    }
    y += tall + label + gap
  }
  return out
}

// Every typed word has to appear somewhere in the text.
function matches(text, query) {
  var hay = String(text || "").toLowerCase()
  return query.toLowerCase().trim().split(/\s+/).every(function(word) { return hay.indexOf(word) >= 0 })
}

// The bar's own panels, which Omarchy's menu doesn't list under these words.
var PANELS = [
  { label: "Wi-Fi and network", icon: "󰖩", panel: "omarchy.network", search: "wifi wi-fi network internet ethernet vpn" },
  { label: "Bluetooth", icon: "󰂯", panel: "omarchy.bluetooth", search: "bluetooth headphones devices" },
  { label: "Sound", icon: "󰕾", panel: "omarchy.audio", search: "sound audio volume microphone speaker output" },
  { label: "Displays", icon: "󰍹", panel: "omarchy.monitor", search: "displays monitor screen resolution scale brightness" },
  { label: "Power and battery", icon: "󰁹", panel: "omarchy.power", search: "power battery profile performance" }
]

// Omarchy's menu as searchable places. A hit only ever opens a menu; it never
// runs the row's action, so pressing Return can't change a setting by surprise.
function settings(raw) {
  var text = String(raw || "").split("\n").filter(function(line) { return !/^\s*\/\//.test(line) }).join("\n")
  var rows
  try { rows = JSON.parse(text.replace(/,(\s*[}\]])/g, "$1")) } catch (e) {
    console.warn("gnome-apps: could not read Omarchy's menu:", e)
    return []
  }
  var out = PANELS.map(function(p) { return { label: p.label, icon: p.icon, iconFont: "", path: "", panel: p.panel, search: p.search } })
  for (var id in rows) {
    var row = rows[id], top = id.split(".")[0]
    if (["setup", "appearance", "trigger", "learn"].indexOf(top) < 0 || !row || !row.label || row.when) continue
    var parent = id.indexOf(".") > 0 ? id.slice(0, id.lastIndexOf(".")) : id
    var up = rows[parent]
    out.push({
      label: String(row.title || row.label), icon: String(row.icon || ""), iconFont: String(row.iconFont || ""),
      path: up && parent !== id ? String(up.label || "") : "",
      route: row.action || row.target ? parent : id,
      search: [row.label, row.title, row.description, (row.aliases || []).join(" "), up ? up.label : ""].join(" ")
    })
  }
  return out
}

function rankFiles(paths, query, home) {
  var q = query.toLowerCase().trim()
  return paths.filter(Boolean).slice(0, 200).map(function(path) {
    var folder = path.slice(-1) === "/"
    var clean = folder ? path.slice(0, -1) : path
    var name = clean.slice(clean.lastIndexOf("/") + 1), lower = name.toLowerCase()
    var parent = clean.slice(0, clean.lastIndexOf("/"))
    var score = (lower === q ? 0 : lower.indexOf(q) === 0 ? 1 : 2) * 100 + clean.split("/").length
    return {
      path: clean, name: name, folder: folder, score: score,
      where: parent.indexOf(home) === 0 ? "~" + parent.slice(home.length) : parent,
      image: !folder && /\.(png|jpe?g|webp|gif|bmp|svg)$/i.test(name)
    }
  }).sort(function(a, b) { return a.score - b.score || (a.path < b.path ? -1 : 1) })
}

function fileIcon(file) {
  if (file.folder) return ["folder", "inode-directory"]
  var ext = file.name.slice(file.name.lastIndexOf(".") + 1).toLowerCase()
  if (/^(mp4|mkv|webm|mov|avi)$/.test(ext)) return ["video-x-generic", "text-x-generic"]
  if (/^(mp3|flac|ogg|wav|m4a)$/.test(ext)) return ["audio-x-generic", "text-x-generic"]
  if (/^(zip|gz|xz|zst|7z|tar)$/.test(ext)) return ["package-x-generic", "text-x-generic"]
  if (ext === "pdf") return ["application-pdf", "x-office-document", "text-x-generic"]
  return ["text-x-generic", "text-plain"]
}
