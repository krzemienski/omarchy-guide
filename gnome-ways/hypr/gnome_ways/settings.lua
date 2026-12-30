-- Shipped defaults; every `gnome-ways apply` replaces this file. Put your own changes in
-- ~/.config/hypr/gnome_ways_user.lua, for example:   return { popup_delay = 200 }
return {
  popup_delay = 150, -- ms Super is held before the icons show, so a quick tap never flashes them
  popup = true,      -- false keeps the switcher and turns only its picture off
  overview = true,   -- Super alone opens the overview; false frees the key
  settle = 400,      -- ms a window keeps the focus before it counts as used
  previews = true,   -- false shows an icon and a title instead of a picture of each window
  app_windows = "on",     -- Super+` switches the windows of one app, and Super+Ctrl+` opens the Quake console; "off" leaves Super+` alone
  alt_tab = "workspace",  -- Alt+Tab: "workspace" (its windows), "same" (as Super+Space) or "off" (Omarchy's own)
  super_tab = "off",      -- "apps" makes Super+Tab the same as Super+Space; "off" keeps Omarchy's next workspace
  window_style = "automatic", -- "floating" lets new windows float, except on workspaces with a layout of their own
  drag_to_edge = true,    -- Super+drag to the left or right edge makes a half, to the top maximizes
  main_share = 0.6,       -- part of the width the large window takes in the Focus layout, 0.15 to 0.85
  shift_arrows = "auto",  -- Super+Shift+Left/Right moves the window to a "monitor" or a "workspace"; "auto" is "monitor", or what omarchy-gnome-tiling.sh was set to
  workspaces = "as needed", -- one empty workspace after the last used one; "ten" lets the keys walk all ten
  ctrl_arrows = "workspaces", -- "text" gives Ctrl+Left/Right back to jumping by word
  super_a = "select all", -- "apps" opens the app grid
  super_v = "paste",      -- "notifications" opens the notification list
  swipe_distance = 0.15,  -- part of the screen a swipe must cross to change workspace; touchpad and touchscreen share it
  swipe_speed = 30,       -- a faster flick than this changes workspace however short it is
  touch_output = "auto",  -- the monitor that finger and pen act on; "auto" is the laptop's own panel
  debug = false,     -- true writes Super, Shift, Space and Escape during a switch to ~/.local/state/gnome-ways/debug.log
}
