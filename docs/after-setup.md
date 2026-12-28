# After the setup

What a script cannot or should not do for you. Take what you use.

1. **Restart once** after the first run, so new packages and settings are all in use. Some commands, such as `rust-analyzer`, are only found after it.
2. **Compare:** `./setup.sh --check` should end with "This machine has everything these parts describe."
3. **Docker** asks for `sudo` on a new Omarchy. `omarchy setup security sudoless docker` changes that after a restart, but then every program you run can take over the machine as root, without a password.

## Sign in

| What | How |
|---|---|
| GitHub | `gh auth login` |
| Claude Code, Codex, Gemini, Cursor, Grok, Qwen, Amp | start each one: `claude`, `codex`, `gemini`, `cursor-agent`, `grok`, `qwen`, `amp` |
| Your own router instead | `./setup.sh agents` asks for its key; test with `omniroute models` |
| Plugins with an account (Notion, Cloudflare and others) | `/mcp` in Claude Code |
| Superwhisper | open it from the app menu, sign in and choose a microphone and a model |
| 1Password, AWS | `op signin`, `aws configure sso` |
| Tailscale | `sudo systemctl enable --now tailscaled`, then `sudo tailscale up` |
| VS Code | Settings Sync, if you use it. It brings your own extensions and may replace settings |

## Copy from the old machine

These hold keys or private work, so they are not in this repository. Copy them over SSH or on a disk of yours, never through a public place.

- `~/.config/omarchy-setup/private.conf`: your values for this setup
- your agent skills: [Your own skills](parts.md#agents)
- `~/.ssh`, if you want to keep the same key. A new key per machine is safer: `ssh-keygen -t ed25519`
- the settings file of your tunnel, and the settings of rclone and similar tools

## Not in here

- **AgentKit** (`ak` and its plugin) is licensed to a person. Install it with your own account.
- **Android SDK**: it has a licence only you can accept. `~/.zshrc` finds it in `~/Android/Sdk`.
- **Chrome's extensions and bookmarks** come with your Google account, when you sign in to Chrome.
