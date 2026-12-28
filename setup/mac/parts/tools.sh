about="more tools: Python and Node command line tools, more language versions, Rust, and programs from GitHub"
recommended=yes
# The lists are in setup/lists/tools, the same as on Linux, and setup/lists/mac/tools.Brewfile.

source "$here/setup/kinds/tools.sh"
PATH=$PATH:/opt/homebrew/opt/rustup/bin # Homebrew leaves it off PATH

steps() {
  local item name
  step "programs that Linux takes from GitHub" packages tools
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
  if with go "protoc-gen-go"; then gotools; fi
  if with rustup "Rust"; then rusts; fi
}
