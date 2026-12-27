"""The ten hyper-black loops: names, timing, post settings and extra inputs.

Order matters: the number is the file prefix (01-..10-), which sorts 1..10
under Omarchy's plain `sort -z` because it is zero-padded.
"""

from __future__ import annotations

from dataclasses import dataclass, field
from pathlib import Path

import numpy as np

SHADER_DIR = Path(__file__).resolve().parent / "shaders"


@dataclass(frozen=True)
class TextSpec:
    """A string rasterized once with a monospace font and bound as a texture.

    The shader gets `sampler2D <uniform>` and `vec4 <uniform>Px` holding
    (width, height, cell width, ascent) in output pixels.
    """
    uniform: str
    text: str
    em: float  # font size as a fraction of the output height


@dataclass(frozen=True)
class Post:
    exposure: float = 1.0
    bloom_fine: tuple[float, float] = (0.004, 0.35)   # (sigma as fraction of height, strength)
    bloom_wide: tuple[float, float] = (0.035, 0.20)
    toe: float = 0.004
    knee: float = 0.6
    vignette: float = 0.25
    grain: float = 0.0


@dataclass(frozen=True)
class Loop:
    num: int
    slug: str
    title: str
    blurb: str
    seconds: int = 20  # loop period = file duration; Omarchy stock loops run 4-20 s
    post: Post = field(default_factory=Post)
    texts: tuple[TextSpec, ...] = ()
    glyphs: bool = False  # binds uGlyphs[64] (procedural 5x7 dot-matrix glyphs)
    theme: str = "hyper-black"
    shader: str = ""  # shader file under shaders/ when it is not loops/<stem>.glsl

    @property
    def stem(self) -> str:
        return f"{self.num:02d}-{self.slug}"

    @property
    def shader_path(self) -> Path:
        return SHADER_DIR / (self.shader or f"loops/{self.stem}.glsl")

    @property
    def label(self) -> str:
        return f"{self.num:02d} · {self.title}"


LOOPS: tuple[Loop, ...] = (
    Loop(1, "neon-horizon", "neon horizon",
         "Green perspective grid scrolling toward a striped red-to-orange sun, vector ridges, scanlines.",
         post=Post(bloom_fine=(0.003, 0.40), bloom_wide=(0.04, 0.20), toe=0.005)),
    Loop(2, "glow-drift", "glow drift",
         "Red, orange, green and pink light orbs orbiting behind a fine halftone screen, film grain.",
         post=Post(bloom_fine=(0.003, 0.30), bloom_wide=(0.05, 0.25), toe=0.006, grain=0.018)),
    Loop(3, "glyph-warp", "glyph warp",
         "Streams of 5x7 dot-matrix glyphs in Hyper pink flying out of a dark centre, with white and orange heads.",
         post=Post(bloom_fine=(0.0025, 0.70), bloom_wide=(0.025, 0.35), toe=0.003),
         glyphs=True),
    Loop(4, "prompt-pulse", "prompt pulse",
         "A large Hyper-pink block cursor breathing after a faint prompt, color-cycled underline.",
         post=Post(bloom_fine=(0.004, 0.45), bloom_wide=(0.06, 0.40), toe=0.003, vignette=0.2),
         texts=(TextSpec("uPrompt", "~ \u276f ", 0.15),)),
    Loop(5, "vector-ribbons", "vector ribbons",
         "Twisted oscilloscope ribbons of thin strands in ANSI red, orange, green and pink over a graticule.",
         post=Post(bloom_fine=(0.0025, 0.50), bloom_wide=(0.03, 0.30), toe=0.003)),
    Loop(6, "starfield", "starfield",
         "A slow drift through a starfield with chromatic fringes, a few warm and green stars.",
         post=Post(bloom_fine=(0.002, 0.55), bloom_wide=(0.02, 0.20), toe=0.002, vignette=0.15)),
    Loop(7, "aurora", "aurora",
         "Striated aurora curtains, green at the hem to orange to red, over a dark ridge and stars.",
         post=Post(bloom_fine=(0.003, 0.30), bloom_wide=(0.05, 0.25), toe=0.006)),
    Loop(8, "contour-drift", "contour drift",
         "Topographic contour lines drifting over a slowly morphing terrain, colored by height.",
         post=Post(bloom_fine=(0.0025, 0.40), bloom_wide=(0.03, 0.20), toe=0.003)),
    Loop(9, "ring-tunnel", "ring tunnel",
         "A dim hexagonal tunnel of dashed rings drifting toward you, red deep inside, pink near.",
         post=Post(bloom_fine=(0.003, 0.50), bloom_wide=(0.04, 0.30), toe=0.003, vignette=0.2)),
    Loop(10, "ember-field", "ember field",
         "Sparse orange and red embers rising and swaying, a faint green horizon haze.",
         post=Post(bloom_fine=(0.003, 0.60), bloom_wide=(0.035, 0.22), toe=0.003)),
)


# ---- the nine other Hyper themes: each has its own character, three loops ----
# Scenes live in shaders/themes/<theme>/NN-slug.glsl and read the theme's colours
# from share/hyper-themes/palettes/<theme>.toml (see palette.load_theme_palette).
# No scene is shared between themes: the same one in other colours looks like the same theme.

def _t(theme: str, num: int, slug: str, title: str, blurb: str, shader: str = "", **kw) -> Loop:
    return Loop(num, slug, title, blurb, theme=theme,
                shader=shader or f"themes/{theme}/{num:02d}-{slug}.glsl", **kw)


THEME_LOOPS: dict[str, tuple[Loop, ...]] = {
    "hyper-ember": (
        _t("hyper-ember", 1, "magma-flow", "magma flow",
           "A slow crust of black plates with molten orange and red seams that open and close.",
           post=Post(bloom_fine=(0.003, 0.45), bloom_wide=(0.04, 0.30), toe=0.004, vignette=0.3)),
        _t("hyper-ember", 2, "heat-pulse", "heat pulse",
           "Thin heat rings spreading from a low point past the corner, orange fading to red, over a coal glow.",
           post=Post(bloom_fine=(0.003, 0.40), bloom_wide=(0.05, 0.30), toe=0.004, vignette=0.3)),
        _t("hyper-ember", 3, "forge-sparks", "forge sparks",
           "Sparks thrown up in long arcs from below the screen, white-hot to orange to red.",
           post=Post(bloom_fine=(0.003, 0.60), bloom_wide=(0.035, 0.22), toe=0.003)),
    ),
    "hyper-phosphor": (
        _t("hyper-phosphor", 1, "phosphor-rain", "phosphor rain",
           "Sparse dot-matrix glyph columns in phosphor green with warm heads (no other theme has it).",
           glyphs=True,
           post=Post(bloom_fine=(0.0025, 0.70), bloom_wide=(0.025, 0.35), toe=0.003)),
        _t("hyper-phosphor", 2, "scope-sweep", "scope sweep",
           "A radar sweep turning over a polar graticule, lighting blips that fade like phosphor.",
           post=Post(bloom_fine=(0.0025, 0.60), bloom_wide=(0.03, 0.30), toe=0.003, vignette=0.3)),
        _t("hyper-phosphor", 3, "signal-ridges", "signal ridges",
           "Stacked line profiles of a drifting signal, each hiding the one behind it, green with lime peaks.",
           post=Post(bloom_fine=(0.0025, 0.50), bloom_wide=(0.03, 0.25), toe=0.003, vignette=0.3)),
    ),
    "hyper-violet": (
        _t("hyper-violet", 1, "prism-beams", "prism beams",
           "Long soft beams of violet and cyan swinging slowly from below the screen through a faint haze.",
           post=Post(bloom_fine=(0.004, 0.40), bloom_wide=(0.06, 0.35), toe=0.004, vignette=0.3)),
        _t("hyper-violet", 2, "caustic-net", "caustic net",
           "A fine, slowly shifting net of light lines, like caustics on a pool floor, violet to cyan.",
           post=Post(bloom_fine=(0.003, 0.40), bloom_wide=(0.04, 0.25), toe=0.005, vignette=0.3)),
        _t("hyper-violet", 3, "light-knot", "light knot",
           "One closed line of light, a torus knot, turning in space, violet to cyan with pulses running along it.",
           post=Post(bloom_fine=(0.002, 0.55), bloom_wide=(0.02, 0.20), toe=0.002, vignette=0.15)),
    ),
    "hyper-cobalt": (
        _t("hyper-cobalt", 1, "dot-sea", "dot sea",
           "A sheet of blue points rolling like deep water, amber on the highest crests.",
           post=Post(bloom_fine=(0.0025, 0.50), bloom_wide=(0.03, 0.25), toe=0.003, vignette=0.3)),
        _t("hyper-cobalt", 2, "night-traffic", "night traffic",
           "A city from the air: dim blue streets to the horizon, amber and blue-white lights streaming.",
           post=Post(bloom_fine=(0.0025, 0.60), bloom_wide=(0.03, 0.30), toe=0.003, vignette=0.3)),
        _t("hyper-cobalt", 3, "plasma-globe", "plasma globe",
           "Thin branching arcs wandering from a bright core to the glass, amber where they touch it.",
           post=Post(bloom_fine=(0.003, 0.60), bloom_wide=(0.035, 0.30), toe=0.003, vignette=0.2)),
    ),
    "hyper-gold": (
        _t("hyper-gold", 1, "honeycomb", "honeycomb",
           "A dark comb whose cells fill with warm light in slow waves.",
           post=Post(bloom_fine=(0.003, 0.40), bloom_wide=(0.04, 0.25), toe=0.004, vignette=0.35)),
        _t("hyper-gold", 2, "orrery", "orrery",
           "Tilted brass rings with fine teeth and small worlds running round a warm sun.",
           post=Post(bloom_fine=(0.0025, 0.50), bloom_wide=(0.03, 0.30), toe=0.003, vignette=0.2)),
        _t("hyper-gold", 3, "gilded-silk", "gilded silk",
           "Cloth of fine gold threads folding slowly, light along the crests, black hollows.",
           post=Post(bloom_fine=(0.003, 0.35), bloom_wide=(0.04, 0.25), toe=0.005, vignette=0.35)),
    ),
    "hyper-crimson": (
        _t("hyper-crimson", 1, "eclipse", "eclipse",
           "A black sun with red streamers breathing behind it and a steel-white bead running round the rim.",
           post=Post(bloom_fine=(0.003, 0.45), bloom_wide=(0.05, 0.30), toe=0.003, vignette=0.2)),
        _t("hyper-crimson", 2, "heartbeat", "heartbeat",
           "A monitor trace written from left to right and fading behind the pen, over faint steel rulings.",
           post=Post(bloom_fine=(0.003, 0.60), bloom_wide=(0.035, 0.35), toe=0.002, vignette=0.25)),
        _t("hyper-crimson", 3, "iris", "iris",
           "The blades of a great shutter opening and closing on a dim red light, steel edges catching it.",
           post=Post(bloom_fine=(0.0025, 0.45), bloom_wide=(0.04, 0.30), toe=0.003, vignette=0.2)),
    ),
    "hyper-ice": (
        _t("hyper-ice", 1, "ice-crystal", "ice crystal",
           "A great six-armed crystal turning slowly while light runs out along its branches.",
           post=Post(bloom_fine=(0.0025, 0.50), bloom_wide=(0.03, 0.25), toe=0.003, vignette=0.2)),
        _t("hyper-ice", 2, "cracked-ice", "cracked ice",
           "A frozen lake from above, a cold light passing underneath and showing the cracks.",
           post=Post(bloom_fine=(0.003, 0.40), bloom_wide=(0.04, 0.25), toe=0.004, vignette=0.3)),
        _t("hyper-ice", 3, "snowfall", "snowfall",
           "Snow through the dark, near flakes large and soft, far ones fine, leaning with the wind.",
           post=Post(bloom_fine=(0.0025, 0.35), bloom_wide=(0.03, 0.20), toe=0.003, vignette=0.2)),
    ),
    "hyper-mono": (
        _t("hyper-mono", 1, "tesseract", "tesseract",
           "A four-dimensional cube turning through itself, drawn as thin white wire.",
           post=Post(bloom_fine=(0.0025, 0.50), bloom_wide=(0.03, 0.22), toe=0.003, vignette=0.2)),
        _t("hyper-mono", 2, "dot-sphere", "dot sphere",
           "A globe of white points, seen through to the far side, with brighter bands washing over it.",
           post=Post(bloom_fine=(0.002, 0.40), bloom_wide=(0.03, 0.20), toe=0.003, vignette=0.2)),
        _t("hyper-mono", 3, "moire", "moir\u00e9",
           "Two sets of hairline circles crossing, and the slow figures that appear between them.",
           post=Post(bloom_fine=(0.002, 0.30), bloom_wide=(0.03, 0.20), toe=0.003, vignette=0.3)),
    ),
    "hyper-lagoon": (
        _t("hyper-lagoon", 1, "jellyfish", "jellyfish",
           "Three teal jellyfish hanging in deep water, bells opening and closing, coral hearts.",
           post=Post(bloom_fine=(0.003, 0.50), bloom_wide=(0.04, 0.35), toe=0.003, vignette=0.2)),
        _t("hyper-lagoon", 2, "shoal", "shoal",
           "Hundreds of small fish wheeling round an empty middle, a flash of light passing over them.",
           post=Post(bloom_fine=(0.002, 0.40), bloom_wide=(0.03, 0.25), toe=0.003, vignette=0.2)),
        _t("hyper-lagoon", 3, "rain-rings", "rain rings",
           "Single drops on still black water, fine rings crossing one another and dying away.",
           post=Post(bloom_fine=(0.0025, 0.45), bloom_wide=(0.035, 0.25), toe=0.003, vignette=0.25)),
    ),
}
THEMES: tuple[str, ...] = ("hyper-black", *THEME_LOOPS)


def get_loop(key: str | int, theme: str = "hyper-black") -> Loop:
    """Find a loop by number (3, "3", "03") or slug ("glyph-warp") in a theme's set."""
    text = str(key).strip()
    pool = LOOPS if theme == "hyper-black" else THEME_LOOPS[theme]
    for loop in pool:
        if text.isdigit() and int(text) == loop.num:
            return loop
        if text in (loop.slug, loop.stem):
            return loop
    names = ", ".join(loop.stem for loop in pool)
    raise KeyError(f"unknown loop {key!r} in {theme}; choose a number or one of: {names}")


# ---- procedural glyphs for the glyph scenes ----

GLYPH_SEED = 0x48595045  # "HYPE"
GLYPH_COUNT = 64


def rain_glyphs(count: int = GLYPH_COUNT, seed: int = GLYPH_SEED) -> np.ndarray:
    """Deterministic 5x7 stroke glyphs, returned as uint32 pairs (bits 0-31, 32-34).

    Bit index is row * 5 + col with row 0 at the top. Glyphs are built from
    2-4 strokes on the 5x7 lattice (some mirrored), which reads as an alien
    script rather than noise, and no font or copyrighted art is involved.
    """
    rng = np.random.default_rng(seed)
    seen: set[bytes] = set()
    out = np.zeros((count, 2), dtype=np.uint32)
    n = 0
    while n < count:
        g = np.zeros((7, 5), dtype=bool)
        for _ in range(int(rng.integers(2, 5))):
            kind = int(rng.integers(0, 4))
            r, c = int(rng.integers(0, 7)), int(rng.integers(0, 5))
            length = int(rng.integers(2, 6))
            if kind == 0:    # horizontal
                g[r, c:min(5, c + length)] = True
            elif kind == 1:  # vertical
                g[r:min(7, r + length), c] = True
            elif kind == 2:  # diagonal
                dc = 1 if rng.random() < 0.5 else -1
                for i in range(length):
                    rr, cc = r + i, c + dc * i
                    if 0 <= rr < 7 and 0 <= cc < 5:
                        g[rr, cc] = True
            else:            # corner
                g[r, c:min(5, c + 3)] = True
                g[r:min(7, r + 3), c] = True
        if rng.random() < 0.35:
            g |= g[:, ::-1]
        lit = int(g.sum())
        key = g.tobytes()
        if not 8 <= lit <= 20 or key in seen:
            continue
        seen.add(key)
        bits = 0
        for row in range(7):
            for col in range(5):
                if g[row, col]:
                    bits |= 1 << (row * 5 + col)
        out[n, 0] = bits & 0xFFFFFFFF
        out[n, 1] = bits >> 32
        n += 1
    return out
