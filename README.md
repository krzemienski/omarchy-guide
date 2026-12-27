# Omarchy workspace

Where this laptop's Omarchy desktop is studied, changed and tested, and where the public repositories are made. This folder is not a git repository, on purpose: parts of it are, or feed, repositories of their own.

## Where things are

| You want to change | Edit here | It reaches others through |
|---|---|---|
| Shortcuts, tiling, workspaces, gestures, animations | `gnome-ways/` (own git repository) | `tools/export-repo.sh` |
| App switcher and overview | `share/gnome-apps/` (own git repository) | `tools/export-repo.sh` |
| System monitor in the bar | `share/system-monitor/` | `tools/export-repo.sh` |
| Theme colours | `share/hyper-themes/palettes/`, then `tools/hyper-themes/generate.py` | `tools/export-repo.sh` and `tools/theme-store/` |
| Moving backgrounds | `tools/hyper-anim/shaders/`, see [its README](tools/hyper-anim/README.md) | the same two |
| Themes for coding agents | `tools/agent-themes/` | `tools/export-repo.sh` |
| The public README, main installer and docs | `~/gnome-ways` directly | the next commit there |
| The field guide web page | `tools/content.py`; `tools/rebuild.sh` builds and checks it | the page it makes |

Never edit the copies in `~/gnome-ways` that come from here, or the theme repositories in `~/hyper-theme-store`: the next export overwrites them.

## From a change to a release

1. Change the source, and run the tests next to it.
2. Desktop pieces also need the lab machine, a virtual Omarchy: [gnome-ways/lab/README.md](gnome-ways/lab/README.md). It is the only place for sent key presses and for anything that may break a desktop.
3. `tools/export-repo.sh` copies the shareable parts into `~/gnome-ways` and refuses private paths. Commit there.
4. For a theme: `tools/theme-store/build.py` updates its own repository, and `tools/theme-store/publish.sh` pushes it. The store follows each repository's default branch by itself.

Why things are the way they are, and what the platform forces: `docs/development.md` in `~/gnome-ways`.

## Rules that protect the laptop

- A change to the laptop's own desktop needs its own yes from the owner. So does anything public.
- `/usr/share/omarchy` belongs to Omarchy; its updates overwrite edits. `~/.config/hypr/input.lua` and `gnome_tiling.lua` belong to the owner.
- The laptop keeps the switcher it has (`nick.gnome-apps`), because its Super+Space was judged right. The public one is a hardened copy with its own id, so the two never collide.
- `share/gnome-apps`, `share/hyper-black` and `share/appimage` are used from these paths by the installed setup. Do not move them.

## Records, not instructions

The folders git ignores say what was decided, tried and measured at the time. They are not kept up to date.
