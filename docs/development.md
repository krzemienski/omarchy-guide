# Working on gnome-ways

For people and coding agents who want to change something here. What each part does is in its own README; this page has the reasons and the limits that the code cannot show.

## Where to start

- What the main installer asks of each part: [install.sh](../install.sh).
- The desktop pieces and their safety net: [gnome-ways/gnome-ways](../gnome-ways/gnome-ways). A piece is one Lua file, plus its list of keys in `gnome-ways/pieces/`.
- Colours: `share/hyper-themes/palettes/`. Everything else in `share/hyper-themes` that carries a colour is generated, except the Ghostty shaders, and `python3 tools/hyper-themes/generate.py --check` fails when a generated file was edited by hand.
- Backgrounds: [tools/hyper-anim](../tools/hyper-anim/README.md).
- One repository per theme, for the Omarchy theme store: `tools/theme-store/`.

## Decisions

**Pieces, not a distribution.** Everything can be added and removed one by one and is written inside the home folder. Replacing Omarchy's own files instead would break with every Omarchy update.

**Super+Space switches apps, not windows**, as GNOME's `switch-applications` does: one entry per app, over all workspaces, and it acts when the key is let go.

**The overview shows workspaces**, as GNOME's does: one at a time, with all of them on a strip. A flat page of every window was built first and dropped, because it hid where a window lives.

**What does not load is taken back.** After a change Hyprland's own errors decide. Someone with a broken keyboard setup may have no way to repair it.

**An installer touches only what it can prove is its own**, by a recorded checksum. Anything else is saved first or left alone, and if it cannot be saved the step fails.

**Switching a theme sets only Omarchy's.** Omarchy carries its theme on to terminals and editors. Setting one there too would pin it, and the next `omarchy theme set` would no longer reach it.

**No scene is used by two themes, and scene 1 is the one in the theme's picture.** The same scene in another colour was taken for the same theme. A test guards the first half.

**The themes stay flat black with text at 4.5:1 or better.** `tools/hyper-themes/contrast.py` lists what falls below. A colour that is true to its source but too dark is lightened.

## What the platform forces

- Hyprland clears its configuration errors within a tenth of a second of a reload. Read them in the same request: `hyprctl --batch 'reload ; configerrors'`. Two separate calls make a broken configuration look clean.
- Unbinding a key in Hyprland removes it from every submap. Keys inside a submap are therefore set last.
- The Omarchy shell keeps a plugin's code in memory. After an update the new files do nothing until `omarchy restart shell`.
- Asking for the picture of a window without a height, or of many windows while they still move, can end the whole shell. The overview waits until they are still.
- Plugins run inside that one shell without a sandbox. Titles, app ids, file names and command output are other people's text: show them as `Text.PlainText`, never put them into a shell command, and never load an app id as an image address.
- Omarchy drops terminal settings and Lua files from a theme that was cloned. The store packages leave them out, so only the installer here gives `hyper-black` its exact terminal colours.
- An open NVIDIA library keeps a laptop's second card awake, so the monitor lets go of a card that does nothing.
- The Mac scripts must run in bash 3.2 with the plain tools of macOS. They have never run on a real Mac.

## Tests

The commands are in the [README](../README.md#make-it-yours). They cover installers, generators and the monitor, and need no special machine. The desktop pieces were tested with real key presses in a virtual Omarchy that is not part of this repository. If you change one, start with `--dry-run`, then try it in a virtual machine, or with the console rescue from the README at hand.
