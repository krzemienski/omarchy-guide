-- Workspaces made as needed, as in GNOME: always one empty one after the last used, and keys that walk the ones that exist.
local core = require("hypr.gnome_ways.core")

local SLOTS = 10 -- Omarchy gives every monitor a block of ten numbers
local TEN = core.settings.workspaces == "ten"

local M = {}
o.gnome_ways.workspaces = M

-- The number before the monitor's own first workspace.
local function base(monitor)
  return o.workspaces and o.workspaces.workspace_id(monitor, 0) or 0
end

-- The workspaces to walk on a monitor, in order, and the empty one at the end (nil after ten used ones).
-- Ones that belong to an unplugged monitor come last, as in Omarchy's bar.
local function walk(monitor)
  local first = base(monitor)
  local seen, own, guests, used = {}, {}, {}, first
  for _, workspace in ipairs(hl.get_workspaces()) do
    local id = tonumber(workspace.id)
    if not workspace.special and id and id > 0 and workspace.monitor and workspace.monitor.name == monitor.name then
      if id > first and id <= first + SLOTS then
        seen[id] = true
        if (workspace.windows or 0) > 0 then used = math.max(used, id) end
      else
        guests[#guests + 1] = id
      end
    end
  end
  local spare = used < first + SLOTS and used + 1 or nil
  if spare then seen[spare] = true end
  for id = first + 1, first + SLOTS do
    if TEN or seen[id] then own[#own + 1] = id end
  end
  table.sort(guests)
  table.move(guests, 1, #guests, #own + 1, own)
  return own, spare, first
end

-- `where` is -1, 1, "first" or "last". Nil at either end, so nothing wraps.
local function target(where)
  local monitor, workspace = hl.get_active_monitor(), hl.get_active_workspace()
  if not monitor or not workspace then return end
  local ids, _, first = walk(monitor)
  local id
  if where == "first" then
    id = ids[1]
  elseif where == "last" then
    id = ids[#ids]
  else
    for index, one in ipairs(ids) do
      if one == workspace.id then id = ids[index + where] end
    end
  end
  if id and id ~= workspace.id then return id, first end
end

function M.go(where)
  local id, first = target(where)
  if not id then return end
  if o.workspaces and id > first and id <= first + SLOTS then
    o.workspaces.focus(id - first)()
  else
    hl.dispatch(hl.dsp.focus({ workspace = tostring(id) }))
  end
end

function M.carry(where)
  local id, first = target(where)
  local window = id and hl.get_active_window()
  if not window then return end
  if o.workspaces and id > first and id <= first + SLOTS then
    o.workspaces.move_window(id - first)()
  else
    hl.dispatch(hl.dsp.window.move({ workspace = tostring(id), follow = true, window = "address:" .. window.address }))
  end
end

function M.carry_to_monitor(side)
  local monitor = hl.get_monitor(side)
  if monitor and hl.get_active_window() then
    hl.dispatch(hl.dsp.window.move({ monitor = monitor.name }))
  end
end

-- Hyprland removes an empty workspace nobody looks at, unless a rule keeps it. So exactly the spare ones are kept.
-- Hyprland merges this into the user's own rule for the same workspace, so only our own field is taken back.
local kept = {}
local function keep()
  local wanted = {}
  for _, monitor in ipairs(hl.get_monitors()) do
    if not monitor.is_mirror then -- a mirror has no workspaces, and would be given the laptop's
      local _, spare = walk(monitor)
      if spare then wanted[spare] = monitor.name end
    end
  end
  for id in pairs(kept) do
    if not wanted[id] then hl.workspace_rule({ workspace = tostring(id), persistent = false }) end
  end
  for id, name in pairs(wanted) do
    if kept[id] ~= name then hl.workspace_rule({ workspace = tostring(id), monitor = name, persistent = true }) end
  end
  kept = wanted
end

-- With ten, the keys walk all of them and Hyprland makes one on arrival. Keeping ten alive would leave Omarchy no free
-- number when it moves a workspace to another monitor.
if core.live and not TEN then
  local soon = core.soon("workspaces", 20, keep)
  for _, event in ipairs({ "window.open", "window.destroy", "window.move_to_workspace", "workspace.active", "workspace.removed",
                           "workspace.move_to_monitor", "monitor.added", "monitor.removed", "config.reloaded", "hyprland.start" }) do
    hl.on(event, soon)
  end
  soon()
  -- A swipe past the empty workspace would otherwise make a second one.
  hl.config({ gestures = { workspace_swipe_create_new = false } })
end

local function pair(mods, back, forward, name, what)
  core.bind(mods .. back, what .. " previous workspace", { "workspaces", name, -1 })
  core.bind(mods .. forward, what .. " next workspace", { "workspaces", name, 1 })
end

pair("SUPER + ", "PAGE_UP", "PAGE_DOWN", "go", "Go to the")
pair("CTRL + ALT + ", "LEFT", "RIGHT", "go", "Go to the")
pair("SUPER + SHIFT + ", "PAGE_UP", "PAGE_DOWN", "carry", "Move window to the")
pair("SUPER + CTRL + ", "LEFT", "RIGHT", "carry", "Move window to the")

if core.settings.ctrl_arrows == "text" then
  hl.unbind("CTRL + LEFT")
  hl.unbind("CTRL + RIGHT")
else
  pair("CTRL + ", "LEFT", "RIGHT", "go", "Go to the")
end

-- omarchy-gnome-tiling.sh writes the user's choice into the first lines of its module.
local function shift_arrows()
  if core.settings.shift_arrows ~= "auto" then return core.settings.shift_arrows end
  local file = io.open((os.getenv("HOME") or "") .. "/.config/hypr/gnome_tiling.lua")
  local text = file and file:read(600) or ""
  if file then file:close() end
  return text:match('SHIFT_ARROWS = "(%a+)"') or "workspace"
end

if shift_arrows() == "monitor" then
  core.bind("SUPER + SHIFT + LEFT", "Move window to the left monitor", { "workspaces", "carry_to_monitor", "l" })
  core.bind("SUPER + SHIFT + RIGHT", "Move window to the right monitor", { "workspaces", "carry_to_monitor", "r" })
else
  pair("SUPER + SHIFT + ", "LEFT", "RIGHT", "carry", "Move window to the")
end

core.bind("SUPER + HOME", "Go to the first workspace", { "workspaces", "go", "first" })
core.bind("SUPER + END", "Go to the last workspace", { "workspaces", "go", "last" })
core.bind("SUPER + SHIFT + HOME", "Move window to the first workspace", { "workspaces", "carry", "first" })
core.bind("SUPER + SHIFT + END", "Move window to the last workspace", { "workspaces", "carry", "last" })
core.bind("SUPER + CTRL + HOME", "Restore window width", "omarchy-hyprland-window-width restore")

return M
