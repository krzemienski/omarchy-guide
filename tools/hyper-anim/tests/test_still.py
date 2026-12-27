import shutil
import subprocess

import pytest
from PIL import Image

from render import write_still

pytestmark = pytest.mark.skipif(shutil.which("ffmpeg") is None, reason="needs ffmpeg")


def _make_loop(tmp_path, noise: bool):
    loops = tmp_path / "backgrounds" / "loops"
    loops.mkdir(parents=True)
    video = loops / "01-test.mp4"
    src = "noise=alls=100:allf=t" if noise else "null"
    subprocess.run(["ffmpeg", "-v", "error", "-nostdin", "-f", "lavfi", "-i", "testsrc2=s=320x200:d=0.2:r=24",
                    "-vf", f"{src},format=yuv420p", "-c:v", "libx264", "-colorspace", "bt709",
                    "-color_range", "tv", str(video)], check=True)
    return video


def test_still_is_frame_zero_png_beside_loops(tmp_path):
    video = _make_loop(tmp_path, noise=False)
    still = write_still(video)
    assert still == tmp_path / "backgrounds" / "01-test.png"
    with Image.open(still) as img:
        assert img.size == (320, 200)
    assert not list((tmp_path / "backgrounds").glob(".*partial*"))


def test_oversized_png_falls_back_to_jpeg_and_replaces_old_still(tmp_path):
    video = _make_loop(tmp_path, noise=True)
    old = tmp_path / "backgrounds" / "01-test.png"
    old.write_bytes(b"stale")
    still = write_still(video, png_limit=1000)
    assert still.suffix == ".jpg"
    assert not old.exists()  # one still per stem, or the background cycle shows two
    with Image.open(still) as img:
        assert img.format == "JPEG" and img.size == (320, 200)


def test_missing_video_raises_runtime_error(tmp_path):
    (tmp_path / "backgrounds" / "loops").mkdir(parents=True)
    with pytest.raises(RuntimeError, match="still from"):
        write_still(tmp_path / "backgrounds" / "loops" / "missing.mp4")
