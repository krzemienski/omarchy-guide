# ComfyUI as a user of its own, with its image models. It cannot read your home folder or use docker.
# shellcheck shell=bash
comfy_tag=v0.50.0 comfy_commit=908b255d84823bcd8449ce149bdd1ef3706a6490
comfy_home=/srv/ai comfy_url=http://127.0.0.1:8188
image_models=(zimage krea krea-uncensored sdxl sdxl-lora flux)

as_comfy() { root -u comfyui env -C $comfy_home HOME=$comfy_home/user UV_CACHE_DIR=$comfy_home/.cache/uv UV_PYTHON_INSTALL_DIR=$comfy_home/python "$@"; }
comfy_up() { curl -sf -m 5 "$comfy_url/api/system_stats" >/dev/null; }
comfy_locked() { [[ $(cat "$comfy_home/ComfyUI/.venv/ai-media.lock.sha256" 2>/dev/null) == "$(sha256sum <"$KIT/comfy/requirements.lock")" ]]; }

setup_image() {
  comfy_base && comfy_code && comfy_service || return 1
  fetch_models "${image_models[@]}"
  local fetched=$?
  connect_webui
  return $fetched
}
connect_webui() { # the image button in the chat page; your own settings there are left alone
  [[ -n $(docker ps -q -f name='^open-webui$') ]] || { skipped "the chat page's image button: set up webui, then this part again"; return 0; }
  local flows=$KIT/comfy/workflows said
  said=$(jq -n --slurpfile i "$flows/inputs.json" --slurpfile m "$flows/krea.api.json" --slurpfile e "$flows/flux-edit.api.json" \
    '{make: {workflow: ($m[0] | (.[].inputs | select(.unet_name?) | .unet_name) = "KreaNoct_V4_int8_convrot.safetensors"), inputs: $i[0].krea}, edit: {workflow: $e[0], inputs: $i[0]["flux-edit"]}}' |
    docker exec -i -w /app/backend open-webui python3 -c "$(<"$KIT/webui/connect-images.py")" 2>/dev/null | tail -n 1)
  case $said in changed) changed "the chat page's image button" ;; same) ok "the chat page's image button" ;; *) fail "the chat page's image button" ;; esac
}
webui_images() { # does the chat page really have a ComfyUI image model?
  [[ $(docker exec -i -w /app/backend open-webui python3 -c "$(<"$KIT/webui/connect-images.py")" --check </dev/null 2>/dev/null | tail -n 1) == ok ]]
}
comfy_base() {
  local dir
  if id comfyui >/dev/null 2>&1; then ok "user comfyui"; else
    root useradd --system --user-group --home-dir $comfy_home/user --no-create-home --shell /usr/bin/nologin comfyui || return 1
    changed "user comfyui"
  fi
  if [[ -d $comfy_home ]]; then ok "$comfy_home"; else
    root btrfs subvolume create "$comfy_home" >/dev/null || return 1
    root mkdir -p $comfy_home/{ComfyUI,models,input,output,user,python,.cache}
    root chown -R comfyui:comfyui "$comfy_home"
    for dir in models input output; do # you and ComfyUI can both write here
      root setfacl -R -m "u:$USER:rwX,u:comfyui:rwX,d:u:$USER:rwX,d:u:comfyui:rwX" "$comfy_home/$dir" || return 1
    done
    changed "$comfy_home"
  fi
  if [[ $(readlink "$HOME/ai") == "$comfy_home" ]]; then ok "$HOME/ai"
  elif [[ -e $HOME/ai ]]; then skipped "$HOME/ai exists already; the files are in $comfy_home"
  else ln -s "$comfy_home" "$HOME/ai"; changed "$HOME/ai"; fi
}
comfy_code() {
  local repo=$comfy_home/ComfyUI fresh=false
  if [[ $(git -c safe.directory="$repo" -C "$repo" rev-parse HEAD 2>/dev/null) == "$comfy_commit" ]]; then ok "ComfyUI $comfy_tag"; else
    as_comfy git -C $repo init -q &&
      as_comfy git -C $repo fetch -q --depth 1 https://github.com/Comfy-Org/ComfyUI.git "$comfy_commit" &&
      as_comfy git -C $repo checkout -q --detach "$comfy_commit" || return 1
    fresh=true
    changed "ComfyUI $comfy_tag"
  fi
  if comfy_locked; then ok "Python packages"; else
    root install -m 644 "$KIT/comfy/requirements.lock" "$comfy_home/requirements.lock"
    as_comfy uv venv -q --clear --python 3.13 --managed-python "$repo/.venv" &&
      as_comfy uv pip install -q --python "$repo/.venv/bin/python" --require-hashes \
        --extra-index-url https://download.pytorch.org/whl/cu132 --index-strategy unsafe-best-match -r "$comfy_home/requirements.lock" || return 1
    sha256sum <"$KIT/comfy/requirements.lock" | root tee "$repo/.venv/ai-media.lock.sha256" >/dev/null
    fresh=true
    changed "Python packages"
  fi
  $fresh || return 0 # the running service shows the rest
  as_comfy "$repo/.venv/bin/python" -c "import torch
a = torch.rand(2048, 2048, device='cuda:0'); assert torch.isfinite(a @ a).all()
print('  ok       torch', torch.__version__, 'on', torch.cuda.get_device_name(0))" || { fail "torch cannot use the GPU"; return 1; }
}
comfy_service() {
  local restart=false gate=false
  root_file "$KIT/comfy/extra_model_paths.yaml" "$comfy_home/extra_model_paths.yaml" && restart=true
  root_file "$KIT/files/comfyui.service" /etc/systemd/system/comfyui.service && restart=true
  root_file "$KIT/bin/gpu-gate" /usr/local/lib/ai-media/gpu-gate && gate=true
  root_file "$KIT/files/ai-gpu-gate.service" /etc/systemd/system/ai-gpu-gate.service && gate=true
  root_file "$KIT/files/ai-media-sleep.service" /etc/systemd/system/ai-media-sleep.service && gate=true
  if $restart || $gate; then root systemctl daemon-reload; fi
  if systemctl is-enabled -q ai-media-sleep; then ok "the graphics card is emptied before sleep"; else
    root systemctl enable -q ai-media-sleep || return 1
    changed "the graphics card is emptied before sleep"
  fi
  if $restart || ! systemctl is-active -q comfyui; then
    root systemctl enable -q comfyui && root systemctl restart comfyui || return 1
  fi
  if $gate || ! systemctl is-active -q ai-gpu-gate; then
    root systemctl enable -q ai-gpu-gate && root systemctl restart ai-gpu-gate || return 1
  fi
  for _ in {1..60}; do comfy_up && return; sleep 2; done
  fail "ComfyUI does not answer: journalctl -u comfyui -u ai-gpu-gate"
  return 1
}
fetch_models() { # one that needs a login does not stop the others
  local model bad=0
  for model in "$@"; do
    if bash "$KIT/lib/fetch.sh" --check "$model" "$comfy_home/models" >/dev/null 2>&1; then ok "model $model"
    elif bash "$KIT/lib/fetch.sh" "$model" "$comfy_home/models"; then changed "model $model"
    else fail "model $model"; bad=1; fi
  done
  return $bad
}
check_models() { local model; for model in "$@"; do check "model $model" bash "$KIT/lib/fetch.sh" --check "$model" "$comfy_home/models"; done; }
made() { # LABEL WORKFLOW [ARGS...]: run it and look at what came out
  local file label=$1; shift
  if file=$("$KIT/bin/comfy-run" --quiet "$@") && [[ -s $file ]]; then ok "$label: $file"; else fail "$label"; fi
}

verify_image() {
  check "ComfyUI answers" comfy_up
  check "the gate that makes room on the GPU" systemctl is-active -q ai-gpu-gate
  check "the graphics card is emptied before sleep" systemctl is-enabled -q ai-media-sleep
  check "it sees the GPU" bash -c "curl -s $comfy_url/api/system_stats | jq -e '.devices[0].type == \"cuda\"'"
  check "only this machine can reach it" bash -c "! ss -Hltn 'sport = :8188 or sport = :8187' | awk '{ print \$4 }' | grep -vqE '^(127\.0\.0\.1|172\.30\.77\.1):'"
  check "its user is not in the docker group" bash -c "! id -nG comfyui | grep -qw docker"
  check "its service cannot see your home folder" bash -c "systemctl show comfyui -p ProtectHome | grep -qx ProtectHome=yes"
  check_models "${image_models[@]}"
  check "the chat page can make and edit images" webui_images
  $generate || return 0
  made "fast image" zimage
  made "best image" krea
  made "best image, uncensored" krea --uncensored
  made "Stable Diffusion" sdxl
  made "Stable Diffusion with a style" sdxl-lora
  made "edited image" flux-edit
}
remove_image() {
  root systemctl disable -q ai-media-sleep
  root systemctl disable -q --now ai-gpu-gate comfyui
  restore_root_file /etc/systemd/system/ai-media-sleep.service
  restore_root_file /etc/systemd/system/comfyui.service
  restore_root_file /etc/systemd/system/ai-gpu-gate.service
  restore_root_file /usr/local/lib/ai-media/gpu-gate
  root systemctl daemon-reload
  root rm -rf "$comfy_home/ComfyUI" "$comfy_home/python" "$comfy_home/.cache"
  if confirm "Delete all image and video models, and everything you made, in $comfy_home?"; then
    root btrfs subvolume delete "$comfy_home" >/dev/null && root userdel comfyui
    [[ $(readlink "$HOME/ai") != "$comfy_home" ]] || rm "$HOME/ai"
  else skipped "the models and what you made stay in $comfy_home"; fi
  changed "ComfyUI removed"
}
