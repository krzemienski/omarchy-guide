# AppImages on Omarchy

How to install an AppImage on Omarchy 4.6 so it behaves like a real app: it shows in the app launcher with its
icon, starts from there, and can be removed cleanly. Tested on Omarchy 4.6.2 (Arch, Hyprland, Quickshell shell).

## The short version

```bash
appimage-install --check ~/Downloads/Something.AppImage   # what runtime it has, and whether it can run here
appimage-install ~/Downloads/Something.AppImage           # install it for your user
appimage-remove something                                 # remove it again (the id is printed at install)
appimage-remove --list                                    # what is installed this way
```

If `--check` says **Mounts here: no**, the AppImage has the old runtime that needs FUSE 2. Install that once, then
run the installer again:

```bash
omarchy pkg add fuse2
```

No root is needed for anything else. Everything goes in your home folder.

## What the installer does

`appimage-install` follows the pattern Omarchy itself uses for the T3 Code AppImage
(`/usr/share/omarchy/bin/omarchy-install-t3code-app`), made general:

1. It copies the AppImage to `~/.local/share/appimages/<id>/<Name>.AppImage` and makes it executable. The file
   in `~/Downloads` is only read. It is never moved, changed or deleted.
2. It reads the app's own desktop entry and icons out of the AppImage with `--appimage-extract`, so the name,
   icon, categories, file types and launch arguments are the ones the app ships with.
3. It writes `~/.local/share/applications/<id>.desktop`. The `Exec` line runs the AppImage by its quoted path
   and keeps the app's own arguments (an Electron app's `--no-sandbox`, the `%U` that passes links and files).
   `TryExec` hides the entry if the file is ever gone.
4. It installs the icons to `~/.local/share/icons/hicolor/<size>/apps/<id>.png`.
5. It refreshes the desktop database. The Omarchy launcher watches `~/.local/share/applications`, so the app shows
   up within a second. You don't need to restart anything.

Running it again on the same app (a newer version, or the installed file itself) replaces the old install. The
AppImage file is swapped by a rename, so a copy of the app that is still running keeps working.

Options:

| Option | Use it when |
|---|---|
| `--check` | You want to know what kind of AppImage it is before installing. Installs nothing. |
| `--extract-and-run` | The AppImage needs FUSE 2 and you can't install `fuse2` right now. It starts more slowly (see below). |
| `--wayland` | An Electron app older than Electron 28 runs blurry or tiny under XWayland. It adds `--ozone-platform-hint=auto`. |
| `--id NAME` | Two apps would get the same id, or you want a different one. |
| `--force` | A launcher or icon with the same name already exists and you want to replace it. |

## Why some AppImages need `fuse2`

An AppImage is a small program (the runtime) followed by a compressed filesystem. When you start it, the runtime
mounts that filesystem with FUSE and runs the app from it. There are two kinds of runtime around:

| Runtime | How to spot it | Needs |
|---|---|---|
| Old AppImageKit runtime (most AppImages built before 2024, e.g. Hyper 3.4.1) | `file` says *dynamically linked*; `--appimage-version` prints `Version: <hash>` | `libfuse.so.2` and `fusermount`, from the `fuse2` package |
| New static type2-runtime (e.g. this AgentKit build, newer electron-builder releases) | `file` says *static-pie linked*; `--appimage-version` prints a type2-runtime URL | only `fusermount3`, from `fuse3`, which Omarchy already has |

Omarchy ships `fuse3` but not `fuse2`, so old-runtime AppImages fail with:

```
dlopen(): error loading libfuse.so.2
AppImages require FUSE to run.
```

`file Something.AppImage` is the safest check, because it runs nothing. `appimage-install --check` tells you the
same thing and more.

### If you can't install fuse2

| Way to run it | Start-up | Space | Catch |
|---|---|---|---|
| Install `fuse2` (recommended) | Fast: mounts, reads only what it needs | None extra | Adds a small package from Arch's `extra` repo, including a setuid `fusermount` from FUSE 2.9.9, which upstream no longer develops |
| `--extract-and-run` (installer flag) | Slow: unpacks the whole app on every launch (Hyper: 98 MB compressed, about 250 MB unpacked) | About 250 MB in `/tmp`, which is RAM here, while it runs | When the first copy of the app exits, it deletes the files that a second copy is still running from. Hyper allows several copies, so this can hit it. |
| `APPIMAGE_EXTRACT_AND_RUN=1` | Same as above | Same | The variable is passed on to everything the app starts. In a terminal app, every AppImage you run from its shells would also unpack itself. The installer uses the argument form instead. |
| Unpack once (`--appimage-extract`) and run `squashfs-root/AppRun` | Fastest | About 2.5 times the AppImage's size on disk | It's no longer a single file, and updates mean unpacking again. Do it by hand if you want it. |

## Electron apps (Hyper, and most AppImages)

- **Sandbox.** Electron's setuid `chrome-sandbox` can't work from an AppImage, because FUSE mounts are `nosuid`.
  Chromium then uses user namespaces instead, and those work on Omarchy (`kernel.unprivileged_userns_clone = 1`).
  Many AppImages still put `--no-sandbox` in their own launcher entry, as Hyper's does. The installer keeps
  whatever the app ships. If you get *"The SUID sandbox helper binary was found, but is not configured correctly"*,
  the entry is missing `--no-sandbox` and user namespaces are off.
- **Wayland.** Omarchy sets `ELECTRON_OZONE_PLATFORM_HINT=wayland`. Electron 28 to 37 honor it. Electron 38 and
  later run on Wayland anyway. Electron 27 and older, which includes Hyper 3.4.1 (Electron 20), ignore it and
  run under XWayland. Omarchy renders XWayland apps at `GDK_SCALE=2` without compositor scaling, so they look
  sharp but a little large. Try `--wayland` if one looks wrong. Results with old Electron versions vary.

## Alternatives, best first

1. **An AUR `-bin` package**, if one exists and is kept current: `omarchy pkg aur add <name>-bin`. The Omarchy
   manual calls this "usually the better route": `omarchy update` updates it, and no FUSE is involved. It's
   worth checking first. For Hyper, `hyper-bin` 3.4.1 exists, but Hyper upstream is archived, so it will never
   update either. There is no AUR package for AgentKit.
2. **Gear Lever**, a GUI AppImage manager with update checks. It lives on Flathub, but Omarchy doesn't ship
   Flatpak. The AUR build (`gearlever`) pulls in `fuse2`, GTK4/libadwaita, dwarfs, 7zip and Python libraries.
   An Omarchy issue reports its `Exec=env ...` launchers confusing Omarchy's browser launcher (omacom/omarchy#5104).
3. **AM / AppMan**, a command-line catalog of portable apps with updates (`appman --launcher
   file.AppImage` adds a local one). It's very active and powerful, but it installs outside pacman through its
   own scripts.
4. **appimaged**, a daemon that integrates every AppImage it finds in `~/Downloads`, `~/Applications`, `$PATH` and
   more. Its own README calls it experimental. Auto-integrating whatever lands in Downloads is not a good default.
5. **AppImageLauncher**. v3 is still in beta, and it registers a system-wide `binfmt_misc` handler that
   intercepts every AppImage run, including scripts such as Omarchy's own T3 installer. It needs root and
   multilib, and it pulls in `fuse2` anyway.

Don't run two integrators at once. Each writes its own launcher, and you get duplicates.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `dlopen(): error loading libfuse.so.2` | Old runtime: `omarchy pkg add fuse2`, then `appimage-install` the file again. |
| `No suitable fusermount binary found on the $PATH` | `omarchy pkg add fuse3`. |
| Not in the launcher | Check that `~/.local/share/applications/<id>.desktop` exists and passes `desktop-file-validate`. The launcher notices files that are added, renamed or touched, but not ones edited in place, so `touch` the file after editing it by hand. |
| Shown in the launcher but nothing starts | The entry's `TryExec` file is missing (moved or deleted), so `gtk-launch` refuses it. Re-run `appimage-install`. |
| Generic icon | The app ships no usable icon, or only a small one (AgentKit ships only 64x64). Drop a PNG at `~/.local/share/icons/hicolor/256x256/apps/<id>.png`. |
| App crashes with SIGBUS after an update | Something overwrote the AppImage while it was running. Replace AppImages by rename (the installer does). |
| A WebKitGTK app (Tauri, Wails, AgentKit) opens blank or dies with `Error 71 (Protocol error)` on NVIDIA | Start it with `WEBKIT_DISABLE_DMABUF_RENDERER=1` (open Omarchy PR omacom/omarchy#9716). |
| `/tmp/appimage_extracted_*` folders pile up | Left by `--appimage-extract-and-run` with the static runtime, which never cleans up (AppImage/type2-runtime#166). Delete them, and prefer a FUSE mount. |
| The second copy of an extract-and-run app broke the first | Known race (AppImage/AppImageKit#1215). Install `fuse2` and re-run the installer. |

## Uninstall

```bash
appimage-remove <id>
```

This removes the AppImage, its launcher entry and its icons: exactly the files the install recorded in
`~/.local/share/appimages/<id>/.manifest`. If you used `--appimage-portable-home`, or anything else is left in that
folder, the folder stays and the command lists what is in it.

App settings are not touched. Delete them yourself if you want them gone:

- Hyper: `~/.config/hyper/` (its `.hyper.js`, here because `XDG_CONFIG_HOME` is set) and `~/.config/Hyper/` (Electron cache).
- AgentKit: wherever it keeps its own data.

Right-click **Remove** in the Omarchy launcher deletes only the launcher entry and leaves the AppImage and icons
behind. `appimage-remove <id>` still cleans those up afterwards.

## Files

- `appimage-install` and `appimage-remove` (this folder) are the source. `./setup.sh apps` copies them to `~/.local/bin/`.
- Installed apps live in `~/.local/share/appimages/<id>/`, with entries in `~/.local/share/applications/` and icons
  in `~/.local/share/icons/hicolor/`.
