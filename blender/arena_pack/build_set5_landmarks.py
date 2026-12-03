"""
Set 5: Landmarks — Gothic Arena Modular Pack (art reference 2026-12-03, 4 props).
Builds, renders a showcase sheet, saves `.blend`, and exports triangulated `.fbx` files:
  1. Obelisk_Runic.fbx        tapered obelisk on a stepped plinth; its runes are a second mesh
                              (`Obelisk_Runic_Glow`) so Roblox can light them as Neon
  2. Mourner_Statue.fbx       "La Plañidera": hooded, winged mourner on a plinth with a censer
  3. Confessional_Ruined.fbx  "Confesionario en Ruinas": three-bay wooden booth, broken crest
  4. Wave_Elevator.fbx        "Elevador de Oleadas": timber gantry, gear and a chained iron cage

Same conventions as Sets 1-4 (README.md): 1 Blender unit = 1 stud, Z up, front faces -Y (which
lands facing +Z in Roblox at yaw 0), pivot at the bottom centre.

Run via:
    blender --background --python blender/arena_pack/build_set5_landmarks.py
"""

import math
import os
import sys

import bpy
from mathutils import Vector

PACK_DIR = os.path.dirname(os.path.abspath(__file__))
if PACK_DIR not in sys.path:
    sys.path.insert(0, PACK_DIR)

from gothic_prop_lib import (  # noqa: E402
    BLEND_DIR,
    PropBuilder,
    export_fbx_asset,
    render_set_showcase,
    reset_scene,
)

# ---------------------------------------------------------------------------------------------
# Runes (straight staves, as in scripts/vectorcraft/build_lobby_emblem.py)
# ---------------------------------------------------------------------------------------------

GLYPHS = {
    "F": [[(0, -.5), (0, .5)], [(0, -.25), (.32, -.5)], [(0, 0), (.32, -.25)]],
    "U": [[(-.28, .5), (-.28, -.5), (.28, -.18), (.28, .5)]],
    "TH": [[(0, -.5), (0, .5)], [(0, -.25), (.3, 0), (0, .25)]],
    "A": [[(0, -.5), (0, .5)], [(0, -.32), (.3, -.5)], [(0, -.06), (.3, -.24)]],
    "R": [[(0, .5), (0, -.5), (.3, -.3), (0, -.06), (.3, .5)]],
    "K": [[(.3, -.5), (-.2, 0), (.3, .5)]],
    "G": [[(-.3, -.5), (.3, .5)], [(.3, -.5), (-.3, .5)]],
    "H": [[(-.25, -.5), (-.25, .5)], [(.25, -.5), (.25, .5)], [(-.25, -.16), (.25, .16)]],
    "N": [[(0, -.5), (0, .5)], [(-.25, -.15), (.25, .12)]],
    "I": [[(0, -.5), (0, .5)]],
    "T": [[(0, -.5), (0, .5)], [(0, -.5), (-.3, -.2)], [(0, -.5), (.3, -.2)]],
    "M": [[(-.25, .5), (-.25, -.5), (.25, .2)], [(.25, .5), (.25, -.5), (-.25, .2)]],
    "O": [[(.2, .5), (-.3, -.1), (0, -.5), (.3, -.1), (-.2, .5)]],
}
FACE_WORDS = [
    ["F", "U", "TH", "A", "R", "K"],
    ["G", "I", "N", "N", "U", "M"],
    ["H", "A", "G", "A", "T", "I"],
    ["O", "TH", "A", "L", "K", "R"],
]
GLYPHS["L"] = [[(0, .5), (0, -.5), (.3, -.25)]]


def _rune_strokes(glyph, cx: float, cz: float, h: float):
    """Yields (x1, z1, x2, z2) segments of one glyph centred at (cx, cz) on a face plane."""
    for stroke in GLYPHS[glyph]:
        for (ax, ay), (bx, by) in zip(stroke, stroke[1:]):
            yield cx + ax * h, cz - ay * h, cx + bx * h, cz - by * h


# ---------------------------------------------------------------------------------------------
# 1. Obelisk
# ---------------------------------------------------------------------------------------------

OB_SHAFT_BOTTOM = 1.25
OB_SHAFT_HEIGHT = 9.4
OB_SHAFT_BASE = 2.3
OB_TAPER = 0.6


def _obelisk_half_width(z: float) -> float:
    t = (z - OB_SHAFT_BOTTOM) / OB_SHAFT_HEIGHT
    return OB_SHAFT_BASE * 0.5 * (1.0 - (1.0 - OB_TAPER) * t)


def make_obelisk(col):
    b = PropBuilder("Obelisk_Runic")
    # Stepped plinth with a moulded lip
    b.add_box((0, 0, 0.3), (4.6, 4.6, 0.6), "Mat_DarkStone", bevel=0.06)
    b.add_box((0, 0, 0.82), (3.7, 3.7, 0.45), "Mat_StoneTrim", bevel=0.05)
    b.add_box((0, 0, 1.12), (3.0, 3.0, 0.26), "Mat_DarkStone", bevel=0.04)
    # Tapered shaft
    zc = OB_SHAFT_BOTTOM + OB_SHAFT_HEIGHT * 0.5
    b.add_box((0, 0, zc), (OB_SHAFT_BASE, OB_SHAFT_BASE, OB_SHAFT_HEIGHT), "Mat_DarkStone",
              taper_top=(OB_TAPER, OB_TAPER), bevel=0.04)
    # Pyramidion cap and a bronze band beneath it
    top = OB_SHAFT_BOTTOM + OB_SHAFT_HEIGHT
    w_top = OB_SHAFT_BASE * OB_TAPER
    b.add_box((0, 0, top - 0.12), (w_top + 0.16, w_top + 0.16, 0.24), "Mat_AgedBronze", bevel=0.02)
    b.add_cylinder((0, 0, top + 0.6), w_top * 0.72, 0.02, 1.2, "Mat_StoneTrim", segments=4, rot_deg=(0, 0, 45))
    # Iron corner clamps at the foot of the shaft
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.add_box((sx * 1.08, sy * 1.08, 1.6), (0.22, 0.22, 0.7), "Mat_RustedIron", bevel=0.02)
    return b.build_object(col)


def make_obelisk_glow(col):
    """The runes, as their own mesh: four faces of six glyphs, and a glowing seam at the cap."""
    b = PropBuilder("Obelisk_Runic_Glow")
    h = 0.62
    stroke_w = 0.1
    depth = 0.08
    faces = (
        (0.0, -1.0),  # front (-Y)
        (1.0, 0.0),  # right (+X)
        (0.0, 1.0),  # back (+Y)
        (-1.0, 0.0),  # left (-X)
    )
    for (nx, ny), word in zip(faces, FACE_WORDS):
        for k, glyph in enumerate(word):
            cz = OB_SHAFT_BOTTOM + 1.15 + k * 1.3
            for x1, z1, x2, z2 in _rune_strokes(glyph, 0.0, cz, h):
                mz = (z1 + z2) * 0.5
                off = _obelisk_half_width(mz) + depth * 0.25
                length = math.hypot(x2 - x1, z2 - z1) + stroke_w * 0.6
                ang = math.degrees(math.atan2(z2 - z1, x2 - x1))
                mx = (x1 + x2) * 0.5
                # Lay the stroke on the face: local x along the face, then turn to the face normal.
                if ny != 0:
                    center = (mx * -ny, ny * off, mz)
                    rot = (0, -ang * -ny, 0)
                    size = (length, depth, stroke_w)
                else:
                    center = (nx * off, mx * nx, mz)
                    rot = (ang * nx, 0, 0)
                    size = (depth, length, stroke_w)
                b.add_box(center, size, "Mat_EmberGlow", rot_deg=rot)
    top = OB_SHAFT_BOTTOM + OB_SHAFT_HEIGHT
    w_top = OB_SHAFT_BASE * OB_TAPER
    b.add_box((0, 0, top + 0.02), (w_top + 0.02, w_top + 0.02, 0.06), "Mat_EmberGlow")
    # Same bottom-centre pivot as the stone, so both meshes line up when placed at one CFrame.
    return b.build_object(col, ground_pivot=False, custom_pivot=(0.0, 0.0, 0.0))


# ---------------------------------------------------------------------------------------------
# 2. La Plañidera
# ---------------------------------------------------------------------------------------------


def make_mourner(col):
    b = PropBuilder("Mourner_Statue")
    # Plinth
    b.add_box((0, 0, 0.28), (2.8, 2.8, 0.56), "Mat_DarkStone", bevel=0.05)
    b.add_box((0, 0, 0.72), (2.3, 2.3, 0.32), "Mat_StoneTrim", bevel=0.04)
    base = 0.88
    # Robe: a revolved bell, slightly wider at the hem, with pleats down the front and sides
    robe = [(1.02, 0.0), (1.0, 0.25), (0.9, 1.2), (0.78, 2.3), (0.68, 3.2), (0.6, 3.8), (0.55, 4.15)]
    b.add_lathe([(r, base + z) for r, z in robe], 12, "Mat_StoneTrim")
    for k in range(-2, 3):
        a = math.radians(-90 + k * 26)
        x, y = math.cos(a) * 0.86, math.sin(a) * 0.86
        b.add_box((x, y, base + 1.4), (0.14, 0.14, 2.6), "Mat_StoneTrim", rot_deg=(0, 0, math.degrees(a) + 90),
                  taper_top=(0.6, 0.6))
    # Shoulders and bowed hood, the face lost in shadow
    b.add_sphere((0, 0.02, base + 4.25), 0.62, "Mat_StoneTrim", u_segs=10, v_segs=7, scale=(1.15, 0.85, 0.55))
    b.add_sphere((0, -0.12, base + 4.82), 0.46, "Mat_StoneTrim", u_segs=10, v_segs=8, scale=(0.92, 1.0, 1.12),
                 rot_deg=(-18, 0, 0))
    b.add_sphere((0, -0.38, base + 4.7), 0.27, "Mat_DarkStone", u_segs=8, v_segs=6, scale=(0.95, 0.6, 1.1),
                 rot_deg=(-18, 0, 0))
    b.add_box((0, -0.42, base + 5.08), (0.7, 0.18, 0.16), "Mat_StoneTrim", rot_deg=(-30, 0, 0))
    # Arms reaching forward to clasp the censer chain
    for sx in (-1, 1):
        b.add_cylinder((sx * 0.42, -0.34, base + 3.75), 0.17, 0.13, 1.05, "Mat_StoneTrim", segments=8,
                       rot_deg=(62, 0, -sx * 20))
    b.add_sphere((0, -0.78, base + 3.42), 0.2, "Mat_StoneTrim", u_segs=8, v_segs=6, scale=(1.3, 0.9, 0.9))
    # Censer on a short chain, hanging in front of the robe
    for k in range(5):
        b.add_chain_link((0, -0.86, base + 3.18 - k * 0.2), 0.22, 0.12, 0.035, "Mat_RustedIron",
                         rot_deg=(0, 0, 90 * (k % 2)))
    cz = base + 2.05
    b.add_sphere((0, -0.86, cz), 0.3, "Mat_AgedBronze", u_segs=10, v_segs=7, scale=(1.0, 1.0, 0.85))
    b.add_cylinder((0, -0.86, cz + 0.3), 0.22, 0.05, 0.3, "Mat_AgedBronze", segments=8)
    b.add_ring((0, -0.86, cz), 0.31, 0.035, "Mat_RustedIron", major_segs=10, minor_segs=4)
    b.add_sphere((0, -0.86, cz - 0.02), 0.16, "Mat_EmberGlow", u_segs=6, v_segs=4)
    # Folded wings rising behind the shoulders: tiers of tapered feathers
    for sx in (-1, 1):
        for k in range(6):
            t = k / 5.0
            length = 3.4 - t * 1.6
            z = base + 1.4 + t * 2.5 + length * 0.5
            x = sx * (0.55 + t * 0.55)
            y = 0.55 + t * 0.18
            b.add_box((x, y, z), (0.28, 0.12, length), "Mat_StoneTrim", rot_deg=(-8, sx * (12 + t * 18), 0),
                      taper_top=(0.25, 0.6), bevel=0.02)
        b.add_box((sx * 0.62, 0.62, base + 4.6), (0.5, 0.22, 0.6), "Mat_StoneTrim", rot_deg=(0, sx * 25, 0),
                  bevel=0.03)
    return b.build_object(col)


# ---------------------------------------------------------------------------------------------
# 3. Confesionario en Ruinas
# ---------------------------------------------------------------------------------------------


def _lattice(b, cx: float, y: float, z0: float, w: float, h: float):
    """A grid of thin bars filling a window of width w and height h, bottom at z0."""
    for k in range(5):
        x = cx - w * 0.5 + (k + 0.5) * w / 5
        b.add_box((x, y, z0 + h * 0.5), (0.05, 0.05, h), "Mat_RustedIron")
    for k in range(6):
        z = z0 + (k + 0.5) * h / 6
        b.add_box((cx, y, z), (w, 0.05, 0.05), "Mat_RustedIron")


def make_confessional(col):
    b = PropBuilder("Confessional_Ruined")
    W, D, H = 5.6, 3.0, 6.0
    # Stone step and wooden floor
    b.add_box((0, 0, 0.15), (W + 0.4, D + 0.4, 0.3), "Mat_DarkStone", bevel=0.04)
    b.add_box((0, 0.05, 0.36), (W, D, 0.12), "Mat_WornWood")
    # Back, sides and the two bay dividers
    b.add_box((0, D * 0.5 - 0.1, H * 0.5 + 0.3), (W, 0.2, H), "Mat_WornWood", bevel=0.02)
    for sx in (-1, 1):
        b.add_box((sx * (W * 0.5 - 0.1), 0, H * 0.5 + 0.3), (0.2, D, H), "Mat_WornWood", bevel=0.02)
        b.add_box((sx * 0.95, 0, H * 0.5 + 0.3), (0.16, D, H - 0.2), "Mat_WornWood")
    # Front posts with carved capitals
    for x in (-W * 0.5 + 0.12, -0.95, 0.95, W * 0.5 - 0.12):
        b.add_box((x, -D * 0.5 + 0.08, H * 0.5 + 0.3), (0.26, 0.26, H), "Mat_WornWood", bevel=0.03)
        b.add_box((x, -D * 0.5 + 0.08, H + 0.12), (0.4, 0.4, 0.24), "Mat_WornWood", bevel=0.03)
    # Centre: the priest's door, hanging open on one hinge
    b.add_box((-0.25, -D * 0.5 - 0.35, 2.45), (1.5, 0.12, 4.1), "Mat_WornWood", rot_deg=(0, 0, 32), bevel=0.02)
    for z in (1.0, 3.9):
        b.add_box((-0.8, -D * 0.5 - 0.08, z), (0.18, 0.1, 0.22), "Mat_RustedIron")
    b.add_box((0, -D * 0.5 + 0.06, 4.95), (1.7, 0.16, 0.7), "Mat_WornWood", bevel=0.02)
    # Side bays: lower panel, lattice window under a pointed arch frame
    for sx in (-1, 1):
        cx = sx * 1.9
        b.add_box((cx, -D * 0.5 + 0.06, 1.55), (1.6, 0.12, 2.3), "Mat_WornWood", bevel=0.02)
        _lattice(b, cx, -D * 0.5 + 0.05, 2.8, 1.3, 1.9)
        for side in (-1, 1):
            b.add_box((cx + side * 0.42, -D * 0.5 + 0.02, 5.05), (0.16, 0.16, 0.95), "Mat_WornWood",
                      rot_deg=(0, -side * 32, 0))
        b.add_box((cx, -D * 0.5 + 0.02, 5.55), (0.2, 0.18, 0.3), "Mat_AgedBronze")
    # Roof slab, cracked through on the right, and a crest of pinnacles
    b.add_box((-1.2, 0, H + 0.45), (3.4, D + 0.5, 0.3), "Mat_WornWood", bevel=0.03)
    b.add_box((1.75, 0.1, H + 0.3), (2.6, D + 0.4, 0.3), "Mat_WornWood", rot_deg=(4, 9, 0), bevel=0.03)
    for x, tilt in ((-2.6, 0), (-0.95, 0), (0.95, 0), (2.5, 22)):
        b.add_spike((x, -D * 0.5 + 0.1, H + 0.62), (math.sin(math.radians(tilt)), 0, 1), 0.85, 0.16,
                    "Mat_WornWood", sides=4)
    # A plank torn off the side, lying on the floor in front
    b.add_box((2.2, -D * 0.5 - 1.1, 0.42), (2.4, 0.5, 0.1), "Mat_WornWood", rot_deg=(0, 4, 28))
    return b.build_object(col)


# ---------------------------------------------------------------------------------------------
# 4. Elevador de Oleadas
# ---------------------------------------------------------------------------------------------


def make_wave_elevator(col):
    b = PropBuilder("Wave_Elevator")
    # Stone base with a sunken shaft rim
    b.add_box((0, 0, 0.4), (6.4, 6.4, 0.8), "Mat_DarkStone", bevel=0.06)
    b.add_box((0, 0, 0.84), (4.4, 4.4, 0.1), "Mat_StoneTrim")
    # Timber gantry: two posts, a crossbeam and diagonal braces
    post_h = 9.0
    for sx in (-1, 1):
        b.add_box((sx * 2.75, 0, 0.8 + post_h * 0.5), (0.5, 0.5, post_h), "Mat_WornWood", bevel=0.03)
        b.add_box((sx * 2.75, 0, 1.2), (0.8, 0.8, 0.5), "Mat_DarkStone", bevel=0.04)
        b.add_box((sx * 2.05, 0, 0.8 + post_h - 1.0), (0.24, 0.24, 2.0), "Mat_WornWood", rot_deg=(0, sx * 45, 0))
        for z in (2.2, 4.6, 7.0):
            b.add_box((sx * 2.75, 0, z), (0.56, 0.56, 0.1), "Mat_RustedIron")
    b.add_box((0, 0, 0.8 + post_h + 0.25), (6.6, 0.55, 0.5), "Mat_WornWood", bevel=0.03)
    # Pulleys on the beam and the winch gear on the right post
    for x in (-0.9, 0.9):
        b.add_cylinder((x, -0.4, 0.8 + post_h - 0.1), 0.42, 0.42, 0.18, "Mat_RustedIron", segments=12,
                       rot_deg=(90, 0, 0))
    gear_c = (3.15, -0.1, 3.4)
    b.add_ring(gear_c, 1.05, 0.12, "Mat_RustedIron", major_segs=16, minor_segs=4, rot_deg=(0, 90, 0))
    b.add_cylinder(gear_c, 0.22, 0.22, 0.4, "Mat_AgedBronze", segments=8, rot_deg=(0, 90, 0))
    for k in range(6):
        a = math.radians(k * 60)
        b.add_box((gear_c[0], gear_c[1] + math.cos(a) * 0.5, gear_c[2] + math.sin(a) * 0.5), (0.1, 0.1, 1.0),
                  "Mat_RustedIron", rot_deg=(math.degrees(a) + 90, 0, 0))
    for k in range(12):
        a = math.radians(k * 30)
        b.add_box((gear_c[0], gear_c[1] + math.cos(a) * 1.22, gear_c[2] + math.sin(a) * 1.22), (0.12, 0.2, 0.2),
                  "Mat_RustedIron", rot_deg=(math.degrees(a), 0, 0))
    # The iron cage, hanging just above the shaft
    cz0, ch, cw = 1.4, 4.2, 3.4
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.add_box((sx * cw * 0.5, sy * cw * 0.5, cz0 + ch * 0.5), (0.16, 0.16, ch), "Mat_RustedIron")
    for z in (cz0, cz0 + ch * 0.5, cz0 + ch):
        for sx in (-1, 1):
            b.add_box((sx * cw * 0.5, 0, z), (0.12, cw, 0.12), "Mat_RustedIron")
            b.add_box((0, sx * cw * 0.5, z), (cw, 0.12, 0.12), "Mat_RustedIron")
    for k in range(1, 6):
        t = -cw * 0.5 + k * cw / 6
        for side in (-1, 1):
            b.add_box((t, side * cw * 0.5, cz0 + ch * 0.5), (0.07, 0.07, ch), "Mat_RustedIron")
            b.add_box((side * cw * 0.5, t, cz0 + ch * 0.5), (0.07, 0.07, ch), "Mat_RustedIron")
    b.add_box((0, 0, cz0 + 0.05), (cw, cw, 0.1), "Mat_WornWood")
    b.add_cylinder((0, 0, cz0 + ch + 0.35), cw * 0.62, 0.3, 0.7, "Mat_RustedIron", segments=4,
                   rot_deg=(0, 0, 45))
    # Chains from the cage crown up to the pulleys
    top = cz0 + ch + 0.7
    for x in (-0.9, 0.9):
        z = top
        k = 0
        while z < 0.8 + post_h - 0.5:
            b.add_chain_link((x * (z - top) / (post_h - top + 0.3), -0.4 * (z - top) / (post_h - top + 0.3), z),
                             0.28, 0.14, 0.04, "Mat_RustedIron", rot_deg=(0, 0, 90 * (k % 2)))
            z += 0.24
            k += 1
    return b.build_object(col)


def main():
    reset_scene()
    col = bpy.data.collections.new("Set5_Landmarks")
    bpy.context.scene.collection.children.link(col)

    obelisk = make_obelisk(col)
    glow = make_obelisk_glow(col)
    export_fbx_asset([obelisk, glow], "Obelisk_Runic.fbx", reset_loc=True)

    builders = [
        ("Mourner_Statue.fbx", make_mourner, (-8, 0, 0)),
        ("Confessional_Ruined.fbx", make_confessional, (0, 0, 0)),
        ("Wave_Elevator.fbx", make_wave_elevator, (9, 0, 0)),
    ]
    objs = []
    for fbx_name, fn, loc in builders:
        obj = fn(col)
        export_fbx_asset([obj], fbx_name, reset_loc=True)
        obj.location = Vector(loc)
        objs.append(obj)
    obelisk.location = Vector((17, 0, 0))
    glow.location = Vector((17, 0, 0))
    objs += [obelisk, glow]

    render_set_showcase("Set5_Landmarks", objs, cam_loc=(4.5, -40, 13), look_at=(4.5, 0, 4.2))
    blend_path = os.path.join(BLEND_DIR, "Set5_Landmarks.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"SAVED {blend_path}")


if __name__ == "__main__":
    main()
