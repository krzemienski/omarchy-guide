about="coding agents (Claude Code, Oh My Pi, OpenCode, Codex, Gemini and more), their settings, and 56 Claude Code plugins"
recommended=yes
# You sign in to each agent yourself. With OMNIROUTE_URL set they all use your own router, and its key
# comes from the desktop keyring. No key is ever written to a file. The plugins: setup/lists/claude-plugins.

hermes_has() { omarchy install hermes cli --check >/dev/null 2>&1; }
hermes_do() { can_root && omarchy install hermes cli --now; }

# Oh My Pi keeps its settings itself, so they go through its own command: NAME is a JSON file of setting and value.
omp_now() { omp config list --scope=global --json 2>/dev/null; }
omp_has() { omp_now | jq -e --slurpfile t "$here/setup/files/$1" '. as $now | all($t[0] | to_entries[]; $now[.key].value == .value)' >/dev/null 2>&1; }
omp_set() { # reads a JSON object of setting and value
  local key value
  while IFS=$'\t' read -r key value; do omp config set "$key" "$value" >/dev/null </dev/null || return 1; done < <(
    jq -r 'to_entries[] | .key + "\t" + (.value | if type == "string" then . else tojson end)')
}
omp_do() {
  local was=$state/omp/${1##*/}; mkdir -p "$(dirname "$was")"
  [[ -e $was ]] || omp_now | jq --slurpfile t "$here/setup/files/$1" 'with_entries(select(.key | in($t[0])) | .value |= .value)' >"$was" || return 1
  omp_set <"$here/setup/files/$1"
}
omp_undo() { # only what is still ours: the earlier value comes back, or the setting goes
  local was=$state/omp/${1##*/} ours key; [[ -f $was ]] || { note "Oh My Pi: not from this setup, left alone"; return 0; }
  ours=$(omp_now | jq --slurpfile t "$here/setup/files/$1" 'with_entries(select(.key as $k | ($t[0] | has($k)) and .value.value == $t[0][$k]) | .value |= .value)') || return 1
  while read -r key; do omp config reset "$key" >/dev/null </dev/null; done < <(jq -r --slurpfile w "$was" 'keys[] | select(. as $k | $w[0] | has($k) | not)' <<<"$ours")
  omp_set < <(jq --slurpfile w "$was" 'with_entries(select(.key as $k | $w[0] | has($k)) | .value = $w[0][.key])' <<<"$ours") && mv "$was" "$was.undone"
}

plugin_has() { jq -e --arg p "$1" '.enabledPlugins[$p] == true' "$HOME/.claude/settings.json" >/dev/null 2>&1 && jq -e --arg p "$1" '.plugins | has($p)' "$HOME/.claude/plugins/installed_plugins.json" >/dev/null 2>&1; }
plugin_do() { claude plugin install --scope user "$1" >/dev/null </dev/null && mark "plugin $1"; }
plugin_undo() { plugin_has "$1" || return 0; marked "plugin $1" || return 0; claude plugin uninstall --scope user "$1" >/dev/null </dev/null && unmark "plugin $1"; }
market_has() { jq -e --arg m "$1" 'has($m)' "$HOME/.claude/plugins/known_marketplaces.json" >/dev/null 2>&1; }
market_do() { claude plugin marketplace add "$2" >/dev/null </dev/null && mark "market $1"; }
market_undo() { market_has "$1" || return 0; marked "market $1" || return 0; claude plugin marketplace remove "$1" >/dev/null </dev/null && unmark "market $1"; }

routerkey_has() { secret-tool lookup service omniroute host "$1" >/dev/null 2>&1; }
routerkey_do() {
  if [[ -t 0 ]] && ! $yes; then note "Paste the key of your router; it is not shown:"; secret-tool store --label=OmniRoute service omniroute host "$1"
  else note "store its key: secret-tool store --label=OmniRoute service omniroute host $1"; return 1; fi
}

shelf=.local/share/agent-library
skills_has() { "$here/tools/agent-library.sh" check; }
skills_do() { "$here/tools/agent-library.sh" unpack "$1"; }

steps() {
  local item url library
  step "the agents" packages packages/agents
  step "Hermes, its command line" hermes
  if have claude || [[ $mode == remove ]]; then
    step "Claude Code settings" json agents/claude.json .claude/settings.json
    step "Anthropic's plugin list on GitHub" market claude-plugins-official anthropics/claude-plugins-official
    while read -r item; do step "plugin ${item%@*}" plugin "$item"; done < <(read_list claude-plugins)
  else line missing "Claude Code settings and plugins: Claude Code is not installed yet"; fi
  if have omp; then step "Oh My Pi settings" omp agents/omp.json
  elif [[ $mode != remove ]]; then line missing "Oh My Pi settings: it is not installed yet"; fi

  if needs "your own router for all agents" OMNIROUTE_URL; then
    step "the router's key, in the keyring" routerkey "$(private OMNIROUTE_HOST)"
    step "Claude Code through the router" json agents/claude-omniroute.json .claude/settings.json
    step "Oh My Pi knows the router" file agents/omp-models.yml .omp/agent/models.yml 600
    ! have omp || step "Oh My Pi's models" omp agents/omp-omniroute.json
    step "OpenCode through the router, with seven roles" json agents/opencode.json .config/opencode/opencode.json
    step "omniroute, to call the router from scripts" file ai/omniroute .local/bin/omniroute 755
  fi

  if needs "your own skills and plugins" AGENT_LIBRARY; then
    library=$(private AGENT_LIBRARY); library=${library/#\~/$HOME}
    step "your own skills, linked into every agent" skills "$library"
    if [[ -f $HOME/$shelf/plugins ]] && have claude; then
      while IFS=$'\t' read -r item url; do step "your marketplace $item" market "$item" "$HOME/$shelf/library/$url"; done <"$HOME/$shelf/marketplaces"
      while read -r item; do step "your plugin ${item%@*}" plugin "$item"; done <"$HOME/$shelf/plugins"
    fi
  fi
}
