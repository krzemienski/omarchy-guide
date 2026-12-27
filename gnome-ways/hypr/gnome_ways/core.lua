-- Loads each piece on its own, so a broken one never takes the others or the keyboard with it.
local M = {}

-- Omarchy also runs this config outside Hyprland to build its key list, with a stand-in `hl`
-- that answers every name. Loading must have no side effects there.
M.live = hl.gnome_ways_probe == nil

local home = os.getenv("HOME") or ""
local LOG = home .. "/.local/state/gnome-ways/errors.log"
local MODULES = { apps = "hypr.gnome_apps" }
local failed_loads = {}
local at_the_end = {}
local notified = false
local logged, lines = {}, 0 -- each error once per load, and never more than 50, or a broken key handler fills the disk

function M.fail(name, err)
  if not M.live then return end
  local text = name .. ": " .. tostring(err)
  if logged[text] or lines >= 50 then return end
  logged[text], lines = true, lines + 1
  local log = io.open(LOG, "a")
  if log then
    log:write(os.date("%Y-%m-%d %H:%M:%S "), text, "\n")
    log:close()
  end
  if not notified then
    notified = true
    hl.exec_cmd("notify-send -a gnome-ways 'GNOME ways: a piece failed' 'Run: gnome-ways status'")
  end
end

-- Wraps a bind, event or timer callback. `cleanup` must leave the keyboard usable.
function M.guard(name, fn, cleanup)
  return function(...)
    local ok, err = pcall(fn, ...)
    if ok then return end
    if cleanup then pcall(cleanup) end
    pcall(M.fail, name, err)
  end
end

-- Takes a key over. `action` is anything o.bind takes, or { piece, function name, argument } for one of our own
-- functions; those also get the expression that Omarchy's keybindings menu runs them through.
function M.bind(keys, description, action, options)
  if type(action) == "table" and action[1] then
    local piece, name, argument = action[1], action[2], action[3]
    local run = M.guard(piece, function() o.gnome_ways[piece][name](argument) end)
    if o.bind_expressions then
      local literal = argument == nil and "" or string.format("%q", argument)
      o.bind_expressions[run] = "function() o.gnome_ways." .. piece .. "." .. name .. "(" .. literal .. ") end"
    end
    action = run
  end
  hl.unbind(keys)
  o.bind(keys, description, action, options)
end

-- One call per event storm, once Hyprland has finished what it was doing.
function M.soon(name, delay, fn)
  local waiting = false
  return function()
    if waiting or not M.live then return end
    waiting = true
    hl.timer(function()
      waiting = false
      M.guard(name, fn)()
    end, { type = "oneshot", timeout = delay })
  end
end

o = o or {}
o.gnome_ways = {}

-- Hyprland runs shortcuts only on an unlocked screen, but gestures always, and Lua cannot see the lock.
function M.unless_locked(expression)
  return function()
    hl.exec_cmd([[test "$(hyprctl locked)" = true || hyprctl eval ']] .. expression .. "'")
  end
end

-- Hyprland has one set of numbers for the touchpad's following swipe and the touchscreen's edge swipe.
function M.swipe()
  hl.config({ gestures = {
    workspace_swipe_invert = true, -- fingers to the left bring the next workspace
    workspace_swipe_use_r = false, -- walk the workspaces that exist, never into a gap
    workspace_swipe_cancel_ratio = M.settings.swipe_distance,
    workspace_swipe_min_speed_to_force = M.settings.swipe_speed,
  } })
end

function M.load(piece)
  local module = MODULES[piece] or ("hypr.gnome_ways." .. piece)
  -- Not `require`: Hyprland's own version hides a failure and returns an empty table.
  local ok, err = pcall(function()
    local chunk = assert(loadfile(assert(package.searchpath(module, package.path))))
    package.loaded[module] = chunk() or true
  end)
  if not ok then
    failed_loads[#failed_loads + 1] = piece .. ": " .. tostring(err)
    M.fail(piece, err)
  end
end

-- Runs after every piece and the user's own files: Hyprland's unbind also takes a key out of every submap.
function M.last(piece, fn)
  at_the_end[#at_the_end + 1] = { piece = piece, fn = fn }
end

-- The last statement of hyprland.lua, so `hyprctl configerrors` names what failed after everything else has loaded.
function M.report()
  local waiting = at_the_end
  at_the_end = {}
  for _, item in ipairs(waiting) do
    local ok, err = pcall(item.fn)
    if not ok then
      failed_loads[#failed_loads + 1] = item.piece .. ": " .. tostring(err)
      M.fail(item.piece, err)
    end
  end
  if M.live and #failed_loads > 0 then error("gnome-ways: " .. table.concat(failed_loads, "; "), 0) end
end

-- Shipped defaults with the user's own changes on top.
M.settings = require("hypr.gnome_ways.settings")
local path = home .. "/.config/hypr/gnome_ways_user.lua"
local file = io.open(path)
if file then
  file:close()
  local ok, own = pcall(dofile, path)
  if ok and type(own) == "table" then
    for key, value in pairs(own) do M.settings[key] = value end
  else
    failed_loads[#failed_loads + 1] = "settings: " .. (ok and "gnome_ways_user.lua must return a table" or tostring(own))
  end
end

return M
