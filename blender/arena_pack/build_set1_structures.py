"""
Set 1: Estructuras Tácticas y Cobertura (Referencia 1) — Gothic Arena Modular Pack.
Builds, renders a showcase sheet, saves `.blend`, and exports 11 triangulated `.fbx` files:
  1. Column_Broken_Square.fbx
  2. Column_Broken_Octagonal.fbx
  3. Column_Fallen_Drums.fbx
  4. Column_Stone_Fragments.fbx
  5. Crypt_Platform_Stepped.fbx
  6. Sarcophagus_Cross_Intact.fbx
  7. Sarcophagus_Cross_Broken.fbx
  8. Iron_Fence_Straight.fbx
  9. Iron_Fence_Corner.fbx
 10. Iron_Fence_Gate_Arch.fbx
 11. Gothic_Pointed_Arch.fbx

Run via:
    blender --background --python blender/arena_pack/build_set1_structures.py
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


def make_column_broken_square(col):
    b = PropBuilder("Column_Broken_Square")
    # Stepped molded Gothic plinth
    b.add_box((0, 0, 0.45), (4.6, 4.6, 0.90), "Mat_StoneTrim", bevel=0.08)
    b.add_box((0, 0, 1.15), (3.8, 3.8, 0.55), "Mat_DarkStone", bevel=0.06, taper_top=(0.90, 0.90))
    b.add_box((0, 0, 1.60), (3.2, 3.2, 0.38), "Mat_StoneTrim", bevel=0.05)

    # Fluted square shaft broken diagonally into staggered jagged stone piers
    b.add_box((0, 0, 3.40), (2.45, 2.45, 3.30), "Mat_DarkStone", bevel=0.05)
    # 4 corner flutes / pilasters with varied fractured heights (diagonal break high at +X/+Y, low at -X/-Y)
    pilasters = [
        (-1.12, -1.12, 3.2),
        (1.12, -1.12, 4.6),
        (-1.12, 1.12, 5.2),
        (1.12, 1.12, 6.4),
        (0.0, -1.24, 3.8),
        (0.0, 1.24, 5.9),
        (-1.24, 0.0, 4.2),
        (1.24, 0.0, 5.6),
    ]
    for px, py, top_z in pilasters:
        h = top_z - 1.75
        b.add_box((px, py, 1.75 + h * 0.5), (0.56, 0.56, h), "Mat_StoneTrim", bevel=0.04)
    # Jagged diagonal fracture crown blocks
    b.add_wedge((0.35, 0.35, 5.45), (1.75, 1.75, 1.55), "Mat_DarkStone", rot_deg=(0, 0, -45))
    b.add_stone_chunk((-0.35, 0.55, 5.55), (1.0, 0.85, 0.95), "Mat_StoneTrim", seed=11, rot_deg=(12, -18, 22))
    b.add_stone_chunk((0.55, -0.25, 4.95), (0.85, 0.90, 0.80), "Mat_DarkStone", seed=12, rot_deg=(-14, 15, -18))

    # Exposed rusted iron tie rods protruding from the diagonal fracture
    for rx, ry, rz, rot in (
        (-0.22, -0.35, 5.45, (18, 24, 0)),
        (0.32, 0.15, 6.45, (-12, -16, 0)),
        (0.68, 0.52, 6.95, (8, -22, 0)),
    ):
        b.add_cylinder((rx, ry, rz), 0.06, 0.05, 1.45, "Mat_RustedIron", segments=6, rot_deg=rot)
    return b.build_object(col)


def make_column_broken_octagonal(col):
    b = PropBuilder("Column_Broken_Octagonal")
    # Octagonal stepped plinth
    b.add_cylinder((0, 0, 0.40), 2.35, 2.35, 0.80, "Mat_StoneTrim", segments=8, bevel=0.07)
    b.add_cylinder((0, 0, 1.05), 1.95, 1.72, 0.55, "Mat_DarkStone", segments=8, bevel=0.05)
    b.add_cylinder((0, 0, 1.50), 1.62, 1.55, 0.36, "Mat_StoneTrim", segments=8, bevel=0.04)

    # Lower intact octagonal shaft
    b.add_cylinder((0, 0, 3.65), 1.38, 1.34, 4.00, "Mat_DarkStone", segments=8, bevel=0.04)
    # Fluting ribs around the 8 faces with jagged diagonal break heights
    for i in range(8):
        ang = math.tau * i / 8.0
        bias = math.cos(ang - 0.6)  # tall on one side, broken low on opposite
        top_z = 5.4 + bias * 1.45
        h = top_z - 1.65
        rx, ry = math.cos(ang) * 1.32, math.sin(ang) * 1.32
        b.add_box(
            (rx, ry, 1.65 + h * 0.5),
            (0.42, 0.28, h),
            "Mat_StoneTrim",
            rot_deg=(0, 0, math.degrees(ang) + 90),
            bevel=0.03,
        )
    # Fractured diagonal wedge & stone shards on top
    b.add_wedge((0.25, 0.15, 6.20), (2.1, 2.1, 1.75), "Mat_DarkStone", rot_deg=(0, 0, -55))
    b.add_stone_chunk((0.45, 0.35, 6.90), (0.95, 0.80, 0.85), "Mat_StoneTrim", seed=21, rot_deg=(14, -10, 30))
    b.add_cylinder((0.1, -0.2, 6.15), 0.055, 0.045, 1.35, "Mat_RustedIron", segments=6, rot_deg=(20, 12, 0))
    return b.build_object(col)


def make_column_fallen_drums(col):
    b = PropBuilder("Column_Fallen_Drums")
    # Two fractured fluted drums lying on their side on the arena floor
    b.add_cylinder((-0.6, 0.0, 1.32), 1.32, 1.28, 4.6, "Mat_DarkStone", segments=8, rot_deg=(0, 88, 16), bevel=0.05)
    for i in range(8):
        ang = math.tau * i / 8.0
        # Fluting ribs wrapped around horizontal drum
        oy, oz = math.cos(ang) * 1.26, 1.32 + math.sin(ang) * 1.26
        b.add_box((-0.6, oy, oz), (4.2, 0.28, 0.28), "Mat_StoneTrim", rot_deg=(math.degrees(ang), 2, 16), bevel=0.03)
    # Attached broken capital plinth sticking off the far end
    b.add_box((2.15, 0.78, 1.48), (1.15, 3.1, 3.1), "Mat_StoneTrim", rot_deg=(0, 2, 16), bevel=0.06)
    b.add_stone_chunk((-2.95, -0.65, 0.55), (1.25, 1.15, 0.85), "Mat_DarkStone", seed=31, rot_deg=(8, -14, 40))
    return b.build_object(col)


def make_column_stone_fragments(col):
    b = PropBuilder("Column_Stone_Fragments")
    specs = [
        ((-1.85, -0.95, 0.45), (1.45, 1.10, 0.88), "Mat_DarkStone", 41, (5, -8, 22)),
        ((0.15, -1.25, 0.36), (1.15, 0.95, 0.72), "Mat_StoneTrim", 42, (-6, 10, -35)),
        ((1.75, -0.35, 0.52), (1.30, 1.20, 1.02), "Mat_DarkStone", 43, (12, 6, 48)),
        ((-0.65, 1.15, 0.42), (1.55, 0.95, 0.82), "Mat_StoneTrim", 44, (-10, -6, 14)),
        ((0.95, 1.25, 0.28), (0.95, 0.80, 0.56), "Mat_DarkStone", 45, (4, 14, -55)),
    ]
    for pos, sz, mat, seed, rot in specs:
        b.add_stone_chunk(pos, sz, mat, seed=seed, rot_deg=rot)
    return b.build_object(col)


def make_crypt_platform_stepped(col):
    b = PropBuilder("Crypt_Platform_Stepped")
    # Main elevated crypt dais (18 wide x 10.5 deep x 2.1 tall)
    b.add_box((0, 1.1, 1.05), (18.0, 10.4, 2.10), "Mat_DarkStone", bevel=0.06)
    # Molded upper coping ledge around the dais perimeter
    b.add_box((0, 1.1, 2.16), (18.35, 10.75, 0.24), "Mat_StoneTrim", bevel=0.05)
    # 3 broad Gothic front steps along -Y (step height 0.70 each)
    for idx, (depth, y_off, h, w) in enumerate(
        (
            (1.15, -4.65, 1.45, 9.2),
            (1.15, -5.75, 0.96, 9.6),
            (1.15, -6.85, 0.48, 10.0),
        )
    ):
        b.add_box((0, y_off, h * 0.5), (w, depth, h), "Mat_StoneTrim" if idx == 2 else "Mat_DarkStone", bevel=0.04)
    # Flanking low cheek walls framing the 3 steps
    for sx in (-1, 1):
        b.add_box((sx * 5.25, -5.65, 0.85), (0.85, 3.4, 1.70), "Mat_StoneTrim", bevel=0.05)
        b.add_box((sx * 8.65, -3.75, 1.20), (1.05, 1.05, 2.40), "Mat_StoneTrim", bevel=0.05)
    return b.build_object(col)


def make_sarcophagus_intact(col):
    b = PropBuilder("Sarcophagus_Cross_Intact")
    # Stepped plinth
    b.add_box((0, 0, 0.24), (3.4, 6.2, 0.48), "Mat_StoneTrim", bevel=0.05)
    # Main coffin chest body (slightly tapered upward)
    b.add_box((0, 0, 1.16), (2.85, 5.55, 1.40), "Mat_DarkStone", bevel=0.06, taper_top=(0.94, 0.96))
    # Recessed side Gothic panels & corner pilasters
    for sx in (-1, 1):
        for sy in (-2.55, 0.0, 2.55):
            b.add_box((sx * 1.44, sy, 1.16), (0.18, 0.42, 1.32), "Mat_StoneTrim", bevel=0.03)
    # Heavy beveled lid slab
    b.add_box((0, 0, 2.08), (3.22, 5.95, 0.46), "Mat_StoneTrim", bevel=0.08, taper_top=(0.88, 0.93))
    # Raised Gothic cross carved in bold relief atop the lid (non-overlapping arms, zero coplanar z-fighting)
    b.add_box((0, 0.15, 2.38), (0.50, 3.85, 0.20), "Mat_StoneTrim", bevel=0.04)
    for sx in (-1, 1):
        b.add_box((sx * 0.64, -0.85, 2.375), (0.78, 0.50, 0.19), "Mat_StoneTrim", bevel=0.04)
    # Bronze corner seal rivets
    for sx in (-1, 1):
        for sy in (-2.45, 2.45):
            b.add_box((sx * 1.15, sy, 2.34), (0.24, 0.24, 0.08), "Mat_AgedBronze", bevel=0.02)
    return b.build_object(col)


def make_sarcophagus_broken(col):
    b = PropBuilder("Sarcophagus_Cross_Broken")
    b.add_box((0, 0, 0.24), (3.4, 6.2, 0.48), "Mat_StoneTrim", bevel=0.05)
    # Hollowed / broken tomb walls (intact rear half + shattered front rim)
    b.add_box((0, 1.15, 1.16), (2.85, 3.15, 1.40), "Mat_DarkStone", bevel=0.05)
    for sx in (-1, 1):
        b.add_box((sx * 1.22, -1.45, 0.92), (0.42, 2.35, 0.95), "Mat_DarkStone", bevel=0.04)
    b.add_box((0, -2.52, 0.85), (2.80, 0.42, 0.82), "Mat_DarkStone", bevel=0.04)
    # Displaced fractured rear lid tilted askew
    b.add_box((0.22, 1.25, 2.02), (3.15, 3.25, 0.44), "Mat_StoneTrim", rot_deg=(-8, 6, 11), bevel=0.06)
    b.add_box((0.20, 1.25, 2.30), (0.46, 2.25, 0.18), "Mat_StoneTrim", rot_deg=(-8, 6, 11), bevel=0.03)
    # Collapsed lid slab + rubble spilled off the front
    b.add_stone_chunk((-0.65, -1.75, 1.12), (1.75, 1.85, 0.42), "Mat_StoneTrim", seed=51, rot_deg=(24, -18, 16))
    b.add_stone_chunk((0.85, -1.35, 0.95), (1.25, 1.10, 0.55), "Mat_DarkStone", seed=52, rot_deg=(-14, 22, -25))
    b.add_stone_chunk((-0.15, -3.15, 0.34), (1.10, 0.95, 0.62), "Mat_StoneTrim", seed=53, rot_deg=(10, 12, 40))
    return b.build_object(col)


def _add_spear_picket(b: PropBuilder, x: float, y: float, z0: float, height: float, bend_deg=(0.0, 0.0, 0.0), broken: bool = False):
    top_h = height * (0.62 if broken else 1.0)
    b.add_box((x, y, z0 + top_h * 0.5), (0.14, 0.14, top_h), "Mat_RustedIron", rot_deg=bend_deg)
    if not broken:
        tip_z = z0 + top_h
        b.add_spike((x, y, tip_z), (0, 0, 1), 0.72, 0.16, "Mat_RustedIron", sides=4)
        b.add_box((x, y, tip_z - 0.12), (0.34, 0.12, 0.12), "Mat_RustedIron")


def make_iron_fence_straight(col):
    b = PropBuilder("Iron_Fence_Straight")
    # Low stone curb + twin end stone piers
    b.add_box((0, 0, 0.55), (10.0, 1.05, 1.10), "Mat_DarkStone", bevel=0.05)
    b.add_box((0, 0, 1.14), (10.15, 1.22, 0.16), "Mat_StoneTrim", bevel=0.03)
    for sx in (-1, 1):
        b.add_box((sx * 4.85, 0, 2.85), (1.25, 1.35, 5.70), "Mat_DarkStone", bevel=0.06)
        b.add_box((sx * 4.85, 0, 5.82), (1.48, 1.58, 0.34), "Mat_StoneTrim", bevel=0.05)
        b.add_spike((sx * 4.85, 0, 5.99), (0, 0, 1), 0.95, 0.56, "Mat_StoneTrim", sides=4)

    # Wrought-iron horizontal rails
    for rz in (1.75, 4.45, 5.65):
        b.add_box((0, 0, rz), (8.6, 0.16, 0.18), "Mat_RustedIron", bevel=0.02)
    # 11 spear-tip pickets (two deliberately bent/broken for Gothic battle damage)
    for i in range(11):
        px = -3.9 + i * 0.78
        if i == 3:
            _add_spear_picket(b, px, 0.0, 1.22, 4.9, bend_deg=(0, 0, 0), broken=True)
        elif i == 7:
            _add_spear_picket(b, px, 0.08, 1.22, 4.9, bend_deg=(9, -5, 0), broken=False)
        else:
            _add_spear_picket(b, px, 0.0, 1.22, 4.9, broken=False)
    # Central iron diamond rosette ornament
    b.add_box((0, 0, 3.10), (0.65, 0.18, 0.65), "Mat_AgedBronze", rot_deg=(0, 45, 0), bevel=0.02)
    return b.build_object(col)


def make_iron_fence_corner(col):
    b = PropBuilder("Iron_Fence_Corner")
    # Sturdy corner stone pier at (0,0) + two 5-stud arms along +X and +Y
    b.add_box((0, 0, 2.95), (1.45, 1.45, 5.90), "Mat_DarkStone", bevel=0.06)
    b.add_box((0, 0, 6.02), (1.70, 1.70, 0.36), "Mat_StoneTrim", bevel=0.05)
    b.add_spike((0, 0, 6.20), (0, 0, 1), 1.05, 0.62, "Mat_StoneTrim", sides=4)

    # +X arm
    b.add_box((2.9, 0, 0.55), (4.6, 1.05, 1.10), "Mat_DarkStone", bevel=0.05)
    b.add_box((2.9, 0, 1.14), (4.7, 1.20, 0.16), "Mat_StoneTrim", bevel=0.03)
    for rz in (1.75, 4.45, 5.65):
        b.add_box((2.9, 0, rz), (4.4, 0.16, 0.18), "Mat_RustedIron")
    for i in range(5):
        _add_spear_picket(b, 1.25 + i * 0.82, 0.0, 1.22, 4.9, broken=(i == 2))

    # +Y arm
    b.add_box((0, 2.9, 0.55), (1.05, 4.6, 1.10), "Mat_DarkStone", bevel=0.05)
    b.add_box((0, 2.9, 1.14), (1.20, 4.7, 0.16), "Mat_StoneTrim", bevel=0.03)
    for rz in (1.75, 4.45, 5.65):
        b.add_box((0, 2.9, rz), (0.16, 4.4, 0.18), "Mat_RustedIron")
    for i in range(5):
        _add_spear_picket(b, 0.0, 1.25 + i * 0.82, 1.22, 4.9, bend_deg=(0, 8, 0) if i == 3 else (0, 0, 0))
    return b.build_object(col)


def make_iron_fence_gate_arch(col):
    b = PropBuilder("Iron_Fence_Gate_Arch")
    # Flanking heavy stone gate piers
    for sx in (-1, 1):
        b.add_box((sx * 4.25, 0, 3.15), (1.40, 1.45, 6.30), "Mat_DarkStone", bevel=0.06)
        b.add_box((sx * 4.25, 0, 6.42), (1.66, 1.70, 0.36), "Mat_StoneTrim", bevel=0.05)
        b.add_spike((sx * 4.25, 0, 6.60), (0, 0, 1), 1.10, 0.58, "Mat_StoneTrim", sides=4)

    # Double gate frame bars (left & right leaves meeting at center X=0)
    for rz in (0.65, 3.35, 5.45):
        b.add_box((0, 0, rz), (7.1, 0.18, 0.22), "Mat_RustedIron", bevel=0.02)
    # 9 arched pickets rising to a Gothic peak in the middle
    for i in range(9):
        px = -3.12 + i * 0.78
        arch_lift = max(0.0, 1.85 * (1.0 - (abs(px) / 3.4) ** 1.4))
        _add_spear_picket(b, px, 0.0, 0.55, 4.95 + arch_lift)

    # Pointed iron arch crown segments spanning pier to pier
    pts = [(-3.55, 5.45), (-2.2, 6.65), (-0.95, 7.42), (0.0, 7.82), (0.95, 7.42), (2.2, 6.65), (3.55, 5.45)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        dx, dz = x1 - x0, z1 - z0
        ln = math.hypot(dx, dz)
        ang = math.degrees(math.atan2(dz, dx))
        b.add_box(((x0 + x1) * 0.5, 0, (z0 + z1) * 0.5), (ln + 0.12, 0.22, 0.22), "Mat_RustedIron", rot_deg=(0, -ang, 0))

    # Central forged bronze cross crest & lock plate
    b.add_box((0, 0, 8.45), (0.20, 0.16, 1.35), "Mat_AgedBronze", bevel=0.02)
    b.add_box((0, 0, 8.68), (0.82, 0.16, 0.20), "Mat_AgedBronze", bevel=0.02)
    b.add_box((0, -0.04, 3.35), (0.72, 0.28, 0.96), "Mat_AgedBronze", bevel=0.03)
    return b.build_object(col)


def make_gothic_pointed_arch(col):
    b = PropBuilder("Gothic_Pointed_Arch")
    # Monumental thick Gothic ogival archway (14 studs wide x 16.5 studs tall) for wave doors & walls
    span_x = 5.4
    pier_h = 9.2
    for sx in (-1, 1):
        # Stepped buttress plinth & thick stone pier
        b.add_box((sx * span_x, 0, 0.65), (3.2, 3.6, 1.30), "Mat_StoneTrim", bevel=0.07)
        b.add_box((sx * span_x, 0, 5.10), (2.6, 2.9, 7.80), "Mat_DarkStone", bevel=0.06)
        # Front engaged half-column buttress
        b.add_box((sx * span_x, -1.35, 5.00), (1.15, 0.95, 7.60), "Mat_StoneTrim", bevel=0.05)
        # Molded Gothic capital abacus
        b.add_box((sx * span_x, 0, pier_h + 0.35), (3.15, 3.45, 0.72), "Mat_StoneTrim", bevel=0.06)

    # Pointed ogival voussoir arch segments (6 curved blocks per side meeting at sharp keystone)
    for sx in (-1, 1):
        # Circular arc centered on opposite spring line produces authentic Gothic pointed arch
        steps = 6
        pts = []
        for k in range(steps + 1):
            t = k / steps
            ang = t * 1.05  # radians from horizontal springer up toward apex
            px = sx * (span_x * math.cos(ang))
            pz = pier_h + 0.6 + 6.4 * math.sin(ang)
            pts.append((px, pz))
        for k in range(steps):
            x0, z0 = pts[k]
            x1, z1 = pts[k + 1]
            mx, mz = (x0 + x1) * 0.5, (z0 + z1) * 0.5
            dx, dz = x1 - x0, z1 - z0
            ln = math.hypot(dx, dz) + 0.25
            ang_deg = math.degrees(math.atan2(dz, dx))
            mat = "Mat_StoneTrim" if k % 2 == 0 else "Mat_DarkStone"
            b.add_box((mx, 0, mz), (ln, 2.75, 1.45), mat, rot_deg=(0, -ang_deg, 0), bevel=0.05)
            # Outer chamfered hood molding
            b.add_box((mx, -1.36, mz), (ln, 0.42, 1.65), "Mat_StoneTrim", rot_deg=(0, -ang_deg, 0), bevel=0.04)

    # Heavy beveled Gothic keystone at apex
    b.add_box((0, -0.05, pier_h + 6.35), (1.35, 3.05, 1.85), "Mat_StoneTrim", bevel=0.06, taper_bot=(0.68, 0.92))
    return b.build_object(col)


def main():
    reset_scene()
    col = bpy.data.collections.new("Set1_Structures")
    bpy.context.scene.collection.children.link(col)

    builders = [
        ("Column_Broken_Square.fbx", make_column_broken_square, (-18, 6, 0)),
        ("Column_Broken_Octagonal.fbx", make_column_broken_octagonal, (-11, 6, 0)),
        ("Column_Fallen_Drums.fbx", make_column_fallen_drums, (-4, 6, 0)),
        ("Column_Stone_Fragments.fbx", make_column_stone_fragments, (3, 6, 0)),
        ("Sarcophagus_Cross_Intact.fbx", make_sarcophagus_intact, (10, 6, 0)),
        ("Sarcophagus_Cross_Broken.fbx", make_sarcophagus_broken, (16, 6, 0)),
        ("Crypt_Platform_Stepped.fbx", make_crypt_platform_stepped, (-12, -8, 0)),
        ("Iron_Fence_Straight.fbx", make_iron_fence_straight, (4, -6, 0)),
        ("Iron_Fence_Corner.fbx", make_iron_fence_corner, (15, -6, 0)),
        ("Iron_Fence_Gate_Arch.fbx", make_iron_fence_gate_arch, (25, -6, 0)),
        ("Gothic_Pointed_Arch.fbx", make_gothic_pointed_arch, (26, 8, 0)),
    ]

    objs = []
    for fbx_name, fn, loc in builders:
        obj = fn(col)
        export_fbx_asset([obj], fbx_name, reset_loc=True)
        obj.location = Vector(loc)
        objs.append(obj)

    render_set_showcase("Set1_Structures", objs, cam_loc=(6, -34, 24), look_at=(4, 0, 3.5))
    blend_path = os.path.join(BLEND_DIR, "Set1_Structures.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"SAVED {blend_path}")


if __name__ == "__main__":
    main()
