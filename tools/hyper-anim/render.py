#!/usr/bin/env python3
"""Render hyper-black background loops on the GPU and encode them with ffmpeg.

Subcommands:
  video LOOP...   render full loops to H.264 MP4 (frames piped, never on disk)
  hashes LOOP...  re-render the first frames and compare with the manifest
  preview LOOP    one frame to PNG, for quick looks
  sheet           one frame of every loop in a grid PNG, for quick looks

LOOP is a number (1-10), a slug (glow-drift) or "all". Run with `uv run`
from this directory (see README.md).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import queue
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

import numpy as np
from PIL import Image

from engine import EngineError, Renderer, create_context, parse_resolution
from loops import LOOPS, THEME_LOOPS, THEMES, Loop, get_loop
from palette import PALETTE_PATH, PaletteError, palette_for

TOOL_DIR = Path(__file__).resolve().parent
GUIDE_DIR = TOOL_DIR.parent.parent
# Omarchy's stock live-background layout: OWE plays backgrounds/loops/<stem>.mp4
# for the still backgrounds/<stem>.png, and the background cycle lists only the stills.
DEFAULT_OUT = GUIDE_DIR / "share" / "hyper-black" / "backgrounds" / "loops"
DEFAULT_EVIDENCE = TOOL_DIR / "out"
THEME_EVIDENCE = DEFAULT_EVIDENCE / "themes"
DEFAULT_RES = "3840x2400"
DEFAULT_FPS = 24  # Omarchy's stock loops are 24 fps
DEFAULT_CRF = 20
# Capped CRF: quality is set by CRF, but a VBV ceiling keeps the busiest loops
# under the 40 MB budget (20 s x 11.5 Mbit/s + one 16 Mbit buffer < 31 MB).
MAXRATE = "11.5M"
BUFSIZE = "16M"
HASH_FRAMES = 3
STILL_PNG_LIMIT = 8_000_000  # bytes; a larger still is written as a quality-95 JPEG instead
STILL_EXTS = (".png", ".jpg", ".jpeg", ".webp")
NEAR_BLACK = 0.08  # luma (0..1, gamma-encoded BT.709) under which a pixel counts as near-black


def rgb_luma(rgb: np.ndarray) -> np.ndarray:
    """BT.709 luma of 8-bit sRGB pixels, 0..1 (what a decoder's Y' plane carries)."""
    f = rgb.astype(np.float32) / 255.0
    return f[..., 0] * 0.2126 + f[..., 1] * 0.7152 + f[..., 2] * 0.0722


def resolve_loops(keys: list[str], theme: str = "hyper-black") -> list[Loop]:
    if not keys or keys == ["all"]:
        return list(LOOPS if theme == "hyper-black" else THEME_LOOPS[theme])
    out: list[Loop] = []
    for key in keys:
        loop = get_loop(key, theme)
        if loop not in out:
            out.append(loop)
    return out


def theme_dirs(theme: str, out_dir: str | None = None, evidence_dir: str | None = None) -> tuple[Path, Path]:
    """Where a theme's loops (backgrounds/loops/) and its render manifests go by default."""
    if theme == "hyper-black":
        return Path(out_dir or DEFAULT_OUT), Path(evidence_dir or DEFAULT_EVIDENCE)
    return (Path(out_dir or GUIDE_DIR / "share" / "hyper-themes" / "backgrounds" / theme / "loops"),
            Path(evidence_dir or THEME_EVIDENCE / theme))


def ffmpeg_command(loop: Loop, width: int, height: int, fps: int, crf: int, dest: Path) -> list[str]:
    return [
        "ffmpeg", "-hide_banner", "-nostdin", "-loglevel", "error", "-y",
        "-f", "rawvideo", "-pix_fmt", "yuv420p", "-s", f"{width}x{height}", "-r", str(fps),
        "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
        "-i", "pipe:0",
        "-c:v", "libx264", "-preset", "slow", "-crf", str(crf), "-maxrate", MAXRATE, "-bufsize", BUFSIZE,
        "-pix_fmt", "yuv420p", "-profile:v", "high", "-x264-params", "aq-mode=3:aq-strength=0.9",
        "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
        "-movflags", "+faststart", "-an",
        "-metadata", f"title={loop.theme} {loop.label}",
        "-f", "mp4", str(dest),
    ]


def palette_digest(theme: str = "hyper-black") -> str:
    if theme == "hyper-black":
        return hashlib.sha256(PALETTE_PATH.read_bytes()).hexdigest()
    from palette import THEME_PALETTE_DIR
    return hashlib.sha256((THEME_PALETTE_DIR / f"{theme}.toml").read_bytes()).hexdigest()


def write_still(video: Path, png_limit: int = STILL_PNG_LIMIT) -> Path:
    """Write the decoded first frame beside the loops/ folder, so the still OWE shows
    before (and while paused instead of) the loop is the frame the loop starts on.

    The frame is decoded with an explicit BT.709 limited-range matrix. It is a
    PNG unless that exceeds png_limit, then a quality-95 4:4:4 JPEG. A still of
    the same stem in another format is removed: every file in backgrounds/ is a
    separate entry in `omarchy theme bg next`.
    """
    bg_dir, stem = video.parent.parent, video.stem
    tmp_png = bg_dir / f".{stem}.partial.png"
    cmd = ["ffmpeg", "-hide_banner", "-nostdin", "-loglevel", "error", "-y", "-i", str(video),
           "-frames:v", "1", "-vf", "scale=in_color_matrix=bt709:in_range=tv,format=rgb24",
           "-update", "1", "-c:v", "png", "-f", "image2", str(tmp_png)]
    try:
        subprocess.run(cmd, check=True, capture_output=True, timeout=120)
    except subprocess.CalledProcessError as exc:
        tmp_png.unlink(missing_ok=True)
        raise RuntimeError(f"still from {video} failed: {exc.stderr.decode(errors='replace').strip()}") from exc
    except subprocess.TimeoutExpired as exc:
        tmp_png.unlink(missing_ok=True)
        raise RuntimeError(f"still from {video} timed out") from exc
    if tmp_png.stat().st_size <= png_limit:
        dest, tmp = bg_dir / f"{stem}.png", tmp_png
    else:
        dest, tmp = bg_dir / f"{stem}.jpg", bg_dir / f".{stem}.partial.jpg"
        with Image.open(tmp_png) as img:
            img.convert("RGB").save(tmp, "JPEG", quality=95, subsampling=0, optimize=True)
        tmp_png.unlink()
    os.replace(tmp, dest)
    for ext in STILL_EXTS:
        other = bg_dir / f"{stem}{ext}"
        if other != dest and other.is_file():
            other.unlink()
    return dest


def render_video(loop: Loop, width: int, height: int, fps: int, crf: int,
                 out_dir: Path, evidence_dir: Path) -> dict:
    """Render one loop to <out_dir>/<NN-slug>.mp4 (out_dir is backgrounds/loops),
    write its frame-0 still to backgrounds/<NN-slug>.png, and write its manifest."""
    palette = palette_for(loop.theme)
    out_dir.mkdir(parents=True, exist_ok=True)
    (evidence_dir / "render").mkdir(parents=True, exist_ok=True)
    (evidence_dir / "logs").mkdir(parents=True, exist_ok=True)
    dest = out_dir / f"{loop.stem}.mp4"
    tmp = out_dir / f".{loop.stem}.partial.mp4"
    log_path = evidence_dir / "logs" / f"{loop.stem}.ffmpeg.log"
    cmd = ffmpeg_command(loop, width, height, fps, crf, tmp)

    renderer = Renderer(loop, palette, width, height, fps)
    frames = renderer.frames
    size = renderer.i420_size()
    ring = [bytearray(size) for _ in range(4)]
    q: queue.Queue = queue.Queue(maxsize=2)
    writer_error: list[BaseException] = []
    hashes: list[str] = []
    t0 = time.monotonic()
    gpu_s = 0.0

    with open(log_path, "w", encoding="utf-8") as log:
        proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=log)

        def writer() -> None:
            try:
                while True:
                    item = q.get()
                    if item is None:
                        return
                    proc.stdin.write(item)
            except BaseException as exc:  # surfaced to the main thread below
                writer_error.append(exc)
                while q.get() is not None:  # drain so the producer never blocks
                    pass

        thread = threading.Thread(target=writer, name=f"ffmpeg-writer-{loop.stem}", daemon=True)
        thread.start()
        try:
            for i in range(frames):
                if writer_error:
                    break
                g0 = time.monotonic()
                renderer.render(i)
                buf = ring[i % len(ring)]
                renderer.read_i420_into(buf)
                gpu_s += time.monotonic() - g0
                if i < HASH_FRAMES:
                    hashes.append(hashlib.sha256(buf).hexdigest())
                q.put(memoryview(buf))
                if i % (fps * 4) == 0:
                    print(f"  {loop.stem}: frame {i}/{frames} ({time.monotonic() - t0:.0f}s)", file=sys.stderr, flush=True)
        finally:
            q.put(None)
            thread.join()
            try:
                proc.stdin.close()
            except BrokenPipeError:
                pass
            rc = proc.wait()
            renderer.release()

    elapsed = time.monotonic() - t0
    if writer_error or rc != 0:
        tmp.unlink(missing_ok=True)
        tail = log_path.read_text(encoding="utf-8", errors="replace")[-2000:]
        cause = f"writer: {writer_error[0]!r}" if writer_error else f"ffmpeg exit {rc}"
        raise RuntimeError(f"{loop.stem}: encode failed ({cause}); ffmpeg log tail:\n{tail}")
    os.replace(tmp, dest)
    still = write_still(dest)

    manifest = {
        "loop": loop.num, "stem": loop.stem, "title": loop.title, "blurb": loop.blurb,
        "file": str(dest), "bytes": dest.stat().st_size,
        "still": str(still), "still_bytes": still.stat().st_size, "still_frame": 0,
        "width": width, "height": height, "fps": fps, "seconds": loop.seconds, "frames": frames,
        "loop_period_s": loop.seconds, "crf": crf, "ffmpeg": cmd[:-1] + ["<dest>"],
        "first_frame_sha256_i420": hashes,
        "wall_seconds": round(elapsed, 2), "gpu_seconds": round(gpu_s, 2),
        "palette_sha256": palette_digest(loop.theme), "theme": loop.theme, "shader": str(loop.shader_path.relative_to(TOOL_DIR)),
        "post": {k: getattr(loop.post, k) for k in loop.post.__dataclass_fields__},
    }
    ctx = create_context()
    try:
        manifest["gl_renderer"] = ctx.info["GL_RENDERER"]
    finally:
        ctx.release()
    (evidence_dir / "render" / f"{loop.stem}.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    return manifest


def first_frame_hashes(loop: Loop, width: int, height: int, fps: int, count: int) -> list[str]:
    renderer = Renderer(loop, palette_for(loop.theme), width, height, fps)
    try:
        buf = bytearray(renderer.i420_size())
        out = []
        for i in range(count):
            renderer.render(i)
            renderer.read_i420_into(buf)
            out.append(hashlib.sha256(buf).hexdigest())
        return out
    finally:
        renderer.release()


def render_rgb(loop: Loop, width: int, height: int, fps: int, index: int | None = None,
               phase: float | None = None) -> np.ndarray:
    renderer = Renderer(loop, palette_for(loop.theme), width, height, fps)
    try:
        if index is None:
            index = round((phase or 0.0) * renderer.frames)
        renderer.render(index)
        return renderer.read_rgb().copy()
    finally:
        renderer.release()


# ---- commands ----

def cmd_video(args: argparse.Namespace) -> int:
    width, height = parse_resolution(args.res)
    if shutil.which("ffmpeg") is None:
        raise EngineError("ffmpeg is not on PATH")
    out_dir, evidence_dir = theme_dirs(args.theme, args.out_dir, args.evidence_dir)
    for loop in resolve_loops(args.loops, args.theme):
        print(f"rendering {loop.stem} at {width}x{height} {args.fps} fps, {loop.seconds}s", file=sys.stderr, flush=True)
        m = render_video(loop, width, height, args.fps, args.crf, out_dir, evidence_dir)
        print(f"{loop.stem}: {m['bytes'] / 1e6:.1f} MB loop, {m['still_bytes'] / 1e6:.1f} MB still, "
              f"{m['wall_seconds']:.0f}s (gpu {m['gpu_seconds']:.0f}s)", flush=True)
    return 0


def cmd_hashes(args: argparse.Namespace) -> int:
    failures = 0
    _, evidence_dir = theme_dirs(args.theme, None, args.evidence_dir)
    for loop in resolve_loops(args.loops, args.theme):
        manifest_path = evidence_dir / "render" / f"{loop.stem}.json"
        if manifest_path.is_file():
            m = json.loads(manifest_path.read_text(encoding="utf-8"))
            width, height, fps = m["width"], m["height"], m["fps"]
            expected = m["first_frame_sha256_i420"][: args.frames]
        else:
            width, height = parse_resolution(args.res)
            fps, expected = args.fps, None
        got = first_frame_hashes(loop, width, height, fps, args.frames)
        for i, h in enumerate(got):
            status = "n/a" if expected is None else ("match" if i < len(expected) and expected[i] == h else "MISMATCH")
            failures += status == "MISMATCH"
            print(f"{loop.stem}\tframe {i}\t{h}\t{status}")
    return 1 if failures else 0


def cmd_preview(args: argparse.Namespace) -> int:
    width, height = parse_resolution(args.res)
    loop = get_loop(args.loop, args.theme)
    rgb = render_rgb(loop, width, height, args.fps, phase=args.phase)
    out = Path(args.out or f"/tmp/hyper-anim-preview/{loop.stem}.png")
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(rgb).save(out)
    print(out)
    return 0


def cmd_sheet(args: argparse.Namespace) -> int:
    width, height = parse_resolution(args.res)
    pool = resolve_loops(["all"], args.theme)
    tiles = [render_rgb(loop, width, height, args.fps, phase=args.phase) for loop in pool]
    for loop, tile in zip(pool, tiles, strict=True):
        luma = rgb_luma(tile)
        print(f"{loop.stem:20s} near-black {float((luma < NEAR_BLACK).mean()):.3f}  peak {float(luma.max()):.3f}")
    gap = 8
    cols = 5 if len(pool) > 5 else len(pool)
    rows = -(-len(pool) // cols)
    sheet = np.zeros((rows * height + (rows - 1) * gap, cols * width + (cols - 1) * gap, 3), dtype=np.uint8)
    sheet[:] = 24
    for n, tile in enumerate(tiles):
        r, c = divmod(n, cols)
        y, x = r * (height + gap), c * (width + gap)
        sheet[y:y + height, x:x + width] = tile
    out = Path(args.out or "/tmp/hyper-anim-preview/sheet.png")
    out.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(sheet).save(out)
    print(out)
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    for_theme = lambda sp: sp.add_argument("--theme", default="hyper-black", choices=THEMES)  # noqa: E731

    v = sub.add_parser("video", help="render loops to MP4")
    v.add_argument("loops", nargs="*", default=["all"])
    v.add_argument("--res", default=DEFAULT_RES)
    v.add_argument("--fps", type=int, default=DEFAULT_FPS)
    v.add_argument("--crf", type=int, default=DEFAULT_CRF)
    v.add_argument("--out-dir", default=None)
    v.add_argument("--evidence-dir", default=None)
    for_theme(v)
    v.set_defaults(func=cmd_video)

    h = sub.add_parser("hashes", help="re-render first frames and compare with the render manifest")
    h.add_argument("loops", nargs="*", default=["all"])
    h.add_argument("--frames", type=int, default=HASH_FRAMES)
    h.add_argument("--res", default=DEFAULT_RES)
    h.add_argument("--fps", type=int, default=DEFAULT_FPS)
    h.add_argument("--evidence-dir", default=None)
    for_theme(h)
    h.set_defaults(func=cmd_hashes)

    pr = sub.add_parser("preview", help="render one frame to PNG")
    pr.add_argument("loop")
    pr.add_argument("--phase", type=float, default=0.5)
    pr.add_argument("--res", default="1920x1200")
    pr.add_argument("--fps", type=int, default=DEFAULT_FPS)
    pr.add_argument("--out")
    for_theme(pr)
    pr.set_defaults(func=cmd_preview)

    s = sub.add_parser("sheet", help="render one frame of every loop into a grid PNG")
    s.add_argument("--phase", type=float, default=0.5)
    s.add_argument("--res", default="768x480")
    s.add_argument("--fps", type=int, default=DEFAULT_FPS)
    s.add_argument("--out")
    for_theme(s)
    s.set_defaults(func=cmd_sheet)
    return p


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if getattr(args, "frames", 1) < 1:
        print("error: --frames must be at least 1", file=sys.stderr)
        return 2
    if getattr(args, "crf", 20) not in range(0, 52):
        print("error: --crf must be 0..51", file=sys.stderr)
        return 2
    try:
        return args.func(args)
    except (EngineError, PaletteError, KeyError, RuntimeError, OSError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
