import hashlib

import numpy as np
import pytest

from engine import EngineError, Renderer, create_context, parse_resolution
from loops import LOOPS
from palette import load_palette

W, H, FPS = 320, 200, 30


@pytest.fixture(scope="module")
def ctx():
    try:
        c = create_context()
    except EngineError as exc:
        pytest.skip(f"no headless EGL context: {exc}")
    yield c
    c.release()


@pytest.mark.parametrize("text", ["3840x2401", "100", "axb", "32x32", "9000x100"])
def test_bad_resolutions_rejected(text):
    with pytest.raises(EngineError):
        parse_resolution(text)


def test_good_resolution_parses():
    assert parse_resolution("3840x2400") == (3840, 2400)


@pytest.mark.gpu
@pytest.mark.parametrize("loop", LOOPS, ids=lambda lp: lp.stem)
def test_frame_at_T_equals_frame_0(ctx, loop):
    r = Renderer(loop, load_palette(), W, H, FPS, ctx=ctx)
    try:
        r.render(0)
        f0 = r.read_rgb().copy()
        r.render(r.frames)
        fT = r.read_rgb().copy()
        r.render(r.frames // 3)
        fmid = r.read_rgb().copy()
    finally:
        r.release()
    assert np.array_equal(f0, fT), f"{loop.stem}: frame N differs from frame 0"
    assert not np.array_equal(f0, fmid), f"{loop.stem}: the loop does not move"


@pytest.mark.gpu
def test_rerender_is_bit_identical_and_i420_layout(ctx):
    loop = LOOPS[2]
    digests = []
    for _ in range(2):
        r = Renderer(loop, load_palette(), W, H, FPS, ctx=ctx)
        try:
            buf = bytearray(r.i420_size())
            assert len(buf) == W * H * 3 // 2
            r.render(5)
            r.read_i420_into(buf)
        finally:
            r.release()
        digests.append(hashlib.sha256(buf).hexdigest())
        y = np.frombuffer(bytes(buf), dtype=np.uint8)
        assert y[: W * H].min() >= 16 and y[: W * H].max() <= 235       # limited-range luma
        assert y[W * H:].min() >= 16 and y[W * H:].max() <= 240         # limited-range chroma
    assert digests[0] == digests[1]


@pytest.mark.gpu
def test_wrong_buffer_size_rejected(ctx):
    r = Renderer(LOOPS[0], load_palette(), W, H, FPS, ctx=ctx)
    try:
        r.render(0)
        with pytest.raises(EngineError):
            r.read_i420_into(bytearray(10))
    finally:
        r.release()


@pytest.mark.gpu
@pytest.mark.parametrize("loop", LOOPS, ids=lambda lp: lp.stem)
def test_loop_point_is_continuous(ctx, loop):
    """The step N-1 -> 0 must look like an ordinary frame step, not a jump."""
    r = Renderer(loop, load_palette(), 640, 400, FPS, ctx=ctx)

    def frame(i):
        r.render(i)
        return r.read_rgb().astype(np.int16)

    try:
        n = r.frames
        f0, last = frame(0), frame(n - 1)
        steps = [np.abs(frame(i + 1) - frame(i)).mean() for i in (0, n // 4, n // 2, 3 * n // 4)]
        wrap = float(np.abs(f0 - last).mean())
    finally:
        r.release()
    assert wrap <= 3.0 * max(steps) + 0.05, f"{loop.stem}: wrap step {wrap:.3f} vs ordinary {steps}"
