about="local AI on an NVIDIA card: CUDA, PyTorch, Jupyter, Ollama with four models (27 GB), claude-local and omp-local"
recommended=no
# Ollama listens on this machine only and never uses its cloud. The models: setup/lists/ollama-models.tsv.
dropin=/etc/systemd/system/ollama.service.d/20-local-gpu.conf
tuned_has() { rootfile_has ai/ollama-local-gpu.conf "$dropin"; }
tuned_there() { [[ -e $dropin ]]; }
tuned_do() { rootfile_do ai/ollama-local-gpu.conf "$dropin" && root systemctl daemon-reload && { ! systemctl is-active -q ollama || root systemctl restart ollama; }; }
tuned_undo() { rootfile_undo ai/ollama-local-gpu.conf "$dropin" && root systemctl daemon-reload; }

source "$here/setup/kinds/ai.sh"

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
