"""Unit tests for kit.py. Run: python3 -I -m unittest discover -s tools/agent-themes/tests"""

from __future__ import annotations

import io
import json
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import kit  # noqa: E402

CODEX = {
    "background": "#000000",
    "foreground": "#FFFFFF",
    "caret": "#F81CE5",
    "selection": "#4A0845",
    "lineHighlight": "#1A1A1A",
    "insertedBackground": "#041d05",
    "deletedBackground": "#1e0503",
}


class DeepMergeTest(unittest.TestCase):
    def test_existing_keys_keep_order_and_new_keys_go_last(self):
        merged = kit.deep_merge({"name": "Omarchy", "base": "dark", "o": {"a": 1, "b": 2}}, {"o": {"b": 3, "c": 4}, "name": "x"})
        self.assertEqual(list(merged), ["name", "base", "o"])
        self.assertEqual(merged["name"], "x")
        self.assertEqual(merged["o"], {"a": 1, "b": 3, "c": 4})
        self.assertEqual(list(merged["o"]), ["a", "b", "c"])

    def test_inputs_are_not_mutated(self):
        base = {"o": {"a": 1}}
        kit.deep_merge(base, {"o": {"a": 2}})
        self.assertEqual(base, {"o": {"a": 1}})


class HermesTest(unittest.TestCase):
    BASE = 'name: omarchy\ndescription: Omarchy system theme\ncolors:\n  background: "#000000"\n  ui_text: "#C7C7C7"\n'

    def test_overlay_replaces_header_and_values_in_place(self):
        overlay = 'name: hyper-black\ndescription: Hyper Black\ncolors:\n  ui_text: "#FFFFFF"\n  extra_key: "#123456"\n'
        self.assertEqual(
            kit.merge_hermes(self.BASE, overlay),
            'name: hyper-black\ndescription: Hyper Black\ncolors:\n  background: "#000000"\n'
            '  ui_text: "#FFFFFF"\n  extra_key: "#123456"\n',
        )

    def test_rejects_lines_outside_the_strict_skin_shape(self):
        for bad in (
            self.BASE + "  ui_text: '#FFFFFF'\n",  # single quotes
            self.BASE + '  ui_text: "#FFF"\n',  # short hex
            self.BASE + "branding:\n",  # another section
            "description: x\nname: y\ncolors:\n",  # wrong order
        ):
            with self.subTest(bad=bad), self.assertRaises(kit.BuildError):
                kit.parse_hermes(bad, "test")


class TmThemeTest(unittest.TestCase):
    def vscode(self, *tokens):
        return {"tokenColors": list(tokens)}

    def load(self, data: bytes) -> kit.JsonObject:
        return plistlib.loads(data)

    def test_globals_scopes_and_diff_backgrounds(self):
        theme = self.load(
            kit.build_tmtheme(
                self.vscode(
                    {"name": "Comment", "scope": ["comment", "punctuation.definition.comment"],
                     "settings": {"foreground": "#686868", "fontStyle": "italic"}},
                    {"name": "Diff Inserted", "scope": ["markup.inserted"], "settings": {"foreground": "#1DC121"}},
                ),
                CODEX,
            )
        )
        rules = theme["settings"]
        self.assertEqual(theme["name"], "hyper-black")
        self.assertEqual(rules[0]["settings"]["caret"], "#F81CE5")
        self.assertNotIn("scope", rules[0])
        self.assertEqual(rules[1]["scope"], "comment, punctuation.definition.comment")
        self.assertEqual(rules[2]["settings"], {"foreground": "#1DC121", "background": "#041d05"})
        # markup.deleted had no rule, so one is appended with only the background.
        self.assertEqual(rules[-1], {"name": "Diff markup.deleted", "scope": "markup.deleted",
                                     "settings": {"background": "#1e0503"}})

    def test_strikethrough_is_dropped_and_empty_style_omitted(self):
        theme = self.load(kit.build_tmtheme(self.vscode(
            {"scope": ["invalid"], "settings": {"foreground": "#C51E14", "fontStyle": "strikethrough"}},
            {"scope": ["markup.bold"], "settings": {"fontStyle": "bold strikethrough"}},
        ), CODEX))
        self.assertNotIn("fontStyle", theme["settings"][1]["settings"])
        self.assertEqual(theme["settings"][2]["settings"]["fontStyle"], "bold")

    def test_rejects_what_syntect_cannot_load(self):
        cases = [
            {"scope": ["x"], "settings": {"fontStyle": "wavy"}},
            {"scope": ["x"], "settings": {"foreground": "#4A084560"}},  # alpha
            {"scope": [], "settings": {"foreground": "#000000"}},
        ]
        for token in cases:
            with self.subTest(token=token), self.assertRaises(kit.BuildError):
                kit.build_tmtheme(self.vscode(token), CODEX)
        with self.assertRaises(kit.BuildError):
            kit.build_tmtheme(self.vscode(), {**CODEX, "caret": "pink"})

    def test_string_scope_is_split(self):
        theme = self.load(kit.build_tmtheme(self.vscode({"scope": "a, b", "settings": {"foreground": "#FFFFFF"}}), CODEX))
        self.assertEqual(theme["settings"][1]["scope"], "a, b")


class RenderedTest(unittest.TestCase):
    def test_missing_file_and_leftover_token_fail(self):
        with self.assertRaises(kit.BuildError):
            kit.rendered({}, "omp.json")
        with self.assertRaisesRegex(kit.BuildError, "unrendered"):
            kit.rendered({"omp.json": '{"a": "{{ nope }}"}'}, "omp.json")
        self.assertEqual(kit.rendered({"omp.json": "{}"}, "omp.json"), "{}")

    def test_parse_json_requires_an_object(self):
        with self.assertRaises(kit.BuildError):
            kit.parse_json("[1]", "x")
        with self.assertRaises(kit.BuildError):
            kit.parse_json("{", "x")


class VscodeTest(unittest.TestCase):
    def test_vsix_is_deterministic_and_complete(self):
        theme = {"name": "hyper-black", "type": "dark", "colors": {}}
        first, second = kit.build_vscode(theme), kit.build_vscode(theme)
        self.assertEqual(first, second)
        vsix = first["hyper-black.vsix"]
        assert isinstance(vsix, bytes)
        names = zipfile.ZipFile(io.BytesIO(vsix)).namelist()
        self.assertEqual(names, sorted([
            "[Content_Types].xml", "extension.vsixmanifest", "extension/README.md", "extension/package.json",
            "extension/themes/hyper-black-color-theme.json",
        ]))
        package = json.loads(first["hyper-black/package.json"])
        self.assertEqual(package["contributes"]["themes"][0]["path"], "./themes/hyper-black-color-theme.json")
        manifest = zipfile.ZipFile(io.BytesIO(vsix)).read("extension.vsixmanifest").decode()
        self.assertIn(f'Version="{package["version"]}"', manifest)

    def test_version_follows_theme_content(self):
        a = json.loads(kit.build_vscode({"colors": {"x": "#000000"}})["hyper-black/package.json"])["version"]
        b = json.loads(kit.build_vscode({"colors": {"x": "#111111"}})["hyper-black/package.json"])["version"]
        self.assertNotEqual(a, b)


class EntryPointTest(unittest.TestCase):
    """The `build` shell entry point hands its arguments to kit.py."""

    ENTRY = Path(kit.TOOL_DIR) / "build"

    def test_help_runs_through_the_shim(self):
        proc = subprocess.run([str(self.ENTRY), "--help"], capture_output=True, text=True, check=False)
        self.assertEqual(proc.returncode, 0, proc.stderr)
        self.assertIn("usage: build", proc.stdout)

    def test_missing_palette_is_an_error(self):
        proc = subprocess.run([str(self.ENTRY), "--colors", "/nonexistent/colors.toml"], capture_output=True,
                              text=True, check=False)
        self.assertEqual(proc.returncode, 2)
        self.assertIn("no such palette", proc.stderr)

    @unittest.skipUnless(shutil.which("shellcheck"), "shellcheck not installed")
    def test_shim_passes_shellcheck(self):
        proc = subprocess.run(["shellcheck", str(self.ENTRY)], capture_output=True, text=True, check=False)
        self.assertEqual(proc.returncode, 0, proc.stdout)


@unittest.skipUnless(kit.RENDERER.is_file(), "Omarchy's renderer is not installed")
class RenderIntegrationTest(unittest.TestCase):
    def test_kit_builds_twice_identically_from_the_real_palette(self):
        if not kit.DEFAULT_COLORS.is_file():
            self.skipTest("palette missing")
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            kit.write(Path(a), kit.assemble(kit.render(kit.DEFAULT_COLORS)))
            kit.write(Path(b), kit.assemble(kit.render(kit.DEFAULT_COLORS)))
            files_a = sorted(p.relative_to(a) for p in Path(a).rglob("*") if p.is_file())
            files_b = sorted(p.relative_to(b) for p in Path(b).rglob("*") if p.is_file())
            self.assertEqual(files_a, files_b)
            for rel in files_a:
                self.assertEqual((Path(a) / rel).read_bytes(), (Path(b) / rel).read_bytes(), rel)
            omp = json.loads((Path(a) / "omp/hyper-black.json").read_text())
            self.assertEqual(omp["name"], "hyper-black")
            self.assertEqual(omp["vars"]["accent"], "#F81CE5")
            self.assertEqual(len(omp["terminal"]["ansi"]), 16)

    def test_write_refuses_a_symlinked_agent_folder(self):
        with tempfile.TemporaryDirectory() as out:
            (Path(out) / "elsewhere").mkdir()
            (Path(out) / "omp").symlink_to(Path(out) / "elsewhere")
            with self.assertRaises(kit.BuildError):
                kit.write(Path(out), {agent: {} for agent in kit.AGENT_DIRS})


if __name__ == "__main__":
    unittest.main()
