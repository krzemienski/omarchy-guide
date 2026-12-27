-- GNOME's timing. Speed 1 is 100 ms. Whether anything moves at all stays Omarchy's and the user's choice.
hl.curve("gnomeOpen", { type = "bezier", points = { { 0.19, 1 }, { 0.22, 1 } } })
hl.curve("gnomeEase", { type = "bezier", points = { { 0.25, 0.46 }, { 0.45, 0.94 } } })
hl.curve("gnomeSlide", { type = "bezier", points = { { 0.215, 0.61 }, { 0.355, 1 } } })

hl.animation({ leaf = "windowsIn", enabled = true, speed = 1.5, bezier = "gnomeOpen", style = "popin 80%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.5, bezier = "gnomeEase", style = "popin 80%" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 1.5, bezier = "gnomeOpen" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.5, bezier = "gnomeEase" })
-- The overview. Hyprland has one time for every layer; Omarchy's own panels opt out of it, its password dialog does not.
-- An older switcher does not opt its popup out either, and that must not linger, so then the times stay as they are.
if o.gnome_apps and o.gnome_apps.popup_at_once then
  hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 2.5, bezier = "gnomeEase" })
  hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 2.5, bezier = "gnomeEase" })
end
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.5, bezier = "gnomeEase" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 2.5, bezier = "gnomeSlide", style = "slide" })
