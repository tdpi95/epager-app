"""Renders the clock-face previews the app shows on its clock face screen, with the pinned firmware's
simulator (tools/fake_board: the real C core and UI), so a preview is exactly what the board draws.

For every board (paper, lcd): Classic ("") and each built-in face whose source
(components/ui_common/faces/*/face.json) has that board, at 10:10 (the usual time in watch photos) on
the simulator's date, with the weather, the battery and Wi-Fi set, English. A face is rendered with every
combination of the options that board's elements use (as gen_builtin_faces.dart offers them), so the app
can show the face as the board's stored options draw it; a face with more than MAX_COMBINATIONS gets its
default options only. Writes assets/clock_faces/<board>/<file>.png (1x, the panel's own pixels; <face>.png
is the default options, <face>_<key>.png another combination) and lib/features/clock_faces/
face_previews.g.dart (which previews exist, by option key).

Run with the firmware tools venv (the first run builds the core library):

    $EPAGER_FIRMWARE_DIR/tools/.venv/bin/python tools/codegen/gen_face_previews.py [--check]

--check writes nothing and exits 1 if a file differs from what would be generated. Rerun after every
contract bump, like gen_builtin_faces.dart.
"""
from __future__ import annotations

import argparse
import itertools
import json
import os
import sys
from pathlib import Path

APP = Path(__file__).resolve().parents[2]
FIRMWARE = Path(os.environ.get("EPAGER_FIRMWARE_DIR", APP.parent / "epager-firmware")).resolve()
sys.path.insert(0, str(FIRMWARE / "tools"))

from fake_board import loopback, png, scenes, scenes_lcd  # noqa: E402

ASSETS = "assets/clock_faces"
DART_OUT = "lib/features/clock_faces/face_previews.g.dart"
CLASSIC = ""
KNOWN_TYPES = ("toggle", "choice", "colour")  # registry face_option_type, as the app offers them
MAX_COMBINATIONS = 64
PAGE_WIDTH = 100  # analysis_options.yaml formatter page_width

# 10:10 local (UTC+7) on the simulator's day: its face_board() sets 15:57.
TZ_MIN = 7 * 60
UTC_S = scenes.TS - scenes.TS % 86400 + 10 * 3600 + 10 * 60 - TZ_MIN * 60


Option = tuple[int, int, int]  # (id, number of values, default value)


def builtin_faces() -> dict[str, dict[str, list[Option]]]:
    """Built-in faces by board, sorted by id: the options that board uses, by option id."""
    out: dict[str, dict[str, list[Option]]] = {"paper": {}, "lcd": {}}
    for f in sorted((FIRMWARE / "components/ui_common/faces").glob("*/face.json")):
        face = json.loads(f.read_text())
        for board, spec in face["boards"].items():
            out.setdefault(board, {})[face["meta"]["id"]] = used_options(face, spec)
    return {k: dict(sorted(v.items())) for k, v in out.items()}


def used_options(face: dict, board: dict) -> list[Option]:
    """The options a board's elements refer to (visible_if or colour_option), with a known type."""
    used = set()
    for e in board.get("elements", []):
        if "colour_option" in e:
            used.add(e["colour_option"])
        used.update(c["option"] for c in e.get("visible_if", []) if "option" in c)
    out = []
    for o in face.get("options", []):
        if o["type"] not in KNOWN_TYPES or o["id"] not in used:
            continue
        count = 2 if o["type"] == "toggle" else len(o.get("choices", []))
        out.append((o["id"], count, int(o.get("default", 0))))
    return sorted(out)


def combinations(options: list[Option]) -> list[dict[int, int]]:
    """Every combination of the option values (the default first), or the default only if too many."""
    default = {i: d for i, _, d in options}
    total = 1
    for _, n, _ in options:
        total *= n
    if total > MAX_COMBINATIONS:
        return [default]
    out = [default]
    for values in itertools.product(*(range(n) for _, n, _ in options)):
        combo = {i: v for (i, _, _), v in zip(options, values)}
        if combo != default:
            out.append(combo)
    return out


def option_key(combo: dict[int, int]) -> str:
    """The key the app looks a preview up by: `id-value` pairs by option id, joined by `_`."""
    return "_".join(f"{i}-{v}" for i, v in sorted(combo.items()))


def file_name(face_id: str, key: str, is_default: bool) -> str:
    base = "classic" if face_id == CLASSIC else face_id
    return f"{base}.png" if is_default else f"{base}_{key}.png"


def wire(combo: dict[int, int]) -> list[int]:
    return [b for i, v in sorted(combo.items()) for b in (i, v)]


Renders = dict[str, list[tuple[str, bool, bytes]]]  # face id -> (option key, is default, PNG)


def render_paper(faces: dict[str, list[dict[int, int]]]) -> Renders:
    b = scenes.face_board()
    loopback.time_sync(b, UTC_S, TZ_MIN)
    scenes.settle(b)
    out: Renders = {}
    for ident, combos in faces.items():
        for n, combo in enumerate(combos):
            scenes.select_face(b, ident, wire(combo))
            out.setdefault(ident, []).append(
                (option_key(combo), n == 0, png.encode(b.panel(), 200, 200, 1, 1))
            )
    return out


def render_lcd(faces: dict[str, list[dict[int, int]]]) -> Renders:
    b = scenes_lcd.face_board()
    loopback.time_sync(b, UTC_S, TZ_MIN)
    scenes_lcd.settle(b)
    out: Renders = {}
    for ident, combos in faces.items():
        for n, combo in enumerate(combos):
            scenes_lcd.select_face(b, ident, wire(combo))
            image = png.encode(scenes_lcd.rgb(b), scenes_lcd.WIDTH, scenes_lcd.HEIGHT, 1, 3)
            out.setdefault(ident, []).append((option_key(combo), n == 0, image))
    return out


def dart_source(boards: dict[str, Renders]) -> str:
    lines = [
        "// GENERATED by tools/codegen/gen_face_previews.py with the pinned firmware's simulator.",
        "// Do not edit by hand.",
        "",
        "/// Preview images of the clock faces this app knows, by board (`variant` name), face id",
        '/// (`""` is Classic) and option key (`id-value` pairs by option id, joined by `_`; `""` for no',
        "/// options): what the board draws at 10:10. The first key of a face is its default options.",
        "const Map<String, Map<String, Map<String, String>>> clockFacePreviews = {",
    ]
    for board, faces in boards.items():
        lines.append(f"  '{board}': {{")
        for ident, renders in faces.items():
            entries = [f"'{k}': '{ASSETS}/{board}/{file_name(ident, k, d)}'" for k, d, _ in renders]
            one_line = f"    '{ident}': {{{', '.join(entries)}}},"
            if len(one_line) <= PAGE_WIDTH:  # as dart format writes it
                lines.append(one_line)
                continue
            lines.append(f"    '{ident}': {{")
            lines.extend(f"      {e}," for e in entries)
            lines.append("    },")
        lines.append("  },")
    lines.append("};")
    return "\n".join(lines) + "\n"


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--check", action="store_true", help="write nothing; exit 1 if anything differs")
    args = ap.parse_args()

    faces = builtin_faces()
    boards: dict[str, Renders] = {}
    files: dict[Path, bytes] = {}
    for board, render in (("paper", render_paper), ("lcd", render_lcd)):
        todo = {CLASSIC: [{}]} | {i: combinations(o) for i, o in faces.get(board, {}).items()}
        boards[board] = render(todo)
        for ident, renders in boards[board].items():
            for key, is_default, data in renders:
                files[APP / ASSETS / board / file_name(ident, key, is_default)] = data
    files[APP / DART_OUT] = dart_source(boards).encode()

    stale = [p for p, data in files.items() if not p.exists() or p.read_bytes() != data]
    expected = {p for p in files if p.suffix == ".png"}
    extra = [p for p in (APP / ASSETS).glob("*/*.png") if p not in expected]
    if args.check:
        for p in stale + extra:
            print(f"gen_face_previews: {p.relative_to(APP)} is out of date", file=sys.stderr)
        if stale or extra:
            print("gen_face_previews: run tools/codegen/gen_face_previews.py", file=sys.stderr)
            return 1
        print(f"gen_face_previews: {len(expected)} previews are up to date")
        return 0
    for p in extra:
        p.unlink()
    for p, data in files.items():
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_bytes(data)
    print(f"gen_face_previews: wrote {len(expected)} previews and {DART_OUT}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
