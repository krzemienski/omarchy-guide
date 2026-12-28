#!/usr/bin/env python3
"""Build the interactive guide: one page made from the files of this repository, so it cannot drift from them.

  python3 guide/build.py [--media DIR] [--out guide/index.html] [--site DIR]

--site also writes the page as a website of its own, which guide/publish-pages.sh puts on GitHub Pages.

DIR holds the small loops THEME.SCENE.mp4 (guide/media.sh makes them). Without it the page shows no moving pictures.
"""
import argparse, base64, html, json, re, tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ORDER = "hyper-black hyper-ember hyper-phosphor hyper-violet hyper-cobalt hyper-gold hyper-crimson hyper-ice hyper-mono hyper-lagoon".split()
REPO = "https://github.com/krzemienski/omarchy-guide"


def rows(path):
    """The lines of one list, without comments."""
    out = []
    for line in (ROOT / "setup/lists" / path).read_text().splitlines():
        line = re.sub(r"\s+#.*", "", line)
        if line.strip() and not line.startswith("#"):
            out.append(line.split("\t"))
    return out


def names(path):
    return [r[0] for r in rows(path)]


def inline(text):
    """The Markdown this repository uses inside a line."""
    text = html.escape(text, quote=False)
    text = re.sub(r"`([^`]+)`", r"<code>\1</code>", text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", text)

    def link(m):
        to = m[2]
        if not to.startswith("http"):
            to = REPO + "/blob/main/" + ("docs/parts.md" + to if to[0] == "#" else re.sub(r"^\.\./", "", to) if to.startswith("../") else "docs/" + to)
        return f'<a href="{html.escape(to)}">{m[1]}</a>'

    return re.sub(r"\[([^\]]+)\]\(([^)]+)\)", link, text)


def block(md):
    out, code, items = [], None, []

    def flush():
        if items:
            out.append("<ul>" + "".join(f"<li>{i}</li>" for i in items) + "</ul>")
            items.clear()

    for line in md.strip().splitlines():
        if line.strip().startswith("```"):
            if code is None:
                flush(); code = []
            else:
                out.append("<pre>" + html.escape("\n".join(code)) + "</pre>"); code = None
        elif code is not None:
            code.append(line.strip())
        elif line.startswith("- "):
            items.append(inline(line[2:]))
        elif line.strip():
            flush(); out.append(f"<p>{inline(line.strip())}</p>")
    flush()
    return "".join(out)


def parts():
    order = re.search(r"^all_parts=\((.*)\)", (ROOT / "setup/lib.sh").read_text(), re.M)[1].split()
    text = (ROOT / "docs/parts.md").read_text()
    prose = dict(re.findall(r"^## (\S+)\n(.*?)(?=^## |\Z)", text, re.M | re.S))
    pieces = re.findall(r"^\| `(\w+)` \| (.+?) \|$", (ROOT / "gnome-ways/README.md").read_text(), re.M)
    contents = {
        "packages": [[t, names(f"packages/{f}")] for t, f in (("Command line", "cli"), ("Containers and clouds", "containers-cloud"), ("Languages", "languages"), ("Editors and terminals", "editors"))],
        "tools": [["Language versions", names("tools/runtimes")], ["Python tools", names("tools/python")], ["Node tools", names("tools/node")], ["Checked GitHub releases", [f"{r[0]} {r[1]}" for r in rows("tools/binaries")]], ["Rust and Go", ["Rust stable", "Rust 1.88.0", "protoc-gen-go", "protoc-gen-go-grpc"]]],
        "shell": [["Packages", names("packages/shell")], ["Settings", ["oh-my-zsh", "powerlevel10k", "Ghostty as the terminal", "text size 14", "tmux with Ctrl+A", "git-lfs"]]],
        "desktop": [["Pieces", [f"{n}: {re.sub(r'[*`]', '', t)}" for n, t in pieces]]],
        "bar": [["Clocks", [c["label"] if isinstance(c, dict) and "label" in c else c.get("name", "") if isinstance(c, dict) else str(c) for c in json.loads((ROOT / "setup/files/omarchy/cities.json").read_text())]]],
        "monitor": [["In the bar", "processor memory swap network disk graphics temperature fan frequency battery".split()]],
        "themes": [["Themes", ORDER]],
        "ai": [["Packages", names("packages/nvidia-ai") + names("packages/python-ai")], ["Models", [f"{r[0]} ({r[1]})" for r in rows("ollama-models.tsv")]], ["Commands", ["claude-local", "omp-local", "vexor"]]],
        "agents": [["Agents", names("packages/agents")], ["Claude Code plugins", [n.split("@")[0] for n in names("claude-plugins")]]],
        "library": [["Themes", names("community-themes.tsv")]],
    }
    out = []
    for name in order:
        src = (ROOT / f"setup/parts/{name}.sh").read_text()
        out.append({"id": name, "about": re.search(r'^about="(.*)"', src, re.M)[1], "rec": "recommended=yes" in src,
                    "prose": block(prose[name]), "contents": contents.get(name, [])})
    return out


def shortcuts():
    out = []
    for line in (ROOT / "gnome-ways/SHORTCUTS.md").read_text().splitlines():
        cells = [c.strip() for c in line.strip("|").split("|")]
        if line.startswith("| ") and len(cells) >= 6 and cells[0] != "Action":
            action, gnome, before, now, piece = cells[:5]
            press = before if now == "unchanged" else now
            if piece == "touchpad" or action == "Super+Tab":  # here the first column is the gesture or the key itself
                does = before if gnome == "none" or action == "Super+Tab" else gnome
                out.append([does[0].upper() + does[1:], action, piece or "Omarchy's own", "nothing" if gnome == "none" else gnome if does != gnome else "the same"])
                continue
            out.append([action, gnome if press == "same" else press, piece or "Omarchy's own", gnome])
    return out


def mac_keys():
    table = (ROOT / "docs/mac.md").read_text().split("\n## Keys\n")[1].split("\n## ")[0]
    cells = [[c.strip() for c in line.strip("|").split("|")] for line in table.splitlines() if line.startswith("| ")]
    return [[does[0].upper() + does[1:], press, tool, omarchy] for press, does, omarchy, tool in cells[1:]]


def mac_clone():
    blocks = (ROOT / "README.md").read_text().split("```bash\n")[1:]
    return next(b for b in blocks if "--filter=blob:none" in b).split("```")[0].strip()


def themes(media):
    out = []
    listed = (ROOT / "docs/themes.md").read_text()
    for name in ORDER:
        file = ROOT / f"share/hyper-themes/palettes/{name}.toml"
        p = tomllib.loads(file.read_text())
        c = p["colors"]
        section = re.search(rf"^## {name}\n(.*?)(?=^## |\Z)", listed, re.M | re.S)[1]
        told = {n: (t, d) for n, t, d in re.findall(r"\*\*(\d+)\. ([^*]+?)\.\*\* ([^|]+?) \|", section)}
        base = ROOT / ("share/hyper-black/backgrounds/loops" if name == "hyper-black" else f"share/hyper-themes/backgrounds/{name}/loops")
        scenes = []
        for loop in sorted(base.glob("*.mp4")):
            title, said = told[str(int(loop.stem[:2]))]
            small = media / f"{name}.{loop.name}" if media else None
            scenes.append([title, said, "data:video/mp4;base64," + base64.b64encode(small.read_bytes()).decode() if small else ""])
        out.append({"id": name, "about": p["about"], "a": c["accent"], "b": p["second"], "text": p["text"], "fg": c["foreground"], "muted": c["muted"],
                    "panel": c["lighter_background"], "ansi": [c[k] for k in "red orange yellow green cyan blue magenta".split()], "scenes": scenes})
    return out


def after():
    text = (ROOT / "docs/after-setup.md").read_text()
    return [[inline(a), inline(b)] for a, b in re.findall(r"^\| ([^|]+?) \| ([^|]+?) \|$", text, re.M) if a not in ("What", "---")]


HEAD = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="description" content="Drive a small Omarchy desktop with GNOME-style shortcuts, try ten animated black themes, look into every part of the setup and copy your install command.">
<meta property="og:title" content="Omarchy setup guide">
<meta property="og:description" content="One script that turns a fresh Omarchy 4 into a whole desktop. Try it in the browser first.">
<meta property="og:image" content="https://krzemienski.github.io/omarchy-guide/preview.png">
<meta property="og:type" content="website">
<meta name="twitter:card" content="summary_large_image">
<link rel="icon" href="data:image/svg+xml,%3Csvg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 16 16'%3E%3Cpath fill='%23000' d='M0 0h16v16H0z'/%3E%3Cpath fill='%23f81ce5' d='M2 3h5v10H2z'/%3E%3Cpath fill='%23ff8a3d' d='M9 3h5v10H9z'/%3E%3C/svg%3E">
<style>body { margin: 0; } img { max-width: 100%; } [hidden] { display: none !important; }</style>
"""


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--media", type=Path)
    ap.add_argument("--out", type=Path, default=ROOT / "guide/index.html")
    ap.add_argument("--site", type=Path)
    a = ap.parse_args()
    pic = lambda n: "data:image/jpeg;base64," + base64.b64encode((ROOT / "docs/images" / n).read_bytes()).decode()
    data = {"parts": parts(), "keys": shortcuts(), "mac": mac_keys(), "macClone": mac_clone(), "themes": themes(a.media), "after": after(), "repo": REPO}
    page = (ROOT / "guide/template.html").read_text()
    page = page.replace("@@OVERVIEW@@", pic("overview.jpg")).replace("@@MONITOR@@", pic("monitor.jpg"))
    page = page.replace("@@DATA@@", json.dumps(data, ensure_ascii=False).replace("<", "\\u003c"))
    a.out.write_text(page)
    if a.site:  # claude.ai wraps the page itself; a website needs the whole document
        a.site.mkdir(parents=True, exist_ok=True)
        top, body = page.split("</style>", 1)
        (a.site / "index.html").write_text(HEAD + top + "</style>\n</head>\n<body>" + body + "</body>\n</html>\n")
        (a.site / "preview.png").write_bytes((ROOT / "share/hyper-themes/previews/hyper-black.png").read_bytes())
        (a.site / ".nojekyll").touch()
    print(f"{a.out}: {len(page) / 1e6:.1f} MB, {len(data['parts'])} parts, {len(data['keys'])} shortcuts and {len(data['mac'])} for a Mac, {sum(len(t['scenes']) for t in data['themes'])} scenes")


main()
