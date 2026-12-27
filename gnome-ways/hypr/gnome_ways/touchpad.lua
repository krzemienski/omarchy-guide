-- The touchpad as in GNOME: workspaces follow three fingers, three fingers up open the overview.
local core = require("hypr.gnome_ways.core")

local M = {}
o.gnome_ways.touchpad = M

core.swipe()

-- Hyprland refuses a second gesture on the same fingers and direction, and reports an unset without one as an error.
-- Omarchy and input.lua leave exactly one, unless Omarchy's gestures are switched off.
local function replace(fingers, directions)
  if _G.omarchy_default_gestures == false then return end
  for _, direction in ipairs(directions) do hl.gesture({ fingers = fingers, direction = direction, action = "unset" }) end
end

replace(3, { "left", "right" })
hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

local function showing(name)
  for _, layer in ipairs(hl.get_layers() or {}) do
    if layer.mapped and layer.namespace == name then return true end
  end
end

-- An older switcher closes whatever holds the keyboard before it opens the overview, also a half-typed text.
local function busy()
  if not o.gnome_apps or o.gnome_apps.popup_at_once then return false end -- the newer one looks for itself
  for _, layer in ipairs(hl.get_layers() or {}) do
    if layer.mapped and layer.keyboard_interactivity == 1 and layer.namespace ~= "gnome-apps-overview" then return true end
  end
end

local APP_GRID = "omarchy-shell omarchy.dock apps"

-- Up: overview, then the app grid.
M.up = core.guard("touchpad", function()
  if showing("omarchy-dock-apps") or busy() then return end
  local overview = showing("gnome-apps-overview")
  o.gnome_apps.overview()
  if overview then hl.exec_cmd(APP_GRID) end
end)

M.down = core.guard("touchpad", function()
  if showing("gnome-apps-overview") then
    o.gnome_apps.overview()
  elseif showing("omarchy-dock-apps") then
    hl.exec_cmd(APP_GRID)
  end
end)

if o.gnome_apps and core.settings.overview ~= false then
  replace(3, { "up", "down" })
  hl.gesture({ fingers = 3, direction = "up", action = core.unless_locked("o.gnome_ways.touchpad.up()") })
  hl.gesture({ fingers = 3, direction = "down", action = core.unless_locked("o.gnome_ways.touchpad.down()") })
end

-- Four fingers take the window along. Down stays Omarchy's fullscreen.
function M.carry(step)
  local workspaces = o.gnome_ways.workspaces
  if workspaces then return workspaces.carry(step) end
  hl.dispatch(hl.dsp.window.move({ workspace = step > 0 and "r+1" or "r-1" }))
end
replace(4, { "left", "right" })
hl.gesture({ fingers = 4, direction = "left", action = core.unless_locked("o.gnome_ways.touchpad.carry(1)") })
hl.gesture({ fingers = 4, direction = "right", action = core.unless_locked("o.gnome_ways.touchpad.carry(-1)") })

return M
