#!/usr/bin/env python3
"""Build the showcase reel and the contact sheet from the rendered loops.

  reel   1920x1200 MP4: a title card, then 6.5 s of each loop joined by 1 s
         crossfades, each with a small monospace label in the lower left
  sheet  5x2 JPEG grid of every loop's middle frame with number and name

No Hyper logo or wordmark is used; text is set in the system monospace font.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from engine import resolve_font
from loops import LOOPS, Loop
from palette import load_palette
from render import DEFAULT_EVIDENCE, DEFAULT_OUT, GUIDE_DIR

SHOWCASE_DIR = GUIDE_DIR / "share" / "hyper-black" / "showcase"
REEL_W, REEL_H, REEL_FPS = 1920, 1200, 24  # same rate as the loops, so no frame duplication
TITLE_S = 3.5          # title card length, including its 1 s crossfade
SEGMENT_S = 6.5        # per-loop segment length, including crossfades
XFADE_S = 1.0
SEGMENT_START_S = 2.0  # where each loop's segment starts inside the loop
TITLE_TEXT = ("hyper-black", " \u00b7 10 live backgrounds for Omarchy")


class ShowcaseError(RuntimeError):
    pass


def _font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont:
    query = "JetBrainsMono Nerd Font:style=" + ("Bold" if bold else "Regular")
    return ImageFont.truetype(str(resolve_font(query)), size=size)


def _draw_runs(draw: ImageDraw.ImageDraw, xy: tuple[float, float], runs: list[tuple[str, tuple]],
               font: ImageFont.FreeTypeFont) -> float:
    """Draw colored text runs left to right from xy (left, baseline); returns end x."""
    x, y = xy
    for text, color in runs:
        draw.text((x, y), text, font=font, fill=color, anchor="ls")
        x += font.getlength(text)
    return x


def _loop_frames(loop: Loop, evidence_dir: Path) -> int:
    manifest = evidence_dir / "render" / f"{loop.stem}.json"
    if not manifest.is_file():
        raise ShowcaseError(f"missing {manifest}; render the loop first")
    return int(json.loads(manifest.read_text(encoding="utf-8"))["frames"])


def _decode_frame(video: Path, index: int, width: int, height: int) -> np.ndarray:
    cmd = ["ffmpeg", "-v", "error", "-nostdin", "-i", str(video),
           "-vf", f"select=eq(n\\,{index}),scale={width}:{height}:flags=lanczos",
           "-frames:v", "1", "-f", "rawvideo", "-pix_fmt", "rgb24", "pipe:1"]
    try:
        raw = subprocess.run(cmd, capture_output=True, check=True, timeout=300).stdout
    except subprocess.CalledProcessError as exc:
        raise ShowcaseError(f"decode of {video} frame {index} failed: {exc.stderr.decode(errors='replace')}") from exc
    if len(raw) != width * height * 3:
        raise ShowcaseError(f"{video}: expected one {width}x{height} frame, got {len(raw)} bytes")
    return np.frombuffer(raw, dtype=np.uint8).reshape(height, width, 3)


# ---- contact sheet ----

def build_sheet(out_dir: Path, evidence_dir: Path, dest: Path) -> Path:
    pal = load_palette()
    pink, white, border = pal.srgb("cursor"), pal.srgb("white"), pal.srgb("border")
    tw, th = 768, 480
    margin, gutter, label_h, header_h = 56, 28, 64, 120
    cols, rows = 5, 2
    W = 2 * margin + cols * tw + (cols - 1) * gutter
    H = header_h + rows * (th + label_h) + (rows - 1) * gutter + margin
    sheet = Image.new("RGB", (W, H), (0, 0, 0))
    draw = ImageDraw.Draw(sheet)
    title_font, label_font = _font(40), _font(30)
    _draw_runs(draw, (margin, 78), [(TITLE_TEXT[0], (255, 255, 255)), (TITLE_TEXT[1], white)], title_font)
    for n, loop in enumerate(LOOPS):
        video = out_dir / f"{loop.stem}.mp4"
        if not video.is_file():
            raise ShowcaseError(f"missing {video}")
        frame = _decode_frame(video, _loop_frames(loop, evidence_dir) // 2, tw, th)
        r, c = divmod(n, cols)
        x = margin + c * (tw + gutter)
        y = header_h + r * (th + label_h + gutter)
        sheet.paste(Image.fromarray(frame), (x, y))
        draw.rectangle((x - 1, y - 1, x + tw, y + th), outline=border, width=1)
        _draw_runs(draw, (x, y + th + 42), [(f"{loop.num:02d}", pink), (f" \u00b7 {loop.title}", white)], label_font)
    dest.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(dest, "JPEG", quality=92, optimize=True, progressive=True)
    return dest


# ---- reel ----

def _title_card(path: Path) -> None:
    pal = load_palette()
    img = Image.new("RGB", (REEL_W, REEL_H), (0, 0, 0))
    draw = ImageDraw.Draw(img)
    font = _font(46)
    total = font.getlength(TITLE_TEXT[0] + TITLE_TEXT[1])
    cell = font.getlength("M")
    x0 = (REEL_W - total - 1.5 * cell) / 2
    base = REEL_H / 2 + 14
    end = _draw_runs(draw, (x0, base), [(TITLE_TEXT[0], (255, 255, 255)), (TITLE_TEXT[1], pal.srgb("white"))], font)
    ascent, descent = font.getmetrics()
    # Hyper-pink block cursor (0.8 alpha over black) after the text
    pink = tuple(round(v * pal.alphas["cursor"]) for v in pal.srgb("cursor"))
    draw.rectangle((end + 0.4 * cell, base - ascent + 6, end + 1.4 * cell, base + descent - 4), fill=pink)
    # thin underline walking red -> orange -> green -> pink
    stops = [pal.srgb(k) for k in ("red", "orange", "green", "cursor")]
    ux0, ux1, uy = int(x0), int(end + 1.4 * cell), int(base + descent + 18)
    for x in range(ux0, ux1):
        t = (x - ux0) / max(1, ux1 - ux0 - 1) * (len(stops) - 1)
        i = min(int(t), len(stops) - 2)
        f = t - i
        col = tuple(round(stops[i][k] * (1 - f) + stops[i + 1][k] * f) for k in range(3))
        draw.line((x, uy, x, uy + 2), fill=col)
    img.save(path)


def _label(loop: Loop, path: Path) -> None:
    pal = load_palette()
    font = _font(24)
    runs = [("hyper-black  ", pal.srgb("bright_black")), (f"{loop.num:02d}", pal.srgb("cursor")),
            (f" \u00b7 {loop.title}", pal.srgb("white"))]
    x, base = 56, REEL_H - 52
    # soft dark backing so the label reads over bright parts of a loop
    shadow = Image.new("L", (REEL_W, REEL_H), 0)
    sd = ImageDraw.Draw(shadow)
    width = sum(font.getlength(t) for t, _ in runs)
    sd.rectangle((x - 18, base - 34, x + width + 18, base + 16), fill=150)
    shadow = shadow.filter(ImageFilter.GaussianBlur(14))
    img = Image.new("RGBA", (REEL_W, REEL_H), (0, 0, 0, 0))
    img.putalpha(shadow)
    draw = ImageDraw.Draw(img)
    _draw_runs(draw, (x, base), [(t, c + (255,)) for t, c in runs], font)
    img.save(path)


def build_reel(out_dir: Path, dest: Path, crf: int = 20) -> Path:
    videos = [out_dir / f"{loop.stem}.mp4" for loop in LOOPS]
    for v in videos:
        if not v.is_file():
            raise ShowcaseError(f"missing {v}")
    with tempfile.TemporaryDirectory(prefix="hyper-reel-") as tmp_s:
        tmp = Path(tmp_s)
        _title_card(tmp / "title.png")
        for loop in LOOPS:
            _label(loop, tmp / f"label-{loop.num:02d}.png")

        cmd = ["ffmpeg", "-hide_banner", "-nostdin", "-loglevel", "error", "-y",
               "-loop", "1", "-framerate", str(REEL_FPS), "-t", str(TITLE_S), "-i", str(tmp / "title.png")]
        for v in videos:
            cmd += ["-ss", str(SEGMENT_START_S), "-t", str(SEGMENT_S), "-i", str(v)]
        for loop in LOOPS:
            cmd += ["-loop", "1", "-framerate", str(REEL_FPS), "-t", str(SEGMENT_S), "-i", str(tmp / f"label-{loop.num:02d}.png")]

        norm = f"fps={REEL_FPS},format=yuv420p,setsar=1,settb=AVTB"
        parts = [f"[0:v]{norm}[t]"]
        n = len(LOOPS)
        fade_in_at, fade_out_at = XFADE_S - 0.1, SEGMENT_S - XFADE_S - 0.6
        for i in range(1, n + 1):
            parts.append(f"[{n + i}:v]format=rgba,fade=t=in:st={fade_in_at}:d=0.6:alpha=1,"
                         f"fade=t=out:st={fade_out_at}:d=0.5:alpha=1[l{i}]")
            parts.append(f"[{i}:v]scale={REEL_W}:{REEL_H}:flags=lanczos,setsar=1[s{i}]")
            parts.append(f"[s{i}][l{i}]overlay=0:0:shortest=1,{norm}[v{i}]")
        prev = "t"
        for i in range(1, n + 1):
            offset = TITLE_S - XFADE_S + (i - 1) * (SEGMENT_S - XFADE_S)
            parts.append(f"[{prev}][v{i}]xfade=transition=fade:duration={XFADE_S}:offset={offset:.3f}[x{i}]")
            prev = f"x{i}"
        total = TITLE_S + n * SEGMENT_S - n * XFADE_S
        parts.append(f"[{prev}]fade=t=in:st=0:d=0.6,fade=t=out:st={total - 1.2:.3f}:d=1.2,format=yuv420p[out]")
        cmd += ["-filter_complex", ";".join(parts), "-map", "[out]",
                "-c:v", "libx264", "-preset", "slow", "-crf", str(crf), "-pix_fmt", "yuv420p", "-profile:v", "high",
                "-x264-params", "aq-mode=3:aq-strength=0.9",
                "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
                "-movflags", "+faststart", "-an", "-metadata", "title=hyper-black \u00b7 10 live backgrounds for Omarchy"]
        dest.parent.mkdir(parents=True, exist_ok=True)
        partial = dest.with_name(f".{dest.stem}.partial.mp4")
        cmd += ["-f", "mp4", str(partial)]
        try:
            subprocess.run(cmd, check=True, capture_output=True, timeout=3600)
        except subprocess.CalledProcessError as exc:
            partial.unlink(missing_ok=True)
            raise ShowcaseError(f"reel encode failed: {exc.stderr.decode(errors='replace')[-3000:]}") from exc
        partial.replace(dest)
    return dest


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("what", nargs="*", choices=["reel", "sheet"], default=["reel", "sheet"])
    p.add_argument("--out-dir", default=str(DEFAULT_OUT), help="where the loop MP4s are")
    p.add_argument("--evidence-dir", default=str(DEFAULT_EVIDENCE))
    p.add_argument("--showcase-dir", default=str(SHOWCASE_DIR))
    p.add_argument("--crf", type=int, default=20)
    args = p.parse_args(argv)
    out_dir, showcase = Path(args.out_dir), Path(args.showcase_dir)
    try:
        if "sheet" in args.what:
            print(build_sheet(out_dir, Path(args.evidence_dir), showcase / "contact-sheet.jpg"))
        if "reel" in args.what:
            print(build_reel(out_dir, showcase / "hyper-black-reel.mp4", args.crf))
    except (ShowcaseError, OSError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
