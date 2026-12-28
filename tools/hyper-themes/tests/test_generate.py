"""Checks for the Hyper theme generator. Run: python3 -m unittest discover -s tools/hyper-themes/tests"""
import json
import sys
import tempfile
import tomllib
import unittest
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import generate as g  # noqa: E402

REPO = g.REPO
OLD = REPO / "share" / "hyper-black"
SHARE = g.SHARE


def palettes():
    return {p.name: p for p in g.load_palettes(SHARE)}


class HyperBlackMatchesHandMadeFiles(unittest.TestCase):
    """The generated hyper-black must carry the colours of the existing hand-made files."""

    def setUp(self):
        self.p = palettes()["hyper-black"]

    def test_terminal_files_are_identical(self):
        self.assertEqual(g.ghostty_conf(self.p), (OLD / "ghostty.conf").read_text())
        self.assertEqual(g.foot_ini(self.p), (OLD / "foot.ini").read_text())
        self.assertEqual(g.alacritty_toml(self.p), (OLD / "alacritty.toml").read_text())
        self.assertEqual(g.kitty_conf(self.p), (OLD / "kitty.conf").read_text())

    def test_colors_toml_same_values(self):
        new = tomllib.loads(g.colors_toml(self.p))
        old = tomllib.loads((OLD / "colors.toml").read_text())
        self.assertEqual(new, old)

    def test_omp_theme_identical(self):
        self.assertEqual(g.dump_json(g.omp_theme(self.p)), (OLD / "agents/omp/hyper-black.json").read_text())

    def test_claude_theme_identical(self):
        self.assertEqual(g.dump_json(g.claude_theme(self.p)), (OLD / "agents/claude/hyper-black.json").read_text())

    def test_vscode_theme_same_colours(self):
        old = json.loads((OLD / "agents/vscode/hyper-black/themes/hyper-black-color-theme.json").read_text())
        new = g.vscode_theme(self.p)
        new["name"] = old["name"]
        self.assertEqual(new, old)

    def test_vendored_base_is_the_hand_made_theme(self):
        # the base keeps the colours hyper-black had before the contrast fix: they name the roles
        before = REPO / "plans/261227-1145-workspace-overview-and-hyper-themes/evidence/hyper-black-before"
        if not before.is_dir():
            self.skipTest("the copy from before the contrast fix is not part of this checkout")
        self.assertEqual(g.VSCODE_BASE.read_text(),
                         (before / "agents/vscode/hyper-black/themes/hyper-black-color-theme.json").read_text())


class AllThemes(unittest.TestCase):
    def test_every_base_colour_has_a_role(self):
        base = json.loads(g.VSCODE_BASE.read_text())
        for p in palettes().values():
            g.recolor(base, p)  # raises on an unmapped colour

    def test_vscode_themes_use_only_palette_colours(self):
        import re
        for p in palettes().values():
            allowed = {v.upper() for v in p.c.values() if v.startswith("#")} | {p.text, *(x.upper() for x in p.derived().values())}
            text = g.dump_json(g.vscode_theme(p))
            for hexa in set(re.findall(r"#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?\b", text)):
                self.assertIn(hexa[:7].upper(), allowed, (p.name, hexa))

    def test_omp_references_resolve(self):
        for p in palettes().values():
            t = g.omp_theme(p)
            for role, ref in t["colors"].items():
                self.assertIn(ref, t["vars"], (p.name, role))
            self.assertEqual(len(t["colors"]), 69)

    def test_same_structure_as_hyper_black_omp(self):
        ref = json.loads((OLD / "agents/omp/hyper-black.json").read_text())
        for p in palettes().values():
            t = g.omp_theme(p)
            self.assertEqual(list(t), list(ref))
            self.assertEqual(list(t["vars"]), list(ref["vars"]))
            self.assertEqual(list(t["colors"]), list(ref["colors"]))

    def test_claude_text_is_readable(self):
        words = ("text", "inactive", "subtle", "suggestion", "permission", "remember", "success", "error", "warning",
                 "merged", "claude", "planMode", "ide", "fastMode")
        for p in palettes().values():
            o = g.claude_theme(p)["overrides"]
            for word in words:
                for back in ("#000000", o["userMessageBackground"]):
                    self.assertGreaterEqual(g.contrast(o[word], back), 3.9 if word in ("subtle", "inactive") else 4.2, (p.name, word, back))
            for back in ("diffAdded", "diffRemoved", "diffAddedWord", "diffRemovedWord", "selectionBg"):
                self.assertGreaterEqual(g.contrast(o["text"], o[back]), 4.5, (p.name, back))

    def test_deterministic(self):
        a, b = g.build_all(SHARE), g.build_all(SHARE)
        self.assertEqual(a, b)

    def test_disk_matches_generator(self):
        for rel, content in g.build_all(SHARE).items():
            data = content if isinstance(content, bytes) else content.encode()
            self.assertEqual((SHARE / rel).read_bytes(), data, rel)

    def test_vsix_holds_every_theme(self):
        with tempfile.TemporaryDirectory() as tmp:
            vsix = Path(tmp) / "x.vsix"
            vsix.write_bytes(g.build_vscode(list(palettes().values()))["vscode/hyper-themes.vsix"])
            with zipfile.ZipFile(vsix) as z:
                self.assertIsNone(z.testzip())
                pkg = json.loads(z.read("extension/package.json"))
                self.assertEqual(len(pkg["contributes"]["themes"]), 10)
                for t in pkg["contributes"]["themes"]:
                    z.read("extension/" + t["path"][2:])

    def test_flat_black_picture(self):
        data = g.flat_black_png(8, 4)
        self.assertTrue(data.startswith(b"\x89PNG"))
        self.assertLess(len(g.flat_black_png()), 100_000)

    def test_ghostty_animated_only_differs_by_shader(self):
        for p in palettes().values():
            a, b = g.ghostty_theme(p, True), g.ghostty_theme(p, False)
            self.assertIn("custom-shader", a)
            self.assertNotIn("custom-shader", b)

    def test_no_home_paths_in_output(self):
        for rel, content in g.build_all(SHARE).items():
            if isinstance(content, str):
                self.assertNotIn("/home/", content, rel)


class MacTerminalTest(unittest.TestCase):
    def setUp(self):
        self.palettes = g.load_palettes(g.SHARE)

    def test_iterm2_profiles_have_their_own_fixed_ids_and_the_palette(self):
        profiles = [g.iterm2_profile(p)["Profiles"][0] for p in self.palettes]
        self.assertEqual(len({x["Guid"] for x in profiles}), 10)
        self.assertEqual(profiles[0]["Guid"], g.iterm2_profile(self.palettes[0])["Profiles"][0]["Guid"])
        for p, x in zip(self.palettes, profiles):
            back = [g.to_hex(round(x[f"Ansi {i} Color"][f"{c} Component"] * 255) for c in ("Red", "Green", "Blue")).upper() for i in range(16)]
            self.assertEqual(back, g.ansi(p))

    def test_terminal_profiles_hold_colours_and_a_font_as_cocoa_archives(self):
        import plistlib
        for p in self.palettes:
            profile = plistlib.loads(g.terminal_profile(p).encode())
            self.assertEqual((profile["name"], profile["type"]), (p.title, "Window Settings"))
            red = plistlib.loads(profile["ANSIRedColor"])
            values = red["$objects"][red["$top"]["root"]]
            self.assertTrue(values["NSRGB"].endswith(b"\0"))
            self.assertEqual(g.to_hex(round(float(v) * 255) for v in values["NSRGB"][:-1].split()).upper(), p.c["red"])
            self.assertEqual(red["$objects"][values["$class"]]["$classname"], "NSColor")
            font = plistlib.loads(profile["Font"])
            self.assertEqual(font["$objects"][font["$objects"][1]["NSName"]], "HackNFM-Regular")

if __name__ == "__main__":
    unittest.main()
