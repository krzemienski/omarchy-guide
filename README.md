# omarchy-guide

One script that turns a fresh [Omarchy](https://omarchy.org) 4 install into my machine: GNOME-style shortcuts and an overview, a system monitor in the bar, ten black themes with moving backgrounds, developer tools, coding agents, local AI and remote access. Take all of it, or only the parts you like.

![The overview, with every workspace on the strip](docs/images/overview.jpg)

**[Try it in the interactive guide](https://krzemienski.github.io/omarchy-guide/)**: drive the desktop, put on the themes, look into every part and pick the command for yours. The same page is also [on claude.ai](https://claude.ai/artifact/G5uxnfhqRUM2MPyhTkkKci).

## Set up a machine

You need Omarchy 4, installed and logged in once.

```bash
git clone https://github.com/krzemienski/omarchy-guide ~/omarchy-guide
cd ~/omarchy-guide
./setup.sh --dry-run     # says what it would do, changes nothing
./setup.sh               # the recommended parts: shows them, asks once, then does it
./setup.sh all           # or everything, also the large downloads
```

If Omarchy itself is behind, as on every new machine, the setup runs `omarchy update` before it installs the first package. It asks for your password twice at the start, and may ask again later, so look in now and then. On a new virtual machine the recommended parts took ten to seventeen minutes; a slow connection makes it longer.

The download is about 1.3 GB on disk, nearly all of it the moving backgrounds, so give it a few minutes.

Want your name in git, your own router or remote access set up in the same go? Fill in [your own values](#your-own-values) first.

Run it in a terminal: it asks for your password when it installs packages. If it stops halfway, run it again; what is already right is left alone. Then do the few things only you can do: [After the setup](docs/after-setup.md).

To choose for yourself:

```bash
./setup.sh --list                         # every part, and which ones are recommended
./setup.sh desktop themes                 # only these
./setup.sh themes --theme hyper-ember     # with another theme
./setup.sh themes --keep-theme            # install the themes, stay with yours
./setup.sh library                        # a part that is not in the recommended set
```

### On a Mac

A Mac with an Apple chip and macOS 27 takes the same setup, with Cmd in the place of Super. Install [Homebrew](https://brew.sh) first. This gets the repository without its videos, 120 MB in place of 1.3 GB; the one that will play is fetched later.

```bash
git clone --depth 1 --filter=blob:none --no-checkout https://github.com/krzemienski/omarchy-guide
cd omarchy-guide
git sparse-checkout set --no-cone '/*' '!*.mp4'
git checkout main
```

Then the same two steps: `./setup.sh --dry-run`, and `./setup.sh`. For the keys, macOS asks you for one far-reaching permission; without it everything else still works. What is different, every key, and the permissions in plain words: [docs/mac.md](docs/mac.md). Most of it is tested on macOS 27 at GitHub; the [checklist for a Mac on a desk](docs/mac-checklist.md) is still open.

## The parts

| Part | What you get |
|---|---|
| [`packages`](docs/parts.md#packages) | about 60 developer packages: command line tools, containers and clouds, languages, editors |
| [`tools`](docs/parts.md#tools) | what pacman does not have: Python and Node tools, more language versions, checked GitHub releases |
| [`shell`](docs/parts.md#shell) | zsh with oh-my-zsh and powerlevel10k, Ghostty, Hack Nerd Font, larger text |
| [`desktop`](docs/parts.md#desktop) | GNOME-style shortcuts, tiling, a layout picker, app switcher, overview, touchpad and touchscreen gestures |
| [`bar`](docs/parts.md#bar) | 12-hour clock with five cities, solid background, battery in percent |
| [`monitor`](docs/parts.md#monitor) | processor, memory, network, disk, sensors and battery in the bar |
| [`agents`](docs/parts.md#agents) | eleven coding agents, their settings, 55 Claude Code plugins, your own router and skills |
| [`themes`](docs/parts.md#themes) | the ten Hyper themes, also for Ghostty, Oh My Pi, Claude Code and VS Code |
| [`dictation`](docs/parts.md#dictation) | hold Ctrl+D and talk |
| [`apps`](docs/parts.md#apps) | Chrome as the browser, the Hyper terminal, and AppImages that install like real apps |
| **Only when you name them, or with `all`** | |
| [`ai`](docs/parts.md#ai) | CUDA, PyTorch, Jupyter and Ollama with four models, on an NVIDIA card (27 GB of models) |
| [`remote`](docs/parts.md#remote) | SSH with keys only, and a tunnel to your own relay server |
| [`library`](docs/parts.md#library) | 279 more dark moving themes from the community (26 GB) |
| [`hardware`](docs/parts.md#hardware) | access to a Shure MV7+ microphone |

![The system monitor](docs/images/monitor.jpg)

What each one changes and why: [docs/parts.md](docs/parts.md).

## Check, update, undo

```bash
./setup.sh --check              # compares this machine with the setup, changes nothing
git pull && ./setup.sh          # update
./setup.sh --remove shell       # take a part out; your earlier files come back
./setup.sh --remove all         # everything
```

A file of yours that has to change is kept in `~/.local/state/omarchy-setup` first. The programs, plugins and themes come from their own projects, mostly in their latest version. Only the single programs from GitHub and Hyper are held to a checksum, so read [docs/parts.md](docs/parts.md) before you run it on a machine you care about.

Installed packages stay when you remove a part, because other things may need them by then.

## Your own values

Your name in git, your own servers and the like are not in here. Put them in a file that stays on your machine; a step whose value is missing is skipped, and says so.

```bash
mkdir -p ~/.config/omarchy-setup
cp setup/private.example.conf ~/.config/omarchy-setup/private.conf
```

## Shortcuts

| Do this | To |
|---|---|
| Tap Super, or three fingers up | see the windows of a workspace, and search everything |
| Super+Space; hold Super to step on | go to the last app |
| Super+Left, Right, Up, Down | left half, right half, maximize, restore |
| Super+Y | arrange the windows side by side, in rows, or around one large one |
| Ctrl+Left, Right, or three fingers sideways | next workspace |
| Super+Ctrl+Left, Right, or four fingers sideways | take the window along to the next workspace |
| Super+Shift+Left, Right | move the window to the other monitor |
| Hold Ctrl+D | dictate |
| Super+Alt+Shift+Space | Omarchy's own menu, which was on Super+Space |

All of them, with what each key did before: [gnome-ways/SHORTCUTS.md](gnome-ways/SHORTCUTS.md).

## Themes

| [![black](share/hyper-themes/media/hyper-black/01-neon-horizon.webp)](docs/themes.md#hyper-black) | [![ember](share/hyper-themes/media/hyper-ember/01-magma-flow.webp)](docs/themes.md#hyper-ember) |
|---|---|
| **`hyper-black`** pink and orange, ten backgrounds | **`hyper-ember`** hot orange and red |
| [![phosphor](share/hyper-themes/media/hyper-phosphor/01-phosphor-rain.webp)](docs/themes.md#hyper-phosphor) | [![violet](share/hyper-themes/media/hyper-violet/01-prism-beams.webp)](docs/themes.md#hyper-violet) |
| **`hyper-phosphor`** terminal green | **`hyper-violet`** violet and cyan |
| [![cobalt](share/hyper-themes/media/hyper-cobalt/01-dot-sea.webp)](docs/themes.md#hyper-cobalt) | [![gold](share/hyper-themes/media/hyper-gold/01-honeycomb.webp)](docs/themes.md#hyper-gold) |
| **`hyper-cobalt`** electric blue and amber | **`hyper-gold`** gold and bronze |
| [![crimson](share/hyper-themes/media/hyper-crimson/01-eclipse.webp)](docs/themes.md#hyper-crimson) | [![ice](share/hyper-themes/media/hyper-ice/01-ice-crystal.webp)](docs/themes.md#hyper-ice) |
| **`hyper-crimson`** blood red and cold steel | **`hyper-ice`** ice cyan and white |
| [![mono](share/hyper-themes/media/hyper-mono/01-tesseract.webp)](docs/themes.md#hyper-mono) | [![lagoon](share/hyper-themes/media/hyper-lagoon/01-jellyfish.webp)](docs/themes.md#hyper-lagoon) |
| **`hyper-mono`** white and silver | **`hyper-lagoon`** deep-sea teal and coral |

[Every theme on a desktop, and all 37 moving backgrounds](docs/themes.md). `omarchy theme set hyper-violet` switches, `omarchy theme bg next` shows the next background. They also work [on a Mac](docs/mac.md#themes).

## If something goes wrong

- A step that fails is named at the end, with the part it belongs to; the others go on.
- If the desktop does not answer: press Ctrl+Alt+F3, log in, and run `~/.local/share/gnome-ways/gnome-ways undo --yes`. Then press Ctrl+Alt+F1 or F2.
- The recommended parts and the theme library were set up from start to end on a brand-new Omarchy 4.6.3, in a virtual machine, on 28 December 2026. `ai` was tested on a laptop with an NVIDIA card.
- Tested with Omarchy 4.6.2 and 4.6.3, Hyprland 0.57.2 and Quickshell 0.3.2. `./gnome-ways/gnome-ways check` compares yours.

## Change it

Everything lives here, and how it fits together is in [docs/development.md](docs/development.md).

## Licence and credits

MIT, see [LICENSE](LICENSE); the sources of the hyper-black colours are in [NOTICE](NOTICE). The system monitor follows the ideas of [system-monitor-applet](https://github.com/paradoxxxzero/gnome-shell-system-monitor-applet) and iStat Menus, and contains no code of either. The `hyper-black` colours come from the [Hyper](https://hyper.is) terminal (MIT, Vercel) and Hyper Term Black for VS Code (MIT, HasseNasse). Not affiliated with GNOME, Omarchy, Vercel or Bjango.
