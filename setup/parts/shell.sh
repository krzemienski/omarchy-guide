about="zsh with oh-my-zsh and powerlevel10k, Ghostty as the terminal, Hack Nerd Font, larger text, tmux and git settings"
recommended=yes

terminal_get() { omarchy default terminal 2>/dev/null; }
terminal_set() { [[ -z $1 ]] || { [[ $1 != ghostty ]] || have ghostty; } && omarchy default terminal "$1" >/dev/null; }
textsize_get() { omarchy display text size 2>/dev/null | sed -n "s/^text size: \([0-9]*\).*/\1/p"; }
textsize_set() { [[ -z $1 ]] || omarchy display text size "$1" >/dev/null; }
git_get() { git config --global --get "$1" || [[ $? == 1 ]]; } # 1: not set
git_set() { if [[ -n $1 ]]; then git config --global "$2" "$1"; else git config --global --unset "$2"; fi; }

steps() {
  step "zsh, its completions and Hack Nerd Font" packages packages/shell
  step "oh-my-zsh" clone https://github.com/ohmyzsh/ohmyzsh.git .oh-my-zsh
  step "powerlevel10k" clone https://github.com/romkatv/powerlevel10k.git .oh-my-zsh/custom/themes/powerlevel10k
  step "~/.zshrc" file zshrc .zshrc
  step "~/.p10k.zsh, the prompt" file p10k.zsh .p10k.zsh
  # Ghostty starts zsh; your login shell stays bash, which Omarchy's own scripts expect.
  # Not before zsh is there, or no terminal window would open.
  if have zsh || [[ $mode == remove ]]; then step "Ghostty starts zsh" setting .config/ghostty/config '^command *=' 'command = direct:/usr/bin/zsh -i'
  else later "Ghostty starts zsh" zsh; fi
  step "Ghostty uses Hack Nerd Font" setting .config/ghostty/config '^font-family *=' 'font-family = "Hack Nerd Font Mono"' first
  step "Ghostty with narrow margins, sides" setting .config/ghostty/config '^window-padding-x *=' 'window-padding-x = 2'
  step "Ghostty with narrow margins, top and bottom" setting .config/ghostty/config '^window-padding-y *=' 'window-padding-y = 2'
  step "Ghostty is the default terminal" value terminal ghostty terminal
  step "text size 14 in the shell, apps and terminals" value text-size 14 textsize
  if have zsh || [[ $mode == remove ]]; then step "tmux: zsh" setting .config/tmux/tmux.conf '^set -g default-shell ' 'set -g default-shell /usr/bin/zsh'; fi
  step "tmux: Ctrl+A as second prefix" setting .config/tmux/tmux.conf '^set -g prefix2 ' 'set -g prefix2 C-a'
  # What `git lfs install` writes, so that large files arrive whole.
  step "git: large files" value git-lfs "git-lfs filter-process" git filter.lfs.process
  step "git: large files, when adding" value git-lfs-clean "git-lfs clean -- %f" git filter.lfs.clean
  step "git: large files, when checking out" value git-lfs-smudge "git-lfs smudge -- %f" git filter.lfs.smudge
  step "git: stop when a large file is missing" value git-lfs-required true git filter.lfs.required
  if needs "git: your name and address" GIT_NAME GIT_EMAIL; then
    step "git: your name" value git-name "$(private GIT_NAME)" git user.name
    step "git: your address" value git-email "$(private GIT_EMAIL)" git user.email
  fi
}
