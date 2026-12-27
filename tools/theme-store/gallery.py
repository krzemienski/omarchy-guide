#!/usr/bin/env python3
"""Write docs/themes.md of the main repository: every theme with its desktop and all its moving backgrounds.

  gallery.py REPO [--check]     paths point into REPO/share, so nothing is copied twice
"""
import argparse
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE), str(HERE.parent / "hyper-themes"), str(HERE.parent / "hyper-anim")]
import generate as g  # noqa: E402
from build import scenes  # noqa: E402


def page() -> str:
    pals = g.load_palettes(g.SHARE)
    out = ["# The ten Hyper themes", "",
           "Every picture of a background below moves: it is the whole 20 second loop, made small. The real ones are 4K",
           "videos. Scene 1 is what you get when you switch to the theme; `omarchy theme bg next` shows the next one.", "",
           " · ".join(f"[{p.title}](#{p.name})" for p in pals), ""]
    for p in pals:
        loops = scenes(p.name)
        out += [f"## {p.name}", "",
                f"{p.about}. Main colour `{p.c['accent']}`, second colour `{p.second}`.", "",
                "```bash", f"./install.sh themes --theme {p.name}", "```", "",
                f"![{p.title} on an Omarchy desktop](../share/hyper-themes/previews/{p.name}.png)", ""]
        width = 2 if len(loops) > 3 else 3
        vids = "hyper-black/backgrounds/loops" if p.name == "hyper-black" else f"hyper-themes/backgrounds/{p.name}/loops"
        for i in range(0, len(loops), width):
            row = loops[i:i + width]
            out += ["| " + " | ".join(f"[![{lp.title}](../share/hyper-themes/media/{p.name}/{lp.stem}.webp)](../share/{vids}/{lp.stem}.mp4)" for lp in row) + " |",
                    "|" + "---|" * len(row),
                    "| " + " | ".join(f"**{lp.num}. {lp.title[0].upper() + lp.title[1:]}.** {lp.blurb}" for lp in row) + " |", ""]
    out += ["Click a background for the full video.", ""]
    return "\n".join(out)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("repo", type=Path)
    ap.add_argument("--check", action="store_true", help="write nothing; fail when the page is out of date or a file is missing")
    a = ap.parse_args()
    dest, text = a.repo / "docs" / "themes.md", page()
    import re
    gone = [m for m in re.findall(r"\]\((\.\./[^)#]+)\)", text) if not (dest.parent / m).is_file()]
    if gone:
        print("missing:", *gone, sep="\n  ")
        return 1
    if a.check:
        same = dest.is_file() and dest.read_text(encoding="utf-8") == text
        print("docs/themes.md is", "up to date" if same else "out of date")
        return 0 if same else 1
    dest.write_text(text, encoding="utf-8")
    print("wrote", dest)
    return 0


if __name__ == "__main__":
    sys.exit(main())
