"""Headless GPU renderer: one loop's shader -> bloom -> composite -> I420/RGB.

Uses moderngl on a headless EGL context (no display needed). Every pass draws
one fullscreen triangle. Output is produced already quantized and dithered
in the GPU, so the CPU only copies bytes to ffmpeg.
"""

from __future__ import annotations

import math
import subprocess
from dataclasses import dataclass
from pathlib import Path

import moderngl
import numpy as np
from PIL import Image, ImageDraw, ImageFont

from loops import SHADER_DIR, Loop, TextSpec, rain_glyphs
from palette import Palette, glsl_constants

GLSL_VERSION = "#version 430 core\n"
VERTEX_SHADER = GLSL_VERSION + """
void main() {
    vec2 p = vec2(float((gl_VertexID << 1) & 2), float(gl_VertexID & 2));
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
"""
SCENE_MAIN = """
out vec4 fragColor;
void main() { fragColor = vec4(max(scene(gl_FragCoord.xy), vec3(0.0)), 1.0); }
"""
FONT_QUERY = "JetBrainsMono Nerd Font:style=Regular"


class EngineError(RuntimeError):
    """The GPU context, a shader, or an input could not be set up."""


def create_context() -> moderngl.Context:
    try:
        return moderngl.create_standalone_context(backend="egl", require=430)
    except Exception as exc:  # moderngl raises plain Exception subclasses from glcontext
        raise EngineError(f"headless EGL OpenGL 4.3 context failed: {exc}") from exc


def resolve_font(query: str = FONT_QUERY) -> Path:
    """Path of the monospace font used for text textures (via fontconfig)."""
    for q in (query, "monospace"):
        try:
            out = subprocess.run(["fc-match", "-f", "%{file}", q], capture_output=True, text=True,
                                 timeout=10, check=True).stdout.strip()
        except (OSError, subprocess.SubprocessError):
            continue
        if out and Path(out).is_file():
            return Path(out)
    raise EngineError(f"no font found for {query!r} or monospace (is fontconfig installed?)")


def parse_resolution(text: str) -> tuple[int, int]:
    try:
        w_s, h_s = text.lower().split("x")
        w, h = int(w_s), int(h_s)
    except ValueError as exc:
        raise EngineError(f"resolution must look like 3840x2400, got {text!r}") from exc
    if w < 64 or h < 64 or w > 8192 or h > 8192:
        raise EngineError(f"resolution {w}x{h} is outside 64..8192")
    if w % 4 or h % 4:
        raise EngineError(f"resolution {w}x{h} must be a multiple of 4 (I420 chroma and quarter-res bloom)")
    return w, h


@dataclass(frozen=True)
class TextTexture:
    texture: moderngl.Texture
    px: tuple[float, float, float, float]  # width, height, cell width, ascent


def _assemble(palette: Palette, body: str, defines: tuple[str, ...] = ()) -> str:
    common = (SHADER_DIR / "common.glsl").read_text(encoding="utf-8")
    head = GLSL_VERSION + "".join(f"#define {d}\n" for d in defines)
    return head + glsl_constants(palette) + common + "\n" + body


class Renderer:
    """Renders frames of one loop at a fixed size. Not thread-safe."""

    def __init__(self, loop: Loop, palette: Palette, width: int, height: int, fps: int,
                 ctx: moderngl.Context | None = None):
        if width % 4 or height % 4:
            raise EngineError(f"resolution {width}x{height} must be a multiple of 4")
        if fps <= 0:
            raise EngineError(f"fps must be positive, got {fps}")
        self.loop = loop
        self.width, self.height, self.fps = width, height, fps
        self.frames = loop.seconds * fps
        self._own_ctx = ctx is None
        self.ctx = ctx or create_context()
        self.font_path: Path | None = None
        try:
            self._build(palette)
        except Exception:
            self.release()
            raise

    # ---- setup ----
    def _program(self, source: str, label: str) -> moderngl.Program:
        try:
            return self.ctx.program(vertex_shader=VERTEX_SHADER, fragment_shader=source)
        except moderngl.Error as exc:
            raise EngineError(f"{label}: shader compile/link failed:\n{exc}") from exc

    def _tex(self, w: int, h: int, components: int, dtype: str, linear: bool) -> moderngl.Texture:
        t = self.ctx.texture((w, h), components, dtype=dtype)
        f = moderngl.LINEAR if linear else moderngl.NEAREST
        t.filter = (f, f)
        t.repeat_x = False
        t.repeat_y = False
        return t

    def _build(self, palette: Palette) -> None:
        if not self.loop.shader_path.is_file():
            raise EngineError(f"missing shader {self.loop.shader_path}")
        scene_src = self.loop.shader_path.read_text(encoding="utf-8")
        post_src = (SHADER_DIR / "post.glsl").read_text(encoding="utf-8")
        self.p_scene = self._program(_assemble(palette, scene_src + SCENE_MAIN), self.loop.stem)
        self.p_down = self._program(_assemble(palette, post_src, ("PASS_DOWNSAMPLE",)), "downsample")
        self.p_blur = self._program(_assemble(palette, post_src, ("PASS_BLUR",)), "blur")
        self.p_comp = self._program(_assemble(palette, post_src, ("PASS_COMPOSITE",)), "composite")
        self.p_y = self._program(_assemble(palette, post_src, ("PASS_OUT_Y",)), "out-y")
        self.p_c = self._program(_assemble(palette, post_src, ("PASS_OUT_C",)), "out-c")
        self.p_rgb = self._program(_assemble(palette, post_src, ("PASS_OUT_RGB",)), "out-rgb")
        self.vaos = {name: self.ctx.vertex_array(p, []) for name, p in (
            ("scene", self.p_scene), ("down", self.p_down), ("blur", self.p_blur), ("comp", self.p_comp),
            ("y", self.p_y), ("c", self.p_c), ("rgb", self.p_rgb))}

        w, h = self.width, self.height
        qw, qh = w // 4, h // 4
        self.t_scene = self._tex(w, h, 4, "f2", linear=True)
        self.t_q = [self._tex(qw, qh, 4, "f2", linear=True) for _ in range(3)]  # down, blurA, blurB
        self.t_tmp = self._tex(qw, qh, 4, "f2", linear=False)
        self.t_disp = self._tex(w, h, 4, "f2", linear=False)
        self.t_y = self._tex(w, h, 1, "f1", linear=False)
        self.t_u = self._tex(w // 2, h // 2, 1, "f1", linear=False)
        self.t_v = self._tex(w // 2, h // 2, 1, "f1", linear=False)
        self.t_rgb = self._tex(w, h, 4, "f1", linear=False)
        fb = self.ctx.framebuffer
        self.f_scene = fb(color_attachments=[self.t_scene])
        self.f_q = [fb(color_attachments=[t]) for t in self.t_q]
        self.f_tmp = fb(color_attachments=[self.t_tmp])
        self.f_disp = fb(color_attachments=[self.t_disp])
        self.f_y = fb(color_attachments=[self.t_y])
        self.f_u = fb(color_attachments=[self.t_u])
        self.f_v = fb(color_attachments=[self.t_v])
        self.f_rgb = fb(color_attachments=[self.t_rgb])

        self.texts: dict[str, TextTexture] = {}
        for spec in self.loop.texts:
            self.texts[spec.uniform] = self._text_texture(spec)
        if self.loop.glyphs:
            self._set_raw(self.p_scene, "uGlyphs", rain_glyphs().astype("<u4").tobytes(), required=True)

        post = self.loop.post
        self._set(self.p_comp, "uExposure", post.exposure)
        self._set(self.p_comp, "uBloomAStr", post.bloom_fine[1])
        self._set(self.p_comp, "uBloomBStr", post.bloom_wide[1])
        self._set(self.p_comp, "uToe", post.toe)
        self._set(self.p_comp, "uKnee", post.knee)
        self._set(self.p_comp, "uVignette", post.vignette)
        self._set(self.p_comp, "uGrain", post.grain)
        self.sigma_a = max(0.6, post.bloom_fine[0] * h / 4.0)
        self.sigma_b = max(0.6, post.bloom_wide[0] * h / 4.0)
        self.ctx.disable(moderngl.BLEND | moderngl.DEPTH_TEST)

    def _text_texture(self, spec: TextSpec) -> TextTexture:
        if self.font_path is None:
            self.font_path = resolve_font()
        size = max(8, round(spec.em * self.height))
        font = ImageFont.truetype(str(self.font_path), size=size)
        ascent, descent = font.getmetrics()
        tw = max(1, math.ceil(font.getlength(spec.text)))
        th = ascent + descent
        img = Image.new("L", (tw, th), 0)
        ImageDraw.Draw(img).text((0, 0), spec.text, font=font, fill=255, anchor="la")
        data = img.transpose(Image.Transpose.FLIP_TOP_BOTTOM).tobytes()
        tex = self.ctx.texture((tw, th), 1, data, alignment=1)
        tex.filter = (moderngl.NEAREST, moderngl.NEAREST)
        tex.repeat_x = tex.repeat_y = False
        cell = font.getlength("M")
        return TextTexture(tex, (float(tw), float(th), float(cell), float(ascent)))

    @staticmethod
    def _set(prog: moderngl.Program, name: str, value, required: bool = False) -> None:
        # The GLSL compiler drops unused uniforms; that is fine unless required.
        if name in prog:
            prog[name].value = value
        elif required:
            raise EngineError(f"uniform {name} is not used by the shader")

    @staticmethod
    def _set_raw(prog: moderngl.Program, name: str, data: bytes, required: bool = False) -> None:
        if name in prog:
            prog[name].write(data)
        elif required:
            raise EngineError(f"uniform {name} is not used by the shader")

    def _draw(self, vao: str, fbo: moderngl.Framebuffer) -> None:
        fbo.use()
        self.vaos[vao].render(moderngl.TRIANGLES, vertices=3)

    # ---- per frame ----
    def phase(self, index: int) -> float:
        return index / self.frames

    def render(self, index: int) -> None:
        """Run scene, bloom and composite for frame `index` (0..N, N == wrap)."""
        if index < 0:
            raise EngineError(f"frame index must be >= 0, got {index}")
        w, h = float(self.width), float(self.height)
        frame_mod = index % self.frames
        for prog in (self.p_scene, self.p_comp):
            self._set(prog, "uRes", (w, h))
            self._set(prog, "uPhase", index / self.frames)
            self._set(prog, "uFrame", frame_mod)
        unit = 0
        for name, tt in self.texts.items():
            tt.texture.use(location=unit)
            self._set(self.p_scene, name, unit)
            self._set(self.p_scene, name + "Px", tt.px)
            unit += 1
        self._draw("scene", self.f_scene)

        # bloom: quarter-res box downsample, then two separable Gaussians
        self.t_scene.use(location=0)
        self._set(self.p_down, "uSrc", 0)
        self._set(self.p_down, "uSrcRes", (w, h))
        self._draw("down", self.f_q[0])
        for dst, sigma in ((1, self.sigma_a), (2, self.sigma_b)):
            self._set(self.p_blur, "uSigma", float(sigma))
            self._set(self.p_blur, "uSrc", 0)
            self.t_q[0].use(location=0)
            self._set(self.p_blur, "uDir", (1, 0))
            self._draw("blur", self.f_tmp)
            self.t_tmp.use(location=0)
            self._set(self.p_blur, "uDir", (0, 1))
            self._draw("blur", self.f_q[dst])

        self.t_scene.use(location=0)
        self.t_q[1].use(location=1)
        self.t_q[2].use(location=2)
        self._set(self.p_comp, "uScene", 0)
        self._set(self.p_comp, "uBloomA", 1)
        self._set(self.p_comp, "uBloomB", 2)
        self._draw("comp", self.f_disp)

    def i420_size(self) -> int:
        return self.width * self.height * 3 // 2

    def read_i420_into(self, buf: bytearray) -> None:
        """Quantize the last rendered frame to BT.709 limited-range I420 into buf."""
        if len(buf) != self.i420_size():
            raise EngineError(f"I420 buffer must be {self.i420_size()} bytes, got {len(buf)}")
        self.t_disp.use(location=0)
        for prog in (self.p_y, self.p_c):
            self._set(prog, "uDisp", 0)
            self._set(prog, "uRes", (float(self.width), float(self.height)))
        self._draw("y", self.f_y)
        self._set(self.p_c, "uPlane", 0)
        self._draw("c", self.f_u)
        self._set(self.p_c, "uPlane", 1)
        self._draw("c", self.f_v)
        ysz = self.width * self.height
        csz = ysz // 4
        self.f_y.read_into(buf, components=1, alignment=1, write_offset=0)
        self.f_u.read_into(buf, components=1, alignment=1, write_offset=ysz)
        self.f_v.read_into(buf, components=1, alignment=1, write_offset=ysz + csz)

    def read_rgb(self) -> np.ndarray:
        """The last rendered frame as dithered 8-bit sRGB, shape (H, W, 3), row 0 = top."""
        self.t_disp.use(location=0)
        self._set(self.p_rgb, "uDisp", 0)
        self._set(self.p_rgb, "uRes", (float(self.width), float(self.height)))
        self._draw("rgb", self.f_rgb)
        raw = self.f_rgb.read(components=3, alignment=1)
        return np.frombuffer(raw, dtype=np.uint8).reshape(self.height, self.width, 3)

    def release(self) -> None:
        gl_types = (moderngl.Texture, moderngl.Framebuffer, moderngl.Program, moderngl.VertexArray)
        for obj in list(vars(self).values()):
            items = obj.values() if isinstance(obj, dict) else obj if isinstance(obj, list) else [obj]
            for item in items:
                if isinstance(item, TextTexture):
                    item = item.texture
                if isinstance(item, gl_types):
                    item.release()
        if self._own_ctx and getattr(self, "ctx", None) is not None:
            self.ctx.release()
            self.ctx = None
