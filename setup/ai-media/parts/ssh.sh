# Harden sshd without locking anyone out: the change undoes itself unless a new login follows.
# shellcheck shell=bash
ssh_conf=/etc/ssh/sshd_config.d/05-remote-control.conf
undo_unit=ai-media-ssh-undo

logins_since() { journalctl -u sshd --since "@$1" --no-pager 2>/dev/null | grep -c "Accepted publickey for $USER "; }
password_refused() { # ssh itself fails here, as it should, so look at what it says
  local answer
  answer=$(ssh -o BatchMode=yes -o PubkeyAuthentication=no -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    "$USER@localhost" true 2>&1)
  [[ $answer == *"Permission denied (publickey)"* ]]
}

setup_ssh() {
  local wanted since
  wanted=$(mktemp)
  sed "s/@@USER@@/$USER/" "$KIT/files/05-remote-control.conf" >"$wanted"
  if root cmp -s "$wanted" "$ssh_conf"; then ok "$ssh_conf"; rm -f "$wanted"; return; fi
  root systemctl stop "$undo_unit.timer" 2>/dev/null
  root systemd-run --quiet --collect --unit="$undo_unit" --on-active=5min \
    /bin/sh -c "rm -f $ssh_conf && systemctl reload sshd" || { rm -f "$wanted"; return 1; }
  root_file "$wanted" "$ssh_conf"
  rm -f "$wanted"
  if ! root sshd -t; then
    root rm -f "$ssh_conf"
    root systemctl stop "$undo_unit.timer"
    fail "sshd does not accept the file; it is removed again"
    return 1
  fi
  since=$(date +%s)
  sleep 1
  root systemctl reload sshd
  say "  Log in from the other machine now. Without a new login the change is undone in 5 minutes."
  while (($(date +%s) - since < 270)); do
    if (($(logins_since "$since") > 0)); then
      root systemctl stop "$undo_unit.timer"
      ok "a new login worked; the change stays"
      return
    fi
    sleep 3
  done
  fail "no new login seen; the change is being undone"
  return 1
}
verify_ssh() {
  check "$ssh_conf" test -f "$ssh_conf"
  check "sshd runs" systemctl is-active -q sshd
  check "the change is not about to be undone" refused systemctl is-active -q "$undo_unit.timer"
  check "a login without a key is refused" password_refused
  if systemctl cat tether-client.service >/dev/null 2>&1; then
    check "the tunnel is up" systemctl is-active -q tether-client
  fi
}
remove_ssh() {
  restore_root_file "$ssh_conf"
  root systemctl reload sshd
}
