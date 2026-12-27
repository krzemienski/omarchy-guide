#!/usr/bin/env python3
"""Check and preview the Ghostty custom shaders in share/hyper-themes/ghostty/shaders/.

  check          wrap each shader the way Ghostty does and run glslangValidator (Vulkan
                 rules, which is what Ghostty compiles to before translating to Metal),
                 then spirv-val on the SPIR-V
  render         draw each shader off-screen over a picture of terminal text, at three
                 moments, and write PNGs (GL 4.3 on the headless EGL context)
  bench          GPU time per frame at 3840x2400 (GL timer query, 300 frames)

Ghostty's own wrapper (version 430 core, a `Globals` std140 block, iChannel0 at
binding 0, mainImage called from main with gl_FragCoord) is copied below, read from
Ghostty 1.4.0's binary. For the off-screen render the block becomes plain uniforms,
which does not change what the shader computes.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

from engine import create_context, resolve_font
from loops import THEMES

GUIDE = Path(__file__).resolve().parents[2]
SHADERS = GUIDE / "share" / "hyper-themes" / "ghostty" / "shaders"
NAMES = THEMES

UNIFORMS = """
    uniform vec3  iResolution;
    uniform float iTime;
    uniform float iTimeDelta;
    uniform float iFrameRate;
    uniform int   iFrame;
    uniform float iChannelTime[4];
    uniform vec3  iChannelResolution[4];
    uniform vec4  iMouse;
    uniform vec4  iDate;
    uniform float iSampleRate;
    uniform vec4  iCurrentCursor;
    uniform vec4  iPreviousCursor;
    uniform vec4  iCurrentCursorColor;
    uniform vec4  iPreviousCursorColor;
    uniform int   iCurrentCursorStyle;
    uniform int   iPreviousCursorStyle;
    uniform int   iCursorVisible;
    uniform float iTimeCursorChange;
    uniform float iTimeFocus;
    uniform int iFocus;
    uniform vec3  iPalette[256];
    uniform vec3  iBackgroundColor;
    uniform vec3  iForegroundColor;
    uniform vec3  iCursorColor;
    uniform vec3  iCursorText;
    uniform vec3  iSelectionForegroundColor;
    uniform vec3  iSelectionBackgroundColor;
"""
DEFINES = """#define CURSORSTYLE_BLOCK        0
#define CURSORSTYLE_BLOCK_HOLLOW 1
#define CURSORSTYLE_BAR          2
#define CURSORSTYLE_UNDERLINE    3
#define CURSORSTYLE_LOCK         4
"""
GHOSTTY_PREFIX = ("#version 430 core\nlayout(binding = 1, std140) uniform Globals {" + UNIFORMS + "};\n" + DEFINES +
                  "layout(binding = 0) uniform sampler2D iChannel0;\n"
                  "layout(location = 0) in vec4 gl_FragCoord;\nlayout(location = 0) out vec4 _fragColor;\n"
                  "#define texture2D texture\n"
                  "void mainImage( out vec4 fragColor, in vec2 fragCoord );\n"
                  "void main() { mainImage (_fragColor, gl_FragCoord.xy); }\n")
LOOSE_PREFIX = ("#version 430 core\n" + UNIFORMS + DEFINES + "uniform sampler2D iChannel0;\nout vec4 _fragColor;\n"
                "void mainImage( out vec4 fragColor, in vec2 fragCoord );\n"
                "void main() { mainImage (_fragColor, gl_FragCoord.xy); }\n")
VERT = "#version 430 core\nvoid main(){vec2 p=vec2(float((gl_VertexID<<1)&2),float(gl_VertexID&2));gl_Position=vec4(p*2.0-1.0,0.0,1.0);}\n"


def check(names: list[str]) -> int:
    bad = 0
    for name in names:
        src = (SHADERS / f"{name}.glsl").read_text(encoding="utf-8")
        with tempfile.TemporaryDirectory() as d:
            frag = Path(d) / f"{name}.frag"
            frag.write_text(GHOSTTY_PREFIX + src, encoding="utf-8")
            spv = Path(d) / f"{name}.spv"
            r = subprocess.run(["glslangValidator", "-V", "--target-env", "vulkan1.1", "-o", str(spv), str(frag)],
                               capture_output=True, text=True)
            msg = (r.stdout + r.stderr).strip()
            ok = r.returncode == 0
            if ok:
                v = subprocess.run(["spirv-val", "--target-env", "vulkan1.1", str(spv)], capture_output=True, text=True)
                ok = v.returncode == 0
                msg += "\n" + (v.stderr or "spirv-val: ok").strip()
        print(f"{name}: {'ok' if ok else 'FAIL'}\n  " + msg.replace("\n", "\n  "))
        bad += not ok
    return 1 if bad else 0


# ---- a realistic picture of terminal text ----

def terminal_picture(w: int, h: int, theme: str) -> np.ndarray:
    """RGBA picture of a terminal: black, anti-aliased text, a selection, a cursor,
    a panel of a lighter background, as a shader would see it in iChannel0."""
    import tomllib
    pal = tomllib.loads((GUIDE / "share" / "hyper-themes" / "palettes" / f"{theme}.toml").read_text())
    c = pal["colors"]
    img = Image.new("RGB", (w, h), (0, 0, 0))
    dr = ImageDraw.Draw(img)
    size = max(12, round(h / 44))
    font = ImageFont.truetype(str(resolve_font()), size=size)
    cw, lh = font.getlength("M"), int(size * 1.35)
    col = lambda k: tuple(int(c[k][i:i + 2], 16) for i in (1, 3, 5))  # noqa: E731
    fg, accent, green, red, yel, blue, muted = (col("foreground"), col("accent"), col("green"), col("red"),
                                                col("yellow"), col("blue"), col("muted"))
    lines = [
        [("~/code/site ", blue), ("main ", accent), ("\u276f ", accent), ("git status", fg)],
        [("On branch main", fg)],
        [("Changes not staged for commit:", fg)],
        [("        modified:   ", red), ("src/render/loop.py", red)],
        [("        modified:   ", red), ("shaders/themes/scope-sweep.glsl", red)],
        [("", fg)],
        [("~/code/site ", blue), ("main ", accent), ("\u276f ", accent), ("git diff --stat", fg)],
        [(" src/render/loop.py | 14 ", fg), ("+++++++++", green), ("-----", red)],
        [(" 1 file changed, 9 insertions(+), 5 deletions(-)", muted)],
        [("", fg)],
        [("~/code/site ", blue), ("main ", accent), ("\u276f ", accent), ("cargo test --release", fg)],
        [("   Compiling site v0.4.2 (/home/user/code/site)", muted)],
        [("    Finished `release` profile [optimized] in 6.41s", muted)],
        [("     Running unittests src/lib.rs", fg)],
        [("test frame::seam_is_exact ... ", fg), ("ok", green)],
        [("test frame::palette_roundtrip ... ", fg), ("ok", green)],
        [("test encode::size_budget ... ", fg), ("FAILED", red)],
        [("warning: ", yel), ("unused variable: `bloom`", fg)],
        [("", fg)],
        [("~/code/site ", blue), ("main ", accent), ("\u276f ", accent), ("ls -la", fg)],
        [("drwxr-xr-x  8 user user  4096 Dec 27 11:40 ", muted), (".", blue)],
        [("-rw-r--r--  1 user user  1587 Dec 23 15:16 ", muted), ("palette.toml", fg)],
        [("-rwxr-xr-x  1 user user  1441 Dec 23 15:05 ", muted), ("render-all.sh", green)],
        [("~/code/site ", blue), ("main ", accent), ("\u276f ", accent)],
    ]
    x0, y0 = int(cw * 2), int(lh * 1.2)
    for n, ln in enumerate(lines):
        x = x0
        for text, colr in ln:
            dr.text((x, y0 + n * lh), text, font=font, fill=colr)
            x += font.getlength(text)
    # selection (the theme's own selection color) over part of line 4
    sel = col("selection")
    sx, sy = x0 + cw * 8, y0 + 4 * lh
    dr.rectangle([sx, sy, sx + cw * 28, sy + lh], fill=sel)
    dr.text((sx, sy), "modified:   shaders/themes/s", font=font, fill=fg)
    # a panel (TUI) in the lighter background, with text on it
    px, py = int(w * 0.60), int(h * 0.12)
    dr.rectangle([px, py, int(w * 0.95), py + lh * 9], fill=col("lighter_background"))
    for i, s in enumerate(["  Files", "  > src/render", "    src/shaders", "    tests", "  Log", "    ok  seam", "    ok  size"]):
        dr.text((px + cw, py + lh * (i + 1)), s, font=font, fill=accent if i == 1 else fg)
    # cursor block at the end of the last line
    cx, cy = x0 + font.getlength("~/code/site main \u276f "), y0 + (len(lines) - 1) * lh
    dr.rectangle([cx, cy, cx + cw, cy + lh], fill=col("accent"))
    rgb = np.asarray(img)
    return np.dstack([rgb, np.full((h, w), 255, np.uint8)])


class Harness:
    def __init__(self, name: str, w: int, h: int, picture: np.ndarray | None):
        self.ctx = create_context()
        self.w, self.h = w, h
        src = (SHADERS / f"{name}.glsl").read_text(encoding="utf-8")
        self.prog = self.ctx.program(vertex_shader=VERT, fragment_shader=LOOSE_PREFIX + src)
        self.vao = self.ctx.vertex_array(self.prog, [])
        pic = picture if picture is not None else np.zeros((h, w, 4), np.uint8)
        self.tex = self.ctx.texture((w, h), 4, np.flipud(pic).tobytes())
        self.tex.filter = (self.ctx.LINEAR if hasattr(self.ctx, "LINEAR") else 9729,) * 2
        self.out = self.ctx.texture((w, h), 4, dtype="f1")
        self.fbo = self.ctx.framebuffer(color_attachments=[self.out])
        self._set("iResolution", (float(w), float(h), 1.0))

    def _set(self, k, v):
        if k in self.prog:
            self.prog[k].value = v

    def draw(self, t: float, frame: int = 0) -> None:
        self._set("iTime", t)
        self._set("iFrame", frame)
        self.tex.use(0)
        self._set("iChannel0", 0)
        self.fbo.use()
        self.vao.render(mode=self.ctx.TRIANGLES, vertices=3)

    def rgb(self) -> np.ndarray:
        raw = self.fbo.read(components=4, alignment=1)
        return np.flipud(np.frombuffer(raw, np.uint8).reshape(self.h, self.w, 4))[..., :3]

    def release(self) -> None:
        self.ctx.release()


def see_through(names: list[str], out: Path, w: int, h: int, opacity: float) -> int:
    """background-opacity < 1: the terminal texture is premultiplied RGBA (cell backgrounds
    black at alpha `opacity`, glyph pixels opaque). Composite shader output over a colourful
    desktop picture, with and without the shader, and report what the glow changes."""
    out.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(3)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    desk = np.stack([0.5 + 0.4 * np.sin(xx / 310 + 1), 0.45 + 0.35 * np.sin(yy / 240 + xx / 900), 0.55 + 0.4 * np.cos(xx / 500 - yy / 380)], -1)
    desk = np.clip(desk + rng.normal(0, 0.02, desk.shape), 0, 1)
    for name in names:
        pic = terminal_picture(w, h, name).astype(np.float32) / 255.0
        covered = pic[..., :3].max(axis=2) > 0.0
        a = np.where(covered, 1.0, opacity).astype(np.float32)       # premultiplied: black bg keeps rgb 0
        pre = np.dstack([pic[..., :3], a])
        hs = Harness(name, w, h, (pre * 255 + 0.5).astype(np.uint8))
        try:
            hs.draw(150.0)
            raw = hs.fbo.read(components=4, alignment=1)
            res = np.flipud(np.frombuffer(raw, np.uint8).reshape(h, w, 4)).astype(np.float32) / 255.0
        finally:
            hs.release()
        comp = lambda p: p[..., :3] + (1 - p[..., 3:4]) * desk  # noqa: E731  premultiplied "over"
        base, shaded = comp(pre), comp(res)
        d = (shaded - base) * 255
        text = covered & (pic[..., :3].max(axis=2) >= 0.12)
        Image.fromarray((shaded * 255 + 0.5).astype(np.uint8)).save(out / f"{name}-opacity{int(opacity * 100)}.png")
        print(f"{name} @ opacity {opacity}: change on text/selection/panel pixels max {np.abs(d[text]).max():.2f}/255; "
              f"on the see-through background mean {d[~covered].mean():.2f}, max {d[~covered].max():.1f}/255; "
              f"alpha unchanged: {bool(np.allclose(res[..., 3], a, atol=1 / 255))}")
    return 0


def render(names: list[str], out: Path, w: int, h: int) -> int:
    out.mkdir(parents=True, exist_ok=True)
    for name in names:
        pic = terminal_picture(w, h, name)
        hs = Harness(name, w, h, pic)
        try:
            frames = {}
            for label, t in (("t0", 0.0), ("t150", 150.0), ("t333", 333.0)):
                hs.draw(t)
                frames[label] = hs.rgb().copy()
                Image.fromarray(frames[label]).save(out / f"{name}-{label}.png")
            base = pic[..., :3].astype(np.int16)
            mask_black = base.max(axis=2) == 0
            added = frames["t333"].astype(np.int16) - base
            lit = ~mask_black
            changed_on_text = int(np.abs(added[lit]).max()) if lit.any() else 0
            # pixels that carry anything above the cutoff must be untouched
            strong = base.max(axis=2) >= 31  # 0.12 * 255
            untouched = int(np.abs(added[strong]).max()) if strong.any() else 0
            glow_vals = added[mask_black]
            print(f"{name}: black-area glow mean {glow_vals.mean():.2f}/255, max {int(glow_vals.max())}/255 "
                  f"(p99.9 {np.percentile(glow_vals, 99.9):.0f}); change on pixels >= 12% bright: {untouched}")
        finally:
            hs.release()
    return 0


def bench(names: list[str], w: int, h: int, frames: int) -> int:
    for name in names:
        hs = Harness(name, w, h, terminal_picture(w, h, name))
        try:
            for i in range(20):
                hs.draw(i * 0.016)
            hs.ctx.finish()
            q = hs.ctx.query(time=True)
            with q:
                for i in range(frames):
                    hs.draw(20 + i * 0.016, i)
                hs.ctx.finish()
            print(f"{name}: {q.elapsed / frames / 1e6:.3f} ms per frame at {w}x{h} (single full-screen pass)")
        finally:
            hs.release()
    return 0


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("cmd", choices=("check", "render", "bench", "seethrough"))
    p.add_argument("names", nargs="*", default=list(NAMES))
    p.add_argument("--res", default="1920x1200")
    p.add_argument("--out", default="/tmp/hyper-anim-preview/term")
    p.add_argument("--opacity", type=float, default=0.7, help="background-opacity for seethrough")
    a = p.parse_args()
    w, h = (int(x) for x in a.res.split("x"))
    if a.cmd == "check":
        return check(a.names)
    if a.cmd == "seethrough":
        return see_through(a.names, Path(a.out), w, h, a.opacity)
    if a.cmd == "render":
        return render(a.names, Path(a.out), w, h)
    return bench(a.names, 3840, 2400, 300)


if __name__ == "__main__":
    sys.exit(main())
