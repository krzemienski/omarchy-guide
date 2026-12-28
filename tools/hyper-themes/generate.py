#!/usr/bin/env python3
"""Generate the Hyper theme family from share/hyper-themes/palettes/*.toml.

Standard library only (Pillow is used for preview.png when it is installed).
Run again and every file comes out identical; `--check` proves it.

Writes, under share/hyper-themes/:
  omarchy/NAME/ and omarchy/NAME-plain/   Omarchy theme folders (no backgrounds
                                          except the flat black one in -plain;
                                          the installer adds stills and loops)
  ghostty/themes/NAME, NAME-plain         Ghostty theme files
  omp/NAME.json                           Oh My Pi theme
  claude/NAME.json                        Claude Code theme
  iterm2/NAME.json                        iTerm2 dynamic profile
  terminal/NAME.terminal                  profile for the Terminal of macOS
  vscode/hyper-themes/ and hyper-themes.vsix   one extension, ten colour themes

Usage: generate.py [--share DIR] [--check]
"""

from __future__ import annotations

import argparse
import functools
import io
import json
import plistlib
import sys
import tomllib
import uuid
import zipfile
import zlib
from pathlib import Path
from xml.sax.saxutils import escape

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
SHARE = REPO / "share" / "hyper-themes"
VSCODE_BASE = HERE / "data" / "hyper-black-vscode-base.json"

NAMES = ["hyper-black", "hyper-ember", "hyper-phosphor", "hyper-violet", "hyper-cobalt",
         "hyper-gold", "hyper-crimson", "hyper-ice", "hyper-mono", "hyper-lagoon"]
SHADER_REF = "~/.config/ghostty/shaders/{name}.glsl"

# Hex colours of the hand-made hyper-black VS Code theme, by role. Every colour
# of that file must be listed (an alpha suffix is kept and the base mapped).
VSCODE_ROLES = {
    "#000000": "background", "#C7C7C7": "foreground", "#686868": "muted",
    "#C7C329": "yellow", "#F81CE5": "accent", "#20C5C6": "cyan", "#3268FC": "blue",
    "#C51E14": "red", "#1DC121": "green", "#FF8A3D": "orange",
    "#FD7CFC": "bright_magenta", "#C839C5": "magenta", "#6A76FB": "bright_blue",
    "#FFFFFF": "text", "#FFFA72": "bright_yellow", "#68FDFE": "bright_cyan",
    "#6B717D": "dark_foreground", "#4A0845": "selection", "#0C0C0C": "panel",
    "#3C3C3C": "border", "#FD6F6B": "bright_red", "#67F86F": "bright_green",
}


# ---- colour helpers -------------------------------------------------------

def parse_hex(value: str) -> tuple[int, int, int]:
    v = value.lstrip("#")
    return int(v[0:2], 16), int(v[2:4], 16), int(v[4:6], 16)


def to_hex(rgb) -> str:
    return "#%02x%02x%02x" % tuple(rgb)


def mix(base: str, top: str, amount: float) -> str:
    """base moved toward top by amount (0..1), rounded half up per channel."""
    a, b = parse_hex(base), parse_hex(top)
    return to_hex(int((x + (y - x) * amount) + 0.5) for x, y in zip(a, b))


def luminance(value: str) -> float:
    def lin(c):
        c /= 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(c) for c in parse_hex(value))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def contrast(a: str, b: str) -> float:
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


# ---- palette --------------------------------------------------------------

class Palette:
    def __init__(self, path: Path):
        data = tomllib.loads(path.read_text(encoding="utf-8"))
        self.raw = data
        self.name: str = data["name"]
        self.title: str = data["title"]
        self.about: str = data["about"]
        self.text = data["text"].upper()
        self.cursor = data["cursor"].upper()
        self.second = data["second"].upper()
        self.c: dict[str, str] = {
            k: (v.upper() if v.startswith("#") else v) for k, v in data["colors"].items()
        }

    def role(self, name: str) -> str:
        """A palette colour by role, including the derived tints."""
        derived = self.derived()
        if name == "text":
            return self.text
        if name in derived:
            return derived[name]
        return self.c[name]

    def derived(self) -> dict[str, str]:
        """Panel and border tints, derived from the palette so any theme gets them.

        The factors reproduce the hand-made hyper-black values exactly.
        """
        bg, lighter = self.c["background"], self.c["lighter_background"]
        muted, fg, accent = self.c["muted"], self.c["foreground"], self.c["accent"]
        return {
            "panel": mix(bg, lighter, 0.46),
            "panelAlt": mix(bg, lighter, 0.77),
            "panelPending": mix(bg, accent, 0.12),
            "panelSuccess": mix(bg, self.c["green"], 0.12),
            "panelError": mix(bg, self.c["red"], 0.12),
            "selectedBackground": mix(bg, accent, 0.22),
            "border": mix(bg, muted, 0.577),
            "borderMuted": mix(bg, muted, 0.385),
            "mutedText": mix(muted, fg, 0.284),
            "dimText": muted,
        }


# ---- terminal files -------------------------------------------------------

def ansi(p: Palette) -> list[str]:
    c = p.c
    return [c["background"], c["red"], c["green"], c["yellow"], c["blue"], c["magenta"], c["cyan"],
            c["foreground"], c["muted"], c["bright_red"], c["bright_green"], c["bright_yellow"],
            c["bright_blue"], c["bright_magenta"], c["bright_cyan"], c["bright_foreground"]]


def colors_toml(p: Palette) -> str:
    lines = [f"# {p.name}: {p.about}. Generated from share/hyper-themes/palettes/{p.name}.toml; do not edit.",
             f'mode = "{p.c["mode"]}"', ""]
    groups = [["accent", "selection", "muted"],
              ["background", "dark_background", "darker_background", "lighter_background"],
              ["foreground", "dark_foreground", "light_foreground", "bright_foreground"],
              ["red", "yellow", "orange", "green", "cyan", "blue", "magenta", "brown"],
              ["bright_red", "bright_yellow", "bright_green", "bright_cyan", "bright_blue", "bright_magenta"]]
    for group in groups:
        lines += [f'{k} = "{p.c[k]}"' for k in group] + [""]
    lines.append("# Focused windows glow in the theme's two colours; unfocused ones stay dark grey.")
    lines.append(f'hyprland_active_border = "{p.c["hyprland_active_border"]}"')
    lines.append(f'hyprland_inactive_border = "{p.c["hyprland_inactive_border"]}"')
    return "\n".join(lines) + "\n"


def ghostty_conf(p: Palette) -> str:
    a = ansi(p)
    out = [f"background = {p.c['background']}", f"foreground = {p.text}", f"cursor-color = {p.cursor}",
           f"cursor-text = {p.c['background']}", f"selection-background = {p.c['selection']}",
           f"selection-foreground = {p.text}", ""]
    out += [f"palette = {i}={v}" for i, v in enumerate(a)]
    return "\n".join(out) + "\n"


def ghostty_theme(p: Palette, animated: bool) -> str:
    head = f"# {p.title}{'' if animated else ' (plain)'}: {p.about}. Generated; do not edit.\n"
    body = ghostty_conf(p)
    if animated:
        body += f"\n# The animated background; the installer puts the shader here.\ncustom-shader = {SHADER_REF.format(name=p.name)}\n"
    return head + body


def foot_ini(p: Palette) -> str:
    a = [v.lstrip("#") for v in ansi(p)]
    bg = p.c["background"].lstrip("#")
    out = ["[colors-dark]", f"foreground={p.text.lstrip('#')}", f"background={bg}",
           "# Blur only applies while the background is see-through, as with Glassy windows,",
           "# and foot reads it only at launch, so it is on from the start.", "blur=yes",
           f"selection-foreground={p.text.lstrip('#')}", f"selection-background={p.c['selection'].lstrip('#')}", "",
           f"cursor={bg} {p.cursor.lstrip('#')}", ""]
    out += [f"regular{i}={a[i]}" for i in range(8)] + [""]
    out += [f"bright{i}={a[8 + i]}" for i in range(8)]
    return "\n".join(out) + "\n"


def alacritty_toml(p: Palette) -> str:
    a = ansi(p)
    bg, c = p.c["background"], p.c
    names = ["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]
    out = ["[colors.primary]", f'background = "{bg}"', f'foreground = "{p.text}"', "",
           "[colors.cursor]", f'text = "{bg}"', f'cursor = "{p.cursor}"', "",
           "[colors.vi_mode_cursor]", f'text = "{bg}"', f'cursor = "{p.cursor}"', "",
           "[colors.search.matches]", f'foreground = "{bg}"', f'background = "{c["yellow"]}"', "",
           "[colors.search.focused_match]", f'foreground = "{bg}"', f'background = "{c["red"]}"', "",
           "[colors.footer_bar]", f'foreground = "{bg}"', f'background = "{c["foreground"]}"', "",
           "[colors.selection]", f'text = "{p.text}"', f'background = "{c["selection"]}"', "",
           "[colors.normal]"]
    out += [f'{n} = "{a[i]}"' for i, n in enumerate(names)] + ["", "[colors.bright]"]
    out += [f'{n} = "{a[8 + i]}"' for i, n in enumerate(names)]
    return "\n".join(out) + "\n"


def kitty_conf(p: Palette) -> str:
    a = ansi(p)
    bg = p.c["background"]
    out = [f"foreground {p.text}", f"background {bg}", f"selection_foreground {p.text}",
           f"selection_background {p.c['selection']}", "", f"cursor {p.cursor}", f"cursor_text_color {bg}", "",
           "# Lets a reload change the background opacity, as Glassy windows do, since",
           "# kitty only allows that when this is on from launch.", "dynamic_background_opacity yes", "",
           f"active_border_color {p.cursor}", f"active_tab_background {p.cursor}", ""]
    out += [f"color{i} {v}" for i, v in enumerate(a)]
    return "\n".join(out) + "\n"


def iterm2_profile(p: Palette) -> dict:
    """A dynamic profile: https://iterm2.com/documentation-dynamic-profiles.html. What it leaves out comes from the default one."""
    def colour(value: str) -> dict:
        r, g, b = (round(c / 255, 6) for c in parse_hex(value))
        return {"Red Component": r, "Green Component": g, "Blue Component": b, "Alpha Component": 1, "Color Space": "sRGB"}
    bg = p.c["background"]
    profile = {"Name": p.title, "Guid": str(uuid.uuid5(uuid.NAMESPACE_URL, f"omarchy-guide/{p.name}")).upper(),
               "Tags": ["Hyper themes"], "Use Separate Colors for Light and Dark Mode": False}
    profile.update({f"Ansi {i} Color": colour(v) for i, v in enumerate(ansi(p))})
    profile.update({"Background Color": colour(bg), "Foreground Color": colour(p.text), "Bold Color": colour(p.text),
                    "Cursor Color": colour(p.cursor), "Cursor Text Color": colour(bg), "Selection Color": colour(p.c["selection"]),
                    "Selected Text Color": colour(p.text), "Link Color": colour(p.c["cyan"])})
    return {"Profiles": [profile]}


def keyed_archive(name: str, values: dict) -> bytes:
    """One Cocoa object the way NSKeyedArchiver writes it, which is how Terminal keeps colours and fonts."""
    objects = ["$null", {**values, "$class": plistlib.UID(2)}, {"$classname": name, "$classes": [name, "NSObject"]}]
    return plistlib.dumps({"$version": 100000, "$archiver": "NSKeyedArchiver", "$top": {"root": plistlib.UID(1)},
                           "$objects": objects}, fmt=plistlib.FMT_BINARY, sort_keys=True)


def terminal_profile(p: Palette) -> str:
    def colour(value: str) -> bytes:
        rgb = " ".join(f"{c / 255:.10g}" for c in parse_hex(value))
        return keyed_archive("NSColor", {"NSRGB": rgb.encode() + b"\0", "NSColorSpace": 2})
    font = keyed_archive("NSFont", {"NSName": plistlib.UID(3), "NSSize": 14.0, "NSfFlags": 16})
    font_archive = plistlib.loads(font)
    font_archive["$objects"].append("HackNFM-Regular")
    names = ["Black", "Red", "Green", "Yellow", "Blue", "Magenta", "Cyan", "White"]
    a = ansi(p)
    profile = {"name": p.title, "type": "Window Settings", "ProfileCurrentVersion": 2.07, "FontAntialias": True,
               "Font": plistlib.dumps(font_archive, fmt=plistlib.FMT_BINARY, sort_keys=True),
               "BackgroundColor": colour(p.c["background"]), "TextColor": colour(p.text), "TextBoldColor": colour(p.text),
               "CursorColor": colour(p.cursor), "SelectionColor": colour(p.c["selection"]), "UseBrightBold": False}
    profile.update({f"ANSI{n}Color": colour(a[i]) for i, n in enumerate(names)})
    profile.update({f"ANSIBright{n}Color": colour(a[8 + i]) for i, n in enumerate(names)})
    return plistlib.dumps(profile, sort_keys=True).decode("utf-8")


# ---- Oh My Pi -------------------------------------------------------------

def omp_theme(p: Palette) -> dict:
    d = p.derived()
    a = ansi(p)
    c = p.c
    variables = {
        "background": c["background"], "foreground": p.text, "accent": c["accent"],
        "selectionBackground": c["selection"], "selectionForeground": p.text,
        "selectedBackground": d["selectedBackground"], "chrome": c["background"],
    }
    variables.update({f"color{i}": v for i, v in enumerate(a)})
    variables.update({
        "orange": c["orange"], "panel": d["panel"], "panelAlt": d["panelAlt"],
        "panelPending": d["panelPending"], "panelSuccess": d["panelSuccess"], "panelError": d["panelError"],
        "border": d["border"], "borderMuted": d["borderMuted"],
        "mutedText": d["mutedText"], "dimText": d["dimText"],
    })
    roles = {
        "accent": "accent", "border": "border", "borderAccent": "accent", "borderMuted": "borderMuted",
        "success": "color2", "error": "color1", "warning": "color3", "muted": "mutedText", "dim": "dimText",
        "text": "foreground", "assistantMessageText": "foreground", "thinkingText": "dimText",
        "selectedBg": "selectedBackground", "userMessageBg": "panel", "userMessageText": "foreground",
        "customMessageBg": "panel", "customMessageText": "foreground", "customMessageLabel": "accent",
        "toolPendingBg": "panelPending", "toolSuccessBg": "panelSuccess", "toolErrorBg": "panelError",
        "toolTitle": "accent", "toolOutput": "foreground", "mdHeading": "color5", "mdLink": "accent",
        "mdLinkUrl": "color6", "mdCode": "color6", "mdCodeBlock": "foreground", "mdCodeBlockBorder": "borderMuted",
        "mdQuote": "mutedText", "mdQuoteBorder": "borderMuted", "mdHr": "borderMuted", "mdListBullet": "color5",
        "toolDiffAdded": "color2", "toolDiffRemoved": "color1", "toolDiffContext": "mutedText",
        "syntaxComment": "dimText", "syntaxKeyword": "color5", "syntaxFunction": "color4",
        "syntaxVariable": "accent", "syntaxString": "color2", "syntaxNumber": "color3", "syntaxType": "color4",
        "syntaxOperator": "color5", "syntaxPunctuation": "mutedText", "thinkingOff": "borderMuted",
        "thinkingMinimal": "accent", "thinkingLow": "accent", "thinkingMedium": "accent",
        "thinkingHigh": "accent", "thinkingXhigh": "accent", "thinkingMax": "color9", "bashMode": "color3",
        "pythonMode": "color5", "btwMode": "accent", "statusLineBg": "panel", "statusLineSep": "color8",
        "statusLineModel": "accent", "statusLinePath": "color6", "statusLineGitClean": "color2",
        "statusLineGitDirty": "color3", "statusLineContext": "color4", "statusLineSpend": "color14",
        "statusLineStaged": "color2", "statusLineDirty": "color3", "statusLineUntracked": "color1",
        "statusLineOutput": "foreground", "statusLineCost": "orange", "statusLineSubagents": "color5",
    }
    return {
        "name": p.name, "vars": variables, "colors": roles,
        "export": {"pageBg": c["background"], "cardBg": d["panel"], "infoBg": d["panelAlt"]},
        "terminal": {"background": "background", "foreground": "foreground", "chrome": "chrome",
                     "widget": "panel", "ansi": [f"color{i}" for i in range(16)]},
    }


# ---- Claude Code ----------------------------------------------------------

def claude_theme(p: Palette) -> dict:
    """The tokens Omarchy fills for Claude Code, plus white text and the subagent colours."""
    c, bg = p.c, p.c["background"]

    def lift(name: str) -> str:
        return mix(c[name], c["foreground"], 0.35)

    def over(name: str, amount: float) -> str:
        return mix(bg, c[name], amount)

    return {"name": p.name, "base": c["mode"], "overrides": {
        "claude": c["accent"], "claudeShimmer": lift("accent"),
        "text": c["bright_foreground"], "inverseText": bg,
        "inactive": mix(c["foreground"], bg, 0.40), "inactiveShimmer": mix(c["foreground"], bg, 0.25),
        "subtle": c["muted"], "suggestion": c["cyan"],
        "permission": c["blue"], "permissionShimmer": lift("blue"),
        "remember": c["yellow"], "success": c["green"], "error": c["red"],
        "warning": c["yellow"], "warningShimmer": lift("yellow"), "merged": c["magenta"],
        "promptBorder": c["accent"], "promptBorderShimmer": lift("accent"),
        "planMode": c["cyan"], "autoAccept": c["yellow"], "bashBorder": c["bright_yellow"], "ide": c["bright_cyan"],
        "diffAdded": over("green", 0.15), "diffRemoved": over("red", 0.15),
        "diffAddedDimmed": over("green", 0.08), "diffRemovedDimmed": over("red", 0.08),
        "diffAddedWord": over("green", 0.32), "diffRemovedWord": over("red", 0.32),
        "userMessageBackground": over("foreground", 0.06), "userMessageBackgroundHover": over("foreground", 0.10),
        "composerSidebarBackground": over("foreground", 0.05),
        "bashMessageBackgroundColor": over("foreground", 0.06), "memoryBackgroundColor": over("foreground", 0.06),
        "selectionBg": c["selection"],
        "rate_limit_fill": c["accent"], "rate_limit_empty": over("foreground", 0.20),
        "briefLabelYou": c["yellow"], "briefLabelClaude": c["accent"],
        "fastMode": c["orange"], "fastModeShimmer": lift("orange"), "effortUltra": c["accent"],
        "red_FOR_SUBAGENTS_ONLY": c["red"], "blue_FOR_SUBAGENTS_ONLY": c["blue"],
        "green_FOR_SUBAGENTS_ONLY": c["green"], "yellow_FOR_SUBAGENTS_ONLY": c["yellow"],
        "purple_FOR_SUBAGENTS_ONLY": c["magenta"], "orange_FOR_SUBAGENTS_ONLY": c["orange"],
        "pink_FOR_SUBAGENTS_ONLY": c["accent"], "cyan_FOR_SUBAGENTS_ONLY": c["cyan"],
    }}


# ---- VS Code --------------------------------------------------------------

def recolor(node, p: Palette):
    """Replace every hex colour of the hyper-black theme by the same role in p."""
    if isinstance(node, dict):
        return {k: recolor(v, p) for k, v in node.items()}
    if isinstance(node, list):
        return [recolor(v, p) for v in node]
    if isinstance(node, str) and node.startswith("#") and len(node) in (7, 9):
        base, alpha = node[:7].upper(), node[7:]
        if base not in VSCODE_ROLES:
            raise ValueError(f"colour {node} of the base VS Code theme has no role")
        return p.role(VSCODE_ROLES[base]) + alpha
    return node


# The base theme paints hover, active and button backgrounds in the muted grey. With muted
# raised so that muted TEXT reads, light text would no longer read on it, so those backgrounds
# take the dark selection colour instead. Separators, progress bars and decorations stay muted.
KEEP_MUTED = ("separator", "progress", "decoration")


def mutedbg_keys(base: dict) -> list:
    return [k for k, v in base["colors"].items()
            if v[:7].upper() == "#686868" and k.lower().endswith("background")
            and not any(w in k.lower() for w in KEEP_MUTED)]


def vscode_theme(p: Palette) -> dict:
    base = json.loads(VSCODE_BASE.read_text(encoding="utf-8"))
    out = recolor(base, p)
    for key in mutedbg_keys(base):
        out["colors"][key] = p.c["selection"] + base["colors"][key][7:]
    out["name"] = p.title
    return out


def dump_json(obj) -> str:
    return json.dumps(obj, indent=2, ensure_ascii=False) + "\n"


VSCODE_README = """# Hyper Themes

Ten flat-black colour themes for VS Code: Hyper Black (pink), Hyper Ember (orange and red),
Hyper Phosphor (green), Hyper Violet (violet and cyan), Hyper Cobalt (blue and amber), Hyper Gold
(gold and bronze), Hyper Crimson (red and steel), Hyper Ice (ice cyan and white), Hyper Mono
(white and silver) and Hyper Lagoon (teal and coral). Pick one with Ctrl+K Ctrl+T (Cmd+K Cmd+T
on a Mac).

The colours of Hyper Black follow the Hyper terminal 3.4.1 defaults and Hyper Term Black
(`hsnazar.hyper-term-theme`, MIT, HasseNasse). The other nine use the same roles with their own
palettes. Not affiliated with Vercel or the Hyper project.
"""

VSIX_CONTENT_TYPES = """<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension=".json" ContentType="application/json"/>
  <Default Extension=".md" ContentType="text/markdown"/>
  <Default Extension=".vsixmanifest" ContentType="text/xml"/>
</Types>
"""

VSIX_MANIFEST = """<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011" xmlns:d="http://schemas.microsoft.com/developer/vsx-schema-design/2011">
  <Metadata>
    <Identity Language="en-US" Id="{name}" Version="{version}" Publisher="{publisher}"/>
    <DisplayName>{display}</DisplayName>
    <Description xml:space="preserve">{description}</Description>
    <Categories>Themes</Categories>
    <Properties>
      <Property Id="Microsoft.VisualStudio.Code.Engine" Value="{engine}"/>
    </Properties>
  </Metadata>
  <Installation>
    <InstallationTarget Id="Microsoft.VisualStudio.Code"/>
  </Installation>
  <Dependencies/>
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true"/>
    <Asset Type="Microsoft.VisualStudio.Services.Content.Details" Path="extension/README.md" Addressable="true"/>
  </Assets>
</PackageManifest>
"""

EXT_NAME, EXT_PUBLISHER, EXT_ENGINE = "hyper-themes", "local", "^1.70.0"
EXT_DESCRIPTION = "Ten flat-black colour themes: Hyper Black, Ember, Phosphor, Violet, Cobalt, Gold, Crimson, Ice, Mono and Lagoon"


def pack_zip(entries: dict[str, str]) -> bytes:
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        for name in sorted(entries):
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            archive.writestr(info, entries[name].encode("utf-8"))
    return buffer.getvalue()


def build_vscode(palettes: list[Palette]) -> dict[str, str | bytes]:
    themes = {f"themes/{p.name}-color-theme.json": dump_json(vscode_theme(p)) for p in palettes}
    version = "1.0.%d" % zlib.crc32("".join(themes[k] for k in sorted(themes)).encode())
    package = {
        "name": EXT_NAME, "displayName": "Hyper Themes", "description": EXT_DESCRIPTION,
        "version": version, "publisher": EXT_PUBLISHER, "engines": {"vscode": EXT_ENGINE},
        "categories": ["Themes"],
        "contributes": {"themes": [
            {"label": p.title, "uiTheme": "vs-dark", "path": f"./themes/{p.name}-color-theme.json"}
            for p in palettes]},
    }
    folder = {"package.json": dump_json(package), "README.md": VSCODE_README, **themes}
    manifest = VSIX_MANIFEST.format(
        name=escape(EXT_NAME), version=escape(version), publisher=escape(EXT_PUBLISHER),
        display="Hyper Themes", description=escape(EXT_DESCRIPTION), engine=escape(EXT_ENGINE))
    vsix = pack_zip({"[Content_Types].xml": VSIX_CONTENT_TYPES, "extension.vsixmanifest": manifest,
                     **{f"extension/{k}": v for k, v in folder.items()}})
    files: dict[str, str | bytes] = {f"vscode/{EXT_NAME}/{k}": v for k, v in folder.items()}
    files[f"vscode/{EXT_NAME}.vsix"] = vsix
    return files


# ---- Omarchy theme folders ------------------------------------------------

@functools.lru_cache
def flat_black_png(width: int = 3840, height: int = 2400) -> bytes:
    def chunk(kind: bytes, data: bytes) -> bytes:
        body = kind + data
        return len(data).to_bytes(4, "big") + body + zlib.crc32(body).to_bytes(4, "big")
    row = b"\x00" + b"\x00" * (width * 3)
    comp = zlib.compressobj(9)
    idat = comp.compress(row * height) + comp.flush()
    ihdr = width.to_bytes(4, "big") + height.to_bytes(4, "big") + bytes([8, 2, 0, 0, 0])
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")


OMARCHY_README = """# {title}{suffix}

{about}.{kind}

Install it with `share/hyper-themes/install.sh` (see the README beside it), which adds the
backgrounds this folder leaves out. Switch to it with `omarchy theme set {folder}`.
"""


def build_omarchy(p: Palette, plain: bool) -> dict[str, str | bytes]:
    folder = p.name + ("-plain" if plain else "")
    kind = (" Plain: no video, a flat black background and the still pictures only."
            if plain else " Animated: each background is a still with a video loop.")
    prefix = f"omarchy/{folder}/"
    files: dict[str, str | bytes] = {
        prefix + "colors.toml": colors_toml(p),
        prefix + "ghostty.conf": ghostty_conf(p),
        prefix + "foot.ini": foot_ini(p),
        prefix + "alacritty.toml": alacritty_toml(p),
        prefix + "kitty.conf": kitty_conf(p),
        prefix + "vscode.json": dump_json({"name": p.title, "extension": f"{EXT_PUBLISHER}.{EXT_NAME}"}),
        prefix + "README.md": OMARCHY_README.format(title=p.title, suffix=" (plain)" if plain else "",
                                                    about=p.about, kind=kind, folder=folder),
    }
    if plain:
        files[prefix + "backgrounds/00-flat-black.png"] = flat_black_png()
    return files


def still_dir(share: Path, name: str) -> Path:
    if name == "hyper-black":
        return share.parent / "hyper-black" / "backgrounds"
    return share / "backgrounds" / name


def build_previews(share: Path, p: Palette) -> dict[str, bytes]:
    """preview.png: the desktop screenshot in previews/, else the first still, scaled by Pillow."""
    shot = share / "previews" / f"{p.name}.png"
    if shot.is_file():
        data = shot.read_bytes()
        return {f"omarchy/{p.name}/preview.png": data, f"omarchy/{p.name}-plain/preview.png": data}
    stills = sorted(still_dir(share, p.name).glob("*.png"))
    if not stills:
        return {}
    try:
        from PIL import Image
    except ImportError:
        print(f"note: Pillow is missing, no preview.png for {p.name}", file=sys.stderr)
        return {}
    with Image.open(stills[0]) as img:
        img = img.convert("RGB").resize((1280, 800), Image.LANCZOS)
        buffer = io.BytesIO()
        img.save(buffer, "PNG", optimize=True)
    data = buffer.getvalue()
    return {f"omarchy/{p.name}/preview.png": data, f"omarchy/{p.name}-plain/preview.png": data}


# ---- everything -----------------------------------------------------------

def load_palettes(share: Path) -> list[Palette]:
    return [Palette(share / "palettes" / f"{n}.toml") for n in NAMES]


def build_all(share: Path) -> dict[str, str | bytes]:
    palettes = load_palettes(share)
    files: dict[str, str | bytes] = {}
    for p in palettes:
        files.update(build_omarchy(p, plain=False))
        files.update(build_omarchy(p, plain=True))
        files[f"ghostty/themes/{p.name}"] = ghostty_theme(p, animated=True)
        files[f"ghostty/themes/{p.name}-plain"] = ghostty_theme(p, animated=False)
        files[f"iterm2/{p.name}.json"] = dump_json(iterm2_profile(p))
        files[f"terminal/{p.name}.terminal"] = terminal_profile(p)
        files[f"omp/{p.name}.json"] = dump_json(omp_theme(p))
        files[f"claude/{p.name}.json"] = dump_json(claude_theme(p))
        files.update(build_previews(share, p))
    files.update(build_vscode(palettes))
    return files


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--share", type=Path, default=SHARE, help="the share/hyper-themes folder")
    ap.add_argument("--check", action="store_true", help="write nothing; fail when a file differs")
    args = ap.parse_args()
    files = build_all(args.share)
    stale = []
    for rel, content in sorted(files.items()):
        path = args.share / rel
        data = content if isinstance(content, bytes) else content.encode("utf-8")
        if args.check:
            if not path.is_file() or path.read_bytes() != data:
                stale.append(rel)
            continue
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.is_file() or path.read_bytes() != data:
            path.write_bytes(data)
    if args.check:
        for rel in stale:
            print("differs:", rel)
        print(f"{len(files)} files checked, {len(stale)} differ")
        return 1 if stale else 0
    print(f"{len(files)} files written under {args.share}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
