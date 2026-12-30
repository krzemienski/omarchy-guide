# Shortcuts

What each key does once its piece is on. "Before" is Omarchy 4.6 with the older `omarchy-gnome-tiling.sh` script; plain Omarchy uses Super+arrows for moving the focus.
Removing a piece gives its keys back. Settings go in `~/.config/hypr/gnome_ways_user.lua`.

**Ctrl+Left and Ctrl+Right change workspace, so they no longer jump by word in text.** `ctrl_arrows = "text"` gives that back.
Workspace keys walk the workspaces that exist: an empty one in the middle is skipped, and one empty one waits at the end.

| Action | GNOME 50 | Before | Now | Piece | To change it | Tested by |
|---|---|---|---|---|---|---|
| Last app; hold to step through apps | Super+Tab | Omarchy menu | Super+Space | apps |  | T01 to T17 |
| Step back through apps | Super+Shift+Tab | Super+Shift+Space: top bar | Super+Shift+Space while switching; else top bar, as before | apps |  | T15a |
| Cancel a switch | Escape | Super+Escape: system menu | Super+Escape while switching; else system menu, as before | apps |  | T70 |
| Windows of the highlighted app | Down | nothing | Super+Down or Super+` while switching | apps |  | T21 |
| Windows of one app | Super+` | Quake console | Super+` | apps | `app_windows = "off"` | grave rows |
| Quake console | none | Super+` | Super+Ctrl+` | apps |  | console |
| Move window to the console | none | Super+Shift+` | unchanged |  |  | to-console |
| Windows of this workspace | Alt+Tab, Alt+Shift+Tab | cycle without a popup | Alt+Tab, Alt+Shift+Tab | apps | `alt_tab = "same"` or `"off"` | alt rows |
| Super+Tab | switch apps | next workspace | unchanged |  | `super_tab = "apps"` | super-tab rows |
| Overview and search | Super | nothing | Super | apps | `overview = false` | T39, T85 |
| In the overview: next workspace | Super+PageDown, scroll | nothing | PageUp, PageDown, Home, End, scroll, swipe, Super+number, or a click on the strip | apps |  | overview-spaces |
| In the overview: move a window | drag it to a workspace | nothing | drag it to a workspace | apps |  | drag rows |
| In the overview: close a window | the cross on its picture | nothing | the cross on its picture | apps |  | close |
| In the overview: leave it, and stay on the workspace that is shown | Escape | nothing | Escape; with a search typed in, the first press clears it | apps |  | quick-escape |
| All apps | Super+A | Super+Alt+Space | unchanged |  | `super_a = "apps"` | T55apps |
| Select all | none | Super+A | unchanged |  |  | select-all |
| Omarchy menu | none | Super+Space | Super+Alt+Shift+Space | apps |  | T50menu |
| Previous, next workspace | Super+PageUp, PageDown; Ctrl+Alt+Left, Right | Ctrl+Alt+arrows: nothing | Super+PageUp, PageDown; Ctrl+Alt+Left, Right; Ctrl+Left, Right | workspaces | `ctrl_arrows = "text"` | T48walk, T37 |
| First, last workspace | Super+Home, End | Super+Home: restore window width | Super+Home, End | workspaces |  | T48walk |
| Restore window width | none | Super+Home | Super+Ctrl+Home. Omarchy's message after saving still names Super+Home | workspaces |  | width |
| Save window width | none | Super+Alt+Home | unchanged |  |  | width |
| Carry the window to a workspace | Super+Shift+PageUp, PageDown, Home, End | no Home and End | Super+Shift+PageUp, PageDown, Home, End; Super+Ctrl+Left, Right | workspaces |  | T48carry |
| Carry the window to the monitor on that side | Super+Shift+Left, Right | to the next workspace | Super+Shift+Left, Right | workspaces | `shift_arrows = "workspace"` | monitor |
| Workspace n | dock app n | Super+1 to 0 | unchanged |  |  | T48number |
| Left half, right half | Super+Left, Right | same | unchanged | tiling |  | T35 |
| Maximize, restore | Super+Up, Down | same | unchanged | tiling |  | T35 |
| Window above, below | none | Super+Ctrl+Up, Down | unchanged | tiling |  | above |
| Quarters, for a floating window | none | nothing | Super+Ctrl+Alt+1 to 4: top left, top right, bottom left, bottom right | tiling |  | T35quarters |
| Half or maximize by dragging | drag to an edge | nothing | Super+drag to the left, right or top edge. Dragging the title bar does not do it: that plugin keeps its clicks | tiling | `drag_to_edge = false` | T41 |
| Choose how the windows of a workspace are arranged | none | nothing | Super+Y: side by side, rows, or one large window | layouts | `main_share = 0.5` | layouts |
| Move a border | none | Super+minus, equal; with Shift up and down, with Alt a little, with Ctrl a lot | unchanged, and also on a layout from Super+Y | layouts |  | layouts |
| Close the window | Alt+F4 | Super+W | Super+W and Alt+F4 | shortcuts |  | T49close |
| Hide the window | Super+H | Super+M | Super+M and Super+H; the dock or Super+Space brings it back | shortcuts |  | T49hide |
| Dictation | none (window menu) | Alt+Space | hold Ctrl+D, or Ctrl+Shift+D to start and stop, with the `dictation` part; otherwise Alt+Space |  |  | by hand |
| Paste | none (notifications) | Super+V | unchanged |  | `super_v = "notifications"` | T64 |
| Three fingers left, right | next, previous workspace | switches when the fingers lift | follows the fingers | touchpad | `swipe_distance`, `swipe_speed` | T28 |
| Three fingers up, up again, down | overview, app grid, close | console; Omarchy menu on down | overview, app grid, close; console and menu keep their keys | touchpad |  | T57 |
| Four fingers left, right, down | none | carry the window; fullscreen | unchanged; carrying stops at the last workspace | touchpad |  | T57four |
