"""Offline checks for the hyper-black kit files, used by the `validate` script.

  checks.py schema SCHEMA FILE         JSON Schema check (draft from the schema's $schema, else 2020-12)
  checks.py omp-pi-parity OMP PI       every pi color token resolves to the same color in the OMP file
  checks.py tmtheme FILE               plist parse plus what syntect (Codex, bat) requires
  checks.py hexes FILE...              list each distinct #rrggbb value with the files using it

Each command prints what it checked and exits 1 on a failure.
"""

from __future__ import annotations

import json
import plistlib
import re
import sys
from pathlib import Path

HEX6 = re.compile(r"^#[0-9A-Fa-f]{6}$")
SYNTECT_FONT_STYLES = {"bold", "italic", "underline", "normal", "regular"}


def cmd_schema(schema_path: str, file_path: str) -> int:
    import jsonschema

    schema = json.loads(Path(schema_path).read_text())
    instance = json.loads(Path(file_path).read_text())
    draft = schema.get("$schema", "")
    if "draft-07" in draft:
        validator_cls = jsonschema.Draft7Validator
    else:
        validator_cls = jsonschema.Draft202012Validator
    validator_cls.check_schema(schema)
    errors = sorted(validator_cls(schema).iter_errors(instance), key=lambda e: list(e.absolute_path))
    print(f"schema: {schema_path} ({validator_cls.__name__})")
    print(f"file:   {file_path}")
    for err in errors:
        where = "/".join(str(p) for p in err.absolute_path) or "(root)"
        print(f"ERROR {where}: {err.message[:300]}")
    print(f"{len(errors)} errors")
    return 1 if errors else 0


def resolve(value: object, variables: dict[str, object], seen: tuple[str, ...] = ()) -> object:
    """Follow pi/OMP var references to a final value."""
    if isinstance(value, str) and value in variables:
        if value in seen:
            raise ValueError(f"circular var reference: {' -> '.join(seen + (value,))}")
        return resolve(variables[value], variables, seen + (value,))
    return value


def cmd_omp_pi_parity(omp_path: str, pi_path: str) -> int:
    omp = json.loads(Path(omp_path).read_text())
    pi = json.loads(Path(pi_path).read_text())
    omp_vars, pi_vars = omp.get("vars", {}), pi.get("vars", {})
    bad = 0
    for token, pi_value in pi["colors"].items():
        if token not in omp["colors"]:
            print(f"MISSING {token} (in pi, not in omp)")
            bad += 1
            continue
        want = str(resolve(pi_value, pi_vars)).lower()
        got = str(resolve(omp["colors"][token], omp_vars)).lower()
        if want != got:
            print(f"DIFF {token}: pi {want} omp {got}")
            bad += 1
    print(f"{len(pi['colors'])} pi tokens compared, {bad} differ; omp adds {len(set(omp['colors']) - set(pi['colors']))}")
    ansi = omp.get("terminal", {}).get("ansi", [])
    resolved_ansi = [str(resolve(v, omp_vars)) for v in ansi]
    print(f"omp terminal.ansi ({len(ansi)}): {' '.join(resolved_ansi)}")
    if len(ansi) != 16 or not all(HEX6.match(v) for v in resolved_ansi):
        print("ERROR terminal.ansi must be 16 resolved #rrggbb colors")
        bad += 1
    return 1 if bad else 0


def cmd_tmtheme(path: str) -> int:
    with open(path, "rb") as handle:
        theme = plistlib.load(handle)
    problems: list[str] = []
    rules = theme.get("settings")
    if not isinstance(theme.get("name"), str) or not isinstance(rules, list) or not rules:
        print("ERROR needs a name and a non-empty settings array")
        return 1
    if "scope" in rules[0]:
        problems.append("first settings entry should be the scope-less globals")
    diff_bg: dict[str, str] = {}
    for index, rule in enumerate(rules):
        for key, value in rule.get("settings", {}).items():
            if key == "fontStyle":
                unknown = [w for w in value.split() if w not in SYNTECT_FONT_STYLES]
                if unknown:
                    problems.append(f"rule {index}: fontStyle {unknown} makes syntect reject the theme")
            elif not HEX6.match(value):
                problems.append(f"rule {index}: {key} {value!r} is not opaque #rrggbb")
        scopes = [s.strip() for s in rule.get("scope", "").split(",")]
        for scope in ("markup.inserted", "markup.deleted"):
            if scope in scopes and "background" in rule.get("settings", {}):
                diff_bg[scope] = rule["settings"]["background"]
    for scope in ("markup.inserted", "markup.deleted"):
        if scope not in diff_bg:
            problems.append(f"{scope} has no opaque background (Codex would use its own diff color)")
    for problem in problems:
        print(f"ERROR {problem}")
    print(f"name {theme['name']}, {len(rules)} entries, globals {rules[0].get('settings')}")
    print(f"diff backgrounds: {diff_bg}")
    print(f"{len(problems)} problems")
    return 1 if problems else 0


def cmd_hexes(*paths: str) -> int:
    seen: dict[str, set[str]] = {}
    for path in paths:
        for value in re.findall(r"#[0-9A-Fa-f]{6}\b", Path(path).read_text(errors="replace")):
            seen.setdefault(value.upper(), set()).add(Path(path).parent.name)
    for value in sorted(seen):
        print(f"{value}  {' '.join(sorted(seen[value]))}")
    return 0


COMMANDS = {"schema": (cmd_schema, 2), "omp-pi-parity": (cmd_omp_pi_parity, 2), "tmtheme": (cmd_tmtheme, 1)}


def main(argv: list[str]) -> int:
    if len(argv) >= 2 and argv[0] == "hexes":
        return cmd_hexes(*argv[1:])
    if not argv or argv[0] not in COMMANDS or len(argv) - 1 != COMMANDS[argv[0]][1]:
        print(__doc__, file=sys.stderr)
        return 2
    func, _ = COMMANDS[argv[0]]
    try:
        return func(*argv[1:])
    except (OSError, ValueError, KeyError, plistlib.InvalidFileException) as exc:
        print(f"ERROR {type(exc).__name__}: {exc}")
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
