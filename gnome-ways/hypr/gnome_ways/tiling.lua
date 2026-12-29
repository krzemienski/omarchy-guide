-- Halves, quarters, maximize and restore. The dwindle and snap code is omarchy-gnome-tiling.sh's own, so both place
-- windows exactly alike.
local core = require("hypr.gnome_ways.core")

local OPPOSITE = { l = "r", r = "l" }
local EDGE = 15    -- px from the edge of the monitor where a dragged window snaps
local DRAGGED = 10 -- px a window must travel before it counts as dragged

local M = {}
o.gnome_ways.tiling = M

-- Where floating windows were before they were snapped, for Super + Down.
local floating_from = {}

local function dispatch(dispatcher)
  return hl.dispatch(dispatcher)
end

local function selector(window)
  return "address:" .. window.address
end

local function leave_fullscreen(window)
  local mode = window.fullscreen or 0
  if mode ~= 0 then
    dispatch(hl.dsp.window.fullscreen({
      mode = mode == 1 and "maximized" or "fullscreen",
      action = "unset",
      window = selector(window),
    }))
  end
end

-- Tiled windows on the window's workspace. Hidden ones are the background tabs
-- of a group, which share the place of the visible one.
local function tiled_windows(workspace)
  local tiled = {}
  for _, window in ipairs(workspace:get_windows()) do
    if window.mapped and not window.floating and not window.hidden then
      tiled[#tiled + 1] = window
    end
  end
  return tiled
end

local function bounds(windows)
  local left, top, right, bottom = math.huge, math.huge, -math.huge, -math.huge
  for _, window in ipairs(windows) do
    left = math.min(left, window.at.x)
    top = math.min(top, window.at.y)
    right = math.max(right, window.at.x + window.size.x)
    bottom = math.max(bottom, window.at.y + window.size.y)
  end
  return { left = left, top = top, right = right, bottom = bottom }
end

-- Dwindle keeps windows in a binary tree. Half of the screen is a direct child
-- of the root, with the root split side by side at an even ratio.
local function tile_dwindle(window, side)
  local windows = tiled_windows(window.workspace)

  -- A lone tiled window always fills the workspace. Remember the side, so the
  -- next window opens on the other half.
  if #windows < 2 then
    dispatch(hl.dsp.layout("preselect " .. OPPOSITE[side]))
    return
  end

  -- Only warns, in Hyprland's log, when the window is already at the root.
  dispatch(hl.dsp.layout("movetoroot " .. selector(window)))

  local area = bounds(tiled_windows(window.workspace))
  -- Full width at the root means the split is stacked. Height can't tell, as a
  -- group's tabs take some of it.
  if window.size.x > area.right - area.left - 2 then
    dispatch(hl.dsp.layout("togglesplit"))
  end

  area = bounds(tiled_windows(window.workspace))
  local on_left = window.at.x - area.left < area.right - (window.at.x + window.size.x)
  if on_left ~= (side == "l") then
    dispatch(hl.dsp.layout("swapsplit"))
  end

  dispatch(hl.dsp.layout("splitratio 1 exact"))
end

local function size_of(monitor)
  local width, height = monitor.width / monitor.scale, monitor.height / monitor.scale
  if (monitor.transform or 0) % 2 == 1 then width, height = height, width end
  return width, height
end

-- A window's place counts from the corner of its monitor, which can be unplugged, moved or rescaled later.
local function place_of(window)
  local monitor = window.monitor
  if not monitor then return end
  local width, height = size_of(monitor)
  return { x = window.at.x - monitor.x, y = window.at.y - monitor.y, width = window.size.x, height = window.size.y,
    on = monitor.name, across = width, down = height }
end

local function put_back(window, place, monitor)
  monitor = monitor or window.monitor
  if not monitor then return end
  local x, y, width, height = place.x, place.y, place.width, place.height
  local across, down = size_of(monitor)
  if monitor.name ~= place.on or across ~= place.across or down ~= place.down then
    -- Another screen than before: keep all of it in view, below the bar and a title bar.
    local reserved = monitor.reserved or {}
    local left, top = (reserved.left or 0) + 10, (reserved.top or 0) + 40
    width = math.min(width, across - left - (reserved.right or 0) - 10)
    height = math.min(height, down - top - (reserved.bottom or 0) - 10)
    x = math.max(left, math.min(x, across - (reserved.right or 0) - 10 - width))
    y = math.max(top, math.min(y, down - (reserved.bottom or 0) - 10 - height))
  end
  local target = selector(window)
  dispatch(hl.dsp.window.resize({ x = math.floor(width), y = math.floor(height), relative = false, window = target }))
  dispatch(hl.dsp.window.move({ x = math.floor(monitor.x + x), y = math.floor(monitor.y + y), relative = false, window = target }))
end

local function gap(value, edge)
  if type(value) == "table" then
    return tonumber(value[edge]) or 0
  end
  return tonumber(value) or 0
end

-- A floating window is placed over half of the space the bar leaves free, or with
-- `row` ("t" or "b") over a quarter, with the same gaps a tiled one gets.
local function snap_floating(window, side, row)
  local monitor = window.monitor
  if not monitor then
    return
  end

  local width, height = size_of(monitor)

  local reserved = monitor.reserved or {}
  local outer, inner = hl.get_config("general.gaps_out"), hl.get_config("general.gaps_in")
  local border = tonumber(hl.get_config("general.border_size")) or 0
  -- Omarchy's titlebar sits above the window, inside the space it is given.
  local titlebar = hl.plugin and hl.plugin.hyprbars and 30 or 0

  local left = monitor.x + (reserved.left or 0)
  local usable = width - (reserved.left or 0) - (reserved.right or 0)
  local top = monitor.y + (reserved.top or 0) + gap(outer, "top") + border + titlebar
  local bottom = monitor.y + height - (reserved.bottom or 0) - gap(outer, "bottom") - border

  if row then
    local middle = monitor.y + ((reserved.top or 0) + height - (reserved.bottom or 0)) / 2
    if row == "t" then
      bottom = middle - gap(inner, "bottom") - border
    else
      top = middle + gap(inner, "top") + border + titlebar
    end
  end

  local from, to
  if side == "l" then
    from = left + gap(outer, "left") + border
    to = left + usable / 2 - gap(inner, "right") - border
  else
    from = left + usable / 2 + gap(inner, "left") + border
    to = left + usable - gap(outer, "right") - border
  end

  floating_from[window.address] = floating_from[window.address] or place_of(window)

  local target = selector(window)
  dispatch(hl.dsp.window.resize({
    x = math.floor(to - from), y = math.floor(bottom - top), relative = false, window = target,
  }))
  dispatch(hl.dsp.window.move({
    x = math.floor(from), y = math.floor(top), relative = false, window = target,
  }))
end

function M.tile(side)
  local window = hl.get_active_window()
  if not window or not window.workspace then
    return
  end

  leave_fullscreen(window)

  if window.floating then
    snap_floating(window, side)
  elseif window.workspace.tiled_layout == "dwindle" then
    tile_dwindle(window, side)
  else
    -- Scrolling and other layouts have no halves, so change places instead.
    dispatch(hl.dsp.window.swap({ direction = side }))
  end
end

function M.maximize()
  local window = hl.get_active_window()
  if window then
    dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = selector(window) }))
  end
end

function M.restore()
  local window = hl.get_active_window()
  if not window then
    return
  end

  if (window.fullscreen or 0) ~= 0 then
    leave_fullscreen(window)
    return
  end

  local from = floating_from[window.address]
  if window.floating and from then
    floating_from[window.address] = nil
    put_back(window, from)
  end
end

-- Quarters are for floating windows; a tiled one keeps its place.
function M.quarter(corner)
  local window = hl.get_active_window()
  if window and window.floating and window.workspace then
    leave_fullscreen(window)
    snap_floating(window, corner:sub(2), corner:sub(1, 1))
  end
end

-- Dropping a window at an edge. Both binds run beside Omarchy's own Super+drag, the second once the window is down.
-- A drag by the title bar never gets here: the title bar plugin keeps those clicks to itself.
local lifted
local function lift()
  local point, window = hl.get_cursor_pos(), hl.get_active_window()
  lifted = nil
  if not point or not window then return end
  -- Over the bar or the wallpaper the active window is still the last one, but nobody picked it up.
  local x, y = point.x - window.at.x, point.y - window.at.y
  if x < -5 or y < -35 or x > window.size.x + 5 or y > window.size.y + 5 then return end
  lifted = { address = window.address, x = point.x, y = point.y, place = place_of(window) }
end

local function drop()
  local point, monitor, window, from = hl.get_cursor_pos(), hl.get_monitor_at_cursor(), hl.get_active_window(), lifted
  lifted = nil
  if not from or not point or not monitor or not window or window.address ~= from.address then return end
  if math.abs(point.x - from.x) + math.abs(point.y - from.y) < DRAGGED then return end -- a click, not a drag

  local width = size_of(monitor)
  local side = point.x <= monitor.x + EDGE and "l" or point.x >= monitor.x + width - EDGE and "r"
  local layout = not window.floating and window.workspace and window.workspace.tiled_layout or ""
  if side and layout:find("lua:gnome-ways-", 1, true) == 1 then
    return -- one of our own layouts: layouts.lua puts the window where it was dropped
  elseif side then
    -- Super+Down brings back the box from before the drag, not one that hangs over the edge.
    if window.floating then floating_from[window.address] = floating_from[window.address] or from.place end
    M.tile(side)
  elseif point.y <= monitor.y + EDGE then
    if window.floating and from.place then put_back(window, from.place, monitor) end
    M.maximize()
  else
    floating_from[window.address] = nil -- put down freely, so this is its own place now
  end
end

hl.on("window.close", function(window)
  if window then floating_from[window.address] = nil end -- a later window may get the same address
end)

if core.settings.drag_to_edge then
  hl.bind("SUPER + mouse:272", core.guard("tiling", lift), { non_consuming = true })
  hl.bind("SUPER + mouse:272", core.guard("tiling", drop), { non_consuming = true, drag = true })
end

core.bind("SUPER + LEFT", "Tile window to the left half", { "tiling", "tile", "l" })
core.bind("SUPER + RIGHT", "Tile window to the right half", { "tiling", "tile", "r" })
core.bind("SUPER + UP", "Maximize window", { "tiling", "maximize" })
core.bind("SUPER + DOWN", "Restore window", { "tiling", "restore" })
core.bind("SUPER + CTRL + UP", "Focus on above window", hl.dsp.focus({ direction = "u" }))
core.bind("SUPER + CTRL + DOWN", "Focus on below window", hl.dsp.focus({ direction = "d" }))

for index, corner in ipairs({ "tl", "tr", "bl", "br" }) do
  local place = (corner:sub(1, 1) == "t" and "top " or "bottom ") .. (corner:sub(2) == "l" and "left" or "right")
  core.bind("SUPER + CTRL + ALT + code:" .. (index + 9), "Floating window to the " .. place .. " quarter", { "tiling", "quarter", corner })
end

-- Omarchy keeps the layout of workspaces that have one of their own. This has to come before it arranges the open
-- windows, which it does further down in hyprland.lua. A layout saved under Appearance > Workspace Layout wins.
if core.settings.window_style == "floating" then
  require("default.hypr.workspace-modes")
  o.workspace_mode({ default = "floating" })
end

return M
