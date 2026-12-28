# The git settings that the shell part of both systems makes.
# shellcheck shell=bash

git_get() { git config --global --get "$1" || [[ $? == 1 ]]; } # 1: not set
git_set() { if [[ -n $1 ]]; then git config --global "$2" "$1"; else git config --global --unset "$2"; fi; }

git_steps() {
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
