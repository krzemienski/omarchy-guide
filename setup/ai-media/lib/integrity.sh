#!/bin/bash
# Prove that this machine stores and reads data correctly, before trusting it with large downloads.
#   integrity.sh [GIB] [OLLAMA_MODEL]
# Round 1 runs idle, round 2 while the model generates on the GPU. Each round hashes a random
# stream as it is written, then reads the file back 5 times from the disk and compares.
set -uo pipefail
size=${1:-16} model=${2:-gemma4:12b-it-q4_K_M}
dir=$(mktemp -d -p "$HOME" .ai-integrity.XXXXXX) load_pid=
# shellcheck disable=SC2329  # called by the trap
cleanup() { [[ -z $load_pid ]] || kill "$load_pid" 2>/dev/null; rm -rf -- "$dir"; }
trap cleanup EXIT
bad=0

sectors_read() { awk '$3 ~ /^(nvme[0-9]+n[0-9]+|sd[a-z]+)$/ { n += $6 } END { print n * 512 }' /proc/diskstats; }
gpu_load() {
  trap 'kill $(jobs -p) 2>/dev/null; exit' TERM
  while :; do
    curl -s http://127.0.0.1:11434/api/generate \
      -d "{\"model\":\"$model\",\"prompt\":\"Write a long story about a river.\",\"stream\":false,\"options\":{\"num_ctx\":4096,\"num_predict\":1500}}" >/dev/null &
    wait $!
  done
}

round() {
  local file=$dir/$1.bin written got i before after
  # The input is limited, not the output: openssl does not stop when the pipe after it closes.
  written=$(head -c "${size}G" /dev/zero | openssl enc -aes-256-ctr -nosalt -pbkdf2 -pass "pass:$RANDOM$RANDOM$(date +%N)" |
    tee "$file" | sha256sum | cut -c1-64)
  sync "$file"
  [[ $(stat -c %s "$file") == $((size * 1024 ** 3)) ]] || { echo "$1: the file has the wrong size"; bad=1; return; }
  for i in 1 2 3 4 5; do
    dd if="$file" of=/dev/null iflag=nocache count=0 status=none # drop it from memory first
    before=$(sectors_read)
    got=$(dd if="$file" bs=16M iflag=direct status=none | sha256sum | cut -c1-64)
    after=$(sectors_read)
    if [[ $got != "$written" ]]; then echo "$1 read $i: DIFFERENT $got, written $written"; bad=1
    elif ((after - before < size * 1024 ** 3 * 9 / 10)); then echo "$1 read $i: matched, but came from memory, not the disk"; bad=1
    else echo "$1 read $i: match"; fi
  done
  rm -f "$file"
}

round idle
gpu_load & load_pid=$!
sleep 20
echo "GPU during round 2: $(nvidia-smi --query-gpu=utilization.gpu,memory.used,temperature.gpu --format=csv,noheader)"
round loaded
echo "GPU at the end: $(nvidia-smi --query-gpu=utilization.gpu,memory.used,temperature.gpu --format=csv,noheader)"
((bad == 0)) && echo "integrity: PASS" || echo "integrity: FAIL"
exit $bad
