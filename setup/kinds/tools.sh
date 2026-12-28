# The kinds of step that the tools part of both systems uses.
# shellcheck shell=bash disable=SC2154  # state and the helpers come from setup/lib.sh

runtime_has() { mise where "$1" >/dev/null 2>&1; }
runtime_do() { mise install -y -q "$1" >/dev/null 2>&1 && mark "runtime $1"; }
runtime_undo() { runtime_has "$1" || return 0; marked "runtime $1" || return 0; mise uninstall -y -q "$1" >/dev/null 2>&1 && unmark "runtime $1"; }

python_has() { uv python find --managed-python --no-python-downloads "$1" >/dev/null 2>&1; }
python_do() { uv python install -q --no-bin "$1" && mark "python $1"; }
python_undo() {
  [[ $1 != 3.12 || ! -e $HOME/$venv ]] || { leave "~/$venv uses Python 3.12"; return 0; }
  python_has "$1" || return 0; marked "python $1" || return 0; uv python uninstall -q "$1" && unmark "python $1"
}

venv=.local/share/venvs/dev312
venv_has() { [[ -x $HOME/$venv/bin/pip ]] && "$HOME/$venv/bin/python" -c 'import sys; sys.exit(sys.version_info[:2] != (3, 12))' 2>/dev/null; }
# No undo: what you installed in it since is yours.
venv_do() {
  [[ ! -e $HOME/$venv ]] || { note "~/$venv is there but does not run; move it away and try again"; return 1; }
  uv venv -q --python 3.12 --seed "$HOME/$venv"
}

uvtool_has() { # NAME, then what uv gets. One that we installed must also have every `--with` of the list.
  local to; to=$(uv tool dir)/$1; [[ -d $to ]] && uv tool list 2>/dev/null | grep -q "^$1 v" || return 1
  made "uvtool $1" || return 0
  while (($#)); do [[ $1 != --with ]] || { shift; grep -q "name = \"${1%%[<>=]*}\"" "$to/uv-receipt.toml" || return 1; }; shift; done
}
uvtool_there() { [[ -d $(uv tool dir)/$1 ]]; }
uvtool_do() { local name=$1; shift; (($#)) || set -- "$name"; uv tool install -q --python 3.12 "$@" && mark "uvtool $name"; }
uvtool_undo() { [[ -d $(uv tool dir)/$1 ]] || return 0; marked "uvtool $1" || return 0; uv tool uninstall -q "$1" && unmark "uvtool $1"; }

npm_there() { npm ls -g --prefix "$HOME/.local" --depth 0 "${1%@[0-9]*}" >/dev/null 2>&1; }
npm_has() { # another version of your own stays
  if npm_there "$1" && ! made "npm ${1%@[0-9]*}"; then npm_exact "$1" || yours=yours; else npm_exact "$1"; fi
}
npm_exact() { npm ls -g --prefix "$HOME/.local" --depth 0 "$1" >/dev/null 2>&1; }
npm_do() { local had=""; ! npm_there "$1" || had=1; npm install -g --silent --no-fund --no-audit --prefix "$HOME/.local" "$1" && { [[ $had ]] || mark "npm ${1%@[0-9]*}"; }; }
npm_undo() { npm_there "$1" || return 0; marked "npm ${1%@[0-9]*}" || return 0; npm uninstall -g --silent --prefix "$HOME/.local" "${1%@[0-9]*}" && unmark "npm ${1%@[0-9]*}"; }

# A program that you put in the place of ours stays.
unchanged() { [[ ! -e $state/ours/program-$1 || $(sum "$HOME/.local/bin/$1") == "$(<"$state/ours/program-$1")" ]] || { leave "you replaced it since"; return 1; }; }

gotool_has() { [[ -x $HOME/.local/bin/$1 ]]; }
gotool_do() { mkdir -p "$HOME/.local/bin"; GOBIN=$HOME/.local/bin go install "$2" && mark "gotool $1" && mkdir -p "$state/ours" && sum "$HOME/.local/bin/$1" >"$state/ours/program-$1"; }
gotool_undo() { gotool_has "$1" || return 0; marked "gotool $1" || return 0; unchanged "$1" || return 0; rm -f -- "$HOME/.local/bin/$1" && unmark "gotool $1"; }

rust_has() { rustup toolchain list 2>/dev/null | grep -q "^$1-" && { [[ $1 != stable ]] || rustup component list --toolchain stable --installed 2>/dev/null | grep -q '^rust-analyzer'; }; }
rust_do() {
  local had=""; ! rustup toolchain list 2>/dev/null | grep -q "^$1-" || had=1
  if [[ $1 == stable ]]; then rustup -q toolchain install stable 2>/dev/null && { rustup default >/dev/null 2>&1 || rustup -q default stable 2>/dev/null; } && rustup -q component add --toolchain stable rustfmt clippy rust-analyzer 2>/dev/null
  else rustup -q toolchain install "$1" --profile minimal 2>/dev/null; fi && { [[ $had ]] || mark "rust $1"; }
}
rust_undo() { rust_has "$1" || return 0; marked "rust $1" || return 0; rustup -q toolchain uninstall "$1" 2>/dev/null && unmark "rust $1"; }

# with COMMAND LABEL: these need a program from the `packages` part
with() { have "$1" || { later "$2" "$1, from the packages part,"; return 1; }; }

pythons() { local v; for v in 3.10 3.11 3.12 3.13 3.14 3.15; do step "Python $v" python "$v"; done; }
gotools() {
  step "protoc-gen-go" gotool protoc-gen-go google.golang.org/protobuf/cmd/protoc-gen-go@v1.36.12
  step "protoc-gen-go-grpc" gotool protoc-gen-go-grpc google.golang.org/grpc/cmd/protoc-gen-go-grpc@v1.6.2
}
rusts() { step "Rust, stable" rust stable; step "Rust 1.88.0" rust 1.88.0; }
