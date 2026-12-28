# What only a Mac has: Homebrew and Apple's own versions of the tools. setup/lib.sh loads this.
# Everything here runs under the bash 3.2 that macOS brings.
# shellcheck shell=bash disable=SC2034,SC2154  # used by, and coming from, setup/lib.sh

parts_dir=$here/setup/mac/parts
all_parts=()

not_here() { # PART: why a part that Omarchy has does not exist on a Mac, or nothing
  case $1 in
  hardware) echo "it is a rule for Linux's device manager" ;;
  remote) echo "a Mac has its own SSH server (System Settings, Sharing), and the tunnel's client is for Linux" ;;
  library) echo "the community themes are for Omarchy's desktop" ;;
  esac
}

brew_there() { # finds Homebrew also when no shell file has put it on PATH yet
  local brew; brew=$(command -v brew) || brew=/opt/homebrew/bin/brew
  [[ -x $brew ]] || return 1
  eval "$("$brew" shellenv bash)"; PATH=$HOME/.local/bin:$PATH
}
gate() {
  local version
  [[ $(uname -m) == arm64 ]] || die "this needs a Mac with an Apple chip"
  version=$(sw_vers -productVersion 2>/dev/null)
  [[ ${version%%.*} =~ ^[0-9]+$ ]] && ((${version%%.*} >= 27)) || die "this needs macOS 27 or later; this Mac has ${version:-an unknown version}"
  brew_there || [[ $mode == remove ]] || die 'this needs Homebrew. Install it with the line from https://brew.sh, then run this again:
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"'
}
prepare() { # the settings of every part are merged with jq
  have jq || [[ $mode != apply ]] || { echo "Installing jq, which this setup needs itself."; brew install -q jq; }
  have jq || die "this needs jq: brew install jq"
}

sum() { shasum -a 256 <"$1" | cut -c1-64; }
# git, but a connection that hangs ends: a Mac has no `timeout`
fetch() { GIT_TERMINAL_PROMPT=0 git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=60 "$@"; }

# --- packages: a Brewfile in setup/lists/mac -----------------------------------------

export HOMEBREW_NO_ENV_HINTS=1
packages_has() { HOMEBREW_NO_AUTO_UPDATE=1 brew bundle check --no-upgrade --file="$here/setup/lists/mac/$1.Brewfile" >/dev/null 2>&1; }
packages_do() { brew bundle install --no-upgrade --file="$here/setup/lists/mac/$1.Brewfile"; }
