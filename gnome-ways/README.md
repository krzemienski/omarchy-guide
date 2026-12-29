# gnome-ways

GNOME's way of working on Omarchy, in pieces you can add and remove one by one. Omarchy keeps its look, menus and updates; nothing is compiled, and nothing outside your home folder is written.

| Piece | What it adds |
|---|---|
| `apps` | Super+Space switches apps with icons and window pictures. Alt+Tab, Super+backtick and the overview on Super, workspace by workspace, with search |
| `tiling` | Halves, maximize and restore; quarters for floating windows; Super+drag to an edge |
| `layouts` | Super+Y arranges the windows of a workspace side by side, in rows, or with one large window and the others stacked beside it |
| `workspaces` | One empty workspace waits at the end; keys walk and carry windows |
| `shortcuts` | Alt+F4 closes, Super+H hides |
| `touchpad` | Workspaces follow three fingers; three fingers up open the overview, again the app grid |
| `touchscreen` | Finger and pen act on the laptop's own panel; one finger from the edge changes workspace |
| `animations` | Window, workspace, tiling and overview movement with GNOME's timing |

Every key, with what it did before: [SHORTCUTS.md](SHORTCUTS.md).

## Use
Run it from this folder, as your normal user:

    ./gnome-ways apply apps --dry-run     # shows the plan, changes nothing
    ./gnome-ways apply apps               # shows the plan, then asks
    ./gnome-ways remove tiling
    ./gnome-ways status
    ./gnome-ways undo                     # takes everything out; your own later edits stay

Pieces work alone: without `apps`, for example, `touchpad` leaves three fingers up and down as they were. A version that does not load is taken back by itself.

## If something goes wrong
1. Press Ctrl+Alt+F3, log in, and run `~/.local/share/gnome-ways/gnome-ways undo --yes`.
2. Press Ctrl+Alt+F1 or F2 to go back to the desktop.

Faults are written to `~/.local/state/gnome-ways/errors.log`. A piece that fails is switched off; Omarchy's own keys keep working.

## Your own settings
Put them in `~/.config/hypr/gnome_ways_user.lua`; updates and removing never touch that file. For example:

    return { popup_delay = 200, alt_tab = "off" }

All settings and their meaning are in [settings.lua](hypr/gnome_ways/settings.lua). Your `looknfeel.lua` loads later and wins over `animations`.

## Window layouts
Super+Y shows the three layouts as pictures. Left, Right and Tab move, S, R and F jump to one, and Enter or a click applies it; Escape changes nothing. **Focus** makes the window you were in the large one.

The choice belongs to that workspace and stays until you choose another, also after a new login. Super+L ends it. Windows that open later join in.

Borders, Super+right button and Super+minus and equal resize, and a window dropped with Super+drag stays where you put it. Choosing the same layout again makes the sizes equal. `main_share = 0.5` gives the large window another share of the width; 0.6 is the default.

## Limits
- On a workspace with one of the `layouts`, Super+Left and Super+Right change places instead of making halves, Super+J does nothing, and the bar shows its plain tiling mark. Sizes you changed are equal again after a new login.
- `layouts` needs a numbered workspace. The scratchpad and named workspaces keep their own way.
- Installing or updating `layouts` restarts Omarchy Shell once. While the screen is locked Omarchy refuses that, and the new card comes with your next login.
- Dragging a title bar to an edge does nothing, because the title bar plugin keeps those clicks. Super+drag works.
- Omarchy moves windows from the middle, GNOME from the bottom edge, so animations are close, not equal.
- With `workspaces`, Super+Home goes to the first workspace and Super+Ctrl+Home restores a saved window width. Omarchy's own message after saving still names Super+Home.
- `animations` also sets how fast Omarchy's password dialog fades (0.25 s); Hyprland has one time for all such surfaces, and Omarchy's other panels do not fade.
- `touchpad` takes over the three-finger and four-finger gestures it uses. If your own `input.lua` already has a three-finger `horizontal` gesture, or sets `omarchy_default_gestures = false` with its own gestures, Hyprland reports a gesture error and `apply touchpad` takes itself back. Delete those lines first, or leave `touchpad` out.
- The direction of two-finger scrolling is not part of any piece. `./setup.sh desktop` sets GNOME's with one line in `input.lua`: `hl.config({ input = { touchpad = { natural_scroll = true } } })`.
- `workspaces` keeps one empty workspace alive with a `persistent` rule. A `persistent` rule of your own for that same number is switched off when the spare one moves on, until the next reload.
- Touchpad swipes and swipes from the screen's edge share `swipe_distance`. At 0.15 a short swipe on the screen is enough, but turning back halfway on the touchpad still changes workspace. At 0.5 turning back works, and the screen needs a very long swipe.
- Tested with the versions in `tested-versions`. `./gnome-ways check` compares them with your machine.
