about="coding agents (Claude Code, Oh My Pi, OpenCode, Codex, Gemini and more), their settings, and 55 Claude Code plugins"
recommended=yes
# You sign in to each agent yourself. With OMNIROUTE_URL set they all use your own router, and its key
# comes from the desktop keyring. No key is ever written to a file. The plugins: setup/lists/claude-plugins.

hermes_has() { omarchy install hermes cli --check >/dev/null 2>&1; }
hermes_do() { can_root && up_to_date && omarchy install hermes cli --now; }

source "$here/setup/kinds/agents.sh"

routerkey_has() { secret-tool lookup service omniroute host "$1" >/dev/null 2>&1; }
routerkey_do() {
  if [[ -t 0 ]] && ! $yes; then note "Paste the key of your router; it is not shown:"; secret-tool store --label=OmniRoute service omniroute host "$1"
  else note "store its key: secret-tool store --label=OmniRoute service omniroute host $1"; return 1; fi
}

steps() {
  step "the agents" packages packages/agents
  step "Hermes, its command line" hermes
  agent_steps
}
