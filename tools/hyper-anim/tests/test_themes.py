"""The three other Hyper themes: registry, palette mapping, exact seams."""

import numpy as np
import pytest

from engine import Renderer, create_context
from loops import THEME_LOOPS, THEMES
from palette import PaletteError, load_theme_palette, palette_for


@pytest.mark.parametrize("theme", list(THEME_LOOPS))
def test_theme_registry_and_palette(theme):
    loops = THEME_LOOPS[theme]
    assert [lp.num for lp in loops] == [1, 2, 3]
    assert len({lp.stem for lp in loops}) == 3
    assert all(lp.shader_path.is_file() and lp.theme == theme for lp in loops)
    pal = load_theme_palette(theme)
    assert pal.colors["background"] == "#000000"
    assert "second" in pal.colors and "accent" in pal.colors


def test_unknown_theme_palette_is_a_clear_error():
    with pytest.raises(PaletteError, match="not found"):
        load_theme_palette("hyper-nothing")


def test_hyper_black_keeps_its_own_palette():
    assert palette_for("hyper-black").colors["cursor"] == "#F81CE5"
    assert THEMES[0] == "hyper-black"


@pytest.mark.parametrize("theme", list(THEME_LOOPS))
def test_theme_loops_are_exactly_periodic(theme):
    ctx = create_context()
    try:
        for lp in THEME_LOOPS[theme]:
            r = Renderer(lp, palette_for(theme), 320, 200, 24, ctx=ctx)
            try:
                r.render(0)
                a = r.read_rgb().copy()
                r.render(r.frames)
                b = r.read_rgb().copy()
                r.render(1)
                c = r.read_rgb().copy()
            finally:
                r.release()
            assert np.array_equal(a, b), f"{lp.stem}: frame N differs from frame 0"
            assert not np.array_equal(a, c), f"{lp.stem}: frame 1 equals frame 0 (nothing moves)"
    finally:
        ctx.release()


def test_no_scene_is_shared_between_themes():
    from loops import LOOPS, THEME_LOOPS
    every = [*LOOPS, *(lp for loops in THEME_LOOPS.values() for lp in loops)]
    assert len({lp.slug for lp in every}) == len(every)
    assert len({lp.shader_path.name.split("-", 1)[1] for lp in every}) == len(every)
