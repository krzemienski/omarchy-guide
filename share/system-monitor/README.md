# System Monitor for Omarchy

CPU, memory, network and more in Omarchy's bar, in the way of the GNOME extension
[system-monitor-applet](https://github.com/paradoxxxzero/gnome-shell-system-monitor-applet), with the deeper view of iStat Menus for the Mac.
Written from scratch; it contains no code of either.

## Use

- **Rest the pointer** on a number: its card opens. Move along the bar and the card follows. Move away and it closes.
- **Click**: the card stays open until you click elsewhere. **Right click**: btop.
- The icons at the top of the card go to the other sections. The buttons under a graph choose 4 minutes, 1 hour or 24 hours.

| Section | Shows |
|---|---|
| Processor | user, system and other shares, every core, load, frequency, temperature, busiest programs |
| Memory | used, cache, available, waiting for memory, swap, largest programs |
| Network | speed, totals, every connection with its addresses (click to copy), signal, your programs online |
| Disks | reading and writing, free space of every volume, your programs using the disk |
| Graphics | load, memory, temperature, power, frequency |
| Sensors | every temperature, fan, voltage, current and power the machine reports |
| Battery | level, time left, power, health, charge cycles, and wireless devices |

## Install

```bash
./install.sh              # install or update
./install.sh --uninstall  # remove
```

## Settings

```bash
omarchy bar set gnomeways.system-monitor items '["cpu","memory","network","temperature"]' --json
omarchy bar set gnomeways.system-monitor style digits
omarchy bar set gnomeways.system-monitor alerts '{"cpu":90,"temperature":95,"disk":90}' --json
omarchy bar move gnomeways.system-monitor --section left
```

| Key | Values |
|---|---|
| `items` | any of `cpu memory swap network disk gpu temperature fan frequency battery`, in order. One the machine lacks stays hidden. All ten with graphs are too wide for a 1920 pixel screen; use `style digits` then. |
| `style` | `both` (default), `graph`, `digits` |
| `interval` | seconds between two looks, 1 to 30 (2) |
| `hover` | `false`: only a click opens the card. `hoverDelay`: milliseconds (250) |
| `bits` | `true`: network speed in bits |
| `fahrenheit` | `true` |
| `alerts` | a notification when `cpu`, `memory`, `temperature` or `disk` passes your limit. Off until you set one. |

## Good to know

- **Cost**: about 0.6 % of one core with the card closed and 3 % while it is open, measured on a 16-thread laptop. Programs are only counted while a card is open.
- **Privacy**: nothing goes online, with one exception: *Public address* asks api.ipify.org when you click it.
- **Memory of a program** is the memory it has for itself, without what it shares.
- **Programs online** counts TCP connections of your own programs. Linux keeps no such count for UDP, so video calls and HTTP/3 are missing there; the totals include them.
- **History** starts again when the shell does.
- A sleeping second graphics card is left asleep. NVIDIA and AMD show load; Intel shows its frequency only.
- Not here, because it needs administrator rights: S.M.A.R.T. health and setting fan speeds.
