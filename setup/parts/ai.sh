about="local AI on an NVIDIA card: CUDA, PyTorch, Jupyter, Ollama with four models (27 GB), claude-local and omp-local"
recommended=no
# Ollama listens on this machine only and never uses its cloud. The models: setup/lists/ollama-models.tsv.
dropin=/etc/systemd/system/ollama.service.d/20-local-gpu.conf
tuned_has() { rootfile_has ai/ollama-local-gpu.conf "$dropin"; }
tuned_there() { [[ -e $dropin ]]; }
tuned_do() { rootfile_do ai/ollama-local-gpu.conf "$dropin" && root systemctl daemon-reload && { ! systemctl is-active -q ollama || root systemctl restart ollama; }; }
tuned_undo() { rootfile_undo ai/ollama-local-gpu.conf "$dropin" && root systemctl daemon-reload; }

model_has() { ollama list 2>/dev/null | awk -v m="$1" '$1 == m { f = 1 } END { exit !f }'; }
model_do() {
  local i; for i in {1..20}; do curl -qfsS --max-time 2 http://127.0.0.1:11434/api/version >/dev/null 2>&1 && break; sleep 0.5; done
  ollama pull "$1" && mark "model $1"
}
model_undo() { ollama list >/dev/null 2>&1 || { ! made "model $1" || { note "Ollama does not answer, so its models cannot be removed"; return 1; }; return 0; }; model_has "$1" || return 0; marked "model $1" || return 0; ollama rm "$1" >/dev/null && unmark "model $1"; }

kernel_has() { [[ -f $HOME/.local/share/jupyter/kernels/cuda/kernel.json ]]; }
kernel_do() { /usr/bin/python -m ipykernel install --user --name cuda --display-name 'Python (Arch CUDA)' >/dev/null && mark "kernel cuda"; }
kernel_undo() { kernel_has || return 0; marked "kernel cuda" || return 0; rm -rf -- "$HOME/.local/share/jupyter/kernels/cuda" && unmark "kernel cuda"; }

steps() {
  local name size what
  if ! lspci -d 10de: 2>/dev/null | grep -q . && [[ $mode != remove ]]; then skip "everything here: this machine has no NVIDIA card"; return; fi
  step "CUDA and Ollama" packages packages/nvidia-ai
  step "PyTorch, ONNX and Jupyter for Arch's own Python" packages packages/python-ai
  step "Jupyter kernel 'Python (Arch CUDA)'" kernel
  step "Ollama: this machine only, one model at a time, 64k context" tuned
  step "Ollama starts with the machine" service ollama.service
  while IFS=$'\t' read -r name size what; do step "$name ($size): $what" model "$name"; done < <(read_list ollama-models.tsv)
  step "claude-local: Claude Code on the local model" file ai/claude-local .local/bin/claude-local 755
  step "omp-local: Oh My Pi on the local model" file ai/omp-local .local/bin/omp-local 755
  step "vexor searches with the local model" json ai/vexor.json .vexor/config.json
}
