#!/usr/bin/env python3
"""List the text pairs of every Hyper theme that fall below 4.5:1 (WCAG AA for body text).

Pairs checked: terminal text and ANSI colours on the background, selection text, Oh My Pi
text roles on the colours they sit on, and every VS Code foreground with its own background,
plus the editor's syntax colours on the editor background. Colours with transparency are skipped.

Usage: contrast.py [--min 4.5] [--theme NAME] [--summary]
"""
import argparse
import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import generate as g  # noqa: E402


def opaque(v):
    return isinstance(v, str) and v.startswith("#") and len(v) == 7


def pairs(p: g.Palette):
    out = []  # (area, label, fg, bg)
    bg = p.c["background"]
    a = g.ansi(p)
    out.append(("terminal", "text", p.text, bg))
    out.append(("terminal", "cursor", p.cursor, bg))
    out.append(("terminal", "selection text", p.text, p.c["selection"]))
    for i, v in enumerate(a):
        if i:
            out.append(("terminal", f"ansi {i}", v, bg))
    out.append(("terminal", "dark_foreground", p.c["dark_foreground"], bg))
    omp = g.omp_theme(p)
    var = omp["vars"]
    roles = omp["colors"]
    for role, ref in roles.items():
        fg = var[ref]
        if role.endswith("Bg") or role in ("selectedBg",):
            continue
        sit = {"toolTitle": ["panelPending", "panelSuccess", "panelError"],
               "toolOutput": ["panelPending", "panelSuccess", "panelError"],
               "toolDiffAdded": ["panelSuccess"], "toolDiffRemoved": ["panelError"]}
        if role.startswith("statusLine") or role.startswith("custom") or role.startswith("userMessage"):
            backs = ["panel"]
        elif role in sit:
            backs = sit[role]
        elif role.startswith(("border", "mdQuoteBorder", "mdHr", "mdCodeBlockBorder", "thinkingOff")):
            continue  # lines, not text
        else:
            backs = ["background"]
        for b in backs:
            out.append(("omp", f"{role} on {b}", fg, var[b]))
    theme = g.vscode_theme(p)
    cols = theme["colors"]
    ebg = cols.get("editor.background", bg)
    for k, v in cols.items():
        if k.lower().endswith("foreground") and opaque(v):
            stem = k[: -len("foreground")]
            bk = stem + ("Background" if k.endswith("Foreground") else "background")
            if opaque(cols.get(bk)):
                out.append(("vscode", k, v, cols[bk]))
    for k, v in theme["semanticTokenColors"].items():
        fg = v["foreground"] if isinstance(v, dict) else v
        if opaque(fg):
            out.append(("vscode", f"semantic {k}", fg, ebg))
    for tok in theme["tokenColors"]:
        fg = tok.get("settings", {}).get("foreground")
        if opaque(fg):
            scope = tok.get("scope", tok.get("name", "?"))
            scope = scope[0] if isinstance(scope, list) else scope
            out.append(("vscode", f"token {scope}", fg, ebg))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--min", type=float, default=4.5)
    ap.add_argument("--theme")
    ap.add_argument("--summary", action="store_true", help="only count per theme and area")
    args = ap.parse_args()
    total = 0
    for p in g.load_palettes(g.SHARE):
        if args.theme and p.name != args.theme:
            continue
        low = []
        seen = set()
        for area, label, fg, bg in pairs(p):
            if "progress" in label:
                continue  # a progress bar, not text
            r = g.contrast(fg, bg)
            key = (area, fg.upper(), bg.upper())
            if r < args.min and key not in seen:
                seen.add(key)
                low.append((area, label, fg.upper(), bg.upper(), r))
        total += len(low)
        counts = {}
        for item in low:
            counts[item[0]] = counts.get(item[0], 0) + 1
        print(f"== {p.name}: {len(low)} pairs below {args.min}:1  {counts}")
        if not args.summary:
            for area, label, fg, bg, r in sorted(low, key=lambda x: x[4]):
                print(f"   {r:5.2f}  {area:8} {label:42} {fg} on {bg}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
