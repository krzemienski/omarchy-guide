# Checklist on a real Mac

About 15 minutes, on a Mac with an Apple chip and macOS 27. What a test machine cannot show is here: keys, looks, a second display, sleep, battery. Note what fails, with the row's name.

First write down three things to compare at the end: your accent colour, your desktop picture and your default browser.

## Install

- [ ] The commands of the [README](../README.md#on-a-mac) work as written, and no video was downloaded.
- [ ] `./setup.sh --dry-run` goes through every part but `ai`, and changes nothing.
- [ ] `./setup.sh` ends without a line that says FAILED.
- [ ] Each permission is announced before macOS asks for it.
- [ ] After the permissions and a new login, `./setup.sh --check` finds nothing missing.

## Three keys first

If one of these fails, stop: the design of the keys has to change.

- [ ] Cmd+Space shows the app switcher, and it stays while Cmd is held.
- [ ] Home in a text goes to the start of the line, and does not tile the window.
- [ ] Cmd+Shift+Right takes the window along to the next Space.

## Every key

- [ ] Each row of the [table](mac.md#keys), once.
- [ ] Cmd+Up in Finder still opens the parent folder.
- [ ] A tap on Cmd opens Mission Control, and Cmd+click on a link does not.
- [ ] Fn+Left on the MacBook's own keyboard goes to the start of the line.
- [ ] Three fingers sideways and up.

## Looks

- [ ] `./setup.sh themes --theme hyper-ember`: accent, highlight and folders turn orange. Which of them needed a new login?
- [ ] Ghostty changes at once, with its moving background.
- [ ] Terminal opens in the theme; iTerm2 lists the profile.
- [ ] Claude Code and Oh My Pi are in the theme.
- [ ] The menu bar shows the weekday, a 12-hour clock, the battery in percent, five cities and the readings of Stats in the theme's colours.

## The moving wallpaper

- [ ] It plays behind the icons, and clicks on the desktop work.
- [ ] It is there on every Space, and on a second display.
- [ ] It goes on after sleep and wake, and after the screen was locked.
- [ ] On battery it stands still; back on power it moves.
- [ ] Under a full-screen app it pauses. To see why it pauses, start the player by hand with `--status`; its [README](../share/hyper-themes/mac/wallpaper/README.md) says how.
- [ ] Mission Control looks right.
- [ ] Activity Monitor: how much processor does `hyper-wallpaper` use while it plays?

## Agents, AI, dictation

- [ ] One question through your router from Claude Code, Oh My Pi and OpenCode, and `omniroute models`.
- [ ] `./setup.sh ai`, then `claude-local` answers. How much memory is in use with the model loaded?
- [ ] Ctrl+D held dictates, after the two keys are set in Superwhisper.
- [ ] Chrome is the default browser after the dialog.

## Out again

- [ ] `./setup.sh --remove all` ends without FAILED and names what stays.
- [ ] The accent colour and the picture on the Space in view are the earlier ones.
- [ ] Your own Karabiner rules and your `~/.zshrc` are as they were.
