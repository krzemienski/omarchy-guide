# What each part does

Every part can be installed, checked, previewed and removed on its own:

```bash
./setup.sh PART             ./setup.sh --check PART
./setup.sh --dry-run PART   ./setup.sh --remove PART
```

On a Mac most parts have the same name and do the same with other means: [mac.md](mac.md) says what differs.

In a result, **yours** means that something of yours is already there, or that you changed it after the setup. It stays, also in an update. To get the setup's own value back, remove the part and install it again.

## packages

Four lists in [setup/lists/packages](../setup/lists/packages): `cli`, `containers-cloud`, `languages` and `editors`, installed with `omarchy pkg add`, after `omarchy update` when your Omarchy is behind. Delete a line you do not want. Removing the part leaves the packages.

Three Java versions are in the list. `sudo archlinux-java set java-17-openjdk` chooses which one `java` is.

## tools

Lists in [setup/lists/tools](../setup/lists/tools). Everything goes in your home folder.

- `runtimes`: more versions of Node, pnpm, Zig, Ruby and others with mise. None is switched on for you: `mise use node@20.12.0` in a project does that.
- `python`: command line tools with uv, each in an environment of its own. Also Python 3.10 to 3.15, and `~/.local/share/venvs/dev312`, the Python 3.12 that `python` and `pip` use in zsh. That folder stays when you remove the part, because by then it holds packages of yours.
- `node`: npm packages in `~/.local`. wrangler is held at one version on purpose; change the number in the list for another.
- `binaries`: programs that only exist as GitHub releases. Version and checksum are in the list, and one that does not match is not installed.
- Rust with rust-analyzer, the two Go plugins for protobuf, and bpytop from the AUR.

## shell

zsh with completions, history and the powerlevel10k prompt. Ghostty and tmux start it. Your login shell stays bash, because Omarchy's own scripts expect it. In Ghostty and tmux only single lines change; the rest of those files stays yours. The text size becomes 14 in Omarchy's own scale, for the shell, apps and terminals together.

`p10k configure` makes another prompt. Your version is then left alone by `--remove`, and kept as a copy if you run the setup again. What you or an installer add at the end of `~/.zshrc` or `~/.p10k.zsh` stays in place, also in an update.

## desktop

GNOME's way of working in eight pieces: apps, tiling, layouts, workspaces, shortcuts, touchpad, touchscreen and animations. The setup switches all of them on. [gnome-ways/README.md](../gnome-ways/README.md) has the pieces, their settings and their limits, and [SHORTCUTS.md](../gnome-ways/SHORTCUTS.md) every key.

It also turns the touchpad's scrolling around, so that the page follows your fingers as in GNOME. That is one line in `~/.config/hypr/input.lua`; set it to `false` for the other direction, and updates leave it that way.

An update keeps to the pieces that are on. On a machine set up before `layouts` existed, this adds the layout picker on Super+Y:

```bash
./gnome-ways/gnome-ways apply layouts
```

To leave a piece out, also for later updates:

```bash
./gnome-ways/gnome-ways remove touchpad
```

A shortcut of yours on the same key gets the new meaning. `./setup.sh --dry-run desktop` names them first.

## bar

Four settings of Omarchy's own bar, made with `omarchy bar`. The cities are in [cities.json](../setup/files/omarchy/cities.json).

## monitor

A widget for the bar with details on hover. What the bar shows, and the limits for a notification, are set with `omarchy bar set`: [share/system-monitor](../share/system-monitor/README.md).

## ai

For NVIDIA cards; without one the part says so and does nothing.

- CUDA, PyTorch, ONNX and Jupyter from Arch's packages, with a Jupyter kernel named "Python (Arch CUDA)".
- Ollama, reachable from this machine only, with its cloud switched off. It holds one model at a time with a context of 64k, because agents need a long one. Flash attention and a cache in q8_0 make that fit in 16 GB.
- Four models, listed with their size in [ollama-models.tsv](../setup/lists/ollama-models.tsv). They were chosen for 16 GB of video memory. With less, delete the larger ones, and change the name in `claude-local` and `omp-local` to one you kept.
- `claude-local` and `omp-local` start Claude Code and Oh My Pi on `gemma4:12b`, the fastest of the four here (40 tokens a second on an RTX 3080 Laptop). `claude-local` keeps a settings folder of its own, so it never touches your account.
- vexor, which searches files by meaning, uses the embedding model. It comes with `tools`.

## agents

Claude Code, Oh My Pi, OpenCode, Codex, Gemini, Cursor, Grok, Qwen, Amp, aichat and Hermes. You sign in to each one yourself.

- **Settings** are merged into yours, for Claude Code and Oh My Pi. Removing the part puts back what you had, except where you changed something since.
- **Plugins** for Claude Code: 55, from Anthropic's two public lists. Every one adds text to each conversation, so delete the lines in [claude-plugins](../setup/lists/claude-plugins) that you have no use for.
- **Your own router.** With `OMNIROUTE_URL` set, Claude Code, Oh My Pi and OpenCode send everything to your OmniRoute server. The setup asks for its key once and stores it in the desktop keyring; the settings hold only the command that reads it. `omniroute models` tests it. Without the value each agent uses its own account.
- **Your own skills.** They are not in this repository, because most were written by others or are private. Pack them on the old machine, copy the file over, and set `AGENT_LIBRARY` to its place:

  ```bash
  tools/agent-library.sh pack ~/.local/share/my-skills
  ```

  The links to them are made again for every agent. Removing the part leaves them; to take them out, delete `~/.local/share/agent-library` and the links that led there.

## themes

Ten themes with 37 moving backgrounds, on flat black: [the gallery](themes.md). `--theme NAME` chooses the one to switch to, `--keep-theme` stays with yours, and `--plain` leaves the moving backgrounds out. Oh My Pi and Claude Code get the same colours once, unless you have chosen a theme there. An update keeps to what you chose; `--animated` brings them back. Moving backgrounds cost some battery. For Macs and other agents: [share/hyper-themes](../share/hyper-themes/README.md) and [share/hyper-black/agents](../share/hyper-black/agents/README.md).

## dictation

Superwhisper, which Omarchy brings along. Hold Ctrl+D to talk, or press Ctrl+Shift+D to start and stop. In a terminal Ctrl+D therefore no longer closes the shell; type `exit`. To change that: `superwhisper shortcuts set hold "Super+D"`.

## apps

Google Chrome becomes the default browser, installed if it is missing. `omarchy default browser firefox` chooses another, and updates keep to it.

Hyper 3.4.1, checked against its checksum, and two commands:

```bash
appimage-install ~/Downloads/Some.AppImage     # with icon, menu entry and window grouping
appimage-remove some
```

More: [share/appimage](../share/appimage/README.md).

## remote

- With `SSH_PUBLIC_KEY`: Omarchy's own SSH setup, which allows that key and no passwords, and opens the firewall for SSH.
- With `TETHER_SETTINGS`: [tether](https://github.com/krzemienski/tether), a tunnel from this machine to a small server of yours, so you can reach it behind any router. The first run prints a key to allow on that server; run it once more afterwards. The settings file holds an API token, so it stays outside this folder; delete it when the tunnel works.

Removing the part switches the tunnel off. The SSH server stays, so that you cannot lock yourself out; `omarchy remove security sshd` takes it away.

## library

279 community themes, cloned from their authors' repositories: [the list](../setup/lists/community-themes.tsv). They appear in Omarchy's theme menu. A repository that is gone is named and skipped.

## hardware

One rule that lets the person at the desk use the sound processor of a Shure MV7+. Everything else about the hardware (NVIDIA driver, fingerprint reader, keyboard) is done by Omarchy's installer.
