-- GNOME's two Super-key habits on Omarchy (Hyprland):
--   Super + Space   "Switch applications": one entry per app, from every workspace.
--                   Tap for the last app. Hold Super and press Space to step, let go to switch.
--   Super alone     The overview: every open window, and search as you type.
-- The key logic lives here; the gnomeways.apps shell plugin only draws.

local M = {}

-- gnome-ways adds settings and an error log; without it these stand in.
local has_core, core = pcall(require, "hypr.gnome_ways.core")
if not has_core or type(core) ~= "table" or not core.guard then
  core = { settings = {} }
  function core.guard(name, fn, cleanup)
    return function(...)
      local ok, err = pcall(fn, ...)
      if ok then return end
      if cleanup then pcall(cleanup) end
      print("gnome-apps: " .. name .. ": " .. tostring(err))
    end
  end
end

local POPUP_DELAY = core.settings.popup_delay or 150 -- ms before the icons show, so a quick tap never flashes them (GNOME's value)
local POPUP = core.settings.popup ~= false            -- false keeps the switcher and turns only the picture off
local OVERVIEW = core.settings.overview ~= false      -- false leaves Super alone without a meaning
local SETTLE = core.settings.settle or 400           -- ms a window keeps focus before it counts as used (skips windows the pointer crosses)
local PREVIEWS = core.settings.previews ~= false     -- false shows an icon and a title instead of a window's picture
local ALT_TAB = core.settings.alt_tab or "off"        -- "workspace" (its windows), "same" (as Super+Space) or "off" (Omarchy's own)
local APP_WINDOWS = core.settings.app_windows or "off" -- "on" gives Super+` to the windows of one app
local SUPER_TAB = core.settings.super_tab or "off"    -- "apps" makes Super+Tab the same as Super+Space
local SUPER = { [133] = true, [134] = true }
-- What is switched, and the modifier that is held meanwhile. The rest of the engine is the same for all of them.
local HOLD = {
  super = { codes = SUPER, names = { "Super_L", "Super_R" } },
  alt = { codes = { [64] = true, [108] = true }, names = { "Alt_L", "Alt_R" } },
}
local MODES = {
  apps = { hold = HOLD.super, submap = "gnome-apps" },
  app_windows = { hold = HOLD.super, submap = "gnome-apps-windows", one_app = true },
  workspace_windows = { hold = HOLD.alt, submap = "gnome-apps-alt", titles = true },
  alt_apps = { hold = HOLD.alt, submap = "gnome-apps-alt" },
}
local MINIMIZED = "special:minimized"

-- On _G so tests can set the order. A reload starts a new Lua state, so nothing here survives one by itself.
local mem = { order = {}, subscriptions = {} }
_G.gnome_apps_state = mem

-- Omarchy also runs this file outside Hyprland to build its key list, with a stand-in `hl` that answers every name.
local LIVE = hl.gnome_ways_probe == nil

local function uptime_ms()
  local file = LIVE and io.open("/proc/uptime")
  if not file then return 0 end
  local seconds = file:read("n")
  file:close()
  return math.floor((seconds or 0) * 1000)
end
-- Keeps rising over a reload and a clock change, because the popup ignores any number it has already passed.
mem.seq = uptime_ms()

local session   -- the open switcher, or nil
local opening   -- presses made while a menu is still closing, or nil; `mode` is the switcher they are for
local tap_armed = false

-- Logs in the lab when its logger is loaded, and to a file while `debug = true` is in the user's settings.
local function trace(event, fields)
  if _G.VP then _G.VP.log(event, fields or {}) end
  local file = LIVE and core.settings.debug and io.open(os.getenv("HOME") .. "/.local/state/gnome-ways/debug.log", "a")
  if not file then return end
  local parts = { os.date("%H:%M:%S"), tostring(uptime_ms()), event }
  for name, value in pairs(fields or {}) do parts[#parts + 1] = name .. "=" .. tostring(value) end
  file:write(table.concat(parts, " "), "\n")
  file:close()
end

local function send(message)
  hl.dispatch(hl.dsp.event("gnome-apps:" .. message))
end

-- Tiling can press a window down to no height at all, or less. Asking the compositor for a picture of one ends the whole
-- shell, so the drawing side is told which windows to show as an icon. 16 px leaves room for one more halving.
local FLAT, TOO_MANY = 16, 60 -- one event carries at most 1024 bytes
local told
local function tell_flat(always)
  local list = {}
  for _, window in ipairs(hl.get_windows({ mapped = true }) or {}) do
    if window.size.x < FLAT or window.size.y < FLAT then list[#list + 1] = (window.address:gsub("0x", "")) end
  end
  local flat = #list > TOO_MANY and "all" or table.concat(list, ",")
  if always or flat ~= told then
    told = flat
    send("flat:" .. flat)
  end
end

local function next_seq()
  mem.seq = mem.seq + 1
  return mem.seq
end

local function active_address()
  local window = hl.get_active_window()
  return window and window.address or nil
end

-- The order survives a reload (every theme change is one) in a small file in memory.
local ORDER_FILE
do
  local runtime, instance = os.getenv("XDG_RUNTIME_DIR"), os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
  if LIVE and runtime and instance then ORDER_FILE = runtime .. "/gnome-apps-order-" .. instance end
end

local function load_order()
  local file = ORDER_FILE and io.open(ORDER_FILE)
  if not file then return end
  for address in file:lines() do mem.order[#mem.order + 1] = address end
  file:close()
end
load_order()

local function save_order()
  local file = ORDER_FILE and io.open(ORDER_FILE, "w")
  if not file then return end
  file:write(table.concat(mem.order, "\n"), "\n")
  file:close()
end

local function forget(address)
  for i, known in ipairs(mem.order) do
    if known == address then
      table.remove(mem.order, i)
      return
    end
  end
end

local function record(address)
  if not address or mem.order[1] == address then return end
  forget(address)
  table.insert(mem.order, 1, address)
  mem.order[201] = nil
  save_order()
end

-- While the switcher is open only its own keys work, so any error must give the keyboard back.
local function abort()
  local ended = session
  session, opening = nil, nil
  hl.dispatch(hl.dsp.submap("reset"))
  if ended then
    ended.popup:set_enabled(false)
    ended.watch:set_enabled(false)
  end
  send("hide:" .. next_seq())
end

local function guard(name, callback)
  return core.guard("apps " .. name, callback, abort)
end

local function after(ms, name, callback)
  return hl.timer(guard(name, callback), { type = "oneshot", timeout = ms })
end

local function on(event, callback)
  table.insert(mem.subscriptions, hl.on(event, guard(event, callback)))
end

on("window.active", function(window)
  if mem.settle then mem.settle:set_enabled(false) end
  local address = window and window.address
  if not address then return end
  if mem.pending then
    -- Going to another workspace focuses that workspace's old window first.
    if mem.pending == address then
      mem.pending = nil
      record(address)
    end
    return
  end
  mem.settle = after(SETTLE, "settle", function()
    if active_address() == address then record(address) end
  end)
end)

local function app_of(window)
  for _, name in ipairs({ window.class or "", window.initial_class or "" }) do
    if name ~= "" then return name end
  end
  return window.address
end

-- Apps, most recently used first; minimized-only apps last, as in GNOME. Each is a list of its windows, newest first.
-- With `workspace`, only that workspace, and every window is an entry of its own.
local function running_apps(on_workspace)
  local rank = {}
  for i, address in ipairs(mem.order) do rank[address] = i end

  local windows = {}
  for _, window in ipairs(hl.get_windows({ mapped = true }) or {}) do
    local workspace = window.workspace
    local minimized = workspace and workspace.name == MINIMIZED
    local wanted = workspace and (minimized or (not workspace.special and not window.hidden))
    if wanted and (not on_workspace or workspace.id == on_workspace) then
      windows[#windows + 1] = {
        address = window.address,
        app = on_workspace and window.address or app_of(window),
        minimized = minimized and 1 or 0,
        rank = rank[window.address] or (1000 + (window.focus_history_id or 999)),
      }
    end
  end
  table.sort(windows, function(a, b)
    if a.minimized ~= b.minimized then return a.minimized < b.minimized end
    if a.rank ~= b.rank then return a.rank < b.rank end
    return a.address < b.address
  end)

  local apps, by_app = {}, {}
  for _, window in ipairs(windows) do
    local app = by_app[window.app]
    if not app then
      app = {}
      by_app[window.app] = app
      apps[#apps + 1] = app
    end
    app[#app + 1] = window.address
  end
  return apps
end

local function find(address)
  for _, window in ipairs(hl.get_windows({ mapped = true }) or {}) do
    if window.address == address then return window end
  end
end

-- A minimized window goes back to the workspace Omarchy's tag says it left.
local function restore(window)
  local selector = "address:" .. window.address
  local tags = window.tags
  if type(tags) == "table" then tags = table.concat(tags, ",") end
  local from = tostring(tags or ""):match("omarchy%-minimized%-from%-([%w_:-]+)")
  if from then
    hl.dispatch(hl.dsp.window.tag({ tag = "-omarchy-minimized-from-" .. from, window = selector }))
  end
  local here = hl.get_active_workspace()
  local target = from or (here and tostring(here.id)) or "1"
  hl.dispatch(hl.dsp.window.move({ workspace = target, follow = false, window = selector }))
end

-- What holds the keyboard: nil, "overview" (ours), "menu" (Omarchy's list menus) or "other".
-- Only the first three may be closed. Anything unknown could be a password or a half-typed text, so it stops us.
local KNOWN = { ["gnome-apps-overview"] = "overview", ["omarchy-menu"] = "menu", ["omarchy-dock-apps"] = "menu" }
local PANEL = "omarchy-keyboard-panel" -- asks for the keyboard on demand, and may hold a Wi-Fi password

local function keyboard_holder()
  local found
  for _, layer in ipairs(hl.get_layers() or {}) do
    local mode, name = layer.keyboard_interactivity or 0, layer.namespace or ""
    if layer.mapped and (mode == 1 or (mode ~= 0 and name == PANEL)) then
      local kind = KNOWN[name]
      if not kind then return "other" end
      found = found == "menu" and found or kind
    end
  end
  return found
end

-- The same menu layer also asks for text (`omarchy menu input`). Its list height is 0 only then; if Omarchy ever
-- renames that function the answer is not a number, and the menu stays open.
local CLOSE_MENU = [[
rows=$(omarchy-shell shell call omarchy.menu dmenuRowListHeight "") || exit 0
[ "${rows%%.*}" -gt 0 ] 2>/dev/null && omarchy-shell -q shell hideAll]]

local CLOSE_WAIT, CLOSE_STEP, CLOSE_SETTLE = 300, 15, 30

-- Runs `next` once nothing holds the keyboard, or `gave_up` if that does not happen in time.
-- Hyprland refuses focus while an overlay has the keyboard, and refocuses a window just after a menu closes.
local function with_keyboard_free(next, gave_up)
  local kind = keyboard_holder()
  if not kind then return next() end
  if kind == "other" then return gave_up() end
  if kind == "overview" then send("close") else hl.exec_cmd(CLOSE_MENU) end
  local waited = 0
  local function look()
    waited = waited + CLOSE_STEP
    local now = keyboard_holder()
    if not now then
      after(CLOSE_SETTLE, "settled", function()
        if keyboard_holder() then gave_up() else next() end
      end)
    elseif now == "other" or waited >= CLOSE_WAIT then
      gave_up()
    else
      after(CLOSE_STEP, "closing", look)
    end
  end
  after(CLOSE_STEP, "closing", look)
end

local function go_to(address)
  local window = find(address)
  if not window then return end
  local home, home_monitor = hl.get_active_workspace(), hl.get_active_monitor()
  home, home_monitor = home and home.id, home_monitor and home_monitor.name
  if window.workspace and window.workspace.name == MINIMIZED then restore(window) end
  if mem.settle then mem.settle:set_enabled(false) end
  mem.pending = address
  local turn = next_seq()
  mem.turn = turn
  hl.dispatch(hl.dsp.focus({ window = "address:" .. address }))
  record(address)
  local landed = active_address() == address
  after(100, "read back", function()
    if mem.turn ~= turn then return end -- another switch came after this one
    local active = active_address()
    trace("FOCUS_AFTER", { addr = active or "none", ok = active == address and 1 or 0 })
    if active == address or not find(address) then return end
    -- An app may hand the focus on to its own dialog. That is still the app the user chose.
    local now, wanted = find(active), find(address)
    if now and app_of(now) == app_of(wanted) then return record(active) end
    -- The list must name what really has the focus.
    forget(address)
    record(active)
    save_order()
    -- Never took it: undo the half switch. Took it and lost it: the user has moved on, so leave the view alone.
    if not landed and home then
      if home_monitor then hl.dispatch(hl.dsp.focus({ monitor = home_monitor })) end
      hl.dispatch(hl.dsp.focus({ workspace = tostring(home) }))
    end
  end)
  after(300, "pending", function()
    if mem.pending == address then mem.pending = nil end
  end)
end

-- For the overview, which closes itself first.
local function dropped() trace("SW_DROPPED", { why = "keyboard held" }) end
function M.focus(address)
  with_keyboard_free(function() go_to(address) end, dropped)
end

local function finish(commit)
  local ended = session
  if not ended then return end
  session = nil
  ended.popup:set_enabled(false)
  ended.watch:set_enabled(false)
  hl.dispatch(hl.dsp.submap("reset"))
  send("hide:" .. next_seq())
  if not commit then return trace("SW_CANCEL") end
  local app = ended.apps[ended.index]
  local address = app and app[math.max(1, ended.window)]
  trace("SW_COMMIT", { sel = address or "none", idx = ended.index })
  if not address or address == active_address() then return end
  local home = hl.get_active_workspace()
  -- A dialog that appeared during the hold keeps the keyboard, and nothing moves behind it.
  with_keyboard_free(function()
    go_to(address)
    if not ended.shown then return end
    -- The screen may have locked during the hold. Lua cannot see that and asking takes about 30 ms, in which the
    -- next key would still reach the old window. So switch first, and take it back if the answer is yes.
    mem.back = { turn = mem.turn, from = ended.from, order = ended.order, home = home and home.id }
    hl.exec_cmd(string.format(
      [[test "$(hyprctl locked)" != true || hyprctl eval 'o.gnome_apps.take_back(%d)']], mem.turn))
  end, dropped)
end

function M.take_back(turn)
  local back = mem.back
  if not back or back.turn ~= turn or mem.turn ~= turn then return end -- a newer switch has taken over
  mem.back = nil
  trace("SW_TAKEN_BACK")
  if back.from and find(back.from) then
    go_to(back.from)
  elseif back.home then
    hl.dispatch(hl.dsp.focus({ workspace = tostring(back.home) }))
  end
  mem.order = back.order
  save_order()
end

-- One event carries at most 1024 bytes, about 70 windows. A longer list is cut to the part around the highlight,
-- and the offset lets the popup still name the right app when one is clicked.
local ROOM, PER_APP = 900, 60

local function draw()
  if not session or not session.shown or not POPUP then return end
  local names = {}
  for i, app in ipairs(session.apps) do
    names[i] = (table.concat(app, "+", 1, math.min(#app, PER_APP)):gsub("0x", ""))
  end
  local first, last = session.index, session.index
  local size = #names[session.index]
  while true do
    local before, behind = names[first - 1], names[last + 1]
    if behind and size + #behind + 1 <= ROOM then
      last, size = last + 1, size + #behind + 1
    elseif before and size + #before + 1 <= ROOM then
      first, size = first - 1, size + #before + 1
    else
      break
    end
  end
  tell_flat(session.told == nil)
  session.told = true
  local flags = (session.mode.titles and "t" or "") .. (PREVIEWS and "p" or "")
  send(string.format("show:%d:%d:%d:%d:%s:%s", next_seq(), session.index - first, session.window - 1, first - 1,
    flags, table.concat(names, ",", first, last)))
end

local function step(direction)
  if session.mode.one_app then
    session.window = (session.window - 1 + direction) % #session.apps[1] + 1
    trace("SW_STEP", { idx = session.window, dir = direction })
    return draw()
  end
  if session.index == 0 and direction < 0 then session.index = 1 end
  session.index = (session.index - 1 + direction) % #session.apps + 1
  session.window = 0
  trace("SW_STEP", { idx = session.index, dir = direction })
  draw()
end

local function held(mode)
  return hl.is_key_down(mode.hold.names[1]) or hl.is_key_down(mode.hold.names[2])
end

local function entries(mode, from)
  if mode.titles then
    local here = hl.get_active_workspace()
    return here and running_apps(here.id) or {}
  end
  local apps = running_apps()
  if not mode.one_app then return apps end
  for _, app in ipairs(apps) do
    for _, address in ipairs(app) do
      if address == from then return #app > 1 and { app } or {} end
    end
  end
  return {}
end

local function start(mode)
  local from = mem.pending and find(mem.pending) and mem.pending or active_address()
  record(from)
  local apps = entries(mode, from)
  local in_first = false
  for _, address in ipairs(apps[1] or {}) do in_first = in_first or address == from end
  if #apps == 0 or (#apps == 1 and in_first and not mode.one_app) then
    trace("SW_NOOP", { n = #apps })
    return false
  end

  session = { mode = mode, apps = apps, index = in_first and 1 or 0, window = mode.one_app and 1 or 0, from = from, shown = false, order = table.move(mem.order, 1, #mem.order, 1, {}) }
  session.popup = after(POPUP_DELAY, "popup", function()
    if session then
      session.shown = true
      draw()
    end
  end)
  -- A release can be missed, for example on another console. Then nobody chose anything: give the keys back and stay.
  local up = 0
  session.watch = hl.timer(guard("watch", function()
    if not session then return end
    up = held(mode) and 0 or up + 1
    if up >= 2 then finish(false) end
  end), { type = "repeat", timeout = 250 })
  hl.dispatch(hl.dsp.submap(mode.submap))
  local names = {}
  for i, app in ipairs(apps) do names[i] = app[1] end
  trace("SW_START", { list = table.concat(names, "|"), active = from or "none" })
  return true
end

function M.step(direction, name)
  local mode = MODES[name or "apps"]
  -- A press that belongs to another switcher is ignored while one is open.
  if session then return session.mode == mode and step(direction) or nil end
  if opening then
    if opening.mode ~= mode then return end
    -- The menu is still closing. A press after a release belongs to a second switch.
    local last = opening[#opening]
    if last.released then opening[#opening + 1] = { steps = { direction } } else table.insert(last.steps, direction) end
    return
  end
  opening = { { steps = { direction } }, mode = mode, name = name }
  hl.dispatch(hl.dsp.submap(mode.submap)) -- already now, so Super+Escape can cancel while a menu closes
  with_keyboard_free(function()
    local switches = opening or {}
    opening = nil
    for _, switch in ipairs(switches) do
      if start(mode) then
        for _, one in ipairs(switch.steps) do step(one) end
        if switch.released then finish(true) end
      end
    end
    if not session then hl.dispatch(hl.dsp.submap("reset")) end
  end, function()
    opening = nil
    hl.dispatch(hl.dsp.submap("reset"))
    trace("SW_DROPPED", { why = "keyboard held" })
  end)
end

-- The windows of the highlighted app (GNOME's second row).
function M.step_window(direction)
  if not session then return end
  if session.mode.one_app then return step(direction) end
  local app = session.apps[session.index]
  if not app or #app < 2 then return end
  if session.window == 0 then
    -- Already in this app: the first press goes to its other window.
    session.window = app[1] == session.from and (direction > 0 and 2 or #app) or 1
  else
    session.window = (session.window - 1 + direction) % #app + 1
  end
  session.shown = true
  draw()
end

function M.leave_windows()
  if session and not session.mode.one_app then
    session.window = 0
    draw()
  end
end

-- A click on an icon, or on a window preview, which names its window.
function M.pick(index, address)
  local app = session and session.apps[index]
  if not app then return end
  session.index, session.window = index, 0
  for i, known in ipairs(app) do
    if known == address then session.window = i end
  end
  finish(true)
end

function M.cancel()
  if opening then
    opening = nil
    hl.dispatch(hl.dsp.submap("reset"))
    trace("SW_CANCEL")
  end
  finish(false)
end

function M.overview()
  if session or opening or not OVERVIEW then return end
  local kind = keyboard_holder()
  if kind == "overview" then return send("toggle") end
  with_keyboard_free(function()
    tell_flat(true)
    send("toggle")
  end, function() end)
end

on("window.open", function() tell_flat() end) -- the others get smaller, also while the overview is open
on("window.move_to_workspace", function() tell_flat() end)

on("window.close", function(window)
  if not window then return end
  forget(window.address) -- a later window may get the same address
  if not session then return end
  for i, app in ipairs(session.apps) do
    for j, address in ipairs(app) do
      if address == window.address then
        table.remove(app, j)
        if i == session.index then
          if j == session.window then session.window = session.mode.one_app and math.min(j, #app) or 0
          elseif j < session.window then session.window = session.window - 1 end
        end
        if #app == 0 then
          table.remove(session.apps, i)
          if i < session.index then session.index = session.index - 1 end
          if session.index > #session.apps then session.index = 1 end
        end
        if #session.apps == 0 then finish(false) else draw() end
        return
      end
    end
  end
end)

-- Hyprland keeps a submap on over a reload, but the switch that turned it on is gone.
on("config.reloaded", function()
  if not session and not opening and hl.get_current_submap():find("^gnome%-apps") then hl.dispatch(hl.dsp.submap("reset")) end
end)

-- Never any other key: this must not become a record of what is typed.
local DEBUG_KEYS = { [133] = "Super_L", [134] = "Super_R", [64] = "Alt_L", [108] = "Alt_R", [50] = "Shift_L", [62] = "Shift_R", [65] = "Space", [23] = "Tab", [9] = "Escape" }

-- Every key passes here before Hyprland matches shortcuts, some of them twice with the same time.
local last_press
on("input.keyboard.key", function(code, time, state)
  if core.settings.debug and DEBUG_KEYS[code] and (session or opening) then
    trace("DEBUG_KEY", { key = DEBUG_KEYS[code], state = state, time = time })
  end
  local mode = session and session.mode or opening and opening.mode
  if state == 1 then
    if SUPER[code] or HOLD.alt.codes[code] then
      if time == last_press then return end
      last_press = time
    end
    tap_armed = SUPER[code] and session == nil or false
    if session and mode.hold.codes[code] then finish(false) end -- the release before this press was missed
  elseif mode and mode.hold.codes[code] then
    if session then finish(true) else opening[#opening].released = true end
  end
end)

local function bind(keys, description, action)
  hl.unbind(keys)
  hl.unbind((keys:gsub("SPACE", "code:65"))) -- the same key, written the other way
  o.bind(keys, description, type(action) == "function" and guard(keys, action) or action)
end

o.gnome_apps = M

bind("SUPER + SPACE", "Switch applications", function() M.step(1) end)
bind("SUPER + ALT + SHIFT + SPACE", "Omarchy menu", { menu = "root" })

if APP_WINDOWS == "on" then
  -- Omarchy binds this key by its number, and an unbind must use the same spelling.
  bind("SUPER + code:49", "Switch windows of this app", function() M.step(1, "app_windows") end)
  bind("SUPER + CTRL + code:49", "Toggle Quake console", hl.dsp.workspace.toggle_special("qconsole"))
end
if ALT_TAB ~= "off" then
  local name = ALT_TAB == "same" and "alt_apps" or "workspace_windows"
  local what = ALT_TAB == "same" and "applications" or "windows of this workspace"
  bind("ALT + TAB", "Switch " .. what, function() M.step(1, name) end)
  bind("ALT + SHIFT + TAB", "Switch " .. what .. ", backwards", function() M.step(-1, name) end)
end
if SUPER_TAB == "apps" then
  bind("SUPER + TAB", "Switch applications", function() M.step(1) end)
  bind("SUPER + SHIFT + TAB", "Switch applications, backwards", function() M.step(-1) end)
end

-- Active only while a switcher is open, so Omarchy's own shortcuts keep their meaning.
-- A key that no line here names would reach the app underneath.
local function while_open(submap, modifier, stepping, windows)
  hl.define_submap(submap, function()
    local function key(keys, callback, repeating)
      hl.bind(modifier .. " + " .. keys, guard(keys, callback), { repeating = repeating or false })
    end
    local function forward() if session then step(1) elseif opening then M.step(1, opening.name) end end
    local function back() if session then step(-1) elseif opening then M.step(-1, opening.name) end end
    for _, name in ipairs({ "SPACE", "TAB", "GRAVE" }) do
      local steps, picks = stepping[name], windows and name == "GRAVE"
      if name == "GRAVE" then name = "code:49" end -- the key left of 1, whatever the layout prints on it
      key(name, steps and forward or picks and function() M.step_window(1) end or function() end)
      key("SHIFT + " .. name, steps and back or picks and function() M.step_window(-1) end or function() end)
    end
    key("RIGHT", forward, true)
    key("LEFT", back, true)
    key("DOWN", function() M.step_window(1) end)
    key("UP", M.leave_windows)
    key("RETURN", function() finish(true) end)
    key("ESCAPE", M.cancel)
  end)
end
local function inner_keys()
  while_open("gnome-apps", "SUPER", { SPACE = true, TAB = true }, true)
  while_open("gnome-apps-windows", "SUPER", { GRAVE = true })
  while_open("gnome-apps-alt", "ALT", { TAB = true }, true)
end
if core.last then core.last("apps", inner_keys) else inner_keys() end

-- The switcher's picture comes and goes at once, like Omarchy's own menus. The animations piece looks for this.
M.popup_at_once = true
hl.layer_rule({ match = { namespace = "^gnome-apps-switcher$" }, no_anim = true, animation = "none" })

-- A plain release bind: Hyprland runs it only when Super went down and up by itself.
for _, name in ipairs(OVERVIEW and { "Super_L", "Super_R" } or {}) do
  hl.bind(name, guard(name, function()
    if tap_armed then
      tap_armed = false
      M.overview()
    end
  end), { release = true, description = "Overview and search" })
end

return M
