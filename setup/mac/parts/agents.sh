about="coding agents (Claude Code, Oh My Pi, OpenCode, Codex, Antigravity and more), their settings, and 55 Claude Code plugins"
recommended=yes
# You sign in to each agent yourself. With OMNIROUTE_URL set they all use your own router, and its key comes from the
# login keychain. No key is ever written to a file. The plugins: setup/lists/claude-plugins.

source "$here/setup/kinds/tools.sh"
source "$here/setup/kinds/agents.sh"
keyring=keychain

# The settings name a program that reads the key. It is ours, outside PATH; setup/os/mac.sh puts its path in.
routerkey_has() { "$router_key" lookup service omniroute host "$1" >/dev/null 2>&1; }
routerkey_do() {
  file_has mac/router-key "${router_key#"$HOME"/}" || file_do mac/router-key "${router_key#"$HOME"/}" 755 || return 1
  ! routerkey_has "$1" || return 0
  # -w comes last, so that it asks and the key is in no list of processes. Never -A: that opens it to every program.
  if [[ -t 0 ]] && ! $yes; then note "Paste the key of your router, twice; it is not shown:"; security add-generic-password -U -a "$1" -s omniroute -w
  else note "store its key: security add-generic-password -U -a $1 -s omniroute -w"; return 1; fi
}
routerkey_undo() { file_undo mac/router-key "${router_key#"$HOME"/}"; yours=""; leave "the key itself stays in your keychain, under omniroute"; }

steps() {
  step "the agents" packages agents
  if with npm "Amp, its command line"; then step "Amp, its command line" npm @ampcode/cli; fi
  agent_steps
}
