#!/bin/bash
# End-to-end checks of share/hyper-themes/install.sh in a throwaway HOME.
# Never touches the real home, settings, editor or terminal. Needs ghostty, omp and code on PATH;
# stubs stand in for omarchy. Usage: test-install.sh [section...]   (sections: dry plain activate claude switched added losses force missing)
set -u
REPO=$(cd "$(dirname "$0")/../../.." && pwd)
INSTALL=$REPO/share/hyper-themes/install.sh
PASS=0
FAIL=0
T=$(mktemp -d /tmp/hyper-install-test.XXXXXX)
trap 'rm -rf "$T"' EXIT

ok() { PASS=$((PASS + 1)); printf 'ok   %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }
check() { # description command...
  local d=$1
  shift
  if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi
}
check_not() {
  local d=$1
  shift
  if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi
}

fresh_home() { # name -> sets H and the environment
  H=$T/$1
  rm -rf "$H"
  mkdir -p "$H/bin"
  unset XDG_CONFIG_HOME XDG_STATE_HOME PI_CODING_AGENT_DIR CLAUDE_CONFIG_DIR
  export HOME=$H
  export VSCODE_ARGS="--user-data-dir $H/vsc-data --extensions-dir $H/vsc-ext"
  export VSCODE_SETTINGS=$H/vsc-data/User/settings.json
  export HYPER_BLACK_BACKGROUNDS=$T/fakebg
  # an omarchy stand-in: remembers the theme the way omarchy does, in current/theme.name
  cat >"$H/bin/omarchy" <<'EOF'
#!/bin/bash
[ "$1 $2" = "theme set" ] || exit 64
mkdir -p "$HOME/.local/state/omarchy/current"
printf '%s\n' "$3" >"$HOME/.local/state/omarchy/current/theme.name"
echo "omarchy theme set $3" >>"$HOME/omarchy-calls.log"
EOF
  chmod +x "$H/bin/omarchy"
  mkdir -p "$H/.local/state/omarchy/current" "$H/.config/omarchy/themes"
  echo titanium >"$H/.local/state/omarchy/current/theme.name"
  export PATH=$H/bin:$ORIG_PATH
}
ORIG_PATH=$PATH

mkdir -p "$T/fakebg/loops"
for n in 01-one 02-two; do
  printf '\211PNG\r\n\032\nfake' >"$T/fakebg/$n.png"
  printf 'fake mp4 %s' "$n" >"$T/fakebg/loops/$n.mp4"
done

# ghostty_shows THEMEFILE NAME CURSOR: a config naming the theme gives that cursor colour
ghostty_shows() {
  local x=$T/gx
  rm -rf "$x"
  mkdir -p "$x/ghostty/themes"
  cp "$1" "$x/ghostty/themes/$2"
  printf 'theme = %s\n' "$2" >"$x/ghostty/config"
  XDG_CONFIG_HOME=$x ghostty +show-config 2>&1 | grep -qi "^cursor-color = $3\$"
}

run() { bash "$INSTALL" "$@" >"$T/out.log" 2>&1; echo $? >"$T/rc"; }
rc() { cat "$T/rc"; }
tree_of() { (cd "$1" && find . -path ./vsc-data -prune -o -path ./vsc-ext -prune -o -path ./.omp -prune -o -type f -print | sort); }

want=${*:-dry plain activate claude switched added losses force missing}
has() { case " $want " in *" $1 "*) return 0 ;; esac; return 1; }

if has dry; then
  echo "== dry run changes nothing"
  fresh_home dry
  before=$(tree_of "$H")
  run --only omarchy,ghostty,omp,vscode --plain --animated --dry-run
  check "dry run exits 0" test "$(rc)" = 0
  check "dry run says what it would do" grep -q "would" "$T/out.log"
  check "dry run leaves the home as it was" test "$before" = "$(tree_of "$H")"
  check_not "dry run creates no state folder" test -e "$H/.local/state/hyper-themes"
  run --only omarchy,ghostty,omp,vscode --plain --dry-run --uninstall
  check "dry uninstall exits 0" test "$(rc)" = 0
fi

if has plain; then
  echo "== plain install, no setting changes"
  fresh_home plain
  mkdir -p "$H/.config/ghostty"
  printf 'font-size = 11\ntheme = Dracula\n' >"$H/.config/ghostty/config"
  cp "$H/.config/ghostty/config" "$T/ghostty.orig"
  run --only omarchy,ghostty,omp --plain
  check "install exits 0" test "$(rc)" = 0
  for t in hyper-black hyper-ember hyper-phosphor hyper-violet hyper-cobalt hyper-gold hyper-crimson hyper-ice hyper-mono hyper-lagoon; do
    d=$H/.config/omarchy/themes/$t-plain
    check "$t-plain omarchy folder has colors, terminals, black picture" test -f "$d/colors.toml" -a -f "$d/ghostty.conf" -a -f "$d/backgrounds/00-flat-black.png"
    check "$t-plain has no loops" test ! -e "$d/backgrounds/loops"
    check "$t ghostty theme installed" test -f "$H/.config/ghostty/themes/$t-plain"
    check "$t omp theme installed" test -f "$H/.omp/agent/themes/$t.json"
    check "$t-plain Ghostty file has no shader" bash -c "! grep -q custom-shader '$H/.config/ghostty/themes/$t-plain'"
    printf 'theme = %s-plain\n' "$t" >"$T/gcfg"
    check "ghostty +validate-config accepts theme $t-plain" ghostty +validate-config --config-file="$T/gcfg"
    check "ghostty resolves $t-plain to its colours" ghostty_shows "$H/.config/ghostty/themes/$t-plain" "$t-plain" "$(sed -n 's/^cursor-color = //p' "$H/.config/ghostty/themes/$t-plain")"
  done
  check "settings untouched without --activate" cmp "$H/.config/ghostty/config" "$T/ghostty.orig"
  check_not "no omp config written" test -e "$H/.omp/agent/config.yml"
  check "omarchy not switched" grep -qx titanium "$H/.local/state/omarchy/current/theme.name"
  check_not "omarchy never called" test -e "$H/omarchy-calls.log"
  echo "== the same again changes nothing, and refuses a hand-made folder"
  run --only omarchy,ghostty,omp --plain
  check "second run exits 0" test "$(rc)" = 0
  check "second run says up to date" grep -q "up to date" "$T/out.log"
  mkdir -p "$H/.config/omarchy/themes/hyper-black"
  echo mine >"$H/.config/omarchy/themes/hyper-black/colors.toml"
  run --only omarchy --theme hyper-black --animated
  check "hand-made folder refused (exit 1)" test "$(rc)" = 1
  check "hand-made folder untouched" grep -qx mine "$H/.config/omarchy/themes/hyper-black/colors.toml"
  check "refusal explains" grep -q "not installed by this script" "$T/out.log"
  echo "== uninstall removes only what was installed"
  run --only omarchy,ghostty,omp --plain --uninstall
  check "uninstall exits 0" test "$(rc)" = 0
  check "plain folders gone" test ! -e "$H/.config/omarchy/themes/hyper-ember-plain"
  check "hand-made folder kept" test -f "$H/.config/omarchy/themes/hyper-black/colors.toml"
  check "ghostty themes gone" test ! -e "$H/.config/ghostty/themes/hyper-ember-plain"
  check "user's ghostty config unchanged" cmp "$H/.config/ghostty/config" "$T/ghostty.orig"
  check "omp themes gone" test ! -e "$H/.omp/agent/themes/hyper-ember.json"
  echo "== animated install from stand-in loops"
  run --only omarchy,ghostty --theme hyper-black --animated
  check "animated install exits 1 until the hand-made folder is gone" test "$(rc)" = 1
  rm -rf "$H/.config/omarchy/themes/hyper-black"
  run --only omarchy,ghostty --theme hyper-black --animated
  check "animated install exits 0" test "$(rc)" = 0
  d=$H/.config/omarchy/themes/hyper-black
  check "stills and loops copied" test -f "$d/backgrounds/01-one.png" -a -f "$d/backgrounds/loops/02-two.mp4"
  check "shader copied" test -f "$H/.config/ghostty/shaders/hyper-black.glsl"
  check "animated Ghostty file names the shader" grep -q "custom-shader = ~/.config/ghostty/shaders/hyper-black.glsl" "$H/.config/ghostty/themes/hyper-black"
  gcfg=$H/ghostty-check.conf
  printf 'theme = hyper-black\n' >"$gcfg"
  check "ghostty +validate-config accepts the animated theme" ghostty +validate-config --config-file="$gcfg"
  run --only omarchy,ghostty --theme hyper-black --animated --uninstall
  check "animated uninstall exits 0" test "$(rc)" = 0
  check "animated folder gone" test ! -e "$d"
  check "shader gone" test ! -e "$H/.config/ghostty/shaders/hyper-black.glsl"
fi

if has activate; then
  echo "== activate and put back"
  fresh_home act
  mkdir -p "$H/.config/ghostty" "$H/vsc-data/User" "$H/.omp/agent"
  printf '# mine\nfont-size = 11\ntheme = Dracula\nwindow-padding-x = 2\n' >"$H/.config/ghostty/config"
  printf '{\n  // my settings\n  "editor.fontSize": 14,\n  "workbench.colorTheme": "Default Dark Modern",\n  "files.autoSave": "off"\n}\n' >"$H/vsc-data/User/settings.json"
  cp "$H/.config/ghostty/config" "$T/g.orig"
  cp "$H/vsc-data/User/settings.json" "$T/v.orig"
  omp config set theme.dark bar >/dev/null
  cp "$H/.omp/agent/config.yml" "$T/o.orig"
  run --only omarchy,ghostty,omp,vscode --theme hyper-ember --plain --activate
  cat "$T/out.log"
  check "install and activate exits 0" test "$(rc)" = 0
  check "ghostty theme line replaced" grep -qx "theme = hyper-ember-plain" "$H/.config/ghostty/config"
  check "ghostty other lines kept" bash -c "grep -q '^# mine' '$H/.config/ghostty/config' && grep -q 'window-padding-x = 2' '$H/.config/ghostty/config'"
  check "ghostty backup made" bash -c "ls '$H/.config/ghostty/'config.hyper-themes-backup-* >/dev/null"
  check "ghostty backup equals the original" bash -c "cmp '$T/g.orig' '$H'/.config/ghostty/config.hyper-themes-backup-*"
  check "ghostty +validate-config accepts the edited config" ghostty +validate-config --config-file="$H/.config/ghostty/config"
  check "ghostty, reading the edited config, shows the theme colours" bash -c "XDG_CONFIG_HOME='$H/.config' ghostty +show-config 2>&1 | grep -qi 'cursor-color = #FF6A1A'"
  check "omp theme.dark is hyper-ember" test "$(omp config get theme.dark)" = hyper-ember
  check "omp backup made" bash -c "ls '$H/.omp/agent/'config.yml.hyper-themes-backup-* >/dev/null"
  check "vscode setting changed" grep -q '"workbench.colorTheme": "Hyper Ember"' "$H/vsc-data/User/settings.json"
  check "vscode other lines and comment kept" bash -c "grep -q 'my settings' '$H/vsc-data/User/settings.json' && grep -q autoSave '$H/vsc-data/User/settings.json'"
  check "vscode extension is listed" bash -c "code $VSCODE_ARGS --list-extensions | grep -qx local.hyper-themes"
  check "omarchy asked to switch" grep -qx "omarchy theme set hyper-ember-plain" "$H/omarchy-calls.log"
  echo "== uninstall puts every setting back"
  run --only omarchy,ghostty,omp,vscode --theme all --plain --uninstall
  cat "$T/out.log"
  check "uninstall exits 0" test "$(rc)" = 0
  check "ghostty config back to the original" cmp "$H/.config/ghostty/config" "$T/g.orig"
  check "vscode settings back to the original" cmp "$H/vsc-data/User/settings.json" "$T/v.orig"
  check "omp theme.dark back to bar" test "$(omp config get theme.dark)" = bar
  check "omarchy theme set back" grep -qx titanium "$H/.local/state/omarchy/current/theme.name"
  check "vscode extension removed" bash -c "! code $VSCODE_ARGS --list-extensions | grep -qx local.hyper-themes"
  check "omarchy folder removed" test ! -e "$H/.config/omarchy/themes/hyper-ember-plain"

  echo "== settings that were not set before are removed again"
  fresh_home act2
  run --only ghostty,omp,vscode --theme hyper-violet --plain --activate
  check "activate on empty settings exits 0" test "$(rc)" = 0
  check "ghostty config created with the theme" grep -qx "theme = hyper-violet-plain" "$H/.config/ghostty/config"
  check "vscode settings created" grep -q 'Hyper Violet' "$H/vsc-data/User/settings.json"
  run --only ghostty,omp,vscode --theme hyper-violet --plain --uninstall
  check "uninstall exits 0" test "$(rc)" = 0
  check "ghostty theme line gone" bash -c "! grep -q hyper-violet '$H/.config/ghostty/config'"
  check "vscode setting gone" bash -c "! grep -q colorTheme '$H/vsc-data/User/settings.json'"
  check "omp back to the default" bash -c "[ \"\$(omp config get theme.dark)\" = titanium ] && ! omp config list --scope global | grep -q hyper"
  echo "== activation needs a single theme"
  run --only ghostty --activate
  check "activate with all themes is refused (exit 2)" test "$(rc)" = 2
  run --only ghostty --theme hyper-black --plain --animated --activate
  check "activate with both kinds is refused (exit 2)" test "$(rc)" = 2
  run --bogus
  check "unknown option is refused (exit 2)" test "$(rc)" = 2
fi

if has losses; then
  echo "== nothing of yours is lost"
  for name in 'A|B' 'Black & White' 'back\slash'; do
    fresh_home losses
    mkdir -p "$H/vsc-data/User"
    printf '{\n  // "workbench.colorTheme": "in a comment",\n  "workbench.colorTheme": "%s",\n  "editor.fontSize": 14\n}\n' "$name" >"$VSCODE_SETTINGS"
    cp "$VSCODE_SETTINGS" "$T/v.orig"
    run --only vscode --theme hyper-ember --activate
    check "VS Code: switched away from '$name'" grep -q '^  "workbench.colorTheme": "Hyper Ember",' "$VSCODE_SETTINGS"
    run --only vscode --theme hyper-ember --uninstall
    check "VS Code: '$name' is back, byte for byte" cmp "$VSCODE_SETTINGS" "$T/v.orig"
  done
  printf '{\n  // "workbench.colorTheme": "Old",\n  "editor.fontSize": 14\n}\n' >"$VSCODE_SETTINGS"
  run --only vscode --theme hyper-ember --activate
  check "VS Code: a setting that is only in a comment is not taken for the setting" grep -q '^  "workbench.colorTheme": "Hyper Ember",' "$VSCODE_SETTINGS"

  fresh_home folder
  D=$H/.config/omarchy/themes/hyper-ember-plain
  run --only omarchy --theme hyper-ember --plain
  echo '# edited' >>"$D/colors.toml"; echo pic >"$H/pic.png"; ln -s "$H/pic.png" "$D/backgrounds/linked.png"
  run --only omarchy --theme hyper-ember --plain
  check "an edited file is saved before an update" sh -c 'grep -rq "# edited" "$HOME/.local/state/hyper-themes/kept"'
  check "a linked picture stays" test -L "$D/backgrounds/linked.png"
  echo real >"$D/backgrounds/real.png"
  chmod -R a-w "$H/.local/state/hyper-themes/kept"
  run --only omarchy --theme hyper-ember --plain --uninstall
  check "what cannot be saved is not deleted" grep -q real "$D/backgrounds/real.png"
  check "and that is a failure" test "$(rc)" = 1
  chmod -R u+w "$H/.local/state/hyper-themes/kept"
  fresh_home byhand2
  D=$H/.config/omarchy/themes/hyper-black-plain
  mkdir -p "$D/backgrounds"; echo 'mine = 1' >"$D/colors.toml"
  run --only omarchy --theme hyper-black --plain --force
  check "--force keeps a copy of a hand-made theme" sh -c 'grep -rq "mine = 1" "$HOME/.local/state/hyper-themes/kept"'

  fresh_home edited
  run --only ghostty --theme hyper-ember
  sed -i '/custom-shader/d' "$H/.config/ghostty/themes/hyper-ember"
  run --only ghostty --theme hyper-ember
  check "an edited theme file is saved before an update" sh -c 'f=$(ls "$HOME"/.local/state/hyper-themes/kept/files-*/.config/ghostty/themes/hyper-ember) && ! grep -q "^custom-shader" "$f"'

  run --only omp,claude --theme hyper-ember
  echo ' ' >>"$H/.omp/agent/themes/hyper-ember.json"; echo '  ' >>"$H/.claude/themes/hyper-ember.json"
  sleep 1; run --only omp,claude --theme hyper-ember
  check "two edited files with one name are both saved" test "$(find "$H/.local/state/hyper-themes/kept" -name hyper-ember.json | wc -l)" = 2

  fresh_home clone
  D=$H/.config/omarchy/themes/hyper-black
  mkdir -p "$D" && git init -q "$D" && echo 'mode = "dark"' >"$D/colors.toml"
  run --only omarchy --theme hyper-black --force
  check "a cloned copy is replaced" test -f "$D/ghostty.conf"
  check_not "and is no clone any more, or Omarchy would ignore its terminal files" git -C "$D" rev-parse --git-dir
  mkdir "$D/locked"; echo x >"$D/locked/x"; chmod 000 "$D/locked"
  run --only omarchy --theme hyper-black
  check "a folder that cannot be read is a failure, and stays" test "$(rc)" = 1 -a -d "$D/locked"
  chmod 755 "$D/locked"

  fresh_home badjson
  mkdir -p "$H/.claude"; echo '{ "theme": "dark" }' >"$H/.claude/settings.json"
  run --only claude --theme hyper-ice --activate
  printf '{\n  "theme": "custom:hyper-ice",\n}\n' >"$H/.claude/settings.json"
  run --only claude --uninstall
  check "Claude: unreadable settings are a failure" test "$(rc)" = 1
  check "Claude: the theme they name stays" test -f "$H/.claude/themes/hyper-ice.json"
  echo '{ "theme": "custom:hyper-ice" }' >"$H/.claude/settings.json"
  run --only claude --uninstall
  check "Claude: corrected, the earlier theme comes back" grep -q '"theme": "dark"' "$H/.claude/settings.json"

  fresh_home wall
  cat >"$H/bin/osascript" <<'EOF'
#!/bin/bash
case "$2" in
*"return found"*) printf '1\t%s\n' "$(cat "$HOME/picture")" ;;
*"set picture of d to f"*) echo "$3" >"$HOME/picture" ;; # the path comes as an argument, never inside the script
esac
EOF
  chmod +x "$H/bin/osascript"; touch "$H/holiday.jpg"; echo "$H/holiday.jpg" >"$H/picture"; mkdir -p "$T/fakebg"
  export HYPER_PLATFORM=mac
  run --only wallpaper --theme hyper-ember --activate
  run --only wallpaper --theme hyper-violet --activate
  check "Mac: the second theme's picture is on" grep -q hyper-violet "$H/picture"
  run --only wallpaper --uninstall
  check "Mac: your own picture is back after two of ours" grep -qx "$H/holiday.jpg" "$H/picture"
  unset HYPER_PLATFORM
fi

if has force; then
  echo "== a file that is not ours"
  fresh_home force
  mkdir -p "$H/.config/ghostty/themes"
  echo mine >"$H/.config/ghostty/themes/hyper-ember-plain"
  run --only ghostty --theme hyper-ember --plain
  check "refused (exit 1)" test "$(rc)" = 1
  check "file untouched" grep -qx mine "$H/.config/ghostty/themes/hyper-ember-plain"
  run --only ghostty --theme hyper-ember --plain --force
  check "--force replaces it" grep -q "background" "$H/.config/ghostty/themes/hyper-ember-plain"
  echo "== a file we installed and the user then edited is left on uninstall"
  echo "# edited" >>"$H/.config/ghostty/themes/hyper-ember-plain"
  run --only ghostty --theme hyper-ember --plain --uninstall
  check "edited file kept" test -f "$H/.config/ghostty/themes/hyper-ember-plain"
  check "says so" grep -q "changed since" "$T/out.log"
fi

theme_on() { cat "$H/.local/state/omarchy/current/theme.name"; }

if has switched; then
  echo "== another of our themes was chosen by hand before the uninstall"
  fresh_home switched
  mkdir -p "$H/.config/ghostty"
  echo "theme = Dracula" >"$H/.config/ghostty/config"
  run --plain
  run --theme hyper-black --plain --activate
  "$H/bin/omarchy" theme set hyper-violet-plain >/dev/null
  echo "theme = hyper-violet-plain" >"$H/.config/ghostty/config"
  omp config set theme.dark hyper-violet >/dev/null
  sed -i 's/Hyper Black/Hyper Violet/' "$VSCODE_SETTINGS"
  run --theme hyper-ember --plain --activate
  "$H/bin/omarchy" theme set hyper-phosphor-plain >/dev/null
  run --uninstall
  check "Omarchy: the theme from before the first of ours" test "$(theme_on)" = titanium
  check "Ghostty: the theme from before the first of ours" grep -qx "theme = Dracula" "$H/.config/ghostty/config"
  check_not "omp: no removed theme is left set" sh -c 'omp config list --scope global | grep "theme.dark = hyper"'
  check_not "VS Code: no removed theme is left set" grep -q "Hyper " "$VSCODE_SETTINGS"
  check "every theme folder is gone" test -z "$(ls "$H/.config/omarchy/themes")"

  echo "== chosen by hand, never activated by the installer"
  fresh_home byhand
  run --plain
  "$H/bin/omarchy" theme set hyper-violet-plain >/dev/null
  run --uninstall
  check "the theme that is on stays" test -f "$H/.config/omarchy/themes/hyper-violet-plain/colors.toml"
  check "and says how to go on" grep -q "Switch first" "$T/out.log"
  check "the others are gone" test ! -e "$H/.config/omarchy/themes/hyper-black-plain"

  echo "== the theme that is on is loaded again after an update"
  : >"$H/omarchy-calls.log"
  run --theme hyper-violet --plain --activate
  check "omarchy theme set ran" grep -q "theme set hyper-violet-plain" "$H/omarchy-calls.log"
fi

if has claude; then
  echo "== Claude Code"
  for tool in jq python3; do
    fresh_home "claude-$tool"
    if [ $tool = python3 ]; then # the same without jq, as on an older Mac
      mkdir "$H/tools"
      for x in bash sh sed awk grep tr cat cp mkdir rm rmdir mktemp dirname basename date tail head cksum cmp uname sort find env python3; do ln -s "$(command -v $x)" "$H/tools/$x"; done
      REAL=$PATH; PATH=$H/tools
    fi
    S=$H/.claude/settings.json
    mkdir -p "$H/.claude"
    printf '{\n  "env": {\n    "theme": "not this one"\n  },\n  "theme": "dark",\n  "model": "caf\303\251"\n}\n' >"$S"
    cp "$S" "$T/c.orig"
    run --only claude
    check "$tool: files alone change no setting" cmp "$S" "$T/c.orig"
    run --only claude --theme hyper-gold --activate
    check "$tool: switched" grep -qx '  "theme": "custom:hyper-gold",' "$S"
    check "$tool: a nested theme and other keys are kept" sh -c "grep -q 'not this one' '$S' && grep -q 'café' '$S'"
    run --only claude --theme hyper-ice --activate
    run --only claude --uninstall
    check "$tool: back to the setting from before the first of ours" cmp "$S" "$T/c.orig"
    check "$tool: theme files gone" test ! -e "$H/.claude/themes/hyper-gold.json"
    printf 'not json' >"$S"
    run --only claude --theme hyper-ice --activate
    check "$tool: broken settings are refused and left" sh -c "[ $(rc) = 1 ] && grep -qx 'not json' '$S'"
    rm "$S"
    run --only claude --theme hyper-ice --activate
    run --only claude --uninstall
    check_not "$tool: a setting that was not there is gone again" grep -q theme "$S"
    if [ $tool = python3 ]; then PATH=$REAL; fi
  done
fi

if has added; then
  echo "== your own picture in a theme folder"
  fresh_home added
  run --only omarchy --theme hyper-black --plain
  D=$H/.config/omarchy/themes/hyper-black-plain
  echo mine >"$D/backgrounds/my cat.png"
  run --only omarchy --theme hyper-black --plain
  check "stays over an update" grep -q mine "$D/backgrounds/my cat.png"
  mv "$T/fakebg/02-two.png" "$T/fakebg/02-new.png"
  run --only omarchy --theme hyper-black --plain
  check "a picture of ours that a new version replaced goes" test ! -e "$D/backgrounds/02-two.png" -a -e "$D/backgrounds/02-new.png"
  check "while your own still stays" grep -q mine "$D/backgrounds/my cat.png"
  echo changed >"$D/backgrounds/02-new.png"; mv "$T/fakebg/02-new.png" "$T/fakebg/02-two.png"
  run --only omarchy --theme hyper-black --plain
  check "one of ours that you changed counts as yours" grep -q changed "$D/backgrounds/02-new.png"
  rm "$D/backgrounds/02-new.png"
  run --only omarchy --theme hyper-black --plain --uninstall
  check "the folder is gone after the uninstall" test ! -e "$D"
  check "and the picture is kept" sh -c 'grep -rq mine "$HOME/.local/state/hyper-themes/kept"'
  check "only that file" test "$(find "$H/.local/state/hyper-themes/kept" -type f | wc -l)" = 1
fi

if has missing; then
  echo "== missing files give clear messages"
  fresh_home missing
  export HYPER_BLACK_BACKGROUNDS=$T/nonexistent
  # a copy of the share folder with no pictures, loops or shaders, as before anything is rendered
  mkdir -p "$T/share"
  for d in palettes ghostty omarchy omp vscode; do cp -R "$REPO/share/hyper-themes/$d" "$T/share/"; done
  cp "$INSTALL" "$T/share/install.sh"
  rm -rf "$T/share/ghostty/shaders"
  INSTALL=$T/share/install.sh
  run --only omarchy --theme hyper-violet --animated
  check "no loops: exit 1" test "$(rc)" = 1
  check "no loops: message names the problem and the way out" grep -q "no loops found.*--plain" "$T/out.log"
  check "no loops: nothing installed" test ! -e "$H/.config/omarchy/themes/hyper-violet"
  run --only ghostty --theme hyper-violet --animated
  check "no shader: exit 1" test "$(rc)" = 1
  check "no shader: message" grep -q "shader.*is missing" "$T/out.log"
  run --only omarchy --theme hyper-violet --plain
  check "plain works without any still" test "$(rc)" = 0
  check "plain still has the black picture" test -f "$H/.config/omarchy/themes/hyper-violet-plain/backgrounds/00-flat-black.png"
fi

echo
echo "passed: $PASS, failed: $FAIL"
[ $FAIL -eq 0 ]
