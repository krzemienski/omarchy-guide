#!/usr/bin/env python3
"""Compare the colours of a Ghostty theme file with what `ghostty +show-config` reports.

Usage: ghostty_colours.py THEME_FILE SHOW_CONFIG_OUTPUT
Exits 1 and prints the differences when a colour is missing or different. Hex case is ignored
(Ghostty prints lower case). A colour Ghostty does not print is accepted
only when it equals Ghostty's default.
"""
import sys

# `ghostty +show-config` leaves out values that equal Ghostty's own default.
DEFAULTS = {"foreground": "#ffffff"}
KEYS = ("background", "foreground", "cursor-color", "cursor-text", "selection-background", "selection-foreground")


def read(path):
    colours = {}
    for line in open(path, encoding="utf-8"):
        if " = " not in line:
            continue
        key, value = line.strip().split(" = ", 1)
        if key in KEYS:
            colours[key] = value.lower()
        elif key == "palette":
            index, colour = value.split("=", 1)
            if int(index) < 16:
                colours[f"palette {int(index)}"] = colour.lower()
    return colours


def main():
    want, got = read(sys.argv[1]), read(sys.argv[2])
    if len(want) != len(KEYS) + 16:
        print(f"theme file has {len(want)} colours, expected {len(KEYS) + 16}")
        return 1
    wrong = {k: (v, got.get(k)) for k, v in want.items() if got.get(k, DEFAULTS.get(k)) != v}
    for k, (w, g) in wrong.items():
        print(f"{k}: file {w}, ghostty {g}")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
