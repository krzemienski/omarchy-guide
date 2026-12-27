# Hyper themes

Ten flat-black themes with one bright colour each, for the Omarchy desktop, Ghostty, Oh My Pi
(`omp`), Claude Code and VS Code. They also install on a Mac (all but the desktop part, plus the
desktop picture). Every theme comes in two kinds:

- **animated** (`hyper-ember`): backgrounds with a video loop, and a Ghostty shader.
- **plain** (`hyper-ember-plain`): the same colours with no video: a flat black background plus
  the still pictures, and no shader.

## The ten themes

| Theme | Look | Main colour | Second colour |
|---|---|---|---|
| `hyper-black` | Hyper's pink over flat black | `#F81CE5` | `#FF8A3D` |
| `hyper-ember` | Hot orange and red | `#FF6A1A` | `#FF2E4D` |
| `hyper-phosphor` | Phosphor green, like an old terminal | `#2BFF6E` | `#B6FF3B` |
| `hyper-violet` | Electric violet and cyan | `#9D6BFF` | `#22D8FF` |
| `hyper-cobalt` | Electric blue and warm amber | `#3D7DFF` | `#FFB454` |
| `hyper-gold` | Gold and bronze | `#FFC629` | `#E8873A` |
| `hyper-crimson` | Blood red and cold steel | `#FF2B4A` | `#A9BACB` |
| `hyper-ice` | Ice cyan and frost white | `#6FE3FF` | `#DFF6FF` |
| `hyper-mono` | White and silver | `#F5F5F5` | `#9AA3AF` |
| `hyper-lagoon` | Deep-sea teal and coral | `#17E9C4` | `#FF7F6B` |

`hyper-black` has ten moving backgrounds and every other theme three. No two themes share one, and
scene 1 is always the one in the theme's picture. `media/NAME/` has a small moving preview of each.

All ten have a pure black `#000000` background and white-ish text. Focused windows get a border
in the two colours. `hyper-black` is the first theme and the others follow its recipe. The
colours of all ten are in `palettes/*.toml`, and every theme file here is made from them.

## Install on Omarchy

From this folder (the pictures for `hyper-black` are in the folder next to it, `share/hyper-black`,
so keep the two together):

```bash
./install.sh --dry-run                       # see what would happen first
./install.sh                                 # copy every animated theme; changes no setting
./install.sh --theme hyper-ember --activate  # copy one theme and switch to it
```

The installer asks the question once: it only copies files until you say `--activate`.

| Option | What it does |
|---|---|
| `--theme NAME` or `--theme all` | One theme or all ten (default: all) |
| `--only omarchy,ghostty,omp,claude,vscode` | Only these parts (default: the ones found on this machine) |
| `--animated` / `--plain` | Which kind. Default: animated. Both together installs both |
| `--activate` | Also switch to the theme. Needs one theme and one kind |
| `--dry-run` | Say what would happen, change nothing |
| `--uninstall` | Take it all out again, see below |
| `--force` | Replace a folder or file that this script did not install |

What goes where:

| Part | Installed to | Switch with |
|---|---|---|
| Omarchy | `~/.config/omarchy/themes/NAME` (colours, terminals, backgrounds, loops) | `omarchy theme set NAME` |
| Ghostty | `~/.config/ghostty/themes/NAME` and `.../shaders/` | `theme = NAME` in the Ghostty config |
| Oh My Pi | `~/.omp/agent/themes/NAME.json` | `omp config set theme.dark NAME` |
| Claude Code | `~/.claude/themes/NAME.json` | `/theme`, or `"theme": "custom:NAME"` in `~/.claude/settings.json` |
| VS Code | one extension, `local.hyper-themes`, with all ten colour themes | Ctrl+K Ctrl+T, then "Hyper Black" and so on |

On Omarchy the desktop theme already colours Ghostty. The separate Ghostty part is for the
animated shader and for using the colours when another Omarchy theme is active.

If you made a theme folder with one of these names by hand, the installer stops and tells you, because
that folder is not its own. With `--force` it is replaced, and your own files in it are kept.
Pictures for the other themes come from `backgrounds/NAME/` in this folder. If they are
not made yet, the animated install says so and stops; `--plain` works without them.

## Install on a Mac

There is nothing to build for the themes. Copy the folder to the Mac in any way you like, for
example from the Linux machine:

```bash
rsync -a share/ my-mac.local:hyper/share/        # or AirDrop, a USB stick, a zip file
```

Then, in Terminal on the Mac:

```bash
cd hyper/share/hyper-themes
bash install-mac.sh --dry-run                       # look first
bash install-mac.sh --theme hyper-violet --activate # install one theme and switch to it
```

It runs with the bash that comes with macOS (3.2) and the normal macOS tools. The parts are
`ghostty`, `omp`, `claude`, `vscode` and `wallpaper`; the options are the same as above. Without `--only` it
uses the apps it finds. A few Mac details:

- Ghostty reads `~/.config/ghostty`. A config in `~/Library/Application Support/com.mitchellh.ghostty`
  is read after it and wins, so `--activate` edits whichever file holds your `theme` line.
- VS Code: if `code` is not on your PATH, the installer finds it inside the app,
  `/Applications/Visual Studio Code.app`.
- `wallpaper` puts the still pictures in `~/Library/Application Support/hyper-themes/`. With
  `--activate` the first still becomes the desktop picture, through `osascript`. macOS may ask once
  to let Terminal control System Events.
- A moving desktop is a separate choice. `--live-wallpaper` builds the small Swift player in
  `mac/wallpaper/` (needs the Xcode command line tools) and copies the loops, but it does not start
  anything; the command to try it, and to keep it on at login, is printed. See `mac/wallpaper/README.md`.

## Switching, and plain against animated

```bash
omarchy theme set hyper-ember          # animated (Omarchy)
omarchy theme set hyper-ember-plain    # the plain one
omarchy theme bg next                  # next background of the theme
```

In Ghostty change `theme = hyper-ember` to `theme = hyper-ember-plain`, or the other way. The
animated theme runs a shader on every frame, which costs some battery; plain does not. Animated
Omarchy themes also hold the video loops, which take disk space (the loops of one theme are
tens to a hundred megabytes), and plain ones hold only pictures. Oh My Pi, Claude Code and VS Code have one
file per colour scheme and no animated kind.

## Undo

```bash
./install.sh --uninstall --theme hyper-ember     # or --theme all
```

It removes only files it installed (a file you changed since is left, with a message) and puts back
what `--activate` changed: the Ghostty `theme` line, Oh My Pi's `theme.dark`, Claude Code's `theme`, VS Code's
`workbench.colorTheme`, the Omarchy theme and the Mac desktop picture. Before `--activate` edits a
file it saves a copy next to it, named `<file>.hyper-themes-backup-<time>`. A record of what was
installed is in `~/.local/state/hyper-themes/`. The VS Code extension holds all ten themes, so
`--theme all --uninstall` removes it; a single theme leaves it.

## Making the files again

The theme files are generated, not written by hand:

```bash
python3 tools/hyper-themes/generate.py           # rewrite every file from palettes/*.toml
python3 tools/hyper-themes/generate.py --check   # fail if a file differs from what it would write
python3 tools/hyper-themes/contrast.py           # list text colours below 4.5:1
```

Running it again gives identical files. `omarchy/NAME/preview.png` is a
screenshot of a desktop using the theme, kept in `previews/`; without one it is scaled from the first
still picture (needs Pillow).

## One theme per repository, for the Omarchy theme store

[themes.omarchy.org](https://themes.omarchy.org) lists themes that are a repository of their own.
`tools/theme-store/build.py` makes those ten repositories from this folder, and
`tools/theme-store/publish.sh` puts them on GitHub and prints the store's form for each, filled in.
It publishes nothing without `--yes`.

```bash
python3 tools/theme-store/build.py --owner YOUR-GITHUB-LOGIN
tools/theme-store/publish.sh --owner YOUR-GITHUB-LOGIN          # says what it would do
```

## What has not been tried on a real Mac

Everything on the Mac side was checked on Linux only:

- `install-mac.sh` ran under real bash 3.2 (the public `bash:3.2` container image), with stand-ins
  for `osascript`, `code` and `omp`. That image uses BusyBox tools, not the BSD tools of macOS. The
  script uses only plain options of `sed`, `awk`, `cp`, `grep`, `cksum` and `mktemp`, but it has not run on BSD tools.
- Not tried: the real `osascript` picture change and restoring the old picture, finding `code` in
  the app bundle, Ghostty's `Application Support` precedence and shaders on macOS, VS Code on macOS,
  and the Swift player, which has never been compiled.

## Credits

The colours of `hyper-black` come from the Hyper terminal 3.4.1 defaults (MIT, Vercel) and Hyper
Term Black for VS Code (`hsnazar.hyper-term-theme`, MIT, HasseNasse). No Hyper logo or name mark is
used, and these themes are not affiliated with or endorsed by Vercel.
