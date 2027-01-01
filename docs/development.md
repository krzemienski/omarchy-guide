# Working on this repository

For people and coding agents who want to change something here. What each part does is in [parts.md](parts.md); this page has the reasons and the limits that the code cannot show.

## Where to start

- The setup: [setup.sh](../setup.sh), the kinds of step in [setup/lib.sh](../setup/lib.sh), and one file per part in `setup/parts/`. A part lists its steps once. The same line installs, checks, previews and undoes, so the four cannot drift apart.
- What differs between Omarchy and a Mac is in `setup/os/linux.sh` and `setup/os/mac.sh`; `setup/lib.sh` loads one of them by `uname`. The Mac's parts are in `setup/mac/parts/`, with the same name where the purpose is the same, its lists in `setup/lists/mac/` and its files in `setup/files/mac/`. What both use is in `setup/kinds/`. A Linux file is never changed for the Mac's sake: `for_here` in `setup/os/mac.sh` puts the few words that differ into a shared file on the way, so there is no second copy to keep in step.
- To add a program, add a line to a list in `setup/lists/`. To add a part, add a file in `setup/parts/` and its name to `all_parts`, and describe it in the README and in [parts.md](parts.md); a test looks for both.
- The desktop pieces and their safety net: [gnome-ways/gnome-ways](../gnome-ways/gnome-ways). A piece is one Lua file, plus its list of keys in `gnome-ways/pieces/`. It can bring a plugin for Omarchy Shell in `gnome-ways/plugins/PIECE/`, which is installed as `gnomeways.PIECE`.
- Colours: `share/hyper-themes/palettes/`. Everything else in `share/hyper-themes` that carries a colour is generated, except the Ghostty shaders, and `python3 tools/hyper-themes/generate.py --check` fails when a generated file was edited by hand.
- Backgrounds: [tools/hyper-anim](../tools/hyper-anim/README.md).
- The interactive guide: `guide/`. It is made from the lists, the docs and the palettes, so run `guide/media.sh DIR` (only when a background changed) and `python3 guide/build.py --media DIR` after changing them. `guide/publish-pages.sh DIR` puts it on GitHub Pages.
- One repository per theme, for the Omarchy theme store: `tools/theme-store/`.

## Decisions

**A step is done when its own check passes afterwards**, not when its command ended without an error. `--check` is that same check, so it can also compare a machine that was set up by hand.

**Nothing personal is in the repository.** `.gitignore` is an allow-list: a new file at the top is left out until it is named there. Personal values live in one file on the machine, keys in the desktop keyring, and `tools/check-private.sh` looks for both before a commit. Run it every time.

**Omarchy's own command first**, a file of ours second. Its commands follow Omarchy's updates; a copied file does not.

**Removing leaves packages.** Other programs may need them by then, and pacman cannot tell why one was wanted.

**Pieces, not a distribution.** Everything can be added and removed one by one and is written inside the home folder. Replacing Omarchy's own files instead would break with every Omarchy update.

**Super+Space switches apps, not windows**, as GNOME's `switch-applications` does: one entry per app, over all workspaces, and it acts when the key is let go.

**The overview shows workspaces**, as GNOME's does: one at a time, with all of them on a strip. A flat page of every window was built first and dropped, because it hid where a window lives.

**A rollback gives the keyboard back first.** Restarting the shell can take a minute and may fail while the screen is locked, so it comes last, and a second Ctrl+C does not stop it halfway.

**What does not load is taken back.** After a change Hyprland's own errors decide. Someone with a broken keyboard setup may have no way to repair it.

**An installer touches only what it can prove is its own**, by a recorded checksum. Anything else is saved first or left alone, and if it cannot be saved the step fails.

**Switching a theme sets only Omarchy's.** Omarchy carries its theme on to terminals and editors. Setting one there too would pin it, and the next `omarchy theme set` would no longer reach it. Oh My Pi and Claude Code do not follow Omarchy, so those two are switched once, and only where you have chosen no theme.

**No scene is used by two themes, and scene 1 is the one in the theme's picture.** The same scene in another colour was taken for the same theme. A test guards the first half.

**The themes stay flat black with text at 4.5:1 or better.** `tools/hyper-themes/contrast.py` lists what falls below. A colour that is true to its source but too dark is lightened.

**One engine for both systems.** A separate Mac installer would need its own records and its own undo, and that is where almost every fault found in review has been.

**The keys of a Mac are merged by name.** Each Karabiner rule of ours has a description that starts with `omarchy-guide:`, and `setup/karabiner.jq` knows by it which are ours, in every profile. Putting back a copy of the whole file would drop the rules you added later. The key table in [mac.md](mac.md#keys) is compared with those descriptions by a test, and the guide reads it from there.

**A value that is set but not in force yet is `waiting`.** macOS lets some settings count only after a dialog or a new login. Taking the old reading for a choice of the user's would leave the setting alone for ever.

## What the platform forces

- Hyprland clears its configuration errors within a tenth of a second of a reload. Read them in the same request: `hyprctl --batch 'reload ; configerrors'`. Two separate calls make a broken configuration look clean.
- Unbinding a key in Hyprland removes it from every submap. Keys inside a submap are therefore set last.
- Hyprland tells a layout written in Lua that a window is being resized, but not how far. The layouts piece therefore follows the pointer itself, and Omarchy's resize keys go through it.
- `hyprctl workspaces` can name the wrong Lua layout, because Hyprland looks it up by type and all of them share one. In Lua, `workspace.tiled_layout` asks the layout itself, but it can keep the name of an earlier one, so the saved file says which is on.
- The Omarchy shell keeps a plugin's code in memory. After an update the new files do nothing until `omarchy restart shell`.
- Asking for the picture of a window without a height, or of many windows while they still move, can end the whole shell. The overview waits until they are still.
- Plugins run inside that one shell without a sandbox. Titles, app ids, file names and command output are other people's text: show them as `Text.PlainText`, never put them into a shell command, and never load an app id as an image address.
- Omarchy drops terminal settings and Lua files from a theme that was cloned. The store packages leave them out, so only the installer here gives `hyper-black` its exact terminal colours.
- An open NVIDIA library keeps a laptop's second card awake, so the monitor lets go of a card that does nothing.
- The Mac scripts must run in bash 3.2 with the plain tools of macOS. GitHub runs them on macOS 27; nobody has gone through the [checklist](mac-checklist.md) on a Mac of their own yet. What that machine taught: `defaults` words "not set" differently since macOS 27, Terminal names a profile after its file, `open` waits for as long as an app hangs in its start (use `start_app`), and `Pictures` and `pictures` are one name.
- A new Omarchy has the package list of its installer, and `omarchy pkg add` installs from that list. So `up_to_date` in `setup/os/linux.sh` runs `omarchy update` before the first package; use it before anything else that installs one. The update has a terminal of its own, so its password does not count for ours: both are asked for at the start.
- The order in `all_parts` matters: `themes` comes after `packages` and `agents`, because it is for the programs that are there by then.

## A new machine

Tests in a throwaway home cannot show that a new machine comes out right: every fault of that kind was invisible on a machine that had been in use. Before a release, or after a change to the order, the lists or an installer:

1. Install the current Omarchy image in a virtual machine with a 1920x1200 screen, 16 GB of memory and an empty disk, and keep a copy of the disk from before the first change.
2. Do what the README says, in a terminal on its desktop, and type the password. Not over SSH: what needs a terminal or the desktop would behave differently.
3. No line may say FAILED. Restart; `./setup.sh --check` must find nothing.
4. Start every program in the lists, put on every theme, press the keys in [SHORTCUTS.md](../gnome-ways/SHORTCUTS.md), and take the parts out again with `--remove`.

Give the machine a network like a real one. With QEMU's own `user` network, uploads are so slow that GitHub ends a large `git` request with error 408; `passt` does not have that. Without a graphics card Omarchy switches animations, blur and shadows off.

## Tests

```bash
tests/test-setup.sh                         # the setup itself, in a throwaway home (seconds)
SETUP_OS=mac tests/test-setup.sh            # the Mac's side, with stand-ins for Apple's commands
tests/test-mac-parts.sh                     # the Mac's own parts, each in a home of its own, side by side
tests/test-bash32.sh                        # both sides under bash 3.2, which macOS brings (needs Docker)
tools/check-private.sh                      # nothing personal, no keys
python3 tools/hyper-themes/generate.py --check
tools/hyper-themes/tests/test-install.sh    # the theme installer
tools/agent-themes/test-install             # themes for the other agents
```

They need no special machine. The Mac's own parts run in throwaway homes with stand-ins for `defaults`, `launchctl` and the rest (`tests/mac-stand-ins.py`). A throwaway `HOME` alone is no sandbox: the suites also unset every `XDG_*`, or the installers would follow those to your real settings. On every push GitHub runs the first four on Linux, and the setup's and the Mac's tests also on macOS 27 (`.github/workflows/mac.yml`), together with `tests/test-on-mac.sh`, which changes real macOS settings and therefore refuses to start anywhere else. The desktop was tried with real key presses in a virtual Omarchy, which is not part of this repository. If you change a desktop piece, start with `--dry-run`, then try it in a virtual machine, or with the console rescue from the [README](../README.md#if-something-goes-wrong) at hand.
