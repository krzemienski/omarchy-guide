# Desktop video on a Mac

A small player that shows a looping video as the desktop picture, on every display and every Space, under the icons.
`./setup.sh themes` and `install-mac.sh --live-wallpaper --activate` build it on your Mac and start it at every login.

Files: `HyperWallpaper.swift` (the player), `build.sh`, `wallpaper-ctl.sh`, `com.hyper-themes.wallpaper.plist.template`,
and `window-check.swift`, which only the tests on GitHub use.

```bash
./build.sh ~/.local/hyper                 # -> ~/.local/hyper/hyper-wallpaper (needs Apple's Command Line Tools)
~/.local/hyper/hyper-wallpaper LOOP.mp4   # try it, Ctrl-C quits
./wallpaper-ctl.sh start ~/.local/hyper/hyper-wallpaper /abs/path/LOOP.mp4
./wallpaper-ctl.sh status                 # playing, ended, or not there
./wallpaper-ctl.sh stop                   # off for this session
./wallpaper-ctl.sh remove                 # off and the login item deleted
```

It is silent, takes no clicks and never keeps the display awake. It pauses while the displays or the Mac sleep, while the
screen is locked, for another user, in Low Power Mode, on battery, and under a window that covers a whole display.
`--play-on-battery` and `--play-when-covered` switch two of these off, `--fit` shows the whole picture instead of filling
the display, and `--status` prints once a second what it does and why it pauses.

The lock screen and Mission Control's small pictures show the still, because macOS lets no window in there.

What has been tried: it type-checks on Linux against stand-ins for Apple's classes, and its scripts run there against a
stand-in for launchd. `tests/test-on-mac.sh` builds it on GitHub's macOS 27 and plays it there on one display. How it looks, on a second display, after sleep and on battery, is on the
[checklist for a real Mac](../../../../docs/mac-checklist.md).
