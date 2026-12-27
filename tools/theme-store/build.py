#!/usr/bin/env python3
"""Make one git repository per Hyper theme, ready for the Omarchy theme store (themes.omarchy.org).

  build.py --owner GITHUB-LOGIN [--out ~/hyper-theme-store] [--email ADDRESS] [NAME...]

Each repository is named omarchy-NAME-theme and holds what the store asks for at its root:
colors.toml, preview.png (a screenshot of a desktop using the theme), backgrounds/ with
backgrounds/loops/, README.md and LICENSE. extras/ holds the matching Ghostty, Oh My Pi and
Claude Code files, media/ the moving pictures of the README. Everything comes from share/.
Running it again commits only what changed. Nothing is uploaded; publish.sh does that.
"""
from __future__ import annotations

import argparse
import filecmp
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path[:0] = [str(HERE.parent / "hyper-themes"), str(HERE.parent / "hyper-anim")]
import generate as g  # noqa: E402

README = """# {title} for Omarchy

{about}, with {count} moving backgrounds. One of the ten Hyper themes.

![{title} on an Omarchy desktop](preview.png)

## Install

```bash
omarchy theme install {url}
```

It switches to the theme at once. `omarchy theme bg next` shows the next background.

## The backgrounds

{gallery}

Each is a 4K loop of 20 seconds, 24 frames a second, with no visible seam. The video stops while a window is full screen; the first frame is also there as a still picture.

## Colours

| | |
|---|---|
| Background | `{background}` |
| Text | `{text}` |
| Main colour | `{accent}` |
| Second colour | `{second}` |

Every text colour has a contrast of at least 4.5:1 on the background.

## Extras: Claude Code, Oh My Pi and Ghostty

Omarchy colours its own apps. These files are for using the theme elsewhere, or for keeping it in one app when you change Omarchy's theme. Omarchy keeps the whole repository in `~/.config/omarchy/themes/{name}` when you install it with the address above; if you installed it by name, clone the repository to get them.

```bash
cd ~/.config/omarchy/themes/{name}/extras

# Claude Code: then choose it with /theme
mkdir -p ~/.claude/themes && cp claude/{name}.json ~/.claude/themes/

# Oh My Pi
mkdir -p ~/.omp/agent/themes && cp omp/{name}.json ~/.omp/agent/themes/
omp config set theme.dark {name}

# Ghostty, with a dim moving glow behind the text: then put "theme = {name}" in ~/.config/ghostty/config
mkdir -p ~/.config/ghostty/themes ~/.config/ghostty/shaders
cp ghostty/{name} ~/.config/ghostty/themes/ && cp ghostty/{name}.glsl ~/.config/ghostty/shaders/
```

For Ghostty without the glow, leave out the last line of the theme file (`custom-shader`).

## License

MIT, see [LICENSE](LICENSE). The backgrounds are drawn by code written for these themes; no photographs or artwork of others are in them.{credit}
"""
CREDIT = (" The colours follow the defaults of the Hyper terminal 3.4.1 (MIT, Vercel) and Hyper Term Black"
          " (`hsnazar.hyper-term-theme`, MIT, HasseNasse). Not affiliated with Vercel or the Hyper project.")


def scenes(name: str) -> list:
    """The theme's scenes, read without starting the renderer."""
    from loops import LOOPS, THEME_LOOPS
    return list(LOOPS if name == "hyper-black" else THEME_LOOPS[name])


def gallery(name: str) -> str:
    items = [(lp, f"media/{lp.stem}.webp") for lp in scenes(name)]
    per_row = 2 if len(items) > 3 else 3
    out = []
    for i in range(0, len(items), per_row):
        row = items[i:i + per_row]
        head = "| " + " | ".join(f"![{lp.title}]({src})" for lp, src in row) + " |"
        text = "| " + " | ".join(f"**{lp.title[0].upper() + lp.title[1:]}.** {lp.blurb}" for lp, _ in row) + " |"
        out += [head, "|" + "---|" * len(row), text, ""]
    return "\n".join(out).rstrip()


def wanted(p: g.Palette, owner: str) -> dict[str, Path | str]:
    share, name = g.SHARE, p.name
    pics = g.still_dir(share, name)
    files: dict[str, Path | str] = {
        "colors.toml": share / "omarchy" / name / "colors.toml",
        "preview.png": share / "previews" / f"{name}.png",
        "LICENSE": share.parent / "hyper-black" / "LICENSE",
        f"extras/claude/{name}.json": share / "claude" / f"{name}.json",
        f"extras/omp/{name}.json": share / "omp" / f"{name}.json",
        f"extras/ghostty/{name}": share / "ghostty" / "themes" / name,
        f"extras/ghostty/{name}.glsl": share / "ghostty" / "shaders" / f"{name}.glsl",
    }
    if name == "hyper-black":  # the credit stands apart from the licence, so that GitHub recognises it
        files["NOTICE"] = share.parent / "hyper-black" / "NOTICE"
    loops = scenes(name)
    for lp in loops:
        still = next((s for s in (pics / f"{lp.stem}.png", pics / f"{lp.stem}.jpg") if s.is_file()), pics / f"{lp.stem}.png")
        files[f"backgrounds/{still.name}"] = still
        files[f"backgrounds/loops/{lp.stem}.mp4"] = pics / "loops" / f"{lp.stem}.mp4"
        files[f"media/{lp.stem}.webp"] = share / "media" / name / f"{lp.stem}.webp"
    files["README.md"] = README.format(
        title=p.title, about=p.about, name=name, count={3: "three", 10: "ten"}[len(loops)],
        url=f"https://github.com/{owner}/omarchy-{name}-theme", gallery=gallery(name),
        background=p.c["background"], text=p.text, accent=p.c["accent"], second=p.second,
        credit=CREDIT if name == "hyper-black" else "")
    return files


def git(repo: Path, *args: str) -> str:
    return subprocess.run(["git", "-C", str(repo), *args], check=True, capture_output=True, text=True).stdout


def build(p: g.Palette, out: Path, owner: str, email: str) -> str:
    files = wanted(p, owner)
    missing = [str(f) for f in files.values() if isinstance(f, Path) and not f.is_file()]
    if missing:
        sys.exit(f"{p.name}: missing\n  " + "\n  ".join(missing))
    repo = out / f"omarchy-{p.name}-theme"
    if not (repo / ".git").is_dir():
        if repo.is_dir() and any(repo.iterdir()):
            sys.exit(f"{repo} holds files but is no repository of this tool; move it away first")
        repo.mkdir(parents=True, exist_ok=True)
        git(repo, "init", "-q", "-b", "main")
    elif git(repo, "status", "--porcelain").strip():
        sys.exit(f"{repo} has changes that are not committed; commit or remove them first")
    git(repo, "config", "user.name", owner)
    git(repo, "config", "user.email", email)
    for old in repo.rglob("*"):
        rel = old.relative_to(repo)
        if rel.parts[0] != ".git" and old.is_file() and str(rel) not in files:
            old.unlink()
    for rel, src in files.items():
        dest = repo / rel
        dest.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(src, str):
            dest.write_text(src, encoding="utf-8")
        elif not dest.is_file() or not filecmp.cmp(src, dest, shallow=False):
            shutil.copyfile(src, dest)
    git(repo, "add", "-A")
    first = subprocess.run(["git", "-C", str(repo), "rev-parse", "-q", "--verify", "HEAD"], capture_output=True).returncode
    if git(repo, "status", "--porcelain").strip():
        git(repo, "commit", "-q", "-m", f"feat: {p.title} for Omarchy" if first else "feat: update the theme")
    size = sum(f.stat().st_size for f in repo.rglob("*") if f.is_file() and ".git" not in f.relative_to(repo).parts)
    return f"{repo.name}: {len(files)} files, {size / 1e6:.0f} MB"


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--owner", required=True, help="the GitHub login the repositories will live under")
    ap.add_argument("--email", help="address on the commits (default: OWNER@users.noreply.github.com)")
    ap.add_argument("--out", type=Path, default=Path.home() / "hyper-theme-store")
    ap.add_argument("names", nargs="*", metavar="NAME")
    a = ap.parse_args()
    for p in g.load_palettes(g.SHARE):
        if not a.names or p.name in a.names:
            print(build(p, a.out, a.owner, a.email or f"{a.owner}@users.noreply.github.com"), flush=True)


if __name__ == "__main__":
    main()
