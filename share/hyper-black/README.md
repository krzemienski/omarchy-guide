# hyper-black

An Omarchy theme built from the Hyper terminal's default colors and the Hyper Term Black theme for VS Code: flat
black, Hyper's hot-pink cursor glow, and hot red, orange and green. It ships ten live backgrounds, each a still with
a seamless video loop, and matching themes for Oh My Pi, Claude Code, pi, OpenCode, Gemini, Qwen, Hermes, Codex and
Aider.

![The ten live backgrounds](showcase/contact-sheet.jpg)

## Install

```bash
omarchy theme install https://github.com/krzemienski/omarchy-hyper-black-theme
```

That clones the theme and switches to it. Omarchy rebuilds terminal configs for any theme it clones from a repo, so
terminals then use `colors.toml`: text in Hyper's ANSI white `#C7C7C7` and a white cursor.

For Hyper's exact look (white `#FFFFFF` text and a pink `#F81CE5` cursor), install it from this folder instead. If you
already have the theme from the command above, add `--force`, which replaces that copy:

```bash
git clone https://github.com/krzemienski/omarchy-guide ~/omarchy-guide
~/omarchy-guide/share/hyper-black/install.sh --apply     # add --agents for the coding-agent themes too
```

## Backgrounds

Each background is a still in `backgrounds/` with a loop of the same name in `backgrounds/loops/`, the layout
Omarchy's own live themes use. Omarchy plays the loop for the still and shows the still while video is paused.
Cycle through them with `omarchy theme bg next`. Every loop is 3840x2400, 24 fps (like Omarchy's own loops), 20 seconds, and
joins up with no visible seam.

| # | Name | What moves |
|---|---|---|
| 01 | Neon Horizon | A green perspective grid scrolling toward a striped red-to-orange sun |
| 02 | Glow Drift | Red, orange, green and pink orbs orbiting behind a halftone screen |
| 03 | Glyph Warp | Pink glyph streams flying out of a dark centre, with white and orange heads |
| 04 | Prompt Pulse | A faint prompt and a breathing Hyper-pink block cursor |
| 05 | Vector Ribbons | Twisted oscilloscope ribbons in orange, green and pink |
| 06 | Starfield | A slow drift through stars with chromatic fringes |
| 07 | Aurora | Aurora curtains from a green hem to orange and red |
| 08 | Contour Drift | Topographic contours drifting over a morphing terrain |
| 09 | Ring Tunnel | A very dim hexagonal tunnel of dashed rings, red to pink |
| 10 | Ember Field | Sparse embers rising over a faint green horizon |

The loops are rendered by a deterministic GPU shader generator, so a re-render gives identical frames.

## Colors

| Role | Color | Source |
|---|---|---|
| Background | `#000000` | Hyper and Hyper Term Black |
| Text | `#FFFFFF` (terminals), ANSI white `#C7C7C7` | Hyper |
| Accent, cursor | `#F81CE5` | Hyper's cursor |
| Selection | `#4A0845` | Hyper's 30% pink selection over black |
| Red / bright | `#EB271D` / `#FD6F6B` | Hyper's `#C51E14`, lightened to pass 4.5:1 contrast |
| Green / bright | `#1DC121` / `#67F86F` | Hyper |
| Yellow / bright | `#C7C329` / `#FFFA72` | Hyper |
| Orange | `#FF8A3D` | Added; Hyper has no orange |
| Blue / bright | `#3E70FC` / `#6A76FB` | Hyper's blue `#0A2FC4`, lightened to pass 4.5:1 contrast |
| Magenta / bright | `#C839C5` / `#FD7CFC` | Hyper |
| Cyan / bright | `#20C5C6` / `#68FDFE` | Hyper |

Focused windows get a pink-to-orange border, and unfocused ones get Hyper's `#333333`.

## Coding agents

`agents/` holds a hyper-black theme for each coding agent that supports one, plus `agents/install.sh`, which copies
the files into place without changing any agent's setting unless you pass `--activate`. See
[agents/README.md](agents/README.md).

## Credits

Colors come from the Hyper terminal 3.4.1 default config (MIT, Vercel) and Hyper Term Black for VS Code
(`hsnazar.hyper-term-theme`, MIT, HasseNasse). No Hyper logo, wordmark or icon is used. hyper-black is not affiliated
with or endorsed by Vercel. The theme itself is MIT; see [LICENSE](LICENSE).
