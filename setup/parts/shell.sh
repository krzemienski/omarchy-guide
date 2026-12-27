about="zsh with oh-my-zsh and powerlevel10k, Ghostty as the terminal, Hack Nerd Font, larger text, tmux and git settings"
recommended=yes

terminal_has() { [[ $(omarchy default terminal 2>/dev/null) == ghostty ]]; }
terminal_do() { have ghostty || return 1; remember_was terminal "$(omarchy default terminal)"; omarchy default terminal ghostty >/dev/null; }
terminal_undo() { local was; was=$(the_was terminal); [[ -z $was ]] || omarchy default terminal "$was" >/dev/null; }
textsize_now() { omarchy display text size 2>/dev/null | sed -n "s/^text size: \([0-9]*\).*/\1/p"; }
textsize_has() { [[ $(textsize_now) == "$1" ]]; }
textsize_do() { remember_was text-size "$(textsize_now)"; omarchy display text size "$1" >/dev/null; }
textsize_undo() { local was; was=$(the_was text-size); [[ -z $was ]] || omarchy display text size "$was" >/dev/null; }
gitconf_has() { [[ $(git config --global --get "$1") == "$2" ]]; }
gitconf_do() { git config --global "$1" "$2"; }
gitconf_undo() { ! gitconf_has "$@" || git config --global --unset "$1"; }

steps() {
  step "zsh, its completions and Hack Nerd Font" packages packages/shell
  step "oh-my-zsh" clone https://github.com/ohmyzsh/ohmyzsh.git .oh-my-zsh
  step "powerlevel10k" clone https://github.com/romkatv/powerlevel10k.git .oh-my-zsh/custom/themes/powerlevel10k
  step "~/.zshrc" file zshrc .zshrc
  step "~/.p10k.zsh, the prompt" file p10k.zsh .p10k.zsh
  # Ghostty starts zsh; your login shell stays bash, which Omarchy's own scripts expect.
  # Not before zsh is there, or no terminal window would open.
  if have zsh || [[ $mode == remove ]]; then step "Ghostty starts zsh" setting .config/ghostty/config '^command *=' 'command = direct:/usr/bin/zsh -i'
  else line missing "Ghostty starts zsh"; fi
  step "Ghostty uses Hack Nerd Font" setting .config/ghostty/config '^font-family *=' 'font-family = "Hack Nerd Font Mono"'
  step "Ghostty with narrow margins, sides" setting .config/ghostty/config '^window-padding-x *=' 'window-padding-x = 2'
  step "Ghostty with narrow margins, top and bottom" setting .config/ghostty/config '^window-padding-y *=' 'window-padding-y = 2'
  step "Ghostty is the default terminal" terminal
  step "text size 14 in the shell, apps and terminals" textsize 14
  if have zsh || [[ $mode == remove ]]; then step "tmux: zsh" setting .config/tmux/tmux.conf '^set -g default-shell ' 'set -g default-shell /usr/bin/zsh'; fi
  step "tmux: Ctrl+A as second prefix" setting .config/tmux/tmux.conf '^set -g prefix2 ' 'set -g prefix2 C-a'
  step "git: large files" gitconf filter.lfs.process "git-lfs filter-process"
  if needs "git: your name and address" GIT_NAME GIT_EMAIL; then
    step "git: your name" gitconf user.name "$(private GIT_NAME)"
    step "git: your address" gitconf user.email "$(private GIT_EMAIL)"
  fi
}
