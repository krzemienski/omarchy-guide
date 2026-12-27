"""Render a hyper-black preview image from the agents' own output, for posting.

Captures, each in a throwaway HOME and without any prompt (so no API credits):
  * Oh My Pi: `omp gallery` composer and apply_patch tool cards, drawn with the kit's OMP theme
  * pi: the start screen with the kit's pi theme
  * Codex: a code sample painted by syntect (through bat) with the kit's .tmTheme
then turns the ANSI into an HTML page and screenshots it in headless Chrome
(`omarchy agent look page`), which opens no window.

Usage: python3 -I preview.py [--kit DIR] [--html FILE] [--png FILE]
"""

from __future__ import annotations

import argparse
import html
import re
import shutil
import subprocess
import sys
import tempfile
import unicodedata
from pathlib import Path

TOOL_DIR = Path(__file__).resolve().parent
GUIDE = TOOL_DIR.parent.parent
DEFAULT_KIT = GUIDE / "share/hyper-black/agents"
DEFAULT_HTML = TOOL_DIR / "out/preview.html"
DEFAULT_PNG = DEFAULT_KIT / "previews/hyper-black-agents.png"
THEME = "hyper-black"
PI_COLS, PI_ROWS = 90, 26
# The hyper-black terminal palette, for ANSI 0-15 and the terminal's default colors.
ANSI16 = [
    "#000000", "#EB271D", "#1DC121", "#C7C329", "#3E70FC", "#C839C5", "#20C5C6", "#C7C7C7",
    "#7A7A7A", "#FD6F6B", "#67F86F", "#FFFA72", "#6A76FB", "#FD7CFC", "#68FDFE", "#FFFFFF",
]
DEFAULT_FG, DEFAULT_BG = "#FFFFFF", "#000000"
SWATCHES = [
    ("accent", "#F81CE5"), ("red", "#EB271D"), ("orange", "#FF8A3D"), ("green", "#1DC121"),
    ("yellow", "#C7C329"), ("cyan", "#20C5C6"), ("blue", "#3E70FC"), ("magenta", "#C839C5"),
]
CODE_SAMPLE = """// hyper-black: Hyper's palette, Hyper Term Black's syntax colors
import { readFile } from "node:fs/promises";

interface Theme { name: string; accent: `#${string}`; }

export async function loadTheme(path: string): Promise<Theme> {
  const raw = await readFile(path, "utf8");
  const theme = JSON.parse(raw) as Theme;
  if (!/^#[0-9a-f]{6}$/i.test(theme.accent)) throw new Error("bad accent");
  return { ...theme, name: theme.name ?? "hyper-black" }; // 6.29:1 on black
}
"""

SGR = re.compile(r"\x1b\[([0-9;:]*)m")
NON_SGR = re.compile(
    r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)"  # OSC
    r"|\x1b[P_^][^\x1b]*\x1b\\"  # DCS, APC, PM
    r"|\x1b\[[0-9;:?<>=]*[ -/]*[@-~]"  # other CSI
    r"|\x1b[()][A-Za-z0-9]|\x1b[=>78DEHMc]"
)


def xterm256(n: int) -> str:
    if n < 16:
        return ANSI16[n]
    if n < 232:
        n -= 16
        steps = [0, 95, 135, 175, 215, 255]
        return "#%02X%02X%02X" % (steps[n // 36], steps[(n // 6) % 6], steps[n % 6])
    gray = 8 + 10 * (n - 232)
    return "#%02X%02X%02X" % (gray, gray, gray)


class AnsiState:
    def __init__(self) -> None:
        self.reset()

    def reset(self) -> None:
        self.fg: str | None = None
        self.bg: str | None = None
        self.bold = self.dim = self.italic = self.underline = self.reverse = False

    def apply(self, params: str) -> None:
        codes = [int(p) if p.isdigit() else 0 for p in re.split(r"[;:]", params)] if params else [0]
        i = 0
        while i < len(codes):
            c = codes[i]
            if c == 0:
                self.reset()
            elif c == 1:
                self.bold = True
            elif c == 2:
                self.dim = True
            elif c == 3:
                self.italic = True
            elif c == 4:
                self.underline = True
            elif c == 7:
                self.reverse = True
            elif c == 22:
                self.bold = self.dim = False
            elif c == 23:
                self.italic = False
            elif c == 24:
                self.underline = False
            elif c == 27:
                self.reverse = False
            elif 30 <= c <= 37 or 90 <= c <= 97:
                self.fg = ANSI16[c - 30 if c < 90 else c - 90 + 8]
            elif 40 <= c <= 47 or 100 <= c <= 107:
                self.bg = ANSI16[c - 40 if c < 100 else c - 100 + 8]
            elif c == 39:
                self.fg = None
            elif c == 49:
                self.bg = None
            elif c in (38, 48) and i + 1 < len(codes):
                if codes[i + 1] == 2 and i + 4 < len(codes):
                    color = "#%02X%02X%02X" % tuple(codes[i + 2 : i + 5])
                    i += 4
                elif codes[i + 1] == 5 and i + 2 < len(codes):
                    color = xterm256(codes[i + 2])
                    i += 2
                else:
                    color = None
                if c == 38:
                    self.fg = color
                else:
                    self.bg = color
            i += 1

    def style(self) -> str:
        fg, bg = self.fg or DEFAULT_FG, self.bg
        if self.reverse:
            fg, bg = bg or DEFAULT_BG, fg
        parts = [f"color:{fg}"]
        if bg:
            parts.append(f"background:{bg}")
        if self.bold:
            parts.append("font-weight:700")
        if self.dim:
            parts.append("opacity:.6")
        if self.italic:
            parts.append("font-style:italic")
        if self.underline:
            parts.append("text-decoration:underline")
        return ";".join(parts)


def ansi_to_html(raw: str) -> str:
    """Convert terminal output to HTML spans; cursor movement and other controls are dropped."""
    raw = raw.replace("\r\n", "\n").replace("\r", "")
    state = AnsiState()
    out: list[str] = []
    pos = 0
    for match in SGR.finditer(raw):
        chunk = NON_SGR.sub("", raw[pos : match.start()])
        chunk = re.sub(r"[\x00-\x08\x0b-\x1f\x7f]", "", chunk)
        if chunk:
            out.append(f'<span style="{state.style()}">{html.escape(chunk)}</span>')
        state.apply(match.group(1))
        pos = match.end()
    tail = re.sub(r"[\x00-\x08\x0b-\x1f\x7f]", "", NON_SGR.sub("", raw[pos:]))
    if tail:
        out.append(f'<span style="{state.style()}">{html.escape(tail)}</span>')
    return "".join(out).strip("\n")


def run(cmd: list[str], home: Path, extra_env: dict[str, str] | None = None, timeout: int = 90) -> str:
    env = {"PATH": "/usr/bin:/bin", "HOME": str(home), "TERM": "xterm-256color", "COLORTERM": "truecolor",
           "LANG": "C.UTF-8", **(extra_env or {})}
    # Bytes, decoded by hand: text mode's universal newlines would turn a tty's "\r\r\n" into two lines.
    proc = subprocess.run(cmd, env=env, cwd=home, capture_output=True, timeout=timeout, check=False)
    if proc.returncode not in (0, 124):
        err = proc.stderr.decode("utf-8", "replace").strip()[:300]
        raise RuntimeError(f"{' '.join(cmd)} exited {proc.returncode}: {err}")
    return proc.stdout.decode("utf-8", "replace")


def capture(kit: Path, work: Path) -> dict[str, str]:
    omp_home = work / "omp"
    (omp_home / ".omp/agent/themes").mkdir(parents=True)
    shutil.copyfile(kit / f"omp/{THEME}.json", omp_home / f".omp/agent/themes/{THEME}.json")
    (omp_home / ".omp/agent/config.yml").write_text(f"theme:\n  dark: {THEME}\n  light: {THEME}\n")
    gallery = ["omp", "gallery", "-w", "92"]
    shots = {
        "omp_composer": run(gallery + ["--composer", "band"], omp_home)
        + run(gallery + ["--composer", "box"], omp_home),
        "omp_tool": run(gallery + ["-t", "apply_patch", "-s", "done"], omp_home)
        + run(gallery + ["-t", "apply_patch", "-s", "failed"], omp_home),
    }
    pi_home = work / "pi"
    pi_home.mkdir()
    pi_cmd = f"stty cols {PI_COLS} rows {PI_ROWS}; timeout 8 pi --theme {kit / 'pi' / (THEME + '.json')} --use-theme {THEME}"
    shots["pi"] = run(["script", "-qec", pi_cmd, "/dev/null"], pi_home)
    bat_home = work / "bat"
    (bat_home / "src/themes").mkdir(parents=True)
    shutil.copyfile(kit / f"codex/{THEME}.tmTheme", bat_home / f"src/themes/{THEME}.tmTheme")
    run(["bat", "cache", "--build", "--source", str(bat_home / "src"), "--target", str(bat_home / "cache")], bat_home)
    sample = bat_home / "theme.ts"
    sample.write_text(CODE_SAMPLE)
    shots["codex"] = run(
        ["bat", "--theme", THEME, "--color", "always", "--style", "numbers", "--paging", "never", str(sample)],
        bat_home,
        {"BAT_CACHE_PATH": str(bat_home / "cache")},
    )
    return shots


def trim_gallery(raw: str) -> str:
    """Drop the gallery's section rulers and state labels; keep the rendered UI."""
    keep = []
    for line in raw.replace("\r\n", "\n").split("\n"):
        plain = NON_SGR.sub("", SGR.sub("", line)).strip()
        if plain.startswith("── ") or plain.startswith("· ") or plain in ("Preview:",):
            continue
        keep.append(line)
    text = "\n".join(keep)
    return re.sub(r"\n{3,}", "\n\n", text).strip("\n")


CSI = re.compile(r"\x1b\[([0-9;:?<>=]*)([ -/]*)([@-~])")
OSC_ETC = re.compile(r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b[P_^][^\x1b]*\x1b\\|\x1b[()][A-Za-z0-9]|\x1b[=>78DEHMc]")


def cell_width(char: str) -> int:
    if unicodedata.combining(char):
        return 0
    return 2 if unicodedata.east_asian_width(char) in ("W", "F") else 1


def screen_to_html(raw: str, cols: int, rows: int) -> str:
    """Replay a full-screen TUI's output on a cols x rows grid and return the last frame as HTML.

    Enough of a terminal for pi's start screen: text with autowrap (DECAWM, which pi turns off
    so long lines clip), CR/LF, SGR, cursor positioning and movement (H f A B C D G d), and erase
    line/screen (K J).
    """
    blank: tuple[str, str] = (" ", "")
    grid: list[list[tuple[str, str]]] = [[blank] * cols for _ in range(rows)]
    state = AnsiState()
    row = col = 0
    autowrap = True
    pos = 0
    # A TUI redraws its last frame on the main screen after it leaves the alternate one; the
    # alternate screen is what the user looked at, so replay only that.
    leave = raw.find("\x1b[?1049l")
    if leave != -1:
        raw = raw[:leave]
    raw = OSC_ETC.sub("", raw)

    def put(text: str) -> None:
        nonlocal row, col, autowrap
        for char in text:
            if char == "\n":
                row += 1
            elif char == "\r":
                col = 0
            elif char == "\b":
                col = max(0, col - 1)
            elif ord(char) < 32 or ord(char) == 127:
                continue
            else:
                width = cell_width(char)
                if width == 0:
                    continue
                if col + width > cols:
                    if not autowrap:
                        continue  # clipped at the right edge, as the terminal would
                    row, col = row + 1, 0
                if row >= rows:
                    grid.pop(0)
                    grid.append([blank] * cols)
                    row = rows - 1
                grid[row][col] = (char, state.style())
                if width == 2 and col + 1 < cols:
                    grid[row][col + 1] = ("", state.style())
                col += width
            if row >= rows:
                grid.pop(0)
                grid.append([blank] * cols)
                row = rows - 1

    for match in CSI.finditer(raw):
        put(raw[pos : match.start()])
        pos = match.end()
        params, final = match.group(1), match.group(3)
        if params.startswith("?") and final in "hl" and "7" in params.lstrip("?").split(";"):
            autowrap = final == "h"
            continue
        if match.group(2) or (params and params[0] in "?<>="):
            continue  # other private modes (alt screen, cursor, mouse) do not change what is drawn
        nums = [int(p) if p.isdigit() else 0 for p in params.split(";")] if params else []
        first = nums[0] if nums else 0
        if final == "m":
            state.apply(params)
        elif final in "Hf":
            row = min(rows - 1, max(0, (nums[0] if nums and nums[0] else 1) - 1))
            col = min(cols - 1, max(0, (nums[1] if len(nums) > 1 and nums[1] else 1) - 1))
        elif final == "A":
            row = max(0, row - (first or 1))
        elif final == "B":
            row = min(rows - 1, row + (first or 1))
        elif final == "C":
            col = min(cols - 1, col + (first or 1))
        elif final == "D":
            col = max(0, col - (first or 1))
        elif final == "G":
            col = min(cols - 1, max(0, (first or 1) - 1))
        elif final == "d":
            row = min(rows - 1, max(0, (first or 1) - 1))
        elif final == "K":
            start, end = {0: (col, cols), 1: (0, col + 1), 2: (0, cols)}.get(first, (col, cols))
            for c in range(start, end):
                grid[row][c] = blank
        elif final == "J" and first in (2, 3):
            grid = [[blank] * cols for _ in range(rows)]
    put(raw[pos:])

    lines: list[str] = []
    for cells in grid:
        while cells and cells[-1] == blank:
            cells = cells[:-1]
        out: list[str] = []
        run_style, run_text = None, ""
        for char, style in cells:
            style = style or f"color:{DEFAULT_FG}"
            if style != run_style and run_text:
                out.append(f'<span style="{run_style}">{html.escape(run_text)}</span>')
                run_text = ""
            run_style = style
            run_text += char
        if run_text:
            out.append(f'<span style="{run_style}">{html.escape(run_text)}</span>')
        lines.append("".join(out))
    while lines and not lines[-1]:
        lines.pop()
    return "\n".join(lines)


PAGE = """<!doctype html>
<html><head><meta charset="utf-8"><title>hyper-black for coding agents</title>
<style>
  html, body {{ margin: 0; background: #000; color: #fff; }}
  body {{ font-family: "JetBrainsMono Nerd Font", "JetBrains Mono", "DejaVu Sans Mono", monospace; padding: 28px 32px; }}
  header {{ display: flex; align-items: baseline; gap: 24px; margin-bottom: 18px; }}
  h1 {{ font-size: 30px; margin: 0; letter-spacing: .5px; }}
  h1 span {{ color: #F81CE5; text-shadow: 0 0 14px rgba(248, 28, 229, .55); }}
  .sub {{ color: #C7C7C7; font-size: 15px; }}
  .swatches {{ display: flex; gap: 10px; margin-left: auto; }}
  .sw {{ width: 26px; height: 26px; border-radius: 6px; }}
  .grid {{ display: grid; grid-template-columns: 1fr 1fr; gap: 20px; }}
  .grid > div {{ min-width: 0; }}
  .card {{ border: 1px solid #333; border-radius: 10px; padding: 12px 14px 14px; background: #000; }}
  .card h2 {{ font-size: 13px; color: #F81CE5; margin: 0 0 8px; font-weight: 600; letter-spacing: .4px; }}
  pre {{ margin: 0; font: inherit; font-size: 12.5px; line-height: 1.32; white-space: pre; overflow: hidden; }}
  .pal {{ display: grid; grid-template-columns: repeat(8, 1fr); gap: 6px; }}
  .pal i {{ display: block; height: 30px; border-radius: 5px; border: 1px solid #222; }}
  .pal span {{ display: block; font-size: 10.5px; color: #C7C7C7; text-align: center; margin-top: 3px; }}
  .roles {{ display: flex; gap: 22px; margin-top: 12px; font-size: 12px; color: #C7C7C7; }}
  .roles b {{ display: inline-block; width: 12px; height: 12px; border-radius: 3px; vertical-align: -1px; margin-right: 6px; border: 1px solid #333; }}
  footer {{ color: #7A7A7A; font-size: 12px; margin-top: 16px; }}
</style></head>
<body>
<header>
  <h1>hyper<span>-black</span></h1>
  <div class="sub">Hyper terminal + Hyper Term Black, for coding agents</div>
  <div class="swatches">{swatches}</div>
</header>
<div class="grid">
  <div>
    <div class="card"><h2>OH MY PI &middot; composer</h2><pre>{omp_composer}</pre></div>
    <div class="card" style="margin-top:20px"><h2>OH MY PI &middot; edit tool</h2><pre>{omp_tool}</pre></div>
    <div class="card" style="margin-top:20px"><h2>TERMINAL PALETTE</h2>{palette}</div>
  </div>
  <div>
    <div class="card"><h2>PI &middot; start screen</h2><pre>{pi}</pre></div>
    <div class="card" style="margin-top:20px"><h2>CODEX &middot; syntax theme (.tmTheme)</h2><pre>{codex}</pre></div>
  </div>
</div>
<footer>Rendered by omp gallery, pi and syntect from the kit files. Also: Claude Code, OpenCode, Gemini CLI,
Qwen Code, Hermes, Aider, VS Code. Hyper is MIT (Vercel); Hyper Term Black is MIT (HasseNasse). Not affiliated with Vercel.</footer>
</body></html>
"""


def palette_html() -> str:
    """ANSI 0-15 as two labelled rows of eight, then the roles that are not ANSI slots."""
    cells = "".join(f'<div><i style="background:{c}"></i><span>{c}</span></div>' for c in ANSI16)
    roles = [("background", DEFAULT_BG), ("text", DEFAULT_FG), ("cursor", "#F81CE5"), ("selection", "#4A0845"),
             ("orange", "#FF8A3D")]
    legend = "".join(f'<span><b style="background:{c}"></b>{name} {c}</span>' for name, c in roles)
    return f'<div class="pal">{cells}</div><div class="roles">{legend}</div>'


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Render the hyper-black agents preview image.")
    parser.add_argument("--kit", type=Path, default=DEFAULT_KIT)
    parser.add_argument("--html", type=Path, default=DEFAULT_HTML)
    parser.add_argument("--png", type=Path, default=DEFAULT_PNG)
    parser.add_argument("--size", default="1720x900")
    args = parser.parse_args(argv)
    try:
        with tempfile.TemporaryDirectory(prefix="hyper-black-preview-") as tmp:
            shots = capture(args.kit.resolve(), Path(tmp))
        page = PAGE.format(
            swatches="".join(f'<div class="sw" title="{n}" style="background:{c}"></div>' for n, c in SWATCHES),
            omp_composer=ansi_to_html(trim_gallery(shots["omp_composer"])),
            omp_tool=ansi_to_html(trim_gallery(shots["omp_tool"])),
            pi=screen_to_html(shots["pi"], PI_COLS, PI_ROWS),
            codex=ansi_to_html(shots["codex"]),
            palette=palette_html(),
        )
        args.html.parent.mkdir(parents=True, exist_ok=True)
        args.html.write_text(page, encoding="utf-8")
        args.png.parent.mkdir(parents=True, exist_ok=True)
        look = subprocess.run(
            ["omarchy", "agent", "look", "page", str(args.html), "--size", args.size, "--out", str(args.png)],
            capture_output=True, text=True, timeout=180, check=False,
        )
    except (OSError, RuntimeError, subprocess.TimeoutExpired) as exc:
        print(f"preview: {exc}", file=sys.stderr)
        return 1
    print(look.stdout.strip())
    if look.returncode != 0:
        print(f"preview: screenshot failed: {look.stderr.strip()}", file=sys.stderr)
        return 1
    print(args.html)
    print(args.png)
    return 0


if __name__ == "__main__":
    sys.exit(main())
