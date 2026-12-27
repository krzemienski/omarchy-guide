#!/bin/bash
# The setup itself, in a throwaway home: installing, checking and undoing each kind of step, and the docs.
# shellcheck disable=SC2016
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/omarchy" "$T/r/setup/parts" "$T/r/setup/lists" "$T/home/.config/hypr" "$T/home/.config/omarchy-setup"
sed "s#/usr/share/omarchy#$T/omarchy#" "$repo/setup.sh" >"$T/r/setup.sh"; chmod +x "$T/r/setup.sh"
sed 's/^all_parts=(.*)$/all_parts=(one two three)/' "$repo/setup/lib.sh" >"$T/r/setup/lib.sh"
mkdir -p "$T/r/setup/files"; cp "$repo/setup/merge.jq" "$T/r/setup/"
printf 'theirs = @@OMNIROUTE_HOST@@\ngone = @@TETHER_SETTINGS@@\nkept = 1\n' >"$T/r/setup/files/conf"
echo '{"a":1,"deep":{"x":2,"y":3}}' >"$T/r/setup/files/ours.json"; echo '{"deep":{"z":[1]}}' >"$T/r/setup/files/more.json"
cat >"$T/r/setup/parts/one.sh" <<'S'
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
  grep '^unchanged()' "$repo/setup/parts/tools.sh"; sed -n '/^binary_/,/^}/p' "$repo/setup/parts/tools.sh"
  cat <<'S'
curl() { while (($#)); do [[ $1 == -o ]] && echo program >"$2"; shift; done; }
steps() { step "good" binary good-tool x "$(echo program | sha256sum | cut -c1-64)" -; step "tampered" binary bad-tool x 0000 -; }
S
} >"$T/r/setup/parts/two.sh"
cat >"$T/r/setup/parts/three.sh" <<'S'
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
echo '{"env":{"URL":"@@OMNIROUTE_URL@@"}}' >"$T/r/setup/files/router.json"
export HOME=$T/home; unset XDG_STATE_HOME XDG_CONFIG_HOME
touch "$T/gitconfig-start"
passed=0 failed=0
is() { if [[ $2 == "$3" ]]; then passed=$((passed + 1)); else failed=$((failed + 1)); printf 'FAIL %s\n  got:  %s\n  want: %s\n' "$1" "$2" "$3"; fi; }
run() { "$T/r/setup.sh" "$@" </dev/null >"$T/out" 2>&1; code=$?; }
count() { awk '/^== Result/ { exit } { print }' "$T/out" | grep -c "^  $1 "; }
texts() { cat "$HOME/.conf" "$HOME/.rc"; }
json() { jq -cS . "$HOME/.settings.json"; }
echo "OMNIROUTE_URL='https://router.example:8443/x'" >"$HOME/.config/omarchy-setup/private.conf"
echo mine >"$HOME/.conf"; printf 'first\nsize = 9\nlast\n' >"$HOME/.rc"; echo '{"a":7,"b":"keep"}' >"$HOME/.settings.json"
before=$(texts) before_json=$(json)

run; is "asks, and refuses without a terminal" "$code" 2
run --dry-run; is "a preview changes nothing" "$(texts) $(json)" "$before $before_json"
is "a preview keeps no record" "$(ls -A "$HOME/.local/state" 2>/dev/null)" ""
run --check; is "check finds the differences" "$code $(count missing) $(count differs)" "1 0 4"
run --yes; is "installs" "$code $(count done) $(count skipped)" "0 4 1"
is "private values are filled in, lines without one are left out" "$(paste -sd';' "$HOME/.conf")" "theirs = router.example;kept = 1"
is "one line changes, the rest stays" "$(paste -sd';' "$HOME/.rc")" "first;size = 14;last"
is "json is merged" "$(json)" '{"a":1,"b":"keep","deep":{"x":2,"y":3,"z":[1]}}'
run --yes; is "a second run does nothing" "$(count ok) $(count done)" "4 0"
run --check; is "check is content" "$code" 0
jq '.deep.y = 99' "$HOME/.settings.json" >"$T/j" && cat "$T/j" >"$HOME/.settings.json"
run --yes --remove one; is "undo puts your files back" "$(texts)" "$before"
is "and your settings, except what you changed since" "$(json)" '{"a":7,"b":"keep","deep":{"y":99}}'
run --yes one; echo edited >>"$HOME/.conf"; run --yes one; is "a line added at the end stays" "$(tail -n 1 "$HOME/.conf") $(count yours)" "edited 1"
sed -i 's/kept = 1/kept = 2/' "$T/r/setup/files/conf"; run --yes one; is "also through an update" "$(paste -sd';' "$HOME/.conf")" "theirs = router.example;kept = 2;edited"
sed -i 's/kept = 2/kept = 1/' "$T/r/setup/files/conf"
run --yes --remove one; is "an edited file is left alone" "$(tail -n 1 "$HOME/.conf")" edited
run --yes one; is "and kept before it is replaced" "$(tail -qn 1 "$HOME"/.local/state/omarchy-setup/kept/*/.conf | sort -u)" edited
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
rm "$HOME/outer/custom/mine"; git -C "$HOME/outer" -c user.name=t -c user.email=t@localhost commit -q --allow-empty -m mine
rm -rf "$HOME/.local/state/omarchy-setup"; mkdir -p "$HOME/.local/state/omarchy-setup"; echo "clone outer" >"$HOME/.local/state/omarchy-setup/made"
run --yes --remove three; is "a clone with a commit of yours stays" "$(git -C "$HOME/outer" log --oneline | wc -l)" 2
echo me >"$HOME/who"; run --yes three; touch "$HOME/silent"; run --yes --remove three; one="$code $(cat "$HOME/.local/state/omarchy-setup/was/who")"
rm "$HOME/silent"; run --yes --remove three; is "no answer is not taken for no value" "$one $code $(cat "$HOME/who")" "1 me 0 me"
echo '{"env":{"OLD":"1"}}' >"$T/r/setup/files/router.json"; run --yes three; echo '{"env":{"NEW":"1"}}' >"$T/r/setup/files/router.json"; run --yes three
run --yes --remove three; is "a setting that a later version drops goes too" "$(json)" '{"b":"keep"}'
rm -rf "$HOME/outer"; run --yes three; git -C "$HOME/outer" checkout -q --detach; git -C "$HOME/outer" -c user.name=t -c user.email=t@localhost commit -q --allow-empty -m loose
run --yes --remove three; is "nor one with a commit on no branch" "$(git -C "$HOME/outer" log --oneline | wc -l)" 2
mkdir "$HOME/dots"; echo linked >"$HOME/dots/conf"; rm -f "$HOME/.conf"; ln -s dots/conf "$HOME/.conf"
rm -rf "$HOME/.local/state/omarchy-setup"; run --yes one; run --yes --remove one; is "a link comes back as a link" "$(readlink "$HOME/.conf") $(cat "$HOME/.conf")" "dots/conf linked"
is "no private value is left in /tmp" "$(find "${TMPDIR:-/tmp}" -maxdepth 1 -name 'tmp.*.src' -newer "$T/gitconfig-start" 2>/dev/null)" ""

run bogus; is "unknown part" "$code" 2
run --theme; is "theme without a name" "$code" 2

# the real parts, and what is written about them
cd "$repo" || exit 1
got=$(
  here=$repo mode=check; source setup/lib.sh; source setup/parts/desktop.sh
  mkdir -p "$HOME/.local/state/gnome-ways" "$installed"; cp -r gnome-ways/. "$installed/"; echo tiling >"$HOME/.local/state/gnome-ways/pieces"
  all_has && echo fine; echo apps >>"$HOME/.local/state/gnome-ways/pieces"; all_has || echo "needs the switcher"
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
  printf 'font = a\nfont = b\n' >"$HOME/fonts"; line_set 'font = c' fonts '^font *=' first; paste -sd';' "$HOME/fonts"
)
is "whole values: updated and put back, and the first of two lines" "$(paste -sd' ' <<<"$flat")" '{"roles":{"a":"3"},"other":1} {"roles":{"a":"mine"},"other":1} font = c;font = b'
is "desktop: the switcher counts only when its piece is on" "$(paste -sd' ' <<<"$got")" "fine needs the switcher"
for file in setup/parts/*.sh; do
  part=$(basename "$file" .sh)
  is "$part is described" "$(grep -c "^## $part\$" docs/parts.md) $(grep -cF "| [\`$part\`]" README.md) $(grep -c "^all_parts=.*\b$part\b" setup/lib.sh)" "1 1 1"
done
is "claude plugins: the number in the text" "$(grep -c @ setup/lists/claude-plugins)" "$(grep -oE '[0-9]+ Claude Code plugins' setup/parts/agents.sh | cut -d' ' -f1)"
is "library: the number in the text" "$(grep -vc '^#' setup/lists/community-themes.tsv)" "$(grep -oE '^about="[0-9]+' setup/parts/library.sh | cut -d'"' -f2)"
broken=$(git ls-files '*.md' | while read -r f; do
  grep -oE '\]\([^)#]+' "$f" | cut -c3- | grep -vE '^(https?|mailto):' | while read -r l; do [[ -e $(dirname "$f")/${l%% *} ]] || echo "$f -> $l"; done
done)
is "links in the documentation" "$broken" ""
for f in README.md docs/*.md; do
  while IFS='#' read -r to place; do
    target=$f; [[ -z $to ]] || target=$(dirname "$f")/$to
    places=$(grep -E '^#+ ' "$target" | sed 's/^#* //' | tr 'A-Z ' 'a-z-' | tr -cd 'a-z0-9\n-')
    grep -qxF -- "$place" <<<"$places" || is "place in a page" "$f: $to#$place" ""
  done < <(grep -oE '\]\([^):]*#[^)]+' "$f" | cut -c3-)
done
for f in setup.sh setup/lib.sh setup/parts/*.sh tools/*.sh; do bash -n "$f" || is "$f" broken ""; done
echo "passed: $passed, failed: $failed"; ((failed == 0))
