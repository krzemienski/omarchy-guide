# Open WebUI in a container that can reach the model servers and nothing else on this machine.
# shellcheck shell=bash
webui_env=$CONF_DIR/webui.env
webui_net=172.30.77.0/24 webui_gate=172.30.77.1
webui_url=http://127.0.0.1:8080
bridges=(ollama:11434 comfyui:8188 lmstudio:1234)

webui_compose() { AI_MEDIA_CONF=$CONF_DIR docker compose -f "$KIT/webui/compose.yaml" "$@"; }
webui_up() { [[ $(curl -s -m 5 "$webui_url/health" | jq -r .status) == true ]]; }
signup_open() { [[ $(curl -s -m 5 "$webui_url/api/config" | jq -r .features.enable_signup) != false ]]; }
from_container() { # PORT: can the container open this port on the machine?
  docker exec open-webui python3 -c "import socket; socket.create_connection(('$webui_gate', $1), 4)" 2>/dev/null
}
# set_env NAME VALUE in the private file; true when that changed something
set_env() {
  [[ $(sed -n "s/^$1=//p" "$webui_env") == "$2" ]] && return 1
  local rest; rest=$(grep -v "^$1=" "$webui_env")
  (umask 077; printf '%s\n' "$rest" "$1=$2" | sed '/^$/d' >"$webui_env.new") && mv "$webui_env.new" "$webui_env"
}

ask_admin() { # the first account; it is an admin and closes the sign-up page
  [[ -t 0 ]] || { say "  The first account needs a name and a password from you. Run in a terminal: setup.sh webui"; return 1; }
  local email password again
  read -r -p "  E-mail for your Open WebUI account (any address, nothing is sent): " email
  while :; do
    read -rs -p "  Password, at least 10 characters: " password; echo
    read -rs -p "  The same again: " again; echo
    [[ $password == "$again" && ${#password} -ge 10 && $password != *[\'\"\$]* && $email == *@* ]] && break
    say "  They differ, are too short, or hold a quote or dollar sign."
  done
  (umask 077; printf '%s\n' "WEBUI_SECRET_KEY=$(openssl rand -hex 32)" "WEBUI_ADMIN_NAME=$USER" \
    "WEBUI_ADMIN_EMAIL=$email" "WEBUI_ADMIN_PASSWORD='$password'" >"$webui_env")
}

setup_webui() {
  local name port unit fresh=false units_changed=false
  if [[ ! -s $webui_env ]]; then ask_admin || return 1; changed "$webui_env"; else ok "$webui_env"; fi

  if systemctl is-enabled -q docker.service; then ok "docker starts with the machine"; else
    [[ -e $STATE_DIR/before/docker.service ]] || systemctl is-enabled docker.service >"$STATE_DIR/before/docker.service"
    root systemctl enable --now docker.service || return 1
    changed "docker starts with the machine"
  fi
  for name in "${bridges[@]}"; do
    port=${name#*:} name=${name%:*} unit=ai-bridge-$name
    sed "s/@@NAME@@/$name/; s/@@PORT@@/$port/; s/@@GATE@@/$webui_gate/" "$KIT/files/ai-bridge.socket" >"$STATE_DIR/$unit.socket"
    sed "s/@@NAME@@/$name/; s/@@PORT@@/$port/" "$KIT/files/ai-bridge.service" >"$STATE_DIR/$unit.service"
    root_file "$STATE_DIR/$unit.socket" "/etc/systemd/system/$unit.socket" && units_changed=true
    root_file "$STATE_DIR/$unit.service" "/etc/systemd/system/$unit.service" && units_changed=true
    rm -f "$STATE_DIR/$unit".{socket,service}
  done
  if $units_changed; then root systemctl daemon-reload; fi
  for name in "${bridges[@]}"; do
    unit=ai-bridge-${name%:*}.socket
    if systemctl is-active -q "$unit" && systemctl is-enabled -q "$unit" && ! $units_changed; then ok "$unit"
    else root systemctl enable -q "$unit" && root systemctl restart "$unit" || return 1; changed "$unit"; fi
  done
  webui_firewall || return 1

  if [[ -z $(docker ps -aq -f name='^open-webui$') ]]; then fresh=true
  elif [[ $(docker inspect -f '{{.Config.Image}}' open-webui) != "$(awk '$1 == "image:" { print $2 }' "$KIT/webui/compose.yaml")" ]]; then
    webui_backup || return 1
  fi
  webui_start || return 1
  if grep -q '^WEBUI_ADMIN_PASSWORD=' "$webui_env"; then # the account exists now, so the password can go
    sed -i '/^WEBUI_ADMIN_PASSWORD=/d' "$webui_env"
    webui_start || return 1
  fi
  if $fresh; then changed "Open WebUI at $webui_url"; else ok "Open WebUI at $webui_url"; fi
}
webui_start() {
  webui_compose up -d --quiet-pull >/dev/null 2>&1 || { webui_compose up -d 2>&1 | tail -n 5; return 1; }
  say "  waiting for Open WebUI; its first start downloads about 1 GB"
  for _ in {1..450}; do webui_up && return; sleep 2; done
  fail "Open WebUI does not answer: docker logs open-webui"
  return 1
}
webui_backup() { # keep the chats before the image changes
  local file; file=open-webui-$(date +%Y%m%dT%H%M%S).tar.zst
  mkdir -p "$STATE_DIR/backups"
  docker stop open-webui >/dev/null &&
    docker run --rm --network none -v open-webui:/data:ro --entrypoint tar "$(docker inspect -f '{{.Image}}' open-webui)" -C /data -cf - . |
    zstd -q -o "$STATE_DIR/backups/$file" && chmod 600 "$STATE_DIR/backups/$file" && changed "chats kept in $STATE_DIR/backups/$file"
}

# The container may ask this machine for names and for the three model servers, and for nothing else.
webui_firewall() {
  if ! grep -qx 'ENABLED=yes' /etc/ufw/ufw.conf || ! systemctl is-active -q ufw; then fail "the firewall (ufw) is off"; return 1; fi
  # ufw itself answers only to root, but its saved rules can be read
  if [[ $(grep -c "^### tuple ### .*$webui_net" /etc/ufw/user.rules) -ge 5 ]]; then ok "firewall rules"; return; fi
  local port
  root ufw insert 1 deny from "$webui_net" comment 'ai-media: nothing else' >/dev/null || return 1
  root ufw insert 1 allow from "$webui_net" to any port 53 comment 'ai-media: names' >/dev/null || return 1
  for port in 11434 8188 1234; do
    root ufw insert 1 allow proto tcp from "$webui_net" to "$webui_gate" port "$port" comment 'ai-media: models' >/dev/null || return 1
  done
  changed "firewall rules"
}

verify_webui() {
  check "docker starts with the machine" systemctl is-enabled -q docker.service
  check "Open WebUI answers" webui_up
  check "only this machine can open it" bash -c "[[ \$(docker port open-webui) == '8080/tcp -> 127.0.0.1:8080' ]]"
  check "nobody can sign up" refused signup_open
  check "no password is left in $webui_env" refused grep -q '^WEBUI_ADMIN_PASSWORD=' "$webui_env"
  check "the container reaches Ollama" from_container 11434
  check "the container cannot reach ssh" refused from_container 22
  check "the container cannot reach the browser's debug port" refused from_container 9222
}
remove_webui() {
  webui_compose down && changed "container removed; the chats stay in the volume open-webui"
  if confirm "Delete all chats and the account too?"; then docker volume rm open-webui && rm -f "$webui_env"; fi
  local name rule
  for name in "${bridges[@]}"; do
    root systemctl disable -q --now "ai-bridge-${name%:*}.socket"
    restore_root_file "/etc/systemd/system/ai-bridge-${name%:*}.socket"
    restore_root_file "/etc/systemd/system/ai-bridge-${name%:*}.service"
  done
  root systemctl daemon-reload
  while rule=$(root ufw status numbered | grep "$webui_net" | tail -n 1 | sed 's/^\[ *\([0-9]*\)\].*/\1/') && [[ -n $rule ]]; do
    root ufw --force delete "$rule" >/dev/null || break
  done
  if [[ $(cat "$STATE_DIR/before/docker.service" 2>/dev/null) == disabled ]]; then
    root systemctl disable -q docker.service
    rm -f "$STATE_DIR/before/docker.service"
  fi
}
