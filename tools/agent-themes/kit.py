"""Build the hyper-black coding-agent theme kit from one colors.toml.

Every color comes from colors.toml through Omarchy's own template renderer
(omarchy-theme-set-templates), run in a throwaway HOME so it writes nothing
outside it:

  * claude, pi, hermes and vscode come from Omarchy's built-in templates, then
    get the small kit overlays in templates/overlays/ (theme name, white text,
    pink cursor, extra tokens). The overlays are templates too.
  * omp, opencode, gemini (also used for qwen) and aider come from the kit's own
    templates in templates/, in the same {{ key }} / {{ mix a b N% }} syntax.
  * codex is a .tmTheme converted from the vscode theme's tokenColors, with the
    globals and diff backgrounds from templates/overlays/codex.json.tpl.

Entry point: the `build` script next to this file ([--colors FILE] [--out DIR]).
With --family it makes the files of the other nine Hyper themes instead, for the agents that
tools/hyper-themes/generate.py does not cover, in share/hyper-themes/agents/NAME/AGENT/.
Rerunning with the same inputs writes byte-identical files.
"""

from __future__ import annotations

import argparse
import io
import json
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
import zipfile
import zlib
from pathlib import Path
from typing import Any
from xml.sax.saxutils import escape

THEME = "hyper-black"
TOOL_DIR = Path(__file__).resolve().parent
TEMPLATES = TOOL_DIR / "templates"
OVERLAYS = TEMPLATES / "overlays"
GUIDE = TOOL_DIR.parent.parent
DEFAULT_COLORS = GUIDE / "share" / THEME / "colors.toml"
DEFAULT_OUT = GUIDE / "share" / THEME / "agents"
OMARCHY_PATH = Path("/usr/share/omarchy")
RENDERER = OMARCHY_PATH / "bin" / "omarchy-theme-set-templates"
# Overlays share names with Omarchy's built-in templates; a user template with
# the same name would replace the built-in, so they render under a prefix.
OVERLAY_PREFIX = "hyper-black-kit-overlay-"
# The agent folders this script owns in the output dir. Each is rewritten whole.
AGENT_DIRS = ("omp", "pi", "claude", "opencode", "gemini", "qwen", "hermes", "codex", "aider", "vscode")
FAMILY = GUIDE / "share" / "hyper-themes"
FAMILY_AGENTS = ("opencode", "codex", "qwen", "hermes", "aider")
HEX6 = re.compile(r"^#[0-9A-Fa-f]{6}$")
HERMES_COLOR = re.compile(r'^  ([a-z_]{1,64}): "(#[0-9A-Fa-f]{6})"$')
# syntect (Codex, bat) accepts only these fontStyle words and rejects the whole theme on any other.
TM_FONT_STYLES = {"bold", "italic", "underline", "normal", "regular"}
# VS Code styles a .tmTheme cannot express; they are dropped rather than breaking the theme.
VSCODE_ONLY_FONT_STYLES = {"strikethrough"}

FileMap = dict[str, "str | bytes"]
JsonObject = dict[str, Any]


class BuildError(Exception):
    """A rendered template did not have the shape the kit expects."""


def render(colors: Path, renderer: Path = RENDERER) -> dict[str, str]:
    """Render Omarchy's built-in templates plus the kit's templates in a sandbox HOME."""
    if not renderer.is_file():
        raise BuildError(f"Omarchy's renderer is missing: {renderer}")
    with tempfile.TemporaryDirectory(prefix="hyper-black-render-") as tmp:
        home = Path(tmp)
        next_theme = home / ".local/state/omarchy/current/next-theme"
        user_templates = home / ".config/omarchy/themed"
        next_theme.mkdir(parents=True)
        user_templates.mkdir(parents=True)
        shutil.copyfile(colors, next_theme / "colors.toml")
        for tpl in sorted(TEMPLATES.glob("*.tpl")):
            shutil.copyfile(tpl, user_templates / tpl.name)
        for tpl in sorted(OVERLAYS.glob("*.tpl")):
            shutil.copyfile(tpl, user_templates / f"{OVERLAY_PREFIX}{tpl.name}")
        # A clean environment: HOME is the sandbox, so XDG_* from the caller
        # cannot point the renderer (or the glass step it ends with) elsewhere.
        env = {
            "PATH": f"{OMARCHY_PATH}/bin:/usr/bin:/bin",
            "HOME": str(home),
            "OMARCHY_PATH": str(OMARCHY_PATH),
            "LC_ALL": "C",
        }
        proc = subprocess.run(
            ["bash", str(renderer)], env=env, cwd=home, capture_output=True, text=True, check=False
        )
        if proc.returncode != 0:
            raise BuildError(f"renderer exited {proc.returncode}: {proc.stderr.strip()}")
        return {p.name: p.read_text(encoding="utf-8") for p in sorted(next_theme.iterdir()) if p.is_file()}


def rendered(outputs: dict[str, str], name: str) -> str:
    """Return one rendered file, failing on a missing file or a token the renderer left alone."""
    text = outputs.get(name)
    if text is None:
        raise BuildError(f"the renderer did not produce {name}")
    if "{{" in text:
        line = next(ln for ln in text.splitlines() if "{{" in ln)
        raise BuildError(f"{name} has an unrendered token (unknown key?): {line.strip()}")
    return text


def parse_json(text: str, label: str) -> JsonObject:
    try:
        data = json.loads(text)
    except json.JSONDecodeError as exc:
        raise BuildError(f"{label} is not valid JSON: {exc}") from exc
    if not isinstance(data, dict):
        raise BuildError(f"{label} is not a JSON object")
    return data


def load_json(outputs: dict[str, str], name: str) -> JsonObject:
    return parse_json(rendered(outputs, name), name)


def overlay_json(outputs: dict[str, str], name: str) -> JsonObject:
    return load_json(outputs, f"{OVERLAY_PREFIX}{name}")


def deep_merge(base: JsonObject, patch: JsonObject) -> JsonObject:
    """Return base with patch applied: existing keys keep their position, new keys go last."""
    merged = dict(base)
    for key, value in patch.items():
        if isinstance(value, dict) and isinstance(merged.get(key), dict):
            merged[key] = deep_merge(merged[key], value)
        else:
            merged[key] = value
    return merged


def dump_json(data: JsonObject) -> str:
    return json.dumps(data, indent=2, ensure_ascii=False) + "\n"


def parse_hermes(text: str, label: str) -> tuple[str, str, dict[str, str]]:
    """Parse the strict skin shape Omarchy publishes: name, description, colors, then '  key: "#rrggbb"'."""
    lines = [ln for ln in text.splitlines() if ln.strip() and not ln.startswith("#")]
    if (
        len(lines) < 3
        or not lines[0].startswith("name: ")
        or not lines[1].startswith("description: ")
        or lines[2] != "colors:"
    ):
        raise BuildError(f"{label}: expected name, description and colors: lines first")
    colors: dict[str, str] = {}
    for ln in lines[3:]:
        match = HERMES_COLOR.match(ln)
        if not match:
            raise BuildError(f"{label}: unexpected line {ln!r}")
        colors[match.group(1)] = match.group(2)
    return lines[0][len("name: ") :], lines[1][len("description: ") :], colors


def merge_hermes(base_text: str, overlay_text: str) -> str:
    """Apply the overlay skin's name, description and colors to Omarchy's skin, keeping its key order."""
    _, _, colors = parse_hermes(base_text, "hermes.yaml")
    name, description, patch = parse_hermes(overlay_text, "hermes overlay")
    colors.update(patch)
    body = "\n".join(f'  {key}: "{value}"' for key, value in colors.items())
    return f"name: {name}\ndescription: {description}\ncolors:\n{body}\n"


def tm_font_style(value: str, label: str) -> str:
    """Map a VS Code fontStyle to the words syntect accepts."""
    words = [w for w in value.split() if w not in VSCODE_ONLY_FONT_STYLES]
    unknown = [w for w in words if w not in TM_FONT_STYLES]
    if unknown:
        raise BuildError(f"{label}: fontStyle {unknown} has no .tmTheme equivalent")
    return " ".join(words)


def build_tmtheme(vscode: JsonObject, codex: JsonObject) -> bytes:
    """Convert vscode tokenColors to a TextMate theme Codex (syntect) can load.

    Codex reads only token foregrounds and the opaque backgrounds of
    markup.inserted / markup.deleted (its diff line colors), so those two get
    the overlay's backgrounds. The globals are kept for other tmTheme readers.
    """
    for key in ("background", "foreground", "caret", "selection", "lineHighlight", "insertedBackground", "deletedBackground"):
        if not HEX6.match(str(codex.get(key, ""))):
            raise BuildError(f"codex overlay {key} is not #rrggbb: {codex.get(key)!r}")
    rules: list[JsonObject] = [
        {"settings": {key: codex[key] for key in ("background", "foreground", "caret", "selection", "lineHighlight")}}
    ]
    diff_backgrounds = {"markup.inserted": codex["insertedBackground"], "markup.deleted": codex["deletedBackground"]}
    covered: set[str] = set()
    for index, token in enumerate(vscode.get("tokenColors", [])):
        label = f"tokenColors[{index}] {token.get('name', '')}".strip()
        scopes = token.get("scope")
        if isinstance(scopes, str):
            scopes = [s.strip() for s in scopes.split(",") if s.strip()]
        if not isinstance(scopes, list) or not scopes or not all(isinstance(s, str) for s in scopes):
            raise BuildError(f"{label}: scope is missing")
        source = token.get("settings", {})
        settings: dict[str, str] = {}
        if "foreground" in source:
            if not HEX6.match(source["foreground"]):
                raise BuildError(f"{label}: foreground {source['foreground']} is not opaque #rrggbb")
            settings["foreground"] = source["foreground"]
        if "fontStyle" in source:
            style = tm_font_style(source["fontStyle"], label)
            if style:
                settings["fontStyle"] = style
        for scope, background in diff_backgrounds.items():
            if scope in scopes:
                settings["background"] = background
                covered.add(scope)
        rule: JsonObject = {"scope": ", ".join(scopes), "settings": settings}
        if token.get("name"):
            rule["name"] = token["name"]
        rules.append(rule)
    for scope, background in diff_backgrounds.items():
        if scope not in covered:
            rules.append({"name": f"Diff {scope}", "scope": scope, "settings": {"background": background}})
    return plistlib.dumps({"name": THEME, "settings": rules}, fmt=plistlib.FMT_XML, sort_keys=True)


VSCODE_README = """# hyper-black for VS Code

A color theme generated from the hyper-black palette: flat black with Hyper pink, hot red, orange and
green, white text and a pink cursor. It is a companion to the original **Hyper Term Black** theme
(`hsnazar.hyper-term-theme`, MIT, HasseNasse), which you can install from the Marketplace instead.

Not affiliated with Vercel or the Hyper project.
"""


VSCODE_PUBLISHER = "local"
VSCODE_ENGINE = "^1.70.0"
VSCODE_DESCRIPTION = "Flat black with Hyper pink, hot red, orange and green (hyper-black palette)"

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
    <DisplayName>{name}</DisplayName>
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


def pack_vsix(entries: dict[str, str]) -> bytes:
    """Zip entries with fixed timestamps and order, so the same input gives the same bytes."""
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w") as archive:
        for name in sorted(entries):
            info = zipfile.ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            archive.writestr(info, entries[name].encode("utf-8"))
    return buffer.getvalue()


def build_vscode(theme: JsonObject) -> FileMap:
    """Wrap the theme as a minimal VS Code extension folder plus a .vsix of it.

    VS Code ignores a copied folder its extensions.json does not list, so the
    .vsix is what `code --install-extension` installs. The version follows the
    theme content, which makes VS Code drop its cached copy when colors change.
    """
    theme_text = dump_json(theme)
    version = f"1.0.{zlib.crc32(theme_text.encode())}"
    package = {
        "name": THEME,
        "displayName": THEME,
        "description": VSCODE_DESCRIPTION,
        "version": version,
        "publisher": VSCODE_PUBLISHER,
        "engines": {"vscode": VSCODE_ENGINE},
        "categories": ["Themes"],
        "contributes": {
            "themes": [{"label": THEME, "uiTheme": "vs-dark", "path": f"./themes/{THEME}-color-theme.json"}]
        },
    }
    folder = {
        "package.json": dump_json(package),
        "README.md": VSCODE_README,
        f"themes/{THEME}-color-theme.json": theme_text,
    }
    manifest = VSIX_MANIFEST.format(
        name=escape(THEME),
        version=escape(version),
        publisher=escape(VSCODE_PUBLISHER),
        description=escape(VSCODE_DESCRIPTION),
        engine=escape(VSCODE_ENGINE),
    )
    vsix = pack_vsix(
        {
            "[Content_Types].xml": VSIX_CONTENT_TYPES,
            "extension.vsixmanifest": manifest,
            **{f"extension/{rel}": text for rel, text in folder.items()},
        }
    )
    files: FileMap = {f"{THEME}/{rel}": text for rel, text in folder.items()}
    files[f"{THEME}.vsix"] = vsix
    return files


def assemble(outputs: dict[str, str]) -> dict[str, FileMap]:
    """Turn the renderer's outputs into the kit's files, per agent folder."""
    claude = deep_merge(load_json(outputs, "claude.json"), overlay_json(outputs, "claude.json"))
    pi = deep_merge(load_json(outputs, "pi.json"), overlay_json(outputs, "pi.json"))
    vscode = deep_merge(load_json(outputs, "vscode-theme.json"), overlay_json(outputs, "vscode-theme.json"))
    gemini = dump_json(load_json(outputs, "gemini.json"))
    hermes = merge_hermes(rendered(outputs, "hermes.yaml"), rendered(outputs, f"{OVERLAY_PREFIX}hermes.yaml"))
    return {
        "omp": {f"{THEME}.json": dump_json(load_json(outputs, "omp.json"))},
        "pi": {f"{THEME}.json": dump_json(pi)},
        "claude": {f"{THEME}.json": dump_json(claude)},
        "opencode": {f"{THEME}.json": dump_json(load_json(outputs, "opencode.json"))},
        "gemini": {f"{THEME}.json": gemini},
        "qwen": {f"{THEME}.json": gemini},
        "hermes": {f"{THEME}.yaml": hermes},
        "codex": {f"{THEME}.tmTheme": build_tmtheme(vscode, overlay_json(outputs, "codex.json"))},
        "aider": {f"{THEME}.aider.conf.yml": rendered(outputs, "aider.conf.yml")},
        "vscode": build_vscode(vscode),
    }


def rename(text: str, name: str, title: str, about: str) -> str:
    """The templates speak of hyper-black; make the text speak of another theme of the family."""
    text = re.sub(r"(?m)^description: .*$", f"description: {title}, {about[0].lower()}{about[1:]}", text)
    text = re.sub(r"(?m)^# hyper-black for aider: .*$", f"# {name} for aider: {about[0].lower()}{about[1:]}.", text)
    text = text.replace("(install.sh --activate --only aider does it with yq)", f"(install.sh --theme {name} --activate --only aider does it with yq)")
    return text.replace(THEME, name)


def build_family(share: Path) -> dict[Path, str]:
    """Every file of the nine other themes, by path under share/hyper-themes."""
    files: dict[Path, str] = {}
    for palette in sorted((share / "palettes").glob("*.toml")):
        data = tomllib.loads(palette.read_text(encoding="utf-8"))
        name = data["name"]
        if name == THEME:
            continue
        kit = assemble(render(share / "omarchy" / name / "colors.toml"))
        for agent in FAMILY_AGENTS:
            for rel, content in kit[agent].items():
                text = content.decode("utf-8") if isinstance(content, bytes) else content
                files[Path("agents") / name / agent / rel.replace(THEME, name)] = rename(text, name, data["title"], data["about"])
    return files


def write_family(share: Path, check: bool) -> int:
    files = build_family(share)
    stale = [rel for rel, text in files.items() if not (share / rel).is_file() or (share / rel).read_text(encoding="utf-8") != text]
    if check:
        for rel in stale:
            print("differs:", rel)
        print(f"{len(files)} files checked, {len(stale)} differ")
        return 1 if stale else 0
    for rel in stale:
        (share / rel).parent.mkdir(parents=True, exist_ok=True)
        (share / rel).write_text(files[rel], encoding="utf-8")
    print(f"{len(files)} files, {len(stale)} written")
    return 0


def write(out: Path, files: dict[str, FileMap]) -> list[Path]:
    """Replace each agent folder under out with its files; nothing else in out is touched."""
    out.mkdir(parents=True, exist_ok=True)
    written: list[Path] = []
    for agent in AGENT_DIRS:
        agent_dir = out / agent
        if agent_dir.is_symlink() or (agent_dir.exists() and not agent_dir.is_dir()):
            raise BuildError(f"{agent_dir} is not a plain directory; refusing to replace it")
        if agent_dir.exists():
            shutil.rmtree(agent_dir)
        for rel, content in files[agent].items():
            path = agent_dir / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            if isinstance(content, bytes):
                path.write_bytes(content)
            else:
                path.write_text(content, encoding="utf-8")
            written.append(path)
    return written


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="build", description="Build the hyper-black agent theme kit.")
    parser.add_argument("--colors", type=Path, default=DEFAULT_COLORS, help="palette (default: %(default)s)")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT, help="kit folder (default: %(default)s)")
    parser.add_argument("--family", action="store_true", help="the other nine themes, in share/hyper-themes/agents")
    parser.add_argument("--check", action="store_true", help="with --family: write nothing, fail when a file differs")
    args = parser.parse_args(argv)
    if args.family:
        try:
            return write_family(FAMILY, args.check)
        except (BuildError, OSError) as exc:
            print(f"build: {exc}", file=sys.stderr)
            return 1
    if not args.colors.is_file():
        print(f"build: no such palette: {args.colors}", file=sys.stderr)
        return 2
    try:
        files = assemble(render(args.colors.resolve()))
        written = write(args.out.resolve(), files)
    except (BuildError, OSError) as exc:
        print(f"build: {exc}", file=sys.stderr)
        return 1
    for path in written:
        print(path)
    return 0


if __name__ == "__main__":
    sys.exit(main())
