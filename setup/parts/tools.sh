about="tools that pacman does not have: Python and Node command line tools, more language versions, checked GitHub releases"
recommended=yes
# The lists are in setup/lists/tools. Everything goes in your home folder; nothing here needs a password.

source "$here/setup/kinds/tools.sh"

# A release is taken only when its checksum is the one in the list. One of your own stays, whatever its version.
binary_has() { # COMMAND URL SHA256 MEMBER
  if made "binary $1"; then [[ -x $HOME/.local/bin/$1 && $(cat "$state/ours/binary-$1" 2>/dev/null) == "$3" ]]; else have "$1" && yours=yours; fi
}
binary_do() {
  local tmp; tmp=$(mktemp -d) || return 1
  (
    trap 'rm -rf "$tmp"' EXIT
    curl --proto '=https' -fLsS --retry 2 -o "$tmp/got" "$2" || exit 1
    [[ $(sum "$tmp/got") == "$3" ]] || { note "the checksum of $1 is wrong, not installed"; exit 1; }
    if [[ $4 != - ]]; then tar -xOzf "$tmp/got" --wildcards --no-wildcards-match-slash "$4" >"$tmp/bin" 2>/dev/null || tar -xOzf "$tmp/got" "./$4" >"$tmp/bin" || exit 1; else mv "$tmp/got" "$tmp/bin"; fi
    [[ -s $tmp/bin ]] && mkdir -p "$HOME/.local/bin" && install -m 755 "$tmp/bin" "$HOME/.local/bin/$1"
  ) && mark "binary $1" && mkdir -p "$state/ours" && echo "$3" >"$state/ours/binary-$1" && sum "$HOME/.local/bin/$1" >"$state/ours/program-$1"
}
binary_undo() { [[ -e $HOME/.local/bin/$1 ]] || return 0; marked "binary $1" || return 0; unchanged "$1" || return 0; rm -f -- "$HOME/.local/bin/$1" && unmark "binary $1"; }

aur_has() { pacman -Qq "$1" >/dev/null 2>&1; }
aur_do() { can_root && omarchy pkg aur add "$1"; }

steps() {
  local item name url sha member
  if with mise "language versions"; then while read -r item; do step "$item" runtime "$item"; done < <(read_list tools/runtimes); fi
  if with uv "Python tools"; then
    pythons
    step "~/$venv, a Python 3.12 to work in" venv
    while IFS=$'\t' read -r name item; do
      # shellcheck disable=SC2086  # the second column is a list of arguments
      step "$name" uvtool "$name" $item
    done < <(read_list tools/python)
  fi
  if with npm "Node tools"; then while read -r item; do step "$item" npm "$item"; done < <(read_list tools/node); fi
  while IFS=$'\t' read -r name item url sha member; do step "$name $item" binary "$name" "$url" "$sha" "$member"; done < <(read_list tools/binaries)
  if with go "protoc-gen-go"; then
    step "protoc-gen-go" gotool protoc-gen-go google.golang.org/protobuf/cmd/protoc-gen-go@v1.36.12
    step "protoc-gen-go-grpc" gotool protoc-gen-go-grpc google.golang.org/grpc/cmd/protoc-gen-go-grpc@v1.6.2
  fi
  if with rustup "Rust"; then step "Rust, stable" rust stable; step "Rust 1.88.0" rust 1.88.0; fi
  step "bpytop, from the AUR" aur bpytop-git
}
