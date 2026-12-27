-- Single keys GNOME users expect.
local core = require("hypr.gnome_ways.core")

core.bind("ALT + F4", "Close window", hl.dsp.window.close())
core.bind("SUPER + H", "Hide window in the dock", "omarchy-hyprland-window-minimize")

if core.settings.super_a == "apps" then
  core.bind("SUPER + A", "All apps", { ipc = "omarchy.dock.apps" })
end
if core.settings.super_v == "notifications" then
  core.bind("SUPER + V", "Notification list", { ipc = "notifications.showHistory" })
end
