# hyper-black for coding agents

hyper-black is the look of the Hyper terminal's defaults (flat black, white text, the hot-pink
`#F81CE5` cursor and Hyper's ANSI palette) combined with the syntax colors of the **Hyper Term
Black** VS Code theme. The result is black with Hyper pink, hot red, orange and green.

This kit gives you a native theme file for every coding agent that supports one, all generated
from the same palette, plus an installer.

![hyper-black in Oh My Pi, pi and Codex](previews/hyper-black-agents.png)

| Role | Color | | Role | Color |
|---|---|---|---|---|
| Background | `#000000` | | Accent (Hyper pink) | `#F81CE5` |
| Text | `#FFFFFF` | | Red | `#EB271D` |
| ANSI white / secondary text | `#C7C7C7` | | Orange | `#FF8A3D` |
| Muted | `#7A7A7A` | | Green | `#1DC121` |
| Selection | `#4A0845` | | Yellow | `#C7C329` |
| Panels | `#1A1A1A` | | Cyan / Blue / Magenta | `#20C5C6` / `#3E70FC` / `#C839C5` |

Two colors are not Hyper's own. The blue is Hyper's `#0A2FC4` lifted to `#3E70FC`, keeping its
hue, so it reads on black (4.5:1 instead of 2.2:1). Hyper has no orange, so `#FF8A3D` fills that slot.

## Install

From this folder:

```sh
bash install.sh              # copy the theme files; no setting changes
bash install.sh --activate   # also switch each agent to hyper-black
```

| Option | What it does |
|---|---|
| `--theme NAME` | Another of the ten [Hyper themes](../../hyper-themes/README.md) (default: `hyper-black`). The others cover OpenCode, Codex, Qwen, Hermes and Aider here |
| `--only omp,claude,...` | Only these agents (default: every agent found on your machine) |
| `--activate` | Also select hyper-black in each agent. Each settings file is backed up first (`<file>.hyper-black-backup-<time>`) |
| `--dry-run` | Print what would happen and change nothing |
| `--uninstall` | Remove the theme files. With `--activate`, also put back the setting each agent had before |

Agent names: `omp`, `pi`, `claude`, `opencode`, `gemini`, `qwen`, `hermes`, `codex`, `aider`, and
`vscode` (only when named in `--only`).

The installer only ever writes files named after the theme (`hyper-black.*`) in theme folders, and it is safe to run
again. It honors `PI_CODING_AGENT_DIR`, `CLAUDE_CONFIG_DIR`, `XDG_CONFIG_HOME`, `GEMINI_CLI_HOME`,
`HERMES_HOME` and `CODEX_HOME`. Copying files needs only bash. `--activate` also uses `jq` (JSON
settings), `yq` (aider), Python 3.11+ (Codex's TOML) and each agent's own CLI where it has one
(`omp`, `hermes`, `code`). Anything it can't edit safely, such as a settings file with comments,
is left alone with a message telling you what to change by hand.

## Agents

| Agent | Kit file | Installs to | Activate |
|---|---|---|---|
| Oh My Pi | `omp/hyper-black.json` | `~/.omp/agent/themes/` | `omp config set theme.dark hyper-black` |
| pi | `pi/hyper-black.json` | `~/.pi/agent/themes/` | `"theme": "hyper-black"` in `~/.pi/agent/settings.json` |
| Claude Code | `claude/hyper-black.json` | `~/.claude/themes/` | `/theme`, or `"theme": "custom:hyper-black"` in `~/.claude/settings.json` |
| OpenCode | `opencode/hyper-black.json` | `~/.config/opencode/themes/` | `/theme`, or `"theme": {"name": "hyper-black", "mode": "dark"}` in `~/.config/opencode/cli.json` |
| Gemini CLI | `gemini/hyper-black.json` | `~/.gemini/themes/` | `"ui": {"theme": "<absolute path>"}` in `~/.gemini/settings.json` |
| Qwen Code | `qwen/hyper-black.json` | `~/.qwen/themes/` | `"ui": {"theme": "<absolute path>"}` in `~/.qwen/settings.json` |
| Hermes Agent | `hermes/hyper-black.yaml` | `~/.hermes/skins/` | `hermes config set display.skin hyper-black` |
| Codex CLI | `codex/hyper-black.tmTheme` | `~/.codex/themes/` | `/theme`, or `[tui]` `theme = "hyper-black"` in `~/.codex/config.toml` |
| Aider | `aider/hyper-black.aider.conf.yml` | merged into `~/.aider.conf.yml` | the keys themselves |
| VS Code | `vscode/hyper-black.vsix` | `code --install-extension` | Ctrl+K Ctrl+T, then hyper-black |

### Oh My Pi (omp)

OMP needs its own file. It requires 66 color tokens, 15 more than a pi theme has, and given a pi
theme it quietly falls back to its built-in `dark` theme. This file also carries the terminal
palette OMP uses for colorful Markdown.

```sh
mkdir -p ~/.omp/agent/themes && cp omp/hyper-black.json ~/.omp/agent/themes/
omp config set theme.dark hyper-black      # or Settings > Appearance > Dark Theme
omp config reset theme.dark                # to go back
```

### pi

pi validates themes strictly and rejects OMP's extra tokens, so use this file, not the OMP one.

```sh
mkdir -p ~/.pi/agent/themes && cp pi/hyper-black.json ~/.pi/agent/themes/
pi --theme pi/hyper-black.json --use-theme hyper-black   # try it once without saving anything
```

To keep it, set `"theme": "hyper-black"` in `~/.pi/agent/settings.json`, or pick it in `/settings`.

### Claude Code

The file builds on Claude's `dark` preset and overrides 49 color tokens.

```sh
mkdir -p ~/.claude/themes && cp claude/hyper-black.json ~/.claude/themes/
claude --settings '{"theme":"custom:hyper-black"}'      # try it for one session
```

To keep it, choose hyper-black in `/theme`, or set `"theme": "custom:hyper-black"` in
`~/.claude/settings.json`. If `~/.claude/themes` didn't exist when Claude started, restart Claude
once. `--safe-mode` turns custom themes off.

### OpenCode

```sh
mkdir -p ~/.config/opencode/themes && cp opencode/hyper-black.json ~/.config/opencode/themes/
```

Pick it in `/theme`, or set `"theme": {"name": "hyper-black", "mode": "dark"}` in
`~/.config/opencode/cli.json`. The file uses the `opencode.ai/v2/theme.json` schema.

### Gemini CLI and Qwen Code

Both read the same file, and both load a theme file only by **absolute path**, and only from
inside your home folder. They don't expand `~`.

```sh
mkdir -p ~/.gemini/themes && cp gemini/hyper-black.json ~/.gemini/themes/
mkdir -p ~/.qwen/themes && cp qwen/hyper-black.json ~/.qwen/themes/
```

Then add this to `~/.gemini/settings.json` (Qwen: `~/.qwen/settings.json`), with your own home path:

```json
{ "ui": { "theme": "/home/you/.gemini/themes/hyper-black.json" } }
```

Qwen's docs note that `/theme` can't switch themes while `ui.theme` is set, so remove the key to
use `/theme` again.

### Hermes Agent

One skin themes the Hermes CLI, TUI and desktop app.

```sh
mkdir -p ~/.hermes/skins && cp hermes/hyper-black.yaml ~/.hermes/skins/
hermes config set display.skin hyper-black
```

If you use Hermes profiles, also copy the skin into `~/.hermes/profiles/<name>/skins/`. The
installer does this for profiles that already exist.

### Codex CLI

Codex themes only syntax highlighting, inline code and diff line backgrounds. Its interface uses
your terminal's colors, so pair this file with a hyper-black terminal (see below).

```sh
mkdir -p ~/.codex/themes && cp codex/hyper-black.tmTheme ~/.codex/themes/
```

Pick it in `/theme`, or add this to `~/.codex/config.toml`:

```toml
[tui]
theme = "hyper-black"
```

### Aider

Aider has no theme files, only nine color options and a Pygments code style. Copy the keys from
`aider/hyper-black.aider.conf.yml` into `~/.aider.conf.yml`, or run
`bash install.sh --only aider --activate`, which merges them with `yq`. mikefarah's `yq` keeps your
comments. The Python `yq` rewrites the file without them, and the backup keeps the original.

### VS Code (optional)

```sh
code --install-extension vscode/hyper-black.vsix         # or: bash install.sh --only vscode
```

Then press Ctrl+K Ctrl+T (Cmd+K Cmd+T on macOS) and pick **hyper-black**. For Cursor or
VSCodium, run the installer with `VSCODE_CLI=cursor` or `VSCODE_CLI=codium`. The source of the
extension is in `vscode/hyper-black/`.

This VS Code theme is generated from the same palette, with white text and a pink cursor. The
original **Hyper Term Black** theme is on the Marketplace as `hsnazar.hyper-term-theme`
(`code --install-extension hsnazar.hyper-term-theme`).

## Agents that follow your terminal colors

These agents have no custom theme files. They draw with your terminal's palette, so set your
terminal to hyper-black first: Hyper itself, or these colors in Ghostty, Kitty, Alacritty, WezTerm
or any other terminal.

| Slot | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7 |
|---|---|---|---|---|---|---|---|---|
| Normal | `#000000` | `#EB271D` | `#1DC121` | `#C7C329` | `#3E70FC` | `#C839C5` | `#20C5C6` | `#C7C7C7` |
| Bright | `#7A7A7A` | `#FD6F6B` | `#67F86F` | `#FFFA72` | `#6A76FB` | `#FD7CFC` | `#68FDFE` | `#FFFFFF` |

Background `#000000`, foreground `#FFFFFF`, cursor `#F81CE5`, selection `#4A0845`.

- **Grok CLI**: set `theme = "terminal"` under `[ui]` in `~/.grok/config.toml`. Grok is still
  rolling the terminal theme out by account, and `GROK_TERMINAL_THEME=1` turns it on early.
- **Factory Droid**: choose the System theme in `/themes` (the `"theme"` key in
  `~/.factory/settings.json`). It reads the terminal's colors. The other built-ins are
  `factory-dark` and `factory-light`.
- **Amp**: has no theme setting. Text in the terminal's default colors follows your terminal, but
  Amp's own accent colors are fixed.
- **Cursor Agent**: has no theme setting. It picks light or dark from the terminal background, so
  a black terminal gives you its dark mode, with GitHub Dark colors for code.

## Uninstall

```sh
bash install.sh --uninstall              # remove the theme files
bash install.sh --uninstall --activate   # also put back the settings you had before
```

## Tested with

Oh My Pi 19.8.11, pi 1.11.0, Claude Code 2.1.357, OpenCode 2.6.7, Gemini CLI 0.71.1, Qwen Code
0.31.0, Hermes Agent 0.21.1, Codex CLI 0.180.0, Aider 0.86.2 and VS Code, on Linux. Every file was
checked by the agent's own loader or by its published schema, without sending a prompt.

All the files here are generated from one palette, so please don't hand-edit them. Fix the
palette and regenerate instead.

## Credits

- [Hyper](https://github.com/vercel/hyper), MIT License, Vercel. hyper-black uses Hyper's default
  color palette. It contains no Hyper code, logo or wordmark.
- Hyper Term Black for VS Code (`hsnazar.hyper-term-theme`), MIT License, © 2017 Nazars-IT
  (HasseNasse).

Not affiliated with or endorsed by Vercel.
