-- Finger and pen act on the laptop's own panel, and one finger from its left or right edge changes workspace.
local core = require("hypr.gnome_ways.core")

local function panel()
  if core.settings.touch_output ~= "auto" then return core.settings.touch_output end
  for _, monitor in ipairs(hl.get_monitors() or {}) do
    if monitor.name:find("^eDP") then return monitor.name end
  end
end

local function aim()
  local name = panel()
  if not name then return end
  hl.config({ input = { touchdevice = { output = name }, tablet = { output = name } }, gestures = { workspace_swipe_touch = true } })
  core.swipe()
end

if core.live then
  aim()
  hl.on("monitor.added", core.guard("touchscreen", aim)) -- at login the panel can arrive after this file
end
