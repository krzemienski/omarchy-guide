about="local AI on Apple's MLX: Ollama with four models (30 GB), Jupyter, claude-local and omp-local"
recommended=no
# Ollama listens on this Mac only and never uses its cloud. The models: setup/lists/mac/ollama-models.tsv.

source "$here/setup/kinds/ai.sh"
server=com.omarchy-setup.ollama

# Another Ollama, from its app or from `brew services`, is yours: it stays as it is, also when it does not run now.
other_server() {
  ! agent_there $server || return 1
  if [[ -d ${SETUP_APPS:-/Applications}/Ollama.app ]]; then who="its app"
  elif [[ -e $HOME/Library/LaunchAgents/homebrew.mxcl.ollama.plist ]]; then who="brew services"
  elif curl -qfsS --max-time 2 http://127.0.0.1:11434/api/version >/dev/null 2>&1; then
    who=$(lsof -nP -iTCP:11434 -sTCP:LISTEN -Fc 2>/dev/null | sed -n 's/^c//p' | head -n 1)
  else return 1; fi
  return 0
}

steps() {
  local name size what who=""
  if [[ $mode != remove ]] && other_server; then
    line yours "you have an Ollama of your own${who:+ ($who)}: it, its settings and its models are left alone"
    note "claude-local and omp-local need this model in it: ollama pull gemma4:12b-mlx"
  else
    step "Ollama and Jupyter" packages ai
    step "Ollama: this Mac only, one model at a time, $((ollama_context / 1024))k context, from every login" agent $server mac/ollama.plist
    if [[ $mode != remove ]] && ((memory < 16)); then skip "the models: they need a Mac with 16 GB of memory or more"
    else while IFS=$'\t' read -r name size what; do step "$name ($size): $what" model "$name"; done < <(read_list mac/ollama-models.tsv); fi
  fi
  step "claude-local: Claude Code on the local model" file ai/claude-local .local/bin/claude-local 755
  step "omp-local: Oh My Pi on the local model" file ai/omp-local .local/bin/omp-local 755
  step "vexor searches with the local model" json ai/vexor.json .vexor/config.json
}
