#!/bin/bash
# The setup itself, in a throwaway home: installing, checking and undoing each kind of step, and the docs.
# On a Mac it tests the Mac's side. SETUP_OS=mac does that on Linux too, with stand-ins for Apple's commands.
# shellcheck disable=SC2016
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
case ${SETUP_OS:-$(uname -s)} in Darwin | mac) os=mac parts=setup/mac/parts ;; *) os=linux parts=setup/parts ;; esac
export SETUP_OS=$os PATH
if [[ $os == mac && $(uname -s) != Darwin ]]; then
  mkdir -p "$T/stubs"; PATH=$T/stubs:$PATH
  printf '#!/bin/sh\n[ "$1" = -m ] && echo "${FAKE_CHIP:-arm64}" || echo Darwin\n' >"$T/stubs/uname"
  printf '#!/bin/sh\necho "${FAKE_MACOS:-27.3.1}"\n' >"$T/stubs/sw_vers"
  printf '#!/bin/sh\necho "brew $*" >>"$HOME/brew.log"\n' >"$T/stubs/brew"
  chmod +x "$T"/stubs/*
fi
hash_of() { if command -v shasum >/dev/null; then shasum -a 256; else sha256sum; fi | cut -c1-64; }
joined() { paste -sd"$1" -; }
swap() { sed "$1" "$2" >"$T/swap" && cat "$T/swap" >"$2"; } # `sed -i` is not the same on a Mac
mkdir -p "$T/omarchy" "$T/r/setup/lists" "$T/r/$parts" "$T/home/.config/hypr" "$T/home/.config/omarchy-setup"
cp -R "$repo/setup/os" "$repo/setup/kinds" "$T/r/setup/"
swap "s#/usr/share/omarchy#$T/omarchy#g" "$T/r/setup/os/linux.sh"
swap 's/^all_parts=(.*)$/all_parts=(one two three four)/' "$T/r/setup/os/mac.sh"
cp "$repo/setup.sh" "$T/r/setup.sh"; chmod +x "$T/r/setup.sh"
sed 's/^all_parts=(.*)$/all_parts=(one two three four)/' "$repo/setup/lib.sh" >"$T/r/setup/lib.sh"
mkdir -p "$T/r/setup/files"; cp "$repo"/setup/*.jq "$T/r/setup/"
printf 'theirs = @@OMNIROUTE_HOST@@\ngone = @@TETHER_SETTINGS@@\nkept = 1\n' >"$T/r/setup/files/conf"
echo '{"a":1,"deep":{"x":2,"y":3}}' >"$T/r/setup/files/ours.json"; echo '{"deep":{"z":[1]}}' >"$T/r/setup/files/more.json"
cat >"$T/r/$parts/one.sh" <<'S'
about="first"
recommended=yes
steps() {
  step "a file" file conf .conf
  step "a line" setting .rc '^size *=' 'size = 14'
  step "json" json ours.json .settings.json
  step "more json" json more.json .settings.json
  if needs "secret thing" TETHER_SETTINGS; then step never false; fi
}
S
{
  printf 'about="second"\nrecommended=no\n'
  grep '^unchanged()' "$repo/setup/kinds/tools.sh"; sed -n '/^binary_/,/^}/p' "$repo/setup/parts/tools.sh"
  cat <<'S'
curl() { while (($#)); do [[ $1 == -o ]] && echo program >"$2"; shift; done; }
steps() { step "good" binary good-tool x "$(cat "$HOME/../program.sum")" -; step "tampered" binary bad-tool x 0000 -; }
S
} >"$T/r/$parts/two.sh"
cat >"$T/r/$parts/three.sh" <<'S'
about="third"
recommended=no
name_get() { [[ ! -e $HOME/silent ]] && { cat "$HOME/$1" 2>/dev/null || true; }; }
name_set() { [[ ! -e $HOME/stuck ]] && if [[ -n $1 ]]; then echo "$1" >"$HOME/$2"; else rm -f "$HOME/$2"; fi; }
steps() {
  step "outer" clone "$ORIGIN" outer
  step "inner" clone "$ORIGIN" outer/custom/inner
  step "name" value who "$WANT" name who
  step "none before" value fresh "$WANT" name fresh
  if needs "router" OMNIROUTE_URL; then step "router" json router.json .settings.json; fi
}
S
cat >"$T/r/$parts/four.sh" <<'S'
about="fourth"
recommended=no
late_get() { cat "$HOME/late"; }
late_set() { echo "$1" >"$HOME/asked"; [[ $(cat "$HOME/late") == "$1" ]] || waits="accept the dialog"; }
steps() { step "late" value late new late; }
S
echo '{"env":{"URL":"@@OMNIROUTE_URL@@"}}' >"$T/r/setup/files/router.json"
echo program | hash_of >"$T/program.sum"
mkdir "$T/tmp"; export TMPDIR=$T/tmp # apart from other runs, for the look at what is left behind
export HOME=$T/home; for x in $(env | sed -n "s/^\(XDG_[A-Z_]*\)=.*/\1/p"); do unset "$x"; done # they lead out of a throwaway home
touch "$T/gitconfig-start"
passed=0 failed=0
is() { if [[ $2 == "$3" ]]; then passed=$((passed + 1)); else failed=$((failed + 1)); printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi; }
run() { "$T/r/setup.sh" "$@" </dev/null >"$T/out" 2>&1; code=$?; }
count() { awk '/^== Result/ { exit } { print }' "$T/out" | grep -c "^  $1 "; }
texts() { cat "$HOME/.conf" "$HOME/.rc"; }
json() { jq -cS . "$HOME/.settings.json"; }
echo "OMNIROUTE_URL='https://router.example:8443/x'" >"$HOME/.config/omarchy-setup/private.conf"
echo old >"$HOME/late"; echo mine >"$HOME/.conf"; printf 'first\nsize = 9\nlast\n' >"$HOME/.rc"; echo '{"a":7,"b":"keep"}' >"$HOME/.settings.json"
before=$(texts) before_json=$(json)

run; is "asks, and refuses without a terminal" "$code" 2
run --dry-run; is "a preview changes nothing" "$(texts) $(json)" "$before $before_json"
is "a preview keeps no record" "$(ls -A "$HOME/.local/state" 2>/dev/null)" ""
run --check; is "check finds the differences" "$code $(count missing) $(count differs)" "1 0 4"
run --yes; is "installs" "$code $(count done) $(count skipped)" "0 4 1"
is "private values are filled in, lines without one are left out" "$(joined ';' <"$HOME/.conf")" "theirs = router.example;kept = 1"
is "one line changes, the rest stays" "$(joined ';' <"$HOME/.rc")" "first;size = 14;last"
is "json is merged" "$(json)" '{"a":1,"b":"keep","deep":{"x":2,"y":3,"z":[1]}}'
run --yes; is "a second run does nothing" "$(count ok) $(count done)" "4 0"
run --check; is "check is content" "$code" 0
jq '.deep.y = 99' "$HOME/.settings.json" >"$T/j" && cat "$T/j" >"$HOME/.settings.json"
run --yes --remove one; is "undo puts your files back" "$(texts)" "$before"
is "and your settings, except what you changed since" "$(json)" '{"a":7,"b":"keep","deep":{"y":99}}'
run --yes one; echo edited >>"$HOME/.conf"; run --yes one; is "a line added at the end stays" "$(tail -n 1 "$HOME/.conf") $(count yours)" "edited 1"
swap 's/kept = 1/kept = 2/' "$T/r/setup/files/conf"; run --yes one; is "also through an update" "$(joined ';' <"$HOME/.conf")" "theirs = router.example;kept = 2;edited"
swap 's/kept = 2/kept = 1/' "$T/r/setup/files/conf"
run --yes --remove one; is "an edited file is left alone" "$(tail -n 1 "$HOME/.conf")" edited
run --yes one; is "and kept before it is replaced" "$(for f in "$HOME"/.local/state/omarchy-setup/kept/*/.conf; do tail -n 1 "$f"; done | sort -u)" edited
run --yes two; is "a wrong checksum is not installed, and is named" "$code $(ls "$HOME/.local/bin") $(grep -c 'two: FAILED  tampered' "$T/out")" "1 good-tool 1"
run --yes --remove all; is "all: only what was set up" "$code $(ls -A "$HOME/.local/bin")$(cat "$HOME/.local/state/omarchy-setup/parts")" "0 "
run --yes --remove all; is "nothing left to remove" "$code" 0
# what is yours stays yours
export ORIGIN=$T/origin WANT=ours GIT_CONFIG_GLOBAL=$T/gitconfig
git init -q "$ORIGIN"; echo custom/ >"$ORIGIN/.gitignore"; git -C "$ORIGIN" add .gitignore; git -C "$ORIGIN" -c user.name=t -c user.email=t@localhost commit -qm one
json() { jq -cS . "$HOME/.settings.json"; }
echo '{"b":"keep"}' >"$HOME/.settings.json"; echo me >"$HOME/who"
run --yes three; is "clones, values, router" "$code $(cat "$HOME/who" "$HOME/fresh" | xargs) $(json)" '0 ours ours {"b":"keep","env":{"URL":"https://router.example:8443/x"}}'
rm "$HOME/.local/state/omarchy-setup/ours/who"; run --yes three; is "a run cut short after setting a value is noted later" "$(cat "$HOME/.local/state/omarchy-setup/ours/who")" ours
WANT=newer; run --yes three; is "an update brings our newer value" "$(cat "$HOME/who")" newer
echo later >"$HOME/who"; WANT=newest; run --yes three; is "but not over one you set since" "$(cat "$HOME/who" "$HOME/fresh" | xargs) $(count yours)" "later newest 1"
mv "$HOME/.config/omarchy-setup/private.conf" "$T/conf"; touch "$HOME/stuck"
run --yes --remove three; is "a failed undo says so, and the part stays listed" "$code $(count FAILED) $(cat "$HOME/.local/state/omarchy-setup/parts")" "1 1 three"
rm "$HOME/stuck"; run --yes --remove three; is "undo works again, without the private value too" "$code $(cat "$HOME/who") $([[ -e $HOME/fresh ]] && echo there) $(json) $([[ -e $HOME/outer ]] && echo there)" '0 later  {"b":"keep"} '
mv "$T/conf" "$HOME/.config/omarchy-setup/private.conf"
echo me >"$HOME/who"; git clone -q "$ORIGIN" "$HOME/outer"; mkdir "$HOME/outer/custom"; echo x >"$HOME/outer/custom/mine"
run --yes three; run --yes --remove three; is "a clone that was there before stays, and so does the value" "$(cat "$HOME/outer/custom/mine" "$HOME/who" | xargs) $([[ -e $HOME/outer/custom/inner ]] && echo there)" "x me "
mv "$HOME/outer" "$T/gone"; run --yes three; echo x >"$HOME/outer/custom/mine"; run --yes --remove three
is "a clone of ours with files of yours in it stays" "$(cat "$HOME/outer/custom/mine")" x
mv "$HOME/outer" "$T/gone2"; rm -rf "$HOME/.local/state/omarchy-setup"; run --yes three; echo '*.zwc' >>"$HOME/outer/.git/info/exclude"; mkdir -p "$HOME/outer/lib"; touch "$HOME/outer/theme.zwc" "$HOME/outer/lib/a.zwc"
run --yes --remove three; is "but what zsh compiled in it does not keep it" "$code $([[ -e $HOME/outer ]] && echo there)" "0 "
rm -rf "$HOME/outer"; mv "$T/gone2" "$HOME/outer"
rm "$HOME/outer/custom/mine"; git -C "$HOME/outer" -c user.name=t -c user.email=t@localhost commit -q --allow-empty -m mine
rm -rf "$HOME/.local/state/omarchy-setup"; mkdir -p "$HOME/.local/state/omarchy-setup"; echo "clone outer" >"$HOME/.local/state/omarchy-setup/made"
run --yes --remove three; is "a clone with a commit of yours stays" "$(git -C "$HOME/outer" log --oneline | grep -c .)" 2
echo me >"$HOME/who"; run --yes three; touch "$HOME/silent"; run --yes --remove three; one="$code $(cat "$HOME/.local/state/omarchy-setup/was/who")"
rm "$HOME/silent"; run --yes --remove three; is "no answer is not taken for no value" "$one $code $(cat "$HOME/who")" "1 me 0 me"
echo '{"env":{"OLD":"1"}}' >"$T/r/setup/files/router.json"; run --yes three; echo '{"env":{"NEW":"1"}}' >"$T/r/setup/files/router.json"; run --yes three
run --yes --remove three; is "a setting that a later version drops goes too" "$(json)" '{"b":"keep"}'
rm -rf "$HOME/outer"; run --yes three; git -C "$HOME/outer" checkout -q --detach; git -C "$HOME/outer" -c user.name=t -c user.email=t@localhost commit -q --allow-empty -m loose
run --yes --remove three; is "nor one with a commit on no branch" "$(git -C "$HOME/outer" log --oneline | grep -c .)" 2
mkdir "$HOME/dots"; echo linked >"$HOME/dots/conf"; rm -f "$HOME/.conf"; ln -s dots/conf "$HOME/.conf"
rm -rf "$HOME/.local/state/omarchy-setup"; run --yes one; run --yes --remove one; is "a link comes back as a link" "$(readlink "$HOME/.conf") $(cat "$HOME/.conf")" "dots/conf linked"
is "no private value is left in /tmp" "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'tmp.*.src' -newer "$T/gitconfig-start" 2>/dev/null)" ""

# an address with a command in it goes into no shell file
echo "OMNIROUTE_URL='https://router.example/\$(touch $T/pwned)'" >"$HOME/.config/omarchy-setup/private.conf"
is "a command in the router's address is left out" "$(here=$repo mode=apply; source "$repo/setup/lib.sh"; if [[ $os == mac ]]; then f=mac/zshrc; else f=zshrc; fi; grep -c 'router.example' "$(source_of $f 2>/dev/null)")" 0
echo "OMNIROUTE_URL='https://router.example:8443/x'" >"$HOME/.config/omarchy-setup/private.conf"

# a value that counts only after a dialog or a new login
run --yes four; is "set, but not in force yet: waiting, with the reason" "$code $(count waiting) $(grep -c 'the dialog' "$T/out")" "0 1 2"
run --check four; is "a check still names it, and does not call it yours" "$code $(count waiting) $(count yours)" "1 1 0"
run --yes four; is "a second run asks again, and it stays waiting" "$(count waiting) $(count yours)" "1 0"
echo third >"$HOME/late"; run --yes four; is "one that you chose while it waited is yours" "$code $(count yours) $(cat "$HOME/late")" "0 1 third"; echo old >"$HOME/late"
echo new >"$HOME/late"; run --yes four; is "in force: ok, and from now on ours" "$code $(count ok) $(cat "$HOME/.local/state/omarchy-setup/ours/late")" "0 1 new"
run --check four; is "and content" "$code" 0
run --yes --remove four; is "taking it back waits too, and says so" "$(cat "$HOME/asked") $(count stays)" "old 1"
echo old >"$HOME/late"

cp "$HOME/.config/omarchy-setup/private.conf" "$T/conf"
echo "OMNIROUTE_URL='https://a.example;touch x/y'" >"$HOME/.config/omarchy-setup/private.conf"
run --yes three; is "a router host with shell characters is refused" "$code $(grep -c 'FAILED .*may only have' "$T/out") $(json)" '1 2 {"b":"keep"}'
cp "$T/conf" "$HOME/.config/omarchy-setup/private.conf"; run --yes --remove all

is "home folder in a message, sizes, and how a file begins" "$(
  here=$repo mode=check; source "$repo/setup/lib.sh"
  printf 'abc' >"$T/a"; printf 'abcdef' >"$T/b"; : >"$T/empty"
  tilde "$HOME/x"; size "$T/b"; begins "$T/a" "$T/b" && echo yes; begins "$T/b" "$T/a" || echo no; begins "$T/empty" "$T/a" && echo yes
)" "~/x6
yes
no
yes"
if [[ $os == mac ]]; then
  run hardware; is "a part that a Mac cannot have is refused, with the reason" "$code $(grep -c 'not for this system: it is a rule' "$T/out") $(cat "$HOME/.local/state/omarchy-setup/parts" 2>/dev/null)" "2 1 "
fi
if [[ -d $T/stubs ]]; then
  FAKE_CHIP=x86_64 run --check; is "an Intel Mac is refused" "$code $(grep -c 'Apple chip' "$T/out")" "2 1"
  FAKE_MACOS=26.7 run --check; is "an older macOS is refused" "$code $(grep -c 'macOS 27 or later; this Mac has 26.7' "$T/out")" "2 1"
  mv "$T/stubs/brew" "$T/brew"; rm -rf "$HOME/.local/state/omarchy-setup"
  run --yes one; is "without Homebrew nothing is written, and the way to get it is shown" "$code $(grep -c 'brew.sh' "$T/out") $(ls -A "$HOME/.local/state")" "2 1 "
  run --yes --remove all; is "but removing works without it" "$code" 0
  mv "$T/brew" "$T/stubs/brew"
fi

run bogus; is "unknown part" "$code" 2
run --theme; is "theme without a name" "$code" 2

# the real parts, and what is written about them
cd "$repo" || exit 1
got=$(
  here=$repo mode=check; source setup/lib.sh; source setup/parts/desktop.sh
  mkdir -p "$HOME/.local/state/gnome-ways" "$installed"; cp -r gnome-ways/. "$installed/"; echo tiling >"$HOME/.local/state/gnome-ways/pieces"
  all_has && echo fine; echo apps >>"$HOME/.local/state/gnome-ways/pieces"; all_has || echo "needs the switcher"
  echo layouts >"$HOME/.local/state/gnome-ways/pieces"; all_has || echo "needs the chooser"
  mkdir -p "$HOME/.config/omarchy/plugins"; cp -r gnome-ways/plugins/layouts "$HOME/.config/omarchy/plugins/gnomeways.layouts"; all_has && echo "has it"
)
flat=$(
  here=$repo mode=apply; source setup/lib.sh; state=$T/flat; mkdir -p "$state/json/omp"; k=omp/x.json
  now='{"roles":{"a":"mine"},"other":1}'
  for want in '{"roles":{"a":"1","b":"2"}}' '{"roles":{"a":"3"}}'; do
    echo "$want" >"$T/want.json"
    merge 'remember($t[0]; $o[0]; $w[0]; $deep)' $k false "$T/want.json" <<<"$now" >"$T/was"; now=$(merge 'apply($t[0]; $o[0]; $deep)' $k false "$T/want.json" <<<"$now")
    mv "$T/was" "$state/json/$k.was"; json_record $k "$T/want.json" false
  done
  jq -c . <<<"$now"; merge 'undo($o[0]; $w[0]; $deep)' $k false <<<"$now" | jq -c .
  printf 'font = a\nfont = b\n' >"$HOME/fonts"; line_set 'font = c' fonts '^font *=' first; joined ';' <"$HOME/fonts"
)
is "whole values: updated and put back, and the first of two lines" "$(joined ' ' <<<"$flat")" '{"roles":{"a":"3"},"other":1} {"roles":{"a":"mine"},"other":1} font = c;font = b'
is "desktop: the switcher and the chooser count only when their piece is on" "$(joined ' ' <<<"$got")" "fine needs the switcher needs the chooser has it"
updated() { # NUMBER of newer packages, EXIT of the update -> what ran, in order, for two lists of packages
  (
    here=$repo mode=apply part=x; SETUP_OS=linux; source setup/lib.sh; : >"$T/ran"; set +e
    eval "checkupdates() { awk 'BEGIN { for (i = 0; i < $1; i++) print i; exit !i }'; }; omarchy() { echo \"\$*\" >>'$T/ran'; [[ \$1 != update ]] || return $2; }"
    sudo() { :; }; read_list() { echo "$1"; }
    packages_do a >/dev/null; echo $?; packages_do b >/dev/null; echo $?
  ) | joined ' '; joined ';' <"$T/ran"
}
is "a download that drops once is tried again, one that is gone is not kept trying" "$(
  here=$repo mode=apply; source setup/lib.sh; state=$T/drops; sleep() { :; }
  fetch() { echo try >>"$T/tries"; mkdir -p "$state/clone.part"; [[ $(grep -c . "$T/tries") -ge $good ]]; }
  good=2; : >"$T/tries"; clone_do x drops-once >/dev/null; echo "$? $(grep -c . "$T/tries") $([[ -d $HOME/drops-once ]] && echo there)"
  good=9; : >"$T/tries"; clone_do x is-gone >/dev/null; echo "$? $(grep -c . "$T/tries") $([[ -d $HOME/is-gone ]] && echo there)"
)" "0 2 there
1 2 "
is "a new machine is updated once, before its first package" "$(updated 3 0)" "0 0
update -y;pkg add a;pkg add b"
is "one that is up to date is not" "$(updated 0 0)" "0 0
pkg add a;pkg add b"
is "nothing is installed on top of an update that failed" "$(updated 3 1)" "1 1
update -y"
is "a Python tool of ours that lacks a part of the list is installed again" "$(
  here=$repo mode=check; source setup/lib.sh; source setup/kinds/tools.sh; state=$T/uv; mkdir -p "$T/uv/tools/openhands"
  uv() { if [[ $2 == dir ]]; then echo "$T/uv/tools"; else echo "openhands v1.16.0"; fi; }
  echo '    { name = "openhands" },' >"$T/uv/tools/openhands/uv-receipt.toml"
  uvtool_has openhands --with authlib openhands && echo "yours stays"; mark "uvtool openhands"
  uvtool_has openhands --with authlib openhands || echo again
  echo '    { name = "authlib", specifier = "<2" },' >>"$T/uv/tools/openhands/uv-receipt.toml"; uvtool_has openhands --with 'authlib<2' openhands && echo fine
)" "yours stays
again
fine"
for file in setup/parts/*.sh; do
  part=$(basename "$file" .sh)
  is "$part is described" "$(grep -c "^## $part\$" docs/parts.md) $(grep -cF "| [\`$part\`]" README.md) $(grep '^all_parts=' setup/lib.sh | grep -cw "$part")" "1 1 1"
done
# Homebrew names that are something else (amp is an editor, grok a regex tool), or are gone; and foreign taps by the formula only
is "no wrong names in the Brewfiles" "$(grep -nE '^[^#]*"(amp|grok|gemini-cli|cursor|hyper|alacritty)"|^tap ' setup/lists/mac/*.Brewfile)" ""
is "foreign formulas are trusted one by one" "$(grep -hE '^(brew|cask) "[^"]*/' setup/lists/mac/*.Brewfile | grep -vc 'trusted: true')" 0
for file in setup/mac/parts/*.sh; do
  part=$(basename "$file" .sh)
  is "$part is described for a Mac" "$(grep -c "^### $part\$" docs/mac.md) $(grep '^all_parts=' setup/os/mac.sh | grep -cw "$part")" "1 1"
done
is "themes come after the agents and editors that they are for" "$(for f in setup/lib.sh setup/os/mac.sh; do grep '^all_parts=' $f | tr -cs 'a-z' '\n' | grep -xE 'packages|agents|themes' | head -n 3 | joined ' '; done | sort -u)" "packages agents themes"
is "every part of a Mac has a file" "$(for part in $(grep '^all_parts=' setup/os/mac.sh | tr -d '()' | cut -d= -f2); do [[ -e setup/mac/parts/$part.sh ]] || echo "$part"; done)" ""
# the table of keys says what the rules say
is "the keys of a Mac in the documentation" "$(awk -F' [|] ' '/[|] Karabiner-Elements/ && /^[|] [A-Z]/ && NF == 4 { sub(/^[|] /, "", $1); print $1 ": " $2 }' docs/mac.md)" "$(jq -r '.rules[].description | ltrimstr("omarchy-guide: ")' setup/files/mac/karabiner-rules.json)"
is "claude plugins: the number in the text" "$(grep -c @ setup/lists/claude-plugins)" "$(grep -oE '[0-9]+ Claude Code plugins' setup/parts/agents.sh | cut -d' ' -f1)"
is "library: the number in the text" "$(grep -vc '^#' setup/lists/community-themes.tsv)" "$(grep -oE '^about="[0-9]+' setup/parts/library.sh | cut -d'"' -f2)"
broken=$(git ls-files '*.md' | while read -r f; do
  grep -oE '\]\([^)#]+' "$f" | cut -c3- | grep -vE '^(https?|mailto):' | while read -r l; do [[ -e $(dirname "$f")/${l%% *} || $(git -C "$(dirname "$f")" ls-files -- "${l%% *}") ]] || echo "$f -> $l"; done
done)
is "links in the documentation" "$broken" ""
for f in README.md docs/*.md; do
  while IFS='#' read -r to place; do
    target=$f; [[ -z $to ]] || target=$(dirname "$f")/$to
    places=$(grep -E '^#+ ' "$target" | sed 's/^#* //' | tr 'A-Z ' 'a-z-' | tr -cd 'a-z0-9\n-')
    grep -qxF -- "$place" <<<"$places" || is "place in a page" "$f: $to#$place" ""
  done < <(grep -oE '\]\([^):]*#[^)]+' "$f" | cut -c3-)
done
for f in setup.sh setup/lib.sh setup/*/*.sh setup/mac/parts/*.sh tools/*.sh tests/*.sh; do [[ -e $f ]] || continue; bash -n "$f" || is "$f" broken ""; done
echo "passed: $passed, failed: $failed"; ((failed == 0))
