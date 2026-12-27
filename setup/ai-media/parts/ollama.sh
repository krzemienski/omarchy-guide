# A newer Ollama beside the packaged one, its models in a folder that system snapshots skip, and
# four uncensored models. The packaged service, its GPU settings and its models stay.
# shellcheck shell=bash
ollama_version=0.40.26 ollama_needs=0.40.25
ollama_dir=/opt/ollama/$ollama_version
ollama_store=/var/lib/ollama-models
ollama_units=/etc/systemd/system/ollama.service.d
ollama_link=/usr/local/bin/ollama
ollama_url=http://127.0.0.1:11434
ollama_models=(fast daily coder large)

api_version() { curl -s -m 5 "$ollama_url/api/version" | jq -r .version; }
wait_ollama() { for _ in {1..30}; do [[ -n $(api_version) ]] && return; sleep 1; done; return 1; }
packaged_is_new() { (($(vercmp "$(pacman -Q ollama | cut -d' ' -f2 | cut -d- -f1)" "$ollama_needs") >= 0)); }
has_model() { curl -s -m 5 "$ollama_url/api/tags" | jq -e --arg m "$1:latest" 'any(.models[]; .name == $m)' >/dev/null; }
only_local() { ! ss -Hltn 'sport = :11434' | awk '{ print $4 }' | grep -vqE '^(127\.0\.0\.1|172\.30\.77\.1):'; }

install_ollama() {
  if root test -x "$ollama_dir/bin/ollama"; then ok "Ollama $ollama_version"; return; fi
  local base=https://github.com/ollama/ollama/releases/download/v$ollama_version
  local file=ollama-linux-amd64.tar.zst work=$HOME/.cache/ai-media/ollama-$ollama_version want
  mkdir -p "$work"
  want=$(curl -fsSL "$base/sha256sum.txt" | awk -v f="$file" '{ sub("^\\./", "", $2) } $2 == f { print $1 }')
  [[ ${#want} == 64 ]] || { fail "no hash for $file in the release"; return 1; }
  if [[ $(sha256sum 2>/dev/null <"$work/$file" | cut -c1-64) != "$want" ]]; then
    curl -fSL -C - --retry 5 --no-progress-meter -o "$work/$file" "$base/$file" || return 1
  fi
  if [[ $(sha256sum <"$work/$file" | cut -c1-64) != "$want" ]]; then
    mv "$work/$file" "$work/$file.bad"
    fail "the Ollama download does not match its hash"
    return 1
  fi
  root mkdir -p "$ollama_dir.new" &&
    root tar --zstd -xf "$work/$file" -C "$ollama_dir.new" --no-same-owner &&
    root mv -T "$ollama_dir.new" "$ollama_dir" || return 1
  rm -rf "$work"
  changed "Ollama $ollama_version in $ollama_dir"
}
drop_link() { [[ $(readlink "$ollama_link") != /opt/ollama/* ]] || root rm -f "$ollama_link"; }

setup_ollama() {
  local restart=false model name
  if packaged_is_new; then
    if [[ -e $ollama_units/40-ai-binary.conf ]]; then
      root rm -f "$ollama_units/40-ai-binary.conf"
      restart=true
      changed "back to the packaged Ollama"
    fi
    drop_link
  else
    install_ollama || return 1
    if [[ $(readlink "$ollama_link") == "$ollama_dir/bin/ollama" ]]; then ok "$ollama_link"
    elif [[ -e $ollama_link && ! -L $ollama_link ]]; then fail "$ollama_link is a file of yours"; return 1
    else root ln -sfn "$ollama_dir/bin/ollama" "$ollama_link"; changed "$ollama_link"; fi
  fi
  if root test -d "$ollama_store/blobs"; then ok "$ollama_store"; else
    root test -d "$ollama_store" || root btrfs subvolume create "$ollama_store" >/dev/null || return 1
    root systemctl stop ollama
    for name in metadata manifests-v2 manifests blobs; do # blobs last: they mark the copy as finished
      if root test -d "/var/lib/ollama/$name"; then
        root cp -a --reflink=always "/var/lib/ollama/$name" "$ollama_store/" || return 1
      fi
    done
    root mkdir -p "$ollama_store/blobs"
    root chown -R ollama:ollama "$ollama_store"
    root chmod 755 "$ollama_store"
    restart=true
    changed "$ollama_store, with the models you had"
  fi
  root_file "$KIT/files/30-ai-models.conf" "$ollama_units/30-ai-models.conf" && restart=true
  if ! packaged_is_new; then
    root_file "$KIT/files/40-ai-binary.conf" "$ollama_units/40-ai-binary.conf" && restart=true
  fi
  if $restart; then root systemctl daemon-reload && root systemctl restart ollama; fi
  wait_ollama || { fail "Ollama does not answer: journalctl -u ollama"; return 1; }
  for model in "${ollama_models[@]}"; do
    if has_model "nick-$model"; then ok "nick-$model"; continue; fi
    make_model "$model" || { fail "nick-$model"; return 1; }
    changed "nick-$model"
  done
}
make_model() {
  local work=$HOME/.cache/ai-media/$1 from try
  from=$(awk '$1 == "FROM" { print $2 }' "$KIT/modelfiles/$1.Modelfile")
  mkdir -p "$work"
  cp "$KIT/modelfiles/$1.Modelfile" "$work/Modelfile"
  if [[ $from == ./* ]]; then bash "$KIT/lib/fetch.sh" "$1" "$work" || return 1; else
    for try in 1 2 3 4 5; do
      ollama pull "$from" >/dev/null 2>"$work/pull.log" && break
      ((try < 5)) || { tail -c 400 "$work/pull.log"; return 1; }
      sleep 5
    done
  fi
  (cd "$work" && ollama create "nick-$1" -f Modelfile >/dev/null 2>create.log) || { tail -c 400 "$work/create.log"; return 1; }
  rm -rf "$work" # Ollama keeps its own copy
}

gpu_share() { # MODEL -> percent of it on the GPU, after a short reply
  curl -s -m 600 "$ollama_url/api/generate" \
    -d "{\"model\":\"$1\",\"prompt\":\"Say hello.\",\"stream\":false,\"options\":{\"num_predict\":20}}" >/dev/null
  curl -s "$ollama_url/api/ps" | jq -r --arg m "$1:latest" '.models[] | select(.name == $m) | (.size_vram * 100 / .size | floor)'
}
verify_ollama() {
  local model share
  if packaged_is_new; then check "Ollama answers" wait_ollama
  else check "Ollama $ollama_version" test "$(api_version)" = "$ollama_version"; fi
  check "models are kept in $ollama_store" grep -q "$ollama_store" "$ollama_units/30-ai-models.conf"
  check "only this machine can reach it" only_local
  for model in "${ollama_models[@]}"; do check "nick-$model" has_model "nick-$model"; done
  $generate || return 0
  for model in "${ollama_models[@]}"; do
    share=$(gpu_share "nick-$model")
    case $model in
    fast | coder) check "nick-$model is all on the GPU (${share:-0}%)" test "${share:-0}" -eq 100 ;;
    *) check "nick-$model uses the GPU (${share:-0}%)" test "${share:-0}" -gt 0 ;;
    esac
  done
}
remove_ollama() {
  local model
  if confirm "Delete the four nick- models?"; then
    for model in "${ollama_models[@]}"; do ollama rm "nick-$model"; done
  fi
  root rm -f "$ollama_units/40-ai-binary.conf"
  drop_link
  if root test -d /var/lib/ollama/blobs; then root rm -f "$ollama_units/30-ai-models.conf"
  else say "  the models stay in $ollama_store, and so does the setting that points there"; fi
  root systemctl daemon-reload
  root systemctl restart ollama
  if [[ -d /opt/ollama ]]; then root rm -rf /opt/ollama && changed "removed /opt/ollama"; fi
}
