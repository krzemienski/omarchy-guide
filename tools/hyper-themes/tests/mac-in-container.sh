#!/bin/bash
# Runs inside the bash:3.2 container. /work is share/hyper-themes (read only), /bg holds stand-in pictures.
# osascript, code and omp are STUBS: this checks bash 3.2 syntax and logic, not the real Mac programs.
set -u
PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); echo "ok   $1"; }
bad() { FAIL=$((FAIL + 1)); echo "FAIL $1"; }
check() { local d=$1; shift; if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi; }

echo "bash version: $BASH_VERSION"
export HOME=/tmp/machome
rm -rf "$HOME"; mkdir -p "$HOME/bin" "$HOME/Library/Application Support/Code/User"
export HYPER_BLACK_BACKGROUNDS=/bg
export PATH=$HOME/bin:$PATH
# osascript stub: logs its program; reports an old picture when asked for the current one
cat >"$HOME/bin/osascript" <<'EOF'
#!/usr/bin/env bash
echo "$*" >>"$HOME/osascript.log"
p=$HOME/picture
case "$*" in
*"return found"*) printf '1\t%s\n' "$(cat "$p" 2>/dev/null || echo "$HOME/old.png")" ;;
*"set picture of d to f"*) echo "$3" >"$p" ;;
esac
EOF
# omp stub: a settings file of "key = value" lines
cat >"$HOME/bin/omp" <<'EOF'
#!/usr/bin/env bash
f=$HOME/omp-settings
[ "$1 $2" = "config set" ] || [ -f "$f" ] || exit 0
case "$1 $2" in
"config list") sed -n 's/^\(.*\)=\(.*\)$/  \1 = \2 (string)/p' "$f" ;;
"config set") grep -v "^$3=" "$f" >"$f.n"; echo "$3=$4" >>"$f.n"; mv "$f.n" "$f"; echo "set $3" ;;
"config reset") grep -v "^$3=" "$f" >"$f.n"; mv "$f.n" "$f"; echo "reset" ;;
"config get") sed -n "s/^$3=//p" "$f" ;;
esac
EOF
chmod +x "$HOME/bin/osascript" "$HOME/bin/omp"; : >"$HOME/old.png"
# VS Code only inside an app bundle, as on a Mac: not on PATH
APPBIN="$HOME/Applications/Visual Studio Code.app/Contents/Resources/app/bin"
mkdir -p "$APPBIN"
cat >"$APPBIN/code" <<'EOF'
#!/usr/bin/env bash
l=$HOME/vscode-extensions
[ -f "$l" ] || { [ "${1:-}" = --install-extension ] || exit 0; }
case "$1" in
--list-extensions) [ -f "$l" ] || exit 0; if [ "${2:-}" = --show-versions ]; then sed 's/$/@1/' "$l"; else cat "$l"; fi ;;
--install-extension) echo local.hyper-themes >>"$l"; echo "$*" >>"$HOME/code-calls.log" ;;
--uninstall-extension) grep -v "^$2$" "$l" >"$l.n"; mv "$l.n" "$l"; echo "$*" >>"$HOME/code-calls.log" ;;
esac
EOF
chmod +x "$APPBIN/code"

run() { bash /work/install-mac.sh "$@" >/tmp/out.log 2>&1; echo $? >/tmp/rc; }
rc() { cat /tmp/rc; }

echo "== syntax and help"
check "bash -n install-mac.sh" bash -n /work/install-mac.sh
check "bash -n install.sh" bash -n /work/install.sh
run --help; check "--help works and shows the Mac parts" grep -q "wallpaper" /tmp/out.log

echo "== dry run"
before=$(find "$HOME" -type f | sort | md5sum 2>/dev/null || find "$HOME" -type f | sort | wc -l)
run --plain --animated --dry-run
check "dry run exits 0" test "$(rc)" = 0
check "dry run finds VS Code inside the app bundle" grep -q "would  *run: code --install-extension" /tmp/out.log
check "dry run mentions the animated Ghostty theme" grep -q "hyper-black" /tmp/out.log
after=$(find "$HOME" -type f | sort | md5sum 2>/dev/null || find "$HOME" -type f | sort | wc -l)
check "dry run changed no file" test "$before" = "$after"
check_not() { local d=$1; shift; if "$@" >/dev/null 2>&1; then bad "$d"; else ok "$d"; fi; }
check_not "dry run made no state folder" test -e "$HOME/.local/state/hyper-themes"
cat /tmp/out.log | head -40

echo "== real run, plain, no activation"
run --plain --theme hyper-black --only ghostty,omp,vscode,wallpaper
check "exit 0" test "$(rc)" = 0
check "Ghostty theme in ~/.config/ghostty/themes" test -f "$HOME/.config/ghostty/themes/hyper-black-plain"
check "still copied for the wallpaper part" test -f "$HOME/Library/Application Support/hyper-themes/hyper-black/01-one.png"
check "extension installed through the app-bundle CLI" grep -q -- "--install-extension" "$HOME/code-calls.log"
check_not "osascript not called without --activate" test -e "$HOME/osascript.log"
check_not "omp setting not written" test -s "$HOME/omp-settings"
check_not "no VS Code setting written" test -e "$HOME/Library/Application Support/Code/User/settings.json"

echo "== activate: Application Support Ghostty config wins"
G="$HOME/Library/Application Support/com.mitchellh.ghostty"
mkdir -p "$G" "$HOME/.config/ghostty"
printf 'font-size = 13\ntheme = Nord\n' >"$G/config"
printf 'theme = Dracula\n' >"$HOME/.config/ghostty/config"
printf '{\n  "editor.fontSize": 14,\n  "workbench.colorTheme": "Default Dark Modern"\n}\n' >"$HOME/Library/Application Support/Code/User/settings.json"
cp "$G/config" /tmp/g.orig; cp "$HOME/Library/Application Support/Code/User/settings.json" /tmp/v.orig; cp "$HOME/.config/ghostty/config" /tmp/gx.orig
echo "theme.dark=mine" >"$HOME/omp-settings"
run --plain --theme hyper-black --activate
cat /tmp/out.log
check "exit 0" test "$(rc)" = 0
check "App Support config got the theme" grep -qx "theme = hyper-black-plain" "$G/config"
check "XDG config left alone" cmp "$HOME/.config/ghostty/config" /tmp/gx.orig
check "omp set" grep -qx "theme.dark=hyper-black" "$HOME/omp-settings"
check "VS Code label set" grep -q '"workbench.colorTheme": "Hyper Black"' "$HOME/Library/Application Support/Code/User/settings.json"
check "osascript set the desktop picture" grep -q "/hyper-black/01-one.png" "$HOME/picture"
check "backup of the Ghostty config" bash -c "cmp /tmp/g.orig \"$G\"/config.hyper-themes-backup-*"

echo "== uninstall"
run --plain --theme hyper-black --uninstall
cat /tmp/out.log
check "exit 0" test "$(rc)" = 0
check "Ghostty config restored" cmp "$G/config" /tmp/g.orig
check "VS Code settings restored" cmp "$HOME/Library/Application Support/Code/User/settings.json" /tmp/v.orig
check "omp restored" grep -qx "theme.dark=mine" "$HOME/omp-settings"
check "picture put back" grep -q "old.png" "$HOME/picture"
check_not "theme file gone" test -e "$HOME/.config/ghostty/themes/hyper-black-plain"
check "the still that was shown stays, and it says why" grep -q "other Spaces may still show it" /tmp/out.log
check_not "the other still is gone" test -e "$HOME/Library/Application Support/hyper-themes/hyper-black/02-two.png"

echo "== live wallpaper is only offered by name"
run --plain --theme hyper-black --only wallpaper
check "no live part without --live-wallpaper" bash -c "! grep -q live /tmp/out.log"
run --plain --theme hyper-black --only wallpaper --live-wallpaper
check "the real build.sh refuses outside a Mac, with its own message (exit 1)" test "$(rc)" = 1
check "the message is shown" grep -q "only runs on a Mac" /tmp/out.log
echo "-- with a stand-in build.sh that makes the player file"
rm -rf /tmp/w2; cp -R /work /tmp/w2
cat >/tmp/w2/mac/wallpaper/build.sh <<'EOF'
#!/bin/bash
mkdir -p "$1"; printf '#!/bin/sh\necho player\n' >"$1/hyper-wallpaper"; chmod +x "$1/hyper-wallpaper"
EOF
bash /tmp/w2/install-mac.sh --plain --theme hyper-black --only wallpaper --live-wallpaper >/tmp/out.log 2>&1; echo $? >/tmp/rc
cat /tmp/out.log
check "live install exits 0" test "$(rc)" = 0
check "player and loops installed" test -x "$HOME/Library/Application Support/hyper-themes/live/hyper-wallpaper" -a -f "$HOME/Library/Application Support/hyper-themes/live/hyper-black/01-one.mp4"
check "it says it did not start anything" grep -q "not started" /tmp/out.log
bash /tmp/w2/install-mac.sh --plain --theme all --only wallpaper --uninstall >/tmp/out.log 2>&1
check_not "player removed by uninstall" test -e "$HOME/Library/Application Support/hyper-themes/live/hyper-wallpaper"
check_not "loops removed by uninstall" test -e "$HOME/Library/Application Support/hyper-themes/live/hyper-black/01-one.mp4"

echo
echo "passed: $PASS, failed: $FAIL"
[ $FAIL -eq 0 ]
