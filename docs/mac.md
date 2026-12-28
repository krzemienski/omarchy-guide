# On a Mac

The same `./setup.sh`, for a Mac with an Apple chip and macOS 27. It brings the shortcuts, the ten themes with their moving backgrounds, the shell, the developer tools, the agents and local AI. Nothing of yours is replaced: the Mac may be in use already.

**State of testing.** Every part is tested on Linux with stand-ins for Apple's commands, and under the old bash that macOS brings. On a test machine at GitHub with macOS 27, `shell`, `desktop`, `bar`, `monitor`, `themes`, the moving wallpaper and `ai` with a small model are also set up, checked and removed for real. The permissions, the keys under your fingers, and the parts `packages`, `tools`, `agents`, `dictation` and `apps` have not been tried on a Mac: the [checklist](mac-checklist.md) is still open. So expect a rough edge, look first with `--dry-run`, and know that `--remove` takes every part out again.

## Install

1. Homebrew, if you do not have it: the one line on [brew.sh](https://brew.sh).
2. The repository, without its videos (about 120 MB in place of 1.3 GB), as the [README](../README.md#on-a-mac) shows.
3. `./setup.sh --dry-run`, then `./setup.sh`.
4. The permissions below, and one new login.

## What only you can allow

macOS asks a person, never a script, for these. The setup says each one before macOS does.

| What | Where in System Settings | Why |
|---|---|---|
| Karabiner-Elements | Privacy & Security, System & App Protection Override; General, Login Items & Extensions | It gives keys another meaning, so it sees and changes every key. Apple describes this permission as access to all data and control of the Mac |
| WhichSpace | Privacy & Security, System & App Protection Override | It carries a window to another Space |
| Your terminal | Privacy & Security, Automation, System Events | Dark mode and the desktop picture. Every program in that terminal can use it then; switch it off there when the setup is done |
| Stats | Menu Bar | To show in the menu bar at all |
| The moving wallpaper, Ollama | General, Login Items & Extensions | They start at login. macOS tells you when they are added |

Both key tools are open source. If you would rather not allow them, the rest works without: Ctrl+Left and Right for Spaces, Fn+Ctrl+arrows for halves, Cmd+Tab for apps.

## Keys

| Press | To | On Omarchy | With |
|---|---|---|---|
| Cmd+Space | go to the last app; hold Cmd to step on, with Shift back | Super+Space | Karabiner-Elements |
| Cmd+Option+Shift+Space | open Spotlight | Super+Alt+Shift+Space, Omarchy's menu | Karabiner-Elements |
| Tap Cmd | Mission Control, every window of the Space | tap Super | Karabiner-Elements |
| Cmd+Left, Right | tile the window to the left or right half | Super+Left, Right | Karabiner-Elements |
| Cmd+Up, Down | maximize, restore; in Finder they keep their meaning | Super+Up, Down | Karabiner-Elements |
| Cmd+Shift+Left, Right | take the window to the next Space | Super+Shift+Left, Right | Karabiner-Elements and WhichSpace |
| Cmd+PageUp, PageDown or Ctrl+Option+Left, Right | previous, next Space | Super+PageUp, PageDown; Ctrl+Alt+Left, Right | Karabiner-Elements |
| Cmd+Home | go to the first Space | Super+Home | Karabiner-Elements and WhichSpace |
| Option+F4 | close the window | Alt+F4 | Karabiner-Elements |
| Home, End | start, end of the line; with Ctrl, of the text; not in terminals | the same | Karabiner-Elements |
| Ctrl+Left, Right | previous, next Space | Ctrl+Left, Right | macOS |
| Ctrl+1 to 9 | desktop 1 to 9 | Super+1 to 9 | macOS |
| Cmd+Ctrl+Option+1 to 4 | tile to a quarter: top left, top right, bottom left, bottom right | Super+Ctrl+Alt+1 to 4 | macOS |
| Three fingers left, right | previous, next Space | the same | macOS |
| Three fingers up | Mission Control | the same | macOS |
| Cmd+W, Cmd+H | close; hide the app | Super+W, Super+H | macOS |
| Hold Ctrl+D | dictate | the same | Superwhisper |

On a MacBook, Fn with the arrows stands for Home, End, PageUp and PageDown.

**What this costs.** Cmd with the arrows no longer moves through text; Home and End do. Cmd+Space no longer opens Spotlight.

**What a Mac cannot do:** an empty Space that always waits (add a few by hand once, in Mission Control), four fingers that carry a window, and a search inside Mission Control.

**If Apple closes the way WhichSpace moves windows,** which is an undocumented one, the two carry keys stop. [AeroSpace](https://github.com/nikitabobko/AeroSpace) does the same with workspaces of its own, at the price of the swipes and of Mission Control by Space.

## The parts

What each part does on Omarchy is in [parts.md](parts.md). Here is what is different.

### packages

The same tools from Homebrew: [setup/lists/mac](../setup/lists/mac). An app that you put in Applications yourself is left alone. Docker runs in Colima, a small virtual machine: start it with `colima start`. CUDA and Arch's own packages have no counterpart.

### tools

The same lists for Python, Node, Rust and Go. What Linux takes from GitHub releases comes from Homebrew.

### shell

Your `~/.zshrc` stays yours and gets one line, which loads `~/.config/omarchy-setup/zshrc`. oh-my-zsh is loaded only when your file has not done so. A prompt of yours in `~/.p10k.zsh` stays. In Ghostty and tmux only single lines change. If you also have a Ghostty file under `~/Library/Application Support`, that one wins, and the setup names what it overrides.

### desktop

The keys above. Our rules are merged into your Karabiner settings by name: your own rules, devices and profiles are not touched, a rule of ours that you edit or delete stays that way, and removing the part takes only ours out. New shortcuts and gestures of macOS count from the next login.

### agents

The same agents, settings and plugins. Antigravity takes the place of Gemini CLI, which Homebrew has switched off. The key of your own router is stored in the login keychain. Like the keyring on Linux, that protects it from other people and not from programs you run yourself.

### themes

The ten themes in Ghostty, kitty, iTerm2, Terminal, VS Code, Claude Code, Oh My Pi, OpenCode, Codex, Qwen, Hermes and aider, whichever are there; and in macOS itself: dark mode, the nearest of Apple's eight accent colours, and the exact colours for highlights and folders, which some programs show only after a new login. iTerm2 wants the profile chosen once by hand.

The theme's first loop plays as the desktop picture on every display and Space, over a still of the same scene. Its player is built on your Mac from [one file of source](../share/hyper-themes/mac/wallpaper/README.md), and pauses on battery, in Low Power Mode, when the screen is locked and under a full-screen window. `--plain` leaves it out. macOS lets a script set the still only on the Spaces in view.

### bar

A 12-hour clock with the weekday, the battery in percent, a solid menu bar, and the five cities as clocks in Stats.

### monitor

[Stats](https://github.com/exelban/stats) in the theme's colours: processor, memory, network, disk, battery and sensors. In its settings, switch on Start at login.

### ai

Only when you name it (`./setup.sh ai`) or with `all`. Ollama with four models in the form for Apple's chips (30 GB), Jupyter, `claude-local`, `omp-local` and vexor. Ollama answers only on this Mac. If you have an Ollama already, from its app or from Homebrew's services, it is left alone and the setup says so. The context is 64k with 32 GB of memory or more, otherwise 32k, and with less than 16 GB no model is downloaded.

### dictation

Superwhisper. Its two keys are set by hand, once: in its Settings, Shortcuts, set Push to Talk to Ctrl+D and Toggle Recording to Ctrl+Shift+D.

### apps

Chrome as the default browser. macOS asks you to confirm. The Hyper terminal is not here: Homebrew stopped carrying it.

## Not on a Mac

`hardware` is a rule for Linux, `library` holds themes for Omarchy's desktop, and `remote` is not needed: macOS has its own SSH server under General, Sharing.

## Taking it out

`./setup.sh --remove all` puts your settings and files back. Some things stay, because macOS keeps them from scripts or because you may need them: Homebrew packages, the Python environment `~/.local/share/venvs/dev312`, the permissions you gave, the default browser, desktop pictures on Spaces that are not in view, and the router's key in your keychain.
