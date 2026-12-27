#!/bin/bash
# Check every generated file with the real programs, in throwaway folders (HOME and every
# config folder point to a temporary directory; nothing of the user's is read or written).
#   Ghostty: +validate-config on each theme file, by name and by absolute path, and +show-config colours
#   omp:     the theme loads (its accent colour reaches `omp gallery`); a broken copy does not (control)
#   VS Code: --install-extension of the .vsix into a temporary profile, then --list-extensions
set -u
REPO=$(cd "$(dirname "$0")/../../.." && pwd)
S=$REPO/share/hyper-themes
THEMES="hyper-black hyper-ember hyper-phosphor hyper-violet hyper-cobalt hyper-gold hyper-crimson hyper-ice hyper-mono hyper-lagoon"
T=$(mktemp -d /tmp/hyper-verify.XXXXXX)
trap 'rm -rf "$T"' EXIT
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "ok   $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL $1"; }
check() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }

export HOME=$T/home
mkdir -p "$HOME"
unset XDG_CONFIG_HOME XDG_STATE_HOME PI_CODING_AGENT_DIR

echo "== ghostty $(ghostty +version 2>/dev/null | head -n 1)"
mkdir -p "$HOME/.config/ghostty/themes" "$HOME/.config/ghostty/shaders"
cp "$S"/ghostty/themes/* "$HOME/.config/ghostty/themes/"
cp "$S"/ghostty/shaders/*.glsl "$HOME/.config/ghostty/shaders/" 2>/dev/null
for t in $THEMES; do
  for v in "$t" "$t-plain"; do
    printf 'theme = %s\n' "$v" >"$T/c.conf"
    check "validate-config, theme by name: $v" ghostty +validate-config --config-file="$T/c.conf"
    printf 'theme = %s\n' "$S/ghostty/themes/$v" >"$T/c.conf"
    check "validate-config, theme by absolute path: $v" ghostty +validate-config --config-file="$T/c.conf"
    # the file as a whole config too: every line must be a known key
    check "validate-config, file read as a config: $v" ghostty +validate-config --config-file="$S/ghostty/themes/$v"
    x=$T/x-$v
    mkdir -p "$x/ghostty"
    printf 'theme = %s\n' "$v" >"$x/ghostty/config"
    cp -R "$HOME/.config/ghostty/themes" "$x/ghostty/"
    XDG_CONFIG_HOME=$x ghostty +show-config >"$T/shown.txt" 2>&1
    check "+show-config applies every colour of $v (background, text, cursor, selection, palette 0-15)" \
      python3 "$REPO/tools/hyper-themes/tests/ghostty_colours.py" "$S/ghostty/themes/$v" "$T/shown.txt"
  done
  check "animated $t names a shader that exists" bash -c "p=\$(sed -n 's/^custom-shader = //p' '$S/ghostty/themes/$t'); p=\"$HOME/\${p#\~/}\"; test -f \"\$p\""
done
printf 'theme = no-such-theme\n' >"$T/c.conf"
check "control: a theme that does not exist is rejected" bash -c "! ghostty +validate-config --config-file='$T/c.conf'"

echo "== omp $(omp --version 2>/dev/null)"
mkdir -p "$HOME/.omp/agent/themes"
cp "$S"/omp/*.json "$HOME/.omp/agent/themes/"
for t in $THEMES; do
  omp config set theme.dark "$t" >/dev/null 2>&1
  acc=$(python3 -c "
import json,sys
d=json.load(open('$S/omp/$t.json'));h=d['vars']['accent'].lstrip('#')
print(';'.join(str(int(h[i:i+2],16)) for i in (0,2,4)))")
  out=$(timeout 90 omp gallery --surface segment --width 80 2>&1)
  check "omp loads $t (accent 38;2;$acc in its output)" bash -c "printf '%s' \"\$1\" | grep -q '38;2;$acc'" _ "$out"
done
# control: a theme missing a required colour is not used
python3 - "$S/omp/hyper-ember.json" "$HOME/.omp/agent/themes/broken.json" <<'E'
import json, sys
d = json.load(open(sys.argv[1])); d["name"] = "broken"; del d["colors"]["toolTitle"]
json.dump(d, open(sys.argv[2], "w"))
E
omp config set theme.dark broken >/dev/null 2>&1
out=$(timeout 90 omp gallery --surface segment --width 80 2>&1)
check "control: a broken omp theme does not give hyper-ember's accent" bash -c "! printf '%s' \"\$1\" | grep -q '38;2;255;106;26'" _ "$out"

echo "== vs code $(code --version 2>/dev/null | head -n 1)"
V="--user-data-dir $T/vsc-data --extensions-dir $T/vsc-ext"
# shellcheck disable=SC2086
check "--install-extension hyper-themes.vsix" bash -c "code $V --install-extension '$S/vscode/hyper-themes.vsix' --force"
# shellcheck disable=SC2086
check "--list-extensions shows local.hyper-themes" bash -c "code $V --list-extensions --show-versions | grep -q '^local.hyper-themes@'"
check "installed extension has ten theme files" test "$(find "$T"/vsc-ext/local.hyper-themes-*/themes -type f | wc -l)" = 10
check "package.json lists all themes with their labels" python3 - "$T"/vsc-ext/local.hyper-themes-*/package.json <<'E'
import json, sys
t = json.load(open(sys.argv[1]))["contributes"]["themes"]
assert [x["label"] for x in t] == ["Hyper " + n for n in "Black Ember Phosphor Violet Cobalt Gold Crimson Ice Mono Lagoon".split()], t
E
for t in $THEMES; do
  check "$t theme file is valid JSON with colours and tokenColors" python3 -c "
import json,sys
d=json.load(open('$S/vscode/hyper-themes/themes/$t-color-theme.json'))
assert len(d['colors'])>600 and len(d['tokenColors'])>50"
done

echo
echo "passed: $PASS, failed: $FAIL"
[ $FAIL -eq 0 ]
