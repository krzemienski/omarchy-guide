from pathlib import Path

import pytest

from palette import PaletteError, glsl_constants, hex_to_linear, hex_to_rgb8, load_palette, srgb_to_linear


def test_shipped_palette_loads_and_has_hyper_cursor():
    pal = load_palette()
    assert pal.colors["cursor"] == "#F81CE5"
    assert pal.alphas["cursor"] == pytest.approx(0.8)


def test_srgb_decode_known_values():
    assert srgb_to_linear(0.0) == 0.0
    assert srgb_to_linear(1.0) == pytest.approx(1.0)
    assert srgb_to_linear(0.5) == pytest.approx(0.21404, abs=1e-5)
    assert hex_to_linear("#000000") == (0.0, 0.0, 0.0)


@pytest.mark.parametrize("bad", ["F81CE5", "#F81CE", "#GG0000", "#F81CE5FF", ""])
def test_bad_hex_is_rejected(bad):
    with pytest.raises(PaletteError):
        hex_to_rgb8(bad)


def _write(tmp_path: Path, body: str) -> Path:
    p = tmp_path / "palette.toml"
    p.write_text(body, encoding="utf-8")
    return p


def test_missing_key_names_the_key(tmp_path):
    shipped = load_palette()
    lines = [f'{k} = "{v}"' for k, v in shipped.colors.items() if k != "orange"]
    path = _write(tmp_path, "[colors]\n" + "\n".join(lines) + "\n[alpha]\ncursor = 0.8\n")
    with pytest.raises(PaletteError, match="orange"):
        load_palette(path)


def test_alpha_out_of_range_is_rejected(tmp_path):
    shipped = load_palette()
    lines = [f'{k} = "{v}"' for k, v in shipped.colors.items()]
    path = _write(tmp_path, "[colors]\n" + "\n".join(lines) + "\n[alpha]\ncursor = 1.5\n")
    with pytest.raises(PaletteError, match="alpha cursor"):
        load_palette(path)


def test_invalid_toml_is_a_palette_error(tmp_path):
    with pytest.raises(PaletteError, match="not valid TOML"):
        load_palette(_write(tmp_path, "[colors\n"))


def test_glsl_constants_cover_every_key():
    pal = load_palette()
    src = glsl_constants(pal)
    for key in pal.colors:
        assert f"const vec3 C_{key.upper()} =" in src
    assert "const float A_CURSOR = 0.800000;" in src
