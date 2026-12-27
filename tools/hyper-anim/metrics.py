#!/usr/bin/env python3
"""Validate rendered loops: ffprobe facts, seamlessness, darkness, flicker, stills.

Layout (Omarchy's stock live backgrounds): the loop is backgrounds/loops/<stem>.mp4
and its still, frame 0, is backgrounds/<stem>.png (or .jpg). For every loop it records:
  - ffprobe JSON (codec, size, fps, duration, pix_fmt, bytes)
  - seam MAD: frame 0 vs the frame rendered at t = T, straight from the
    generator (8-bit RGB). Must be at noise level (about 0).
  - motion MAD: frame 0 vs frame 1 from the generator, as a reference
  - from the decoded MP4 (luma plane, every frame): near-black share
    (luma < 0.08), peak luma, consecutive-frame MAD (median and max) and the
    wrap pair (last -> first), which shows the loop point in playback
  - stills: decoded frames 0 and mid as full-size PNGs
  - the shipped still: present once, full size, and equal to the generator's
    frame 0 within compression error (MAD)

Writes loop-metrics.tsv, ffprobe.json and stills/ into the evidence dir.
"""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
from concurrent.futures import ProcessPoolExecutor
from dataclasses import asdict, dataclass
from pathlib import Path

import numpy as np

from loops import Loop
from PIL import Image

from loops import THEMES
from render import NEAR_BLACK, STILL_EXTS, render_rgb, resolve_loops, theme_dirs

Y_BLACK, Y_RANGE = 16.0, 219.0
NEAR_BLACK_CODE = Y_BLACK + NEAR_BLACK * Y_RANGE   # decoded Y' below this is near-black
SEAM_LIMIT = 0.05        # 8-bit units; "noise level"
NEAR_BLACK_MIN_SHARE = 0.55
FLICKER_RATIO = 3.0      # max consecutive MAD may be at most this x the median ...
FLICKER_FLOOR = 0.5      # ... unless it stays under this many code values anyway
STILL_MAD_LIMIT = 3.0    # shipped still vs generator frame 0 (8-bit RGB); compression error only


class MetricsError(RuntimeError):
    pass


@dataclass
class LoopMetrics:
    loop: str
    file: str
    frames_decoded: int
    seam_mad_raw: float
    seam_maxabs_raw: int
    motion_mad_raw: float
    wrap_mad_raw: float
    wrap_mad_decoded: float
    consec_mad_median: float
    consec_mad_max: float
    near_black_mean: float
    near_black_min: float
    peak_luma: float
    peak_luma_p9999: float
    still_file: str
    still_mad_vs_f0: float
    seamless: bool
    dark_enough: bool
    no_flicker: bool
    still_ok: bool

    @property
    def verdict(self) -> str:
        return "PASS" if self.seamless and self.dark_enough and self.no_flicker and self.still_ok else "FAIL"


def ffprobe(path: Path) -> dict:
    cmd = ["ffprobe", "-v", "error", "-print_format", "json", "-show_format", "-show_streams", str(path)]
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, check=True, timeout=60).stdout
    except subprocess.CalledProcessError as exc:
        raise MetricsError(f"ffprobe failed on {path}: {exc.stderr.strip()}") from exc
    data = json.loads(out)
    video = next((s for s in data.get("streams", []) if s.get("codec_type") == "video"), None)
    if video is None:
        raise MetricsError(f"{path} has no video stream")
    num, den = (int(x) for x in video.get("avg_frame_rate", "0/1").split("/"))
    return {
        "file": str(path),
        "codec": video.get("codec_name"),
        "profile": video.get("profile"),
        "width": video.get("width"),
        "height": video.get("height"),
        "fps": round(num / den, 3) if den else None,
        "duration_s": float(data["format"].get("duration", 0.0)),
        "nb_frames": int(video.get("nb_frames", 0)),
        "pix_fmt": video.get("pix_fmt"),
        "color_range": video.get("color_range"),
        "color_space": video.get("color_space"),
        "bit_rate": int(data["format"].get("bit_rate", 0)),
        "bytes": path.stat().st_size,
        "megabytes": round(path.stat().st_size / 1e6, 2),
        "raw": data,
    }


def decoded_luma_stats(path: Path, width: int, height: int) -> dict:
    """Stream every frame's Y plane (no pixel-format conversion) and measure it."""
    frame_bytes = width * height * 3 // 2
    ysize = width * height
    cmd = ["ffmpeg", "-v", "error", "-nostdin", "-i", str(path), "-f", "rawvideo", "-pix_fmt", "yuv420p", "pipe:1"]
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    near, peaks, p9999, mads = [], [], [], []
    first = prev = None
    n = 0
    try:
        assert proc.stdout is not None
        while True:
            buf = proc.stdout.read(frame_bytes)
            if not buf:
                break
            if len(buf) != frame_bytes:
                raise MetricsError(f"{path}: truncated frame {n} ({len(buf)} of {frame_bytes} bytes)")
            y = np.frombuffer(buf, dtype=np.uint8, count=ysize).reshape(height, width)
            near.append(float(np.count_nonzero(y < NEAR_BLACK_CODE)) / ysize)
            peaks.append(int(y.max()))
            if n % 30 == 0:
                p9999.append(float(np.percentile(y, 99.99)))
            yi = y.astype(np.int16)
            if prev is not None:
                mads.append(float(np.abs(yi - prev).mean()))
            else:
                first = yi
            prev = yi
            n += 1
    finally:
        _, err = proc.communicate()
    if proc.returncode != 0:
        raise MetricsError(f"decode failed for {path}: {err.decode(errors='replace').strip()}")
    if n < 2 or first is None or prev is None:
        raise MetricsError(f"{path}: decoded only {n} frames")
    wrap = float(np.abs(prev - first).mean())
    to_luma = lambda code: (code - Y_BLACK) / Y_RANGE  # noqa: E731
    return {
        "frames": n,
        "near_black_mean": float(np.mean(near)),
        "near_black_min": float(np.min(near)),
        "peak_luma": to_luma(max(peaks)),
        "peak_luma_p9999": to_luma(max(p9999)),
        "consec_mad_median": float(np.median(mads)),
        "consec_mad_max": float(np.max(mads)),
        "wrap_mad": wrap,
    }


def extract_still(path: Path, index: int, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["ffmpeg", "-v", "error", "-nostdin", "-y", "-i", str(path),
           "-vf", f"select=eq(n\\,{index})", "-frames:v", "1", "-update", "1", str(dest)]
    try:
        subprocess.run(cmd, check=True, capture_output=True, timeout=300)
    except subprocess.CalledProcessError as exc:
        raise MetricsError(f"could not extract frame {index} of {path}: {exc.stderr.decode(errors='replace')}") from exc


def find_still(bg_dir: Path, stem: str) -> Path:
    found = [bg_dir / f"{stem}{ext}" for ext in STILL_EXTS if (bg_dir / f"{stem}{ext}").is_file()]
    if len(found) != 1:
        raise MetricsError(f"expected exactly one still for {stem} in {bg_dir}, found {[p.name for p in found]}")
    return found[0]


def measure(loop: Loop, out_dir: Path, evidence_dir: Path) -> tuple[LoopMetrics, list[dict]]:
    video = out_dir / f"{loop.stem}.mp4"
    manifest_path = evidence_dir / "render" / f"{loop.stem}.json"
    if not video.is_file():
        raise MetricsError(f"missing {video}; render it first")
    if not manifest_path.is_file():
        raise MetricsError(f"missing {manifest_path}; render it with render.py video")
    m = json.loads(manifest_path.read_text(encoding="utf-8"))
    w, h, fps, frames = m["width"], m["height"], m["fps"], m["frames"]
    probe = ffprobe(video)
    still = find_still(out_dir.parent, loop.stem)
    still_probe = ffprobe(still)

    f0 = render_rgb(loop, w, h, fps, index=0).astype(np.int16)
    f1 = render_rgb(loop, w, h, fps, index=1).astype(np.int16)
    fN = render_rgb(loop, w, h, fps, index=frames).astype(np.int16)
    fL = render_rgb(loop, w, h, fps, index=frames - 1).astype(np.int16)
    seam = np.abs(fN - f0)
    seam_mad, seam_max = float(seam.mean()), int(seam.max())
    motion_mad = float(np.abs(f1 - f0).mean())
    with Image.open(still) as img:
        still_rgb = np.asarray(img.convert("RGB")).astype(np.int16)
    still_mad = float(np.abs(still_rgb - f0).mean()) if still_rgb.shape == f0.shape else float("inf")
    wrap_raw = float(np.abs(f0 - fL).mean())   # the loop point as the generator draws it

    d = decoded_luma_stats(video, w, h)
    stills = evidence_dir / "stills"
    extract_still(video, 0, stills / f"{loop.stem}-f0000.png")
    extract_still(video, frames // 2, stills / f"{loop.stem}-f{frames // 2:04d}.png")

    flicker_limit = max(FLICKER_RATIO * d["consec_mad_median"], FLICKER_FLOOR)
    lm = LoopMetrics(
        loop=loop.stem, file=video.name, frames_decoded=d["frames"],
        seam_mad_raw=seam_mad, seam_maxabs_raw=seam_max, motion_mad_raw=motion_mad, wrap_mad_raw=wrap_raw,
        wrap_mad_decoded=d["wrap_mad"], consec_mad_median=d["consec_mad_median"], consec_mad_max=d["consec_mad_max"],
        near_black_mean=d["near_black_mean"], near_black_min=d["near_black_min"],
        peak_luma=d["peak_luma"], peak_luma_p9999=d["peak_luma_p9999"],
        seamless=(seam_mad <= SEAM_LIMIT and d["frames"] == frames and d["wrap_mad"] <= flicker_limit
                  and wrap_raw <= max(FLICKER_RATIO * motion_mad, FLICKER_FLOOR)),
        dark_enough=d["near_black_mean"] >= NEAR_BLACK_MIN_SHARE,
        no_flicker=d["consec_mad_max"] <= flicker_limit,
        still_file=still.name, still_mad_vs_f0=still_mad,
        still_ok=still_mad <= STILL_MAD_LIMIT,
    )
    return lm, [probe, still_probe]


TSV_COLUMNS = [
    ("loop", "loop"), ("file", "file"), ("frames", "frames_decoded"),
    ("seam_mad_raw_f0_vs_fT", "seam_mad_raw"), ("seam_maxabs_raw", "seam_maxabs_raw"),
    ("motion_mad_raw_f0_vs_f1", "motion_mad_raw"), ("wrap_mad_raw_fN-1_vs_f0", "wrap_mad_raw"),
    ("wrap_mad_decoded_last_to_first", "wrap_mad_decoded"),
    ("consec_mad_median", "consec_mad_median"), ("consec_mad_max", "consec_mad_max"),
    ("near_black_mean", "near_black_mean"), ("near_black_min", "near_black_min"),
    ("peak_luma", "peak_luma"), ("peak_luma_p99.99", "peak_luma_p9999"),
    ("still", "still_file"), ("still_mad_vs_generator_f0", "still_mad_vs_f0"),
]


def write_tsv(rows: list[LoopMetrics], dest: Path) -> None:
    lines = [
        "# MAD values are mean absolute differences in 8-bit code values: raw = generator RGB at full size,",
        "# decoded = luma plane of the encoded MP4. near_black = share of pixels with luma < 0.08 (decoded).",
        f"# Pass: seam_mad_raw <= {SEAM_LIMIT}; near_black_mean >= {NEAR_BLACK_MIN_SHARE}; consec_mad_max and the",
        f"# wrap pair <= max({FLICKER_RATIO} x consec_mad_median, {FLICKER_FLOOR});",
        f"# raw wrap <= max({FLICKER_RATIO} x raw motion, {FLICKER_FLOOR}); decoded frame count = loop frames;",
        f"# one still per loop beside loops/, full size, within {STILL_MAD_LIMIT} MAD of the generator's frame 0.",
        "\t".join([c for c, _ in TSV_COLUMNS] + ["verdict"]),
    ]
    for r in rows:
        vals = []
        for _, attr in TSV_COLUMNS:
            v = getattr(r, attr)
            vals.append(f"{v:.4f}" if isinstance(v, float) else str(v))
        lines.append("\t".join(vals + [r.verdict]))
    dest.write_text("\n".join(lines) + "\n", encoding="utf-8")


def _measure_job(args: tuple[str, str, str, str]) -> tuple[dict, list[dict]]:
    key, out_dir, evidence_dir, theme = args
    loop = resolve_loops([key], theme)[0]
    lm, probes = measure(loop, Path(out_dir), Path(evidence_dir))
    return asdict(lm), probes


MEDIA_EXTS = (".jpg", ".jpeg", ".png", ".gif", ".bmp", ".webp", ".mp4", ".m4v", ".mov", ".webm", ".mkv", ".avi")


def check_layout(loops_dir: Path, dest: Path, theme: str = "hyper-black") -> bool:
    """Record what `omarchy theme bg next` will cycle through and check the pairing.

    Mirrors omarchy-theme-bg-next: files directly in backgrounds/ with a media
    extension, ordered by `sort -z`. Each must be a still with loops/<stem>.mp4.
    """
    bg_dir = loops_dir.parent
    names = [p.name for p in bg_dir.iterdir() if p.is_file() and p.suffix.lower() in MEDIA_EXTS]
    ordered = subprocess.run(["sort", "-z"], input="".join(n + "\0" for n in names), capture_output=True,
                             text=True, check=True).stdout.split("\0")
    ordered = [n for n in ordered if n]
    expected = [f"{lp.stem}" for lp in resolve_loops(["all"], theme)]
    lines = [f"backgrounds/ as `omarchy theme bg next` cycles it (find -maxdepth 1 | sort -z): {bg_dir}"]
    ok = [Path(n).stem for n in ordered] == expected
    for n in ordered:
        stem, ext = Path(n).stem, Path(n).suffix.lower()
        loop = loops_dir / f"{stem}.mp4"
        paired = ext in STILL_EXTS and loop.is_file()
        ok &= paired
        lines.append(f"  {n:28s} -> loops/{stem}.mp4 {'(present)' if loop.is_file() else '(MISSING)'}")
    lines.append(f"layout: {'PASS' if ok else 'FAIL'} ({len(ordered)} entries; expected {expected[0][:2]}..{expected[-1][:2]}, each a still paired "
                 "with a loop, no other media in backgrounds/)")
    dest.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(lines[-1])
    return ok


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("loops", nargs="*", default=["all"])
    p.add_argument("--theme", default="hyper-black", choices=THEMES)
    p.add_argument("--out-dir", default=None, help="the loops/ dir; stills sit in its parent")
    p.add_argument("--evidence-dir", default=None)
    p.add_argument("--extra", nargs="*", default=[], help="more media files to ffprobe (reel, contact sheet)")
    p.add_argument("--jobs", type=int, default=3)
    args = p.parse_args(argv)
    out_dir, evidence = theme_dirs(args.theme, args.out_dir, args.evidence_dir)
    args.out_dir, args.evidence_dir = str(out_dir), str(evidence)
    evidence.mkdir(parents=True, exist_ok=True)
    try:
        loops = resolve_loops(args.loops, args.theme)
        jobs = [(lp.stem, args.out_dir, args.evidence_dir, args.theme) for lp in loops]
        with ProcessPoolExecutor(max_workers=max(1, args.jobs)) as pool:
            results = list(pool.map(_measure_job, jobs))
        rows = [LoopMetrics(**r) for r, _ in results]
        probes = [pr for _, prs in results for pr in prs]
        for extra in args.extra:
            probes.append(ffprobe(Path(extra)))
    except (MetricsError, KeyError, OSError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    write_tsv(rows, evidence / "loop-metrics.tsv")
    layout_ok = check_layout(Path(args.out_dir), evidence / "layout.txt", args.theme)
    probe_dir = evidence / "ffprobe"
    probe_dir.mkdir(exist_ok=True)
    summary = []
    for pr in probes:
        name = Path(pr["file"]).name
        (probe_dir / f"{name}.json").write_text(json.dumps(pr["raw"], indent=2) + "\n", encoding="utf-8")
        summary.append({k: v for k, v in pr.items() if k != "raw"})
    (evidence / "ffprobe.json").write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    for r in rows:
        print(f"{r.loop:20s} seam {r.seam_mad_raw:.4f}  motion {r.motion_mad_raw:.3f}  wrap raw {r.wrap_mad_raw:.3f} "
              f"dec {r.wrap_mad_decoded:.3f}  "
              f"consec med {r.consec_mad_median:.3f} max {r.consec_mad_max:.3f}  black {r.near_black_mean:.3f} "
              f"(min {r.near_black_min:.3f})  peak {r.peak_luma:.3f}  still {r.still_mad_vs_f0:.3f}  {r.verdict}")
    return 0 if layout_ok and all(r.verdict == "PASS" for r in rows) else 1


if __name__ == "__main__":
    sys.exit(main())
