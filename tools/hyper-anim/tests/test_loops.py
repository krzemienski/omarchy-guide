import subprocess

import numpy as np
import pytest

from loops import LOOPS, get_loop, rain_glyphs


def test_ten_loops_in_order_with_shaders():
    assert [lp.num for lp in LOOPS] == list(range(1, 11))
    assert len({lp.slug for lp in LOOPS}) == 10
    for loop in LOOPS:
        assert loop.shader_path.is_file(), loop.shader_path
        assert 12 <= loop.seconds <= 20  # Omarchy-style loops; period = duration


def test_file_names_sort_1_to_10_under_omarchy_sort():
    # omarchy-theme-bg-next lists backgrounds with `find ... -print0 | sort -z`.
    names = [f"{lp.stem}.mp4" for lp in LOOPS]
    shuffled = list(reversed(names))
    out = subprocess.run(["sort", "-z"], input="\0".join(shuffled) + "\0", capture_output=True,
                         text=True, check=True).stdout
    assert [n for n in out.split("\0") if n] == names


@pytest.mark.parametrize("key,num", [("3", 3), ("03", 3), ("glyph-warp", 3), ("10-ember-field", 10), (7, 7)])
def test_get_loop_accepts_number_slug_and_stem(key, num):
    assert get_loop(key).num == num


def test_get_loop_rejects_unknown():
    with pytest.raises(KeyError):
        get_loop("11")


def test_rain_glyphs_are_deterministic_unique_and_in_range():
    a, b = rain_glyphs(), rain_glyphs()
    assert np.array_equal(a, b)
    assert a.shape == (64, 2)
    assert np.all(a[:, 1] < 8)  # only bits 32-34 live in the high word
    bits = [(int(lo) | (int(hi) << 32)) for lo, hi in a]
    assert len(set(bits)) == 64
    assert all(8 <= bin(v).count("1") <= 20 for v in bits)
