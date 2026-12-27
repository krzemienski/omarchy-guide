about="reach this machine from anywhere: SSH with keys only, and a tunnel to your own relay server"
recommended=no
# The tunnel is the tether project: https://github.com/krzemienski/tether (branch linux-client). Its page
# explains the relay. Its settings file holds an API token, so it stays outside this repository.
hardened=/etc/ssh/sshd_config.d/10-omarchy-hardening.conf
sshd_has() { systemctl is-active -q sshd && [[ -f $hardened ]] && grep -qF -- "$(cut -d' ' -f1,2 <<<"$1")" "$HOME/.ssh/authorized_keys" 2>/dev/null; }
sshd_do() { can_root && omarchy setup security sshd --key="$1"; }

source_has() { [[ $(git -C "$HOME/tether" config --get remote.origin.url 2>/dev/null) == *krzemienski/tether* && -f $HOME/tether/client/install-linux-client.sh ]]; }
source_do() { [[ ! -e $HOME/tether ]] && git clone -q -b linux-client https://github.com/krzemienski/tether.git "$HOME/tether"; }
tunnel_has() { systemctl is-active -q tether-client.service && systemctl is-active -q tether-heal.timer; }
tunnel_do() {
  local settings; settings=$(private TETHER_SETTINGS); settings=${settings/#\~/$HOME}
  [[ -f $settings ]] || { note "there is no file $(tilde "$settings"); start from ~/tether/examples/config.env.example"; return 1; }
  if ! root test -f /etc/tether/id_ed25519.pub; then
    note "Allow this key on the relay, then run ./setup.sh remote again:"
    root bash "$HOME/tether/client/install-linux-client.sh" keygen
    return 1
  fi
  root bash "$HOME/tether/client/install-linux-client.sh" install "$settings"
}
tunnel_undo() { ! systemctl is-enabled tether-client.service tether-heal.timer 2>/dev/null | grep -qx enabled || root systemctl disable --now tether-client.service tether-heal.timer; }

steps() {
  if needs "SSH server" SSH_PUBLIC_KEY; then step "SSH server, with keys only" sshd "$(private SSH_PUBLIC_KEY)"; fi
  if [[ $mode == check ]] && tunnel_has || needs "tunnel" TETHER_SETTINGS; then
    step "~/tether, its source" source
    step "tunnel to the relay, checked every minute" tunnel
  fi
}
