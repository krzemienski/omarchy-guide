# Models of a local Ollama: the same on both systems.
# shellcheck shell=bash

model_has() { ollama list 2>/dev/null | awk -v m="$1" '$1 == m { f = 1 } END { exit !f }'; }
model_do() {
  local i; for i in {1..20}; do curl -qfsS --max-time 2 http://127.0.0.1:11434/api/version >/dev/null 2>&1 && break; sleep 0.5; done
  ollama pull "$1" && mark "model $1"
}
model_undo() { ollama list >/dev/null 2>&1 || { ! made "model $1" || { note "Ollama does not answer, so its models cannot be removed"; return 1; }; return 0; }; model_has "$1" || return 0; marked "model $1" || return 0; ollama rm "$1" >/dev/null && unmark "model $1"; }
