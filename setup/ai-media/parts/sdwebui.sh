# Stable Diffusion WebUI: Forge Neo, the maintained successor of AUTOMATIC1111's page (txt2img, img2img,
# inpainting, LoRAs). It reads the same model folders as ComfyUI and runs as the same locked-down user.
# It starts when its page is opened and stops after 30 idle minutes, so it does not hold the GPU all day.
# shellcheck shell=bash
source "$KIT/parts/image.sh"
forge_tag=2.34 forge_commit=e943d2fcf2b58b556ec19053f2d77084131f7eb6
forge_home=$comfy_home/forge forge_url=http://127.0.0.1:7860
forge_units=(sd-webui.service sd-webui-proxy.service sd-webui-proxy.socket)

forge_at_pin() { [[ $(git -c safe.directory="$forge_home" -C "$forge_home" rev-parse HEAD 2>/dev/null) == "$forge_commit" ]]; }
forge_installed() { [[ $(cat "$forge_home/venv/ai-media.installed" 2>/dev/null) == "$forge_commit" ]]; }

setup_sdwebui() {
  comfy_up || { fail "set up image first"; return 1; }
  forge_code && forge_packages && forge_settings && forge_service
}
forge_code() {
  if forge_at_pin; then ok "Forge Neo $forge_tag"; return; fi
  root install -d -o comfyui -g comfyui -m 775 "$forge_home" &&
    as_comfy git -C "$forge_home" init -q &&
    as_comfy git -C "$forge_home" fetch -q --depth 1 https://github.com/Haoming02/sd-webui-forge-classic.git "$forge_commit" &&
    as_comfy git -C "$forge_home" checkout -q --detach "$forge_commit" || return 1
  changed "Forge Neo $forge_tag"
}
forge_packages() { # once per version: the service itself never installs anything
  if forge_installed; then ok "its Python packages"; return; fi
  say "  installing its Python packages (about 6 GB); this takes several minutes"
  if ! as_comfy uv venv -q --clear --python 3.13 --managed-python --seed "$forge_home/venv" ||
    ! as_comfy env -C "$forge_home" VIRTUAL_ENV="$forge_home/venv" PATH="$forge_home/venv/bin:/usr/bin" "$forge_home/venv/bin/python" -c \
      'import sys; sys.argv = ["launch.py", "--uv"]; import launch; launch.prepare_environment()'; then
    fail "its Python packages"
    return 1
  fi
  as_comfy "$forge_home/venv/bin/python" -c "import torch
a = torch.rand(2048, 2048, device='cuda:0'); assert torch.isfinite(a @ a).all()
print('  ok       torch', torch.__version__, 'on', torch.cuda.get_device_name(0))" || { fail "torch cannot use the GPU"; return 1; }
  printf '%s\n' "$forge_commit" | as_comfy tee "$forge_home/venv/ai-media.installed" >/dev/null
  changed "its Python packages"
}
# Forge refuses to start unless its settings carry the settings version of its code.
forge_settings_version() { sed -nE 's/^VERSION_UID: Final\[str\] = "([^"]+)"\r?$/\1/p' "$forge_home/modules/launch_utils.py"; }
forge_settings() { # the first time, or after a version change; otherwise the settings are yours, in its Settings tab
  local version file=$forge_home/config.json
  version=$(forge_settings_version)
  [[ -n $version ]] || { fail "cannot read the settings version of Forge $forge_tag"; return 1; }
  if [[ $(jq -r '.VERSION_UID // empty' "$file" 2>/dev/null) == "$version" ]]; then ok "its settings"; return; fi
  [[ ! -e $file ]] || as_comfy cp "$file" "$file.before-$version" # keep what was there
  jq -n --arg v "$version" '{VERSION_UID: $v, outdir_samples: "/srv/ai/output/forge", auto_launch_browser: "Disable"}' |
    as_comfy tee "$file" >/dev/null || return 1
  changed "its settings: pictures go to $comfy_home/output/forge"
}
forge_service() {
  local unit changed_unit=false
  for unit in "${forge_units[@]}"; do root_file "$KIT/files/$unit" "/etc/systemd/system/$unit" && changed_unit=true; done
  if $changed_unit; then
    root systemctl daemon-reload
    root systemctl stop sd-webui-proxy.service sd-webui.service # the next visit starts the new version
  fi
  if systemctl is-enabled -q sd-webui-proxy.socket && systemctl is-active -q sd-webui-proxy.socket; then
    ok "it starts when you open $forge_url"
  else
    root systemctl enable -q --now sd-webui-proxy.socket || return 1
    changed "it starts when you open $forge_url"
  fi
}
forge_make() { # starts it if needed, then makes one SDXL picture through its API
  local out=$comfy_home/output/forge-check.png
  curl -sf -m 900 "$forge_url/sdapi/v1/txt2img" -H 'Content-Type: application/json' -d '{"prompt": "a red fox in snow, photograph",
    "steps": 20, "width": 1024, "height": 1024, "override_settings": {"sd_model_checkpoint": "sd_xl_base_1.0"}}' |
    jq -r '.images[0]' | base64 -d >"$out" && [[ $(file -b --mime-type "$out") == image/png ]]
}

verify_sdwebui() {
  check "Forge Neo $forge_tag" forge_at_pin
  check "its Python packages" forge_installed
  check "it starts when its page is opened" systemctl is-active -q sd-webui-proxy.socket
  check "only this machine can reach it" bash -c "! ss -Hltn 'sport = :7860 or sport = :7861' | awk '{ print \$4 }' | grep -vqE '^127\.0\.0\.1:'"
  check "its service cannot see your home folder" bash -c "systemctl show sd-webui -p ProtectHome | grep -qx ProtectHome=yes"
  $generate || return 0
  check "picture from its API: $comfy_home/output/forge-check.png" forge_make
}
remove_sdwebui() {
  local unit
  root systemctl disable -q --now sd-webui-proxy.socket
  root systemctl stop sd-webui-proxy.service sd-webui.service
  for unit in "${forge_units[@]}"; do restore_root_file "/etc/systemd/system/$unit"; done
  root systemctl daemon-reload
  root rm -rf "$forge_home"
  changed "Forge Neo removed; the pictures it made stay in $comfy_home/output/forge"
}
