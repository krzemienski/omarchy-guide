"""Load palette.toml and turn it into GLSL constants.

Colors are authored as sRGB hex and converted to linear light, because the
shaders blend light additively and only encode back to sRGB at the end.
"""

from __future__ import annotations

import re
import tomllib
from dataclasses import dataclass
from pathlib import Path

PALETTE_PATH = Path(__file__).resolve().parent / "palette.toml"

# Every key the shaders reference. A missing key is a hard error so a palette
# swap cannot silently fall back to black.
REQUIRED_COLORS: tuple[str, ...] = (
    "background", "foreground", "cursor", "selection", "border",
    "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white",
    "bright_black", "bright_red", "bright_green", "bright_yellow", "bright_blue",
    "bright_magenta", "bright_cyan", "bright_white",
    "orange", "cursor_green",
)
REQUIRED_ALPHAS: tuple[str, ...] = ("cursor",)

_HEX = re.compile(r"^#([0-9a-fA-F]{6})$")
_KEY = re.compile(r"^[a-z][a-z0-9_]*$")


class PaletteError(ValueError):
    """palette.toml is missing a key or holds a value that is not a color."""


@dataclass(frozen=True)
class Palette:
    colors: dict[str, str]   # key -> "#RRGGBB" (sRGB)
    alphas: dict[str, float]  # key -> 0..1

    def linear(self, key: str) -> tuple[float, float, float]:
        return hex_to_linear(self.colors[key])

    def srgb(self, key: str) -> tuple[int, int, int]:
        return hex_to_rgb8(self.colors[key])


def hex_to_rgb8(value: str) -> tuple[int, int, int]:
    match = _HEX.match(value)
    if not match:
        raise PaletteError(f"{value!r} is not a #RRGGBB color")
    raw = match.group(1)
    return int(raw[0:2], 16), int(raw[2:4], 16), int(raw[4:6], 16)


def srgb_to_linear(channel: float) -> float:
    """IEC 61966-2-1 sRGB decode for one channel in 0..1."""
    if channel <= 0.04045:
        return channel / 12.92
    return ((channel + 0.055) / 1.055) ** 2.4


def hex_to_linear(value: str) -> tuple[float, float, float]:
    r, g, b = hex_to_rgb8(value)
    return srgb_to_linear(r / 255.0), srgb_to_linear(g / 255.0), srgb_to_linear(b / 255.0)


def load_palette(path: Path = PALETTE_PATH) -> Palette:
    try:
        data = tomllib.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise PaletteError(f"palette file not found: {path}") from exc
    except tomllib.TOMLDecodeError as exc:
        raise PaletteError(f"{path} is not valid TOML: {exc}") from exc

    colors_raw = data.get("colors")
    alphas_raw = data.get("alpha", {})
    if not isinstance(colors_raw, dict):
        raise PaletteError(f"{path} has no [colors] table")
    if not isinstance(alphas_raw, dict):
        raise PaletteError(f"{path}: [alpha] must be a table")

    colors: dict[str, str] = {}
    for key, value in colors_raw.items():
        if not _KEY.match(key):
            raise PaletteError(f"color key {key!r} must be lower_snake_case")
        if not isinstance(value, str):
            raise PaletteError(f"color {key} must be a \"#RRGGBB\" string, got {value!r}")
        hex_to_rgb8(value)  # validates
        colors[key] = value.upper()

    alphas: dict[str, float] = {}
    for key, value in alphas_raw.items():
        if not _KEY.match(key):
            raise PaletteError(f"alpha key {key!r} must be lower_snake_case")
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not 0.0 <= float(value) <= 1.0:
            raise PaletteError(f"alpha {key} must be a number in 0..1, got {value!r}")
        alphas[key] = float(value)

    missing = [k for k in REQUIRED_COLORS if k not in colors]
    missing += [f"alpha.{k}" for k in REQUIRED_ALPHAS if k not in alphas]
    if missing:
        raise PaletteError(f"{path} is missing: {', '.join(missing)}")
    return Palette(colors=colors, alphas=alphas)


def glsl_constants(palette: Palette) -> str:
    """GLSL `const` lines: C_<KEY> as linear vec3, A_<KEY> as float."""
    lines = ["// generated from palette.toml (linear light)"]
    for key in sorted(palette.colors):
        r, g, b = palette.linear(key)
        lines.append(f"const vec3 C_{key.upper()} = vec3({r:.8f}, {g:.8f}, {b:.8f}); // {palette.colors[key]}")
    for key in sorted(palette.alphas):
        lines.append(f"const float A_{key.upper()} = {palette.alphas[key]:.6f};")
    return "\n".join(lines) + "\n"


# ---- the other Hyper themes: palettes/NAME.toml is the single colour source ----

THEME_PALETTE_DIR = Path(__file__).resolve().parents[2] / "share" / "hyper-themes" / "palettes"


def load_theme_palette(name: str, directory: Path = THEME_PALETTE_DIR) -> Palette:
    """Build a Palette (the keys the shaders know) from share/hyper-themes/palettes/NAME.toml.

    Mapping: the terminal colors come from [colors]; `white` is the foreground,
    `bright_black` the muted gray, `cursor_green` the theme's bright green.
    Two keys are new and only the newer scenes use them: `second` (the second
    animation colour) and `accent` (the theme's own colour, equal to `cursor`).
    """
    path = directory / f"{name}.toml"
    try:
        data = tomllib.loads(path.read_text(encoding="utf-8"))
    except FileNotFoundError as exc:
        raise PaletteError(f"theme palette not found: {path}") from exc
    except tomllib.TOMLDecodeError as exc:
        raise PaletteError(f"{path} is not valid TOML: {exc}") from exc
    c = data.get("colors")
    if not isinstance(c, dict):
        raise PaletteError(f"{path} has no [colors] table")
    try:
        colors = {
            "background": c["background"], "foreground": c["foreground"], "cursor": data["cursor"],
            "selection": c["selection"], "border": "#333333", "black": "#000000", "white": c["foreground"],
            "bright_black": c["muted"], "bright_white": c["bright_foreground"], "orange": c["orange"],
            "cursor_green": c["bright_green"], "second": data["second"], "accent": c["accent"],
        }
        for k in ("red", "green", "yellow", "blue", "magenta", "cyan"):
            colors[k] = c[k]
            colors[f"bright_{k}"] = c[f"bright_{k}"]
    except KeyError as exc:
        raise PaletteError(f"{path} is missing {exc}") from exc
    for key, value in colors.items():
        hex_to_rgb8(value)
        colors[key] = value.upper()
    missing = [k for k in REQUIRED_COLORS if k not in colors]
    if missing:
        raise PaletteError(f"{path}: palette is missing {', '.join(missing)}")
    return Palette(colors=colors, alphas={"cursor": 0.8})


def palette_for(theme: str) -> Palette:
    """hyper-black keeps its own palette.toml (its renders are hash-checked); the rest read palettes/."""
    return load_palette() if theme == "hyper-black" else load_theme_palette(theme)
