r"""
Build the Lobby floor emblem with VectorCraft's command API (headless `vectorcraft-cli run`).

The emblem is the C-sword-X seal from the art reference: a stepped 8-point frame of two
squares, an outer runic ring, eight lancet petals with thorns, an inner runic ring, and the
seal itself (a spiked C, an X and a vertical sword) on a blood-red disc. Every shape is a
VectorCraft command, so the art is editable in the app afterwards (`--source`).

Runes are drawn as stroke paths rather than text: VectorCraft ships no Runic font, and real
Elder Futhark staves are straight lines anyway.

Run:
    python scripts/vectorcraft/build_lobby_emblem.py
writes assets/lobby-emblem.png (1024 x 1024, transparent outside the frame) and
blender/vectorcraft/lobby-emblem.vectorcraft (the editable source, not served).
"""

from __future__ import annotations

import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CLI = Path(r"C:\Program Files\ArtCraft\VectorCraft\vectorcraft-cli.exe")
OUT_PNG = ROOT / "assets" / "lobby-emblem.png"
OUT_SOURCE = ROOT / "blender" / "vectorcraft" / "lobby-emblem.vectorcraft"

SIZE = 1024
C = SIZE / 2

# Palette: aged bronze lines over blackened iron and dried-blood red, glowing ember runes.
BRONZE = "#a88a62"
BRONZE_DARK = "#6e5840"
IRON = "#2b2426"
IRON_LIGHT = "#3d3335"
BLOOD = "#5c171c"
BLOOD_DEEP = "#2a0b0e"
BLOOD_CORE = "#7d2128"
STEEL_HI = "#ddd6cb"
STEEL_MID = "#9a9186"
STEEL_LO = "#5a524b"
RUNE = "#e8424c"

steps: list[dict] = []


def cmd(command: str, **params) -> int:
    steps.append({"command": command, "params": params})
    return len(steps) - 1


def ref(i: int) -> str:
    return f"${i}.id"


def paint(i: int, fill=None, stroke=None, weight: float | None = None, gradient=None, stroke_gradient=None,
          join: str = "miter", cap: str = "butt") -> None:
    if gradient is not None:
        cmd("paint.setFill", ids=[ref(i)], gradient=gradient)
    elif fill is None:
        cmd("paint.setFill", ids=[ref(i)], none=True)
    else:
        cmd("paint.setFill", ids=[ref(i)], color=fill)
    if stroke_gradient is not None:
        cmd("paint.setStroke", ids=[ref(i)], gradient=stroke_gradient)
    elif stroke is None:
        cmd("paint.setStroke", ids=[ref(i)], none=True)
    else:
        cmd("paint.setStroke", ids=[ref(i)], color=stroke)
    if weight is not None:
        cmd("stroke.set", ids=[ref(i)], weight=weight, join=join, cap=cap)


def radial(inner: str, outer: str) -> dict:
    return {"kind": "radial", "stops": [{"offset": 0, "color": inner}, {"offset": 1, "color": outer}]}


def linear(stops: list[str], angle: float = 90) -> dict:
    n = len(stops) - 1
    return {"kind": "linear", "angle": angle, "stops": [{"offset": k / n, "color": c} for k, c in enumerate(stops)]}


def circle(r: float, cx: float = C, cy: float = C) -> int:
    return cmd("shape.ellipse", x=cx - r, y=cy - r, width=2 * r, height=2 * r)


def poly(points: list[tuple[float, float]], closed: bool = True) -> int:
    return cmd("path.create", anchors=[{"x": round(x, 2), "y": round(y, 2)} for x, y in points], closed=closed)


def path_d(d: str) -> int:
    return cmd("path.create", d=d)


def polar(r: float, deg: float, cx: float = C, cy: float = C) -> tuple[float, float]:
    a = math.radians(deg)
    return cx + r * math.cos(a), cy + r * math.sin(a)


# ---------------------------------------------------------------------------------------------
# Frame
# ---------------------------------------------------------------------------------------------


# The two squares: a diamond reaching the canvas edge (rotation 0, corner up) and an upright
# square whose corners nearly reach the canvas corners (rotation 45). Radius is centre to corner.
DIAMOND_R = 505
SQUARE_R = 660
FRAME_STEPS = 4
FRAME_STEP = 20


def build_frame() -> None:
    # Two squares, one turned 45 degrees: the 8-point silhouette, then stepped inner borders.
    for rot, r in ((45, SQUARE_R), (0, DIAMOND_R)):
        i = cmd("shape.polygon", cx=C, cy=C, radius=r, sides=4, rotation=rot)
        paint(i, gradient=radial(IRON_LIGHT, IRON), stroke=BRONZE, weight=6)
    for k in range(1, FRAME_STEPS + 1):
        for rot, r in ((45, SQUARE_R), (0, DIAMOND_R)):
            i = cmd("shape.polygon", cx=C, cy=C, radius=r - k * FRAME_STEP * math.sqrt(2), sides=4, rotation=rot)
            paint(i, stroke=BRONZE if k % 2 == 1 else BRONZE_DARK, weight=3.5 if k % 2 == 1 else 2.5)


def build_outer_ring() -> None:
    i = circle(408)
    paint(i, gradient=radial(BLOOD, BLOOD_DEEP), stroke=BRONZE, weight=7)
    i = circle(394)
    paint(i, stroke=BRONZE_DARK, weight=2.5)
    i = circle(334)
    paint(i, stroke=BRONZE, weight=6)


def build_petals() -> None:
    # Eight lancet petals (a filled 8-point star) traced twice for the interlaced look of the
    # reference, plus a 16-point thorn crown just outside the inner ring.
    i = cmd("shape.star", cx=C, cy=C, radius1=332, radius2=222, points=8, rotation=22.5)
    paint(i, gradient=radial(BLOOD_CORE, BLOOD_DEEP), stroke=BRONZE, weight=5)
    i = cmd("shape.star", cx=C, cy=C, radius1=306, radius2=230, points=8, rotation=22.5)
    paint(i, stroke=BRONZE_DARK, weight=2.5)
    i = cmd("shape.star", cx=C, cy=C, radius1=332, radius2=222, points=8, rotation=0)
    paint(i, stroke=BRONZE_DARK, weight=3)
    i = cmd("shape.star", cx=C, cy=C, radius1=268, radius2=232, points=16, rotation=11.25)
    paint(i, gradient=radial(BRONZE, BRONZE_DARK), stroke=IRON, weight=2)


def build_inner_ring() -> None:
    i = circle(230)
    paint(i, fill=BLOOD_DEEP, stroke=BRONZE, weight=7)
    i = circle(218)
    paint(i, stroke=BRONZE_DARK, weight=2)
    i = circle(170)
    paint(i, gradient=radial(BLOOD_CORE, BLOOD), stroke=BRONZE, weight=6)


# ---------------------------------------------------------------------------------------------
# Runes
# ---------------------------------------------------------------------------------------------

# Unit glyphs, x in [-0.35, 0.35], y in [-0.5, 0.5] with y up = -0.5. Straight staves only.
GLYPHS: dict[str, list[list[tuple[float, float]]]] = {
    "F": [[(0, -.5), (0, .5)], [(0, -.25), (.32, -.5)], [(0, 0), (.32, -.25)]],
    "U": [[(-.28, .5), (-.28, -.5), (.28, -.18), (.28, .5)]],
    "TH": [[(0, -.5), (0, .5)], [(0, -.25), (.3, 0), (0, .25)]],
    "A": [[(0, -.5), (0, .5)], [(0, -.32), (.3, -.5)], [(0, -.06), (.3, -.24)]],
    "R": [[(0, .5), (0, -.5), (.3, -.3), (0, -.06), (.3, .5)]],
    "K": [[(.3, -.5), (-.2, 0), (.3, .5)]],
    "G": [[(-.3, -.5), (.3, .5)], [(.3, -.5), (-.3, .5)]],
    "W": [[(0, .5), (0, -.5), (.3, -.28), (0, -.06)]],
    "H": [[(-.25, -.5), (-.25, .5)], [(.25, -.5), (.25, .5)], [(-.25, -.16), (.25, .16)]],
    "N": [[(0, -.5), (0, .5)], [(-.25, -.15), (.25, .12)]],
    "I": [[(0, -.5), (0, .5)]],
    "J": [[(-.08, -.5), (-.3, -.2), (-.08, .1)], [(.08, -.1), (.3, .2), (.08, .5)]],
    "P": [[(-.2, -.5), (-.2, .5)], [(-.2, -.5), (.22, -.28)], [(-.2, .5), (.22, .28)]],
    "Z": [[(0, -.5), (0, .5)], [(0, -.08), (-.3, -.4)], [(0, -.08), (.3, -.4)]],
    "S": [[(.22, -.5), (-.22, -.14), (.22, .14), (-.22, .5)]],
    "T": [[(0, -.5), (0, .5)], [(0, -.5), (-.3, -.2)], [(0, -.5), (.3, -.2)]],
    "B": [[(-.2, -.5), (-.2, .5), (.25, .26), (-.2, 0), (.25, -.26), (-.2, -.5)]],
    "E": [[(-.25, .5), (-.25, -.5), (0, -.2), (.25, -.5), (.25, .5)]],
    "M": [[(-.25, .5), (-.25, -.5), (.25, .2)], [(.25, .5), (.25, -.5), (-.25, .2)]],
    "L": [[(0, .5), (0, -.5), (.3, -.25)]],
    "O": [[(.2, .5), (-.3, -.1), (0, -.5), (.3, -.1), (-.2, .5)]],
    "D": [[(-.3, .5), (-.3, -.5), (.3, .5), (.3, -.5), (-.3, .5)]],
}

# Words in Elder Futhark spellings, picked for meaning: the Complex's oath.
OUTER_WORDS = ["F-E-H-U", "TH-U-R-S", "A-N-S-U", "R-A-I-D", "K-E-N-A", "G-E-B-O", "W-U-N-J", "H-A-G-A"]
INNER_WORDS = ["S-T-I-R-B", "E-L-D-U-M", "B-L-O-D-A", "I-S-A-Z-O"]


def glyph_d(name: str, cx: float, cy: float, deg: float, h: float) -> str:
    # Staves point outward (radial up), text runs clockwise along the ring.
    a = math.radians(deg)
    ux, uy = math.cos(a), math.sin(a)  # outward
    tx, ty = -math.sin(a), math.cos(a)  # clockwise tangent
    parts = []
    for stroke in GLYPHS[name]:
        pts = []
        for lx, ly in stroke:
            x = cx + lx * h * tx - ly * h * ux
            y = cy + lx * h * ty - ly * h * uy
            pts.append(f"{x:.2f},{y:.2f}")
        parts.append("M" + " L".join(pts))
    return " ".join(parts)


def build_rune_ring(words: list[str], radius: float, start_deg: float, h: float, spacing_deg: float) -> list[int]:
    ids = []
    step = 360 / len(words)
    for w, word in enumerate(words):
        letters = word.split("-")
        center = start_deg + w * step
        first = center - spacing_deg * (len(letters) - 1) / 2
        for k, letter in enumerate(letters):
            deg = first + k * spacing_deg
            x, y = polar(radius, deg)
            i = path_d(glyph_d(letter, x, y, deg, h))
            paint(i, stroke=RUNE, weight=3.2, join="round", cap="round")
            ids.append(i)
    return ids


# ---------------------------------------------------------------------------------------------
# The seal: C, X and sword
# ---------------------------------------------------------------------------------------------


def build_c(cx: float, cy: float) -> None:
    r_out, r_in = 128, 86
    gap = 52  # degrees of opening either side of 0 (pointing right)
    a0, a1 = gap, 360 - gap
    o0, o1 = polar(r_out, a0, cx, cy), polar(r_out, a1, cx, cy)
    i0, i1 = polar(r_in, a0, cx, cy), polar(r_in, a1, cx, cy)
    d = (
        f"M{o0[0]:.2f},{o0[1]:.2f} A{r_out},{r_out} 0 1 1 {o1[0]:.2f},{o1[1]:.2f} "
        f"L{i1[0]:.2f},{i1[1]:.2f} A{r_in},{r_in} 0 1 0 {i0[0]:.2f},{i0[1]:.2f} Z"
    )
    i = path_d(d)
    paint(i, gradient=linear([STEEL_HI, STEEL_MID, STEEL_LO], angle=60), stroke=IRON, weight=4)
    # Barbed horn at each tip of the C, and three thorns down its back.
    for a, sign in ((a0, 1), (a1, -1)):
        base_out = polar(r_out + 6, a, cx, cy)
        base_in = polar(r_in - 6, a, cx, cy)
        tip = polar((r_out + r_in) / 2, a - sign * 28, cx, cy)
        tip = (tip[0] + 34 * math.cos(math.radians(a + sign * 60)), tip[1] + 34 * math.sin(math.radians(a + sign * 60)))
        i = poly([base_out, tip, base_in])
        paint(i, gradient=linear([STEEL_HI, STEEL_LO]), stroke=IRON, weight=3)
    for a in (150, 180, 210):
        b1 = polar(r_out - 2, a - 9, cx, cy)
        b2 = polar(r_out - 2, a + 9, cx, cy)
        t = polar(r_out + 34, a, cx, cy)
        i = poly([b1, t, b2])
        paint(i, gradient=linear([STEEL_HI, STEEL_LO]), stroke=IRON, weight=3)


def bar(cx: float, cy: float, length: float, width: float, deg: float) -> int:
    a = math.radians(deg)
    ux, uy = math.cos(a), math.sin(a)
    px, py = -uy, ux
    hl, hw = length / 2, width / 2
    pts = [
        (cx + ux * hl + px * hw, cy + uy * hl + py * hw),
        (cx + ux * hl - px * hw, cy + uy * hl - py * hw),
        (cx - ux * hl - px * hw, cy - uy * hl - py * hw),
        (cx - ux * hl + px * hw, cy - uy * hl + py * hw),
    ]
    return poly(pts)


def build_sword(cx: float) -> None:
    top_guard, bottom_tip = 300, 800
    # Blade: a long diamond-tipped wedge with a dark fuller down the middle.
    blade = poly([(cx - 22, top_guard + 22), (cx + 22, top_guard + 22), (cx + 16, bottom_tip - 70), (cx, bottom_tip),
                  (cx - 16, bottom_tip - 70)])
    paint(blade, gradient=linear([STEEL_LO, STEEL_HI, STEEL_LO], angle=0), stroke=IRON, weight=4)
    fuller = poly([(cx - 4, top_guard + 40), (cx + 4, top_guard + 40), (cx + 3, bottom_tip - 120), (cx - 3, bottom_tip - 120)])
    paint(fuller, fill=STEEL_LO)


def build_hilt(cx: float) -> None:
    gy = 300
    # Crossguard with down-swept spiked quillons.
    guard = poly([(cx - 96, gy - 4), (cx - 70, gy + 2), (cx - 24, gy + 4), (cx + 24, gy + 4), (cx + 70, gy + 2),
                  (cx + 96, gy - 4), (cx + 84, gy + 18), (cx + 30, gy + 26), (cx - 30, gy + 26), (cx - 84, gy + 18)])
    paint(guard, gradient=linear([STEEL_HI, STEEL_LO]), stroke=IRON, weight=4)
    for sx in (-1, 1):
        spike = poly([(cx + sx * 92, gy - 2), (cx + sx * 124, gy - 26), (cx + sx * 104, gy + 16)])
        paint(spike, gradient=linear([STEEL_HI, STEEL_LO]), stroke=IRON, weight=3)
    grip = poly([(cx - 11, gy - 4), (cx + 11, gy - 4), (cx + 9, gy - 110), (cx - 9, gy - 110)])
    paint(grip, gradient=linear([BRONZE_DARK, BRONZE, BRONZE_DARK], angle=0), stroke=IRON, weight=3)
    for k in range(5):
        y = gy - 20 - k * 20
        wrap = path_d(f"M{cx - 10:.1f},{y:.1f} L{cx + 10:.1f},{y - 8:.1f}")
        paint(wrap, stroke=IRON, weight=2.5, cap="round")
    pommel = poly([(cx, gy - 150), (cx + 20, gy - 124), (cx, gy - 100), (cx - 20, gy - 124)])
    paint(pommel, gradient=radial(STEEL_HI, STEEL_LO), stroke=IRON, weight=3)
    gem = circle(6, cx, gy - 124)
    paint(gem, fill=RUNE, stroke=IRON, weight=1.5)


def build_seal() -> None:
    cx, cy = C - 8, C + 18
    build_c(cx, cy)
    build_sword(C)
    for deg in (45, -45):
        i = bar(C, cy, 168, 34, deg)
        paint(i, gradient=linear([STEEL_HI, STEEL_MID, STEEL_LO], angle=deg + 90), stroke=IRON, weight=4)
    build_hilt(C)


# ---------------------------------------------------------------------------------------------


def build() -> list[dict]:
    cmd("artboard.setProps", index=0, x=0, y=0, width=SIZE, height=SIZE, color=None)
    build_frame()
    build_outer_ring()
    outer_runes = build_rune_ring(OUTER_WORDS, 366, -90 + 22.5, 34, 7.2)
    build_petals()
    build_inner_ring()
    inner_runes = build_rune_ring(INNER_WORDS, 198, -45, 22, 9.5)
    runes = cmd("object.group", ids=[ref(i) for i in outer_runes + inner_runes])
    cmd("effect.apply", effect="stylize.outerGlow", ids=[ref(runes)],
        params={"blur": 9, "color": "#ff2a36", "mode": "screen", "opacity": 85})
    build_seal()
    return steps


def main() -> int:
    if not CLI.exists():
        print(f"error: VectorCraft CLI not found at {CLI}", file=sys.stderr)
        return 1
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    OUT_SOURCE.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        script = Path(tmp) / "lobby-emblem.json"
        script.write_text(json.dumps(build()), encoding="utf-8")
        proc = subprocess.run(
            [str(CLI), "run", "--commands", str(script), "--export", str(OUT_SOURCE), "--export", str(OUT_PNG)],
            capture_output=True,
            text=True,
            encoding="utf-8",
        )
    failed = [line for line in proc.stdout.splitlines() if '"error"' in line]
    if proc.returncode != 0 or failed:
        print(proc.stdout[-4000:], proc.stderr[-2000:], file=sys.stderr)
        return 1
    print(f"wrote {OUT_PNG.relative_to(ROOT)} and {OUT_SOURCE.relative_to(ROOT)} ({len(steps)} commands)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
