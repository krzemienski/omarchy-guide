-- Side by side, rows and focus: three ways to tile all windows of a workspace, chosen with Super + Y.
local core = require("hypr.gnome_ways.core")
local paths = require("default.hypr.paths")

local PREFIX = "gnome-ways-"
local SAVED = (paths.state_home or (os.getenv("HOME") .. "/.local/state")) .. "/omarchy/workspace-layouts/"

local M = {}
o.gnome_ways.layouts = M

local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
local main_share = clamp(tonumber(core.settings.main_share) or 0.6, 0.15, 0.85)

local function selector(address) return "address:" .. address end

local function notify(text)
  hl.exec_cmd("notify-send -a gnome-ways 'Window layout' '" .. text .. "'")
end

-- --- shapes ---------------------------------------------------------------------------------------------------------
-- A layout of n windows is n - 1 cuts, each a part of the area. Columns are cut from left to right and rows from top
-- to bottom. In Focus the first cut ends the large window, and the others divide the stack beside it.

local function even(count, from)
  local cuts = {}
  for i = 1, count - 1 do cuts[#cuts + 1] = i / count end
  if from then table.insert(cuts, 1, from) end
  return cuts
end

local EQUAL = {
  columns = function(n) return even(n) end,
  rows = function(n) return even(n) end,
  main = function(n) return n > 1 and even(n - 1, main_share) or {} end,
}

local function columns(area, cuts, first, n)
  local boxes = {}
  for i = 1, n do
    local from, to = i > 1 and cuts[first + i - 2] or 0, i < n and cuts[first + i - 1] or 1
    boxes[i] = { x = area.x + area.w * from, y = area.y, w = area.w * (to - from), h = area.h }
  end
  return boxes
end

local function rows(area, cuts, first, n)
  local boxes = {}
  for i = 1, n do
    local from, to = i > 1 and cuts[first + i - 2] or 0, i < n and cuts[first + i - 1] or 1
    boxes[i] = { x = area.x, y = area.y + area.h * from, w = area.w, h = area.h * (to - from) }
  end
  return boxes
end

local BOXES = {
  columns = function(area, cuts, n) return columns(area, cuts, 1, n) end,
  rows = function(area, cuts, n) return rows(area, cuts, 1, n) end,
  main = function(area, cuts, n)
    if n == 1 then return { area } end
    local left = area.w * cuts[1]
    local boxes = rows({ x = area.x + left, y = area.y, w = area.w - left, h = area.h }, cuts, 2, n - 1)
    table.insert(boxes, 1, { x = area.x, y = area.y, w = left, h = area.h })
    return boxes
  end,
}

-- --- sizes ------------------------------------------------------------------------------------------------------------
-- The cuts the user has moved, by workspace, layout and number of windows, so closing a window and opening it again
-- brings the old sizes back. They outlive a reload, such as a theme change makes, but not the session.
local LEAST = 0.1 -- no window gets smaller than this part of the area
local session = os.getenv("HYPRLAND_INSTANCE_SIGNATURE")
local SIZES = os.getenv("XDG_RUNTIME_DIR") and session and os.getenv("XDG_RUNTIME_DIR") .. "/gnome-ways-layouts"
local sizes = {}

local function size_key(id, name, n) return id .. " " .. name .. " " .. n end

local function cuts_of(id, name, n)
  return id and sizes[size_key(id, name, n)] or EQUAL[name](n)
end

local function store_sizes()
  local file = SIZES and io.open(SIZES, "w")
  if not file then return end
  file:write(session, "\n")
  for key, cuts in pairs(sizes) do
    local words = { key }
    for i, cut in ipairs(cuts) do words[i + 1] = ("%.5f"):format(cut) end
    file:write(table.concat(words, " "), "\n")
  end
  file:close()
end

local function read_sizes()
  local file = SIZES and io.open(SIZES)
  if not file then return end
  if file:read("l") == session then
    for line in file:lines() do
      local id, name, n, rest = line:match("^(%d+) (%a+) (%d+) (.+)$")
      local cuts = {}
      for cut in (rest or ""):gmatch("%S+") do cuts[#cuts + 1] = tonumber(cut) end
      if BOXES[name] and #cuts == tonumber(n) - 1 then sizes[size_key(id, name, n)] = cuts end
    end
  end
  file:close()
end

-- Moves one cut to a part of the area, no closer to its neighbours than LEAST.
local function move_cut(id, name, n, index, to)
  local cuts = table.move(cuts_of(id, name, n), 1, n - 1, 1, {})
  -- The first cut of Focus runs the other way than the rest, so they do not limit each other.
  local alone = name == "main" and index == 1
  local before = not alone and index > (name == "main" and 2 or 1) and cuts[index - 1] or 0
  local after = not alone and cuts[index + 1] or 1
  if after - before < 2 * LEAST then return end -- too many windows to leave each one its least
  cuts[index] = clamp(to, before + LEAST, after - LEAST)
  sizes[size_key(id, name, n)] = cuts
end

-- --- the saved choice --------------------------------------------------------------------------------------------------

-- `tiled_layout` can keep the name of an earlier layout of ours, so the saved file says which one is on.
local function chosen(id)
  local file = io.open(SAVED .. id .. ".lua")
  if not file then return end
  local name = file:read("a"):match('"lua:' .. PREFIX:gsub("%-", "%%-") .. '(%a+)"')
  file:close()
  return name
end

-- As Omarchy saves its own layouts, in whole. Its reader knows only names of plain letters, and without the first line
-- it would take the workspace for an automatic one and see nothing to change on the way back.
local function save(id, mode)
  local path = SAVED .. id .. ".lua"
  local file = io.open(path .. ".new", "w")
  if not file then
    os.execute("mkdir -p '" .. SAVED:gsub("'", "'\\''") .. "'")
    file = io.open(path .. ".new", "w")
  end
  local written = file and file:write(('-- mode = "picked"\no.workspace_mode({ workspace = "%d", mode = "%s" })\n'):format(id, mode))
  if file then written = file:close() and written end
  if not (written and os.rename(path .. ".new", path)) then notify("Chosen, but it could not be saved.") end
end

-- --- the large window -----------------------------------------------------------------------------------------------
-- Hyprland hands the windows to a new layout one at a time, after the call that chose it has returned. So the window
-- that is to be the large one is a request, by workspace, and it is used up as soon as that window is there: one that
-- stayed would undo the user's own moves.
-- The choice is saved after that, not before: Hyprland watches a saved file that it has loaded and reloads when it
-- changes, and a reload forgets requests and timers.
local requests = {}

local function settle(id, request)
  if not request or requests[id] ~= request then return end
  requests[id] = nil
  save(id, request.mode)
end

-- The context does not say which workspace it is for.
local function workspace_of(ctx)
  for _, target in ipairs(ctx.targets) do
    local workspace = target.window and target.window.workspace
    if workspace then return workspace.id end
  end
end

local function claim(ctx, id)
  local request = requests[id]
  if not request or request.found then return end
  for i, target in ipairs(ctx.targets) do
    if target.window and target.window.address == request.address then
      request.found = true
      local first = i > 1 and ctx.targets[1].window
      local from, to = selector(request.address), first and selector(first.address)
      -- Not from in here, while Hyprland is arranging.
      hl.timer(core.guard("layouts", function()
        if requests[id] ~= request then return end
        -- By address: by direction it can land on another monitor.
        if to then hl.dispatch(hl.dsp.window.swap({ window = from, target = to })) end
        settle(id, request)
      end), { type = "oneshot", timeout = 1 })
      return
    end
  end
end

-- --- what Hyprland calls ----------------------------------------------------------------------------------------------

-- What was arranged last on each workspace: { name, area, order = the windows' addresses }.
local seen = {}
-- The border that the pointer holds: { id, name, n, index, upright, from = the pointer's place, start = the cut's }.
local held

-- Hyprland arranges again on every move of a resize, but does not say by how much. So the held border follows the
-- pointer, and only while the workspace still looks as it did when it was taken.
local function follow(id, name, n, area)
  if not held or held.id ~= id or held.name ~= name or held.n ~= n then return end
  local point = hl.get_cursor_pos()
  if not point then return end
  local moved = held.upright and (point.x - held.from.x) / area.w or (point.y - held.from.y) / area.h
  if moved ~= 0 or held.moved then
    held.moved = true
    move_cut(id, name, n, held.index, held.start + moved)
  end
end

local function arrange(name, ctx)
  local n = #ctx.targets
  if n == 0 then return end
  local id, area = workspace_of(ctx), ctx.area
  if id then follow(id, name, n, area) end
  local boxes = BOXES[name](area, cuts_of(id, name, n), n)
  for i, target in ipairs(ctx.targets) do target:place(boxes[i]) end
  if not id then return end
  local order = {}
  for i, target in ipairs(ctx.targets) do order[i] = target.window and target.window.address or "" end
  seen[id] = { name = name, area = { x = area.x, y = area.y, w = area.w, h = area.h }, order = order }
  if name == "main" then claim(ctx, id) end
end

-- Any message has Hyprland arrange the workspace again, which is all that ours is for.
local AGAIN = "gnome-ways-again"
local function message(name, ctx, text)
  if name == "main" and text == AGAIN then claim(ctx, workspace_of(ctx)) end
end

-- Not core.guard, which drops the answer that layout_msg owes.
for name in pairs(BOXES) do
  hl.layout.register(PREFIX .. name, {
    recalculate = function(ctx)
      local ok, err = pcall(arrange, name, ctx)
      if ok then return end
      pcall(core.fail, "layouts", err)
      for i, target in ipairs(ctx.targets) do target:place(ctx:column(i, #ctx.targets)) end
    end,
    layout_msg = function(ctx, text)
      local ok, err = pcall(message, name, ctx, text)
      if not ok then pcall(core.fail, "layouts", err) end
      return true -- also for Omarchy's own, such as the split of Super + J: there is nothing to report
    end,
  })
end

-- --- choosing ---------------------------------------------------------------------------------------------------------

local function windows_of(id)
  local windows = {}
  for _, window in ipairs(hl.get_workspace_windows(tostring(id)) or {}) do
    if window.mapped then windows[window.address] = window end
  end
  return windows
end

-- The active workspace and the window in focus there, or nothing on the scratchpad and on named workspaces, which
-- have no layout of their own.
local function here()
  local workspace, window = hl.get_active_workspace(), hl.get_active_window()
  if not workspace or workspace.id < 1 or hl.get_active_special_workspace() then
    notify("Only numbered workspaces can have a layout.")
    return
  end
  local on_it = window and window.workspace and window.workspace.id == workspace.id
  return workspace.id, on_it and window.address or nil
end

-- pick("rows") arranges the active workspace; the chooser names the workspace and window it was opened for.
function M.pick(name, id, address)
  if not core.live then return end
  if not BOXES[name] then error("no layout named " .. tostring(name), 0) end
  if id == nil then
    id, address = here()
    if not id then return end
  end
  id = math.tointeger(id)
  if not id or id < 1 then return notify("Only numbered workspaces can have a layout.") end

  local windows = windows_of(id)
  if type(address) ~= "string" or not windows[address] then address = nil end
  for _, window in pairs(windows) do
    local mode = window.fullscreen or 0
    if mode ~= 0 then
      hl.dispatch(hl.dsp.window.fullscreen({
        mode = mode == 1 and "maximized" or "fullscreen", action = "unset", window = selector(window.address),
      }))
    end
  end

  local mode, again = "lua:" .. PREFIX .. name, chosen(id) == name
  if again then -- chosen once more, it starts with equal sizes
    for key in pairs(sizes) do
      if key:find("^" .. id .. " " .. name .. " ") then sizes[key] = nil end
    end
    store_sizes()
  end
  local request = { address = address, mode = mode }
  requests[id] = request
  o.workspace_mode({ workspace = tostring(id), mode = mode })
  -- Nothing changed, so Hyprland arranges nothing by itself.
  if again and (hl.get_active_workspace() or {}).id == id then hl.dispatch(hl.dsp.layout(AGAIN)) end
  local window = name == "main" and address and windows_of(id)[address]
  if not window or window.floating then -- one that the user floated on its own stays so
    settle(id, request)
  else
    -- Should it never be arranged, the choice still has to be saved.
    hl.timer(core.guard("layouts", function() settle(id, request) end), { type = "oneshot", timeout = 1000 })
  end
  hl.exec_cmd("omarchy-shell -q omarchy.workspaces refresh; omarchy-shell -q omarchy.dock refresh")
end

-- How many places a layout would have: a group is one, and a window the user floated on its own has none.
local function places(id)
  local count = 0
  for _, window in pairs(windows_of(id)) do
    local group = window.group
    local shown = not group or not group.current or group.current.address == window.address
    if shown and (not window.floating or o.has_tag(window, "omarchy-mode-floated")) then count = count + 1 end
  end
  return count
end

-- Shows the chooser, or closes it. What it was opened for goes with it and is not remembered here, so closing it leaves
-- nothing behind.
function M.open()
  local id, address = here()
  if not id then return end
  local payload = ('{"id":%d,"window":"%s","current":"%s","count":%d}'):format(id, address or "", chosen(id) or "", places(id))
  hl.exec_cmd("omarchy-shell shell toggle gnomeways.layouts '" .. payload .. "'")
end

core.bind("SUPER + Y", "Choose a window layout", { "layouts", "open" })

-- --- resizing and dropping ------------------------------------------------------------------------------------------

-- A window's workspace id, what was arranged there and its place in it, if one of our layouts holds that window. The
-- name of the layout is not enough: a window that floats, and a workspace set to floating, still report ours.
local function placed(window)
  local workspace = window and window.workspace
  if not workspace or window.floating or (window.fullscreen or 0) ~= 0 then return end
  local last = (workspace.tiled_layout or ""):find("lua:" .. PREFIX, 1, true) == 1 and seen[workspace.id]
  for i, address in ipairs(last and last.order or {}) do
    if address == window.address then return workspace.id, last, i end
  end
end

-- resize("100 0"): the border to the right of the window in focus moves by that much, or for the last window the one to
-- its left; with "0 100" the one below or above it. Everywhere else this is Omarchy's own resize.
function M.resize(by)
  local dx, dy = by:match("^(%-?%d+) (%-?%d+)$")
  dx, dy = tonumber(dx), tonumber(dy)
  local id, last, i = placed(hl.get_active_window())
  if not id then
    hl.dispatch(hl.dsp.window.resize({ x = dx, y = dy, relative = true }))
    return
  end
  local name, n, index = last.name, #last.order, nil
  if name == "main" then
    if dx ~= 0 then
      index = n > 1 and 1
    else
      index = i > 1 and n > 2 and math.min(i, n - 1)
    end
  elseif (name == "columns") == (dx ~= 0) then
    index = n > 1 and math.min(i, n - 1)
  end
  if not index then return end
  local by_part = dx ~= 0 and dx / last.area.w or dy / last.area.h
  move_cut(id, name, n, index, cuts_of(id, name, n)[index] + by_part)
  hl.dispatch(hl.dsp.layout(AGAIN))
  store_sizes()
end

local function inside(point, window, margin)
  local x, y = point.x - window.at.x, point.y - window.at.y
  return x >= -margin and y >= -margin and x < window.size.x + margin and y < window.size.y + margin
end

-- Takes the border nearest to the pointer. A plain press counts only between the windows, where Hyprland resizes too.
local function take(between)
  held = nil
  local point, monitor = hl.get_cursor_pos(), hl.get_monitor_at_cursor()
  local workspace = monitor and not monitor.active_special_workspace and monitor.active_workspace
  local last = workspace and (workspace.tiled_layout or ""):find("lua:" .. PREFIX, 1, true) == 1 and seen[workspace.id]
  if not point or not last or workspace.has_fullscreen then return end
  local area, n = last.area, #last.order
  if point.x < area.x or point.y < area.y or point.x > area.x + area.w or point.y > area.y + area.h then return end
  for _, window in pairs(windows_of(workspace.id)) do
    -- A floating window lies on top, and its own border reaches a little further out.
    if window.floating and inside(point, window, 20) or between and inside(point, window, 0) then return end
  end

  local cuts, nearest = cuts_of(workspace.id, last.name, n), math.huge
  for index, cut in ipairs(cuts) do
    local upright = last.name == "columns" or last.name == "main" and index == 1
    local distance = math.abs(upright and point.x - area.x - area.w * cut or point.y - area.y - area.h * cut)
    if last.name == "main" and index > 1 then -- these end where the large window begins
      distance = distance + math.max(0, area.x + area.w * cuts[1] - point.x)
    end
    if distance < nearest then
      nearest = distance
      held = { id = workspace.id, name = last.name, n = n, index = index, upright = upright, from = point, start = cut }
    end
  end
end

local function let_go()
  if not held then return end
  -- Hyprland leaves out moves that come too fast, so the last stretch is made up for here.
  if held.moved then
    hl.dispatch(hl.dsp.layout(AGAIN))
    store_sizes()
  end
  held = nil
end

-- A window floats from the moment it is picked up, so the others close up, and put down it comes last, even after a
-- click. By the time the second bind runs it is tiled again, and it goes to the place that holds the pointer among as
-- many windows as there are now.
local lifted
local function lift()
  local point, window = hl.get_cursor_pos(), hl.get_active_window()
  -- Over the bar or the wallpaper the active window is still the last one, but nobody picked it up.
  lifted = point and window and (window.floating or inside(point, window, 5)) and window.address
end

local function drop()
  local point, window, from = hl.get_cursor_pos(), hl.get_active_window(), lifted
  lifted = nil
  if not point or not from or not window or window.address ~= from then return end
  local id, last, i = placed(window)
  if not id then return end
  local area, n = last.area, #last.order
  local x, y = clamp(point.x, area.x, area.x + area.w - 1), clamp(point.y, area.y, area.y + area.h - 1)
  for to, box in ipairs(BOXES[last.name](area, cuts_of(id, last.name, n), n)) do
    if x >= box.x and x < box.x + box.w and y >= box.y and y < box.y + box.h then
      -- One place at a time, so the others keep their order.
      for k = i, to + (to < i and 1 or -1), to < i and -1 or 1 do
        local other = last.order[to < i and k - 1 or k + 1]
        hl.dispatch(hl.dsp.window.swap({ window = selector(window.address), target = selector(other) }))
      end
      -- A swap takes the pointer along to the middle of the window.
      if to ~= i then hl.dispatch(hl.dsp.cursor.move({ x = point.x, y = point.y })) end
      return
    end
  end
end

for _, step in ipairs({ { "", 100, "" }, { "ALT + ", 25, " a little" }, { "CTRL + ", 300, " a lot" } }) do
  local plain, by, much = step[1], step[2], step[3]
  local shift = plain == "CTRL + " and "CTRL + SHIFT + " or "SHIFT + " .. plain
  core.bind("SUPER + " .. plain .. "code:20", "Expand window left" .. much, { "layouts", "resize", -by .. " 0" })
  core.bind("SUPER + " .. plain .. "code:21", "Shrink window left" .. much, { "layouts", "resize", by .. " 0" })
  core.bind("SUPER + " .. shift .. "code:20", "Shrink window up" .. much, { "layouts", "resize", "0 " .. -by })
  core.bind("SUPER + " .. shift .. "code:21", "Expand window down" .. much, { "layouts", "resize", "0 " .. by })
end

if core.live then
  read_sizes()

  -- Beside Omarchy's own mouse binds and the apps, which still get every press.
  hl.bind("SUPER + mouse:273", core.guard("layouts", function() take(false) end), { non_consuming = true })
  hl.bind("mouse:272", core.guard("layouts", function() take(true) end), { non_consuming = true })
  for _, button in ipairs({ "mouse:272", "mouse:273" }) do
    hl.bind(button, core.guard("layouts", let_go), { non_consuming = true, release = true, ignore_mods = true })
  end
  hl.bind("SUPER + mouse:272", core.guard("layouts", lift), { non_consuming = true })
  hl.bind("SUPER + mouse:272", core.guard("layouts", drop), { non_consuming = true, drag = true })

  hl.on("window.close", core.guard("layouts", function(window)
    for id, request in pairs(requests) do
      if window and window.address == request.address then settle(id, request) end
    end
  end))
  hl.on("window.move_to_workspace", core.guard("layouts", function(window, workspace)
    for id, request in pairs(requests) do
      if window and window.address == request.address and not (workspace and workspace.id == id) then settle(id, request) end
    end
  end))
end

return M
