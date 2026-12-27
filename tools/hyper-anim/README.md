# hyper-anim

A deterministic generator for the ten live backgrounds of the `hyper-black`
Omarchy theme. Each loop is a GLSL fragment shader rendered on the GPU
(moderngl on a headless EGL context), dithered straight to BT.709 I420, and
piped into `ffmpeg`/libx264. No frames are written to disk.

Each loop ships as a pair: a still `backgrounds/NN-slug.png` (frame 0) and the
video `backgrounds/loops/NN-slug.mp4` (3840x2400, 24 fps, 20 s, period = duration).

| # | stem | what it shows |
|---|---|---|
| 01 | `01-neon-horizon` | green perspective grid scrolling toward a striped red-to-orange sun, vector ridges, scanlines |
| 02 | `02-glow-drift` | red, orange, green and pink orbs orbiting behind a halftone screen, fine grain |
| 03 | `03-glyph-warp` | pink glyph streams flying out of a dark centre, white and orange heads |
| 04 | `04-prompt-pulse` | faint `~ ❯` prompt and a breathing Hyper-pink block cursor, color-cycled underline |
| 05 | `05-vector-ribbons` | twisted oscilloscope ribbons in ANSI red/orange, green and pink over a graticule |
| 06 | `06-starfield` | slow drift through stars with chromatic fringes, a few warm, green and pink stars |
| 07 | `07-aurora` | striated aurora curtains, green hem to orange to red, over a ridge and stars |
| 08 | `08-contour-drift` | topographic contours drifting over a morphing terrain, colored by height |
| 09 | `09-ring-tunnel` | very dim hexagonal tunnel of dashed rings, red inside, pink near |
| 10 | `10-ember-field` | sparse embers rising and swaying, a faint green horizon |

Loops land in `share/hyper-black/backgrounds/loops/`, each with its
decoded first frame as a still in `backgrounds/` (Omarchy's stock layout); the reel and
contact sheet in `share/hyper-black/showcase/`; render
manifests, metrics and stills in
`out/`.

## Setup

Needs `uv`, `ffmpeg` (with libx264, drawtext not required), fontconfig with
JetBrains Mono (Omarchy's default font), and a GPU with OpenGL 4.3 through EGL.

```bash
cd tools/hyper-anim
uv sync                 # creates .venv with moderngl, numpy, pillow
uv run pytest -q        # palette, registry, sort order, exact seams, determinism
```

## Re-render

All ten, then the determinism check, the reel, the contact sheet and the metrics:

```bash
./render-all.sh
```

One loop (or a few), by number or slug; metrics and showcase are refreshed for all ten:

```bash
./render-all.sh 3            # glyph-warp
./render-all.sh 2 aurora
```

Just the loop and its still, without the follow-up steps:

```bash
uv run python render.py video 7                    # 3840x2400, 24 fps, CRF 20, plus its still
uv run python render.py video 7 --res 2560x1600    # smaller output
```

Quick looks while editing a shader (written to `/tmp/hyper-anim-preview/`):

```bash
uv run python render.py preview 9 --phase 0.25 --res 1920x1200
uv run python render.py sheet                        # all ten, with near-black share and peak
```

Other steps on their own:

```bash
uv run python render.py hashes all     # re-render frames 0-2, compare sha256 with the manifests
uv run python metrics.py               # loop-metrics.tsv, ffprobe.json, layout.txt, stills/
uv run python showcase.py reel sheet   # hyper-black-reel.mp4, contact-sheet.jpg
```

A 4K loop takes about 20-50 s here (RTX 3080 Laptop for the shaders, which
need 8-40 ms a frame; libx264 `-preset slow` on 16 cores is the bottleneck),
and the whole pipeline about 8 minutes.

## Swap the palette

Every color comes from `palette.toml`. Each key becomes a GLSL constant
`C_<KEY>` in linear light (`bright_red` -> `C_BRIGHT_RED`), and `[alpha]`
entries become `A_<KEY>`. To change the look, edit the hex values and run
`./render-all.sh`. Rules:

- Keep every key listed in `palette.py` `REQUIRED_COLORS`; a missing key or a
  value that is not `#RRGGBB` stops the render with a message naming it.
- The values match the theme's `share/hyper-black/colors.toml`. Hyper has no
  orange; `orange` (#FF8A3D) and `cursor_green` are this theme's own choices,
  and `blue` is lifted from Hyper's #0A2FC4 to #3268FC for contrast. The rest
  follow Hyper 3.4.1's defaults. No loop uses blue at the moment.
- The render manifest records the palette's sha256, so a file can always be
  traced to the palette that made it.

## How the loops stay seamless

Time enters a shader only through `uPhase = frame / N` and only through
functions with period 1: `cyc(k)` / `wrap(k)` (an angle or position for `k`
whole cycles per loop, reduced with `fract` so `uPhase = 1.0` gives exactly
what `uPhase = 0.0` gives), and noise whose time lattice wraps (`pnoise3`,
`pfbm` with an integer period). Per-frame grain is seeded with `frame mod N`.
So frame N, rendered at t = T, is bit-identical to frame 0, and the encoded
file holds frames 0..N-1 (480 at 24 fps x 20 s) and plays back as an endless loop. The tests check
both halves: frame N equals frame 0, and the N-1 -> 0 step is an ordinary step.
Hashes use integer arithmetic, so a re-render reproduces the same bytes.

## Encoding

H.264 High, yuv420p, BT.709 limited range (tagged), libx264 `-preset slow
-crf 20` with a VBV cap (`-maxrate 11.5M -bufsize 16M`) so even the busiest loop
stays under 40 MB, `aq-mode=3` against banding in dark areas, and
`+faststart`. Banding is also prevented before quantizing: the GPU adds a
static triangular dither of one code value to every lit pixel (pure black is
left exactly black, so blacks stay flat and cheap to encode).

## Naming

Omarchy cycles backgrounds with `find ... | sort -z` (plain byte/locale sort),
so the files use zero-padded prefixes `01-` .. `10-`; an unpadded `10-` would
sort before `2-`. `omarchy theme bg current` strips the numeric prefix, so the
names show as "Neon Horizon" and so on.

## Layout

The files follow Omarchy 4.6's stock live-background layout (see the stock
`hackerman` and `lumon` themes): `backgrounds/NN-name.png` is a still, and the OWE
daemon plays `backgrounds/loops/NN-name.mp4` for it (`owed` looks up
`<dir>/loops/<stem>.mp4`). The background cycle lists only the top level of
`backgrounds/`, so the ten stills are the ten choices. The still is the loop's
decoded first frame (explicit BT.709 conversion), written by `render.py`, so
the switch from still to video doesn't jump. It is a PNG, or a quality-95 JPEG
if the PNG would pass 8 MB; a still of the same stem in another format is
removed so the cycle never shows two entries for one loop. `metrics.py` checks
the pairing and writes the cycle order to `evidence/video/layout.txt`.
The still is also what shows while video is paused (fullscreen
windows, the battery poster setting) and what `omarchy agent look theme` checks;
ImageMagick can't read the 4K MP4s within that check's time limit. A theme with
MP4s only would also get a generated wallpaper added, because `omarchy-theme-set`
checks for image files.

## Files

- `palette.toml`, `palette.py`: the colors and their GLSL constants
- `loops.py`: the ten loops (names, length, bloom/toe/grain settings, glyph table)
- `engine.py`: EGL context, passes (scene, bloom, composite, I420/RGB output)
- `shaders/common.glsl`: hashing, periodic noise, line and glow helpers
- `shaders/post.glsl`: bloom, composite, dithered output passes
- `shaders/loops/NN-slug.glsl`: one scene per loop
- `render.py`: render CLI (loops and stills); `metrics.py`: validation; `showcase.py`: reel and sheet
- `tests/`: palette, registry and sort order, exact seams and continuity, determinism, still writer
- `render-all.sh`: the full pipeline, each heavy step through `ak host gate`

## The other nine Hyper themes, the Ghostty shaders, the Mac player

`render.py`, `metrics.py` take `--theme NAME` (default `hyper-black`). Each theme has three loops (`loops.py`
`THEME_LOOPS`; scenes in `shaders/themes/NAME/`). No scene is used by two themes, and a test checks it:
the same scene in other colours looks like the same theme. `motion-previews.sh` makes the small moving
pictures for READMEs. Colours come from `share/hyper-themes/palettes/NAME.toml` through
`palette.load_theme_palette`; shaders may use `C_ACCENT` and `C_SECOND` besides the old keys. Output goes to
`share/hyper-themes/backgrounds/NAME/{NN-slug.png,loops/NN-slug.mp4}`, manifests and metrics to
`out/themes/`.

```bash
uv run python render.py video 1 2 3 --theme hyper-violet
uv run python metrics.py --theme hyper-violet
uv run python render.py sheet --theme hyper-ember      # quick look, 3 loops
```

`termshader.py check|render|bench` validates the animated Ghostty shaders in
`share/hyper-themes/ghostty/shaders/` (glslang with Ghostty's own wrapper, then spirv-val), draws them
off-screen over a picture of terminal text, and times them. Mac wallpaper player:
`share/hyper-themes/mac/wallpaper/` (not run on a Mac).
