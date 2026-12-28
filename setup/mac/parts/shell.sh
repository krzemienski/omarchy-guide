about="zsh with oh-my-zsh and powerlevel10k, Ghostty as the terminal, Hack Nerd Font, larger text, tmux and git settings"
recommended=yes

source "$here/setup/kinds/shell.sh"

# Your own ~/.zshrc stays as it is and gets one line, which loads ours.
load='[[ ! -r ~/.config/omarchy-setup/zshrc ]] || source ~/.config/omarchy-setup/zshrc'

# A prompt that you made with `p10k configure` stays.
prompt_has() { if [[ -e $HOME/$2 && -z $(recorded "$HOME/$2") ]]; then yours=yours; else file_has "$@"; fi; }
prompt_there() { file_there "$@"; }
prompt_do() { file_do "$@"; }
prompt_undo() { file_undo "$@"; }

# Ghostty reads a second file on a Mac, and that one wins.
other_ghostty() {
  local file key; [[ $mode != remove ]] || return 0
  for file in config config.ghostty; do
    file="$HOME/Library/Application Support/com.mitchellh.ghostty/$file"
    for key in font-family font-size window-padding-x window-padding-y; do
      ! grep -qE "^[[:space:]]*$key *=" "$file" 2>/dev/null || line yours "Ghostty: $key is also set in $(tilde "$file"), and that file wins"
    done
  done
}

steps() {
  step "completions for zsh, tmux, Ghostty and Hack Nerd Font" packages shell
  step "oh-my-zsh" clone https://github.com/ohmyzsh/ohmyzsh.git .oh-my-zsh
  step "powerlevel10k" clone https://github.com/romkatv/powerlevel10k.git .oh-my-zsh/custom/themes/powerlevel10k
  step "~/.p10k.zsh, the prompt" prompt p10k.zsh .p10k.zsh
  step "our settings for zsh" file mac/zshrc .config/omarchy-setup/zshrc
  step "~/.zshrc loads them" setting .zshrc 'omarchy-setup/zshrc' "$load"
  step "Ghostty uses Hack Nerd Font" setting .config/ghostty/config '^font-family *=' 'font-family = "Hack Nerd Font Mono"' first
  step "Ghostty: text size 14" setting .config/ghostty/config '^font-size *=' 'font-size = 14'
  step "Ghostty with narrow margins, sides" setting .config/ghostty/config '^window-padding-x *=' 'window-padding-x = 2'
  step "Ghostty with narrow margins, top and bottom" setting .config/ghostty/config '^window-padding-y *=' 'window-padding-y = 2'
  other_ghostty
  step "tmux: zsh" setting .config/tmux/tmux.conf '^set -g default-shell ' 'set -g default-shell /bin/zsh'
  step "tmux: Ctrl+A as second prefix" setting .config/tmux/tmux.conf '^set -g prefix2 ' 'set -g prefix2 C-a'
  git_steps
}
