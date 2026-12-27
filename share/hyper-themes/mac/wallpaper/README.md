# Desktop video on a Mac

**Not run on a Mac.** Everything here was written on Linux. `bash -n` and shellcheck pass
on the two scripts, the plist template parses, the Swift file was syntax-checked with
`swiftc -parse` on Linux (which does not resolve AppKit or AVFoundation), and every API
was looked up in Apple's documentation. Nothing was compiled or run against macOS.

Files: `HyperWallpaper.swift` (the player), `build.sh`, `wallpaper-ctl.sh`,
`com.hyper-themes.wallpaper.plist.template`.

```bash
xcode-select --install                    # once, if swiftc is missing
./build.sh ~/.local/hyper                 # -> ~/.local/hyper/hyper-wallpaper
~/.local/hyper/hyper-wallpaper LOOP.mp4   # try it, Ctrl-C quits
./wallpaper-ctl.sh start ~/.local/hyper/hyper-wallpaper /abs/path/LOOP.mp4
./wallpaper-ctl.sh stop                   # off for this session
./wallpaper-ctl.sh remove                 # off and the agent file deleted
```

The player puts one window per screen just above the system wallpaper and below the
desktop icons, on every Space, ignoring the mouse; it is muted, pauses while the screens
sleep and in Low Power Mode, and does not touch the Desktop and Screen Saver setting.
Options: `--fit` (letterbox instead of fill), `--pause-when-covered` (off by default: it
relies on window occlusion reports for a desktop-level window, which are unverified),
`--play-on-battery-saver`.

First things to check on a real Mac: the build compiles; the video sits behind the icons
and not over them; it follows you across Spaces and appears on a second display;
pausing on screen sleep and Low Power Mode; Activity Monitor shows low CPU for a 4K H.264
loop (decoding is shared by all screens).
