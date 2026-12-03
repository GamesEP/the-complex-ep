"""
Set 4: Elementos Dinámicos y Destruibles (Referencia 4) — Gothic Arena Modular Pack.
Builds, renders a showcase sheet, saves `.blend`, and exports 14 triangulated `.fbx` files:
  1. Barrel_Wood_Intact.fbx
  2. Barrel_Wood_Broken.fbx
  3. Barrel_Wood_Fragments.fbx
  4. Crate_Wood_Intact.fbx
  5. Crate_Wood_Broken.fbx
  6. Crate_Wood_Fragments.fbx
  7. Amphora_Clay_Tall.fbx
  8. Amphora_Clay_Round.fbx
  9. Amphora_Clay_Broken.fbx
 10. Amphora_Clay_Fragments.fbx
 11. Brazier_Stone_Square.fbx
 12. Floor_Grate_Square.fbx
 13. Loot_Chest_Base.fbx + Loot_Chest_Lid.fbx (rear-hinge pivot!)
 14. Loot_Chest_Complete.fbx (both articulated meshes in one file)

Run via:
    blender --background --python blender/arena_pack/build_set4_dynamic.py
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


def make_barrel_intact(col):
    b = PropBuilder("Barrel_Wood_Intact")
    # Bulging staved medieval oak barrel (radius 1.05..1.28, height 3.2 studs)
    profile = [
        (1.02, 0.00),
        (1.16, 0.65),
        (1.28, 1.60),
        (1.16, 2.55),
        (1.02, 3.20),
    ]
    b.add_lathe(profile, segments=12, mat="Mat_WornWood")
    # Recessed top & bottom lid rim collar
    b.add_ring((0, 0, 3.16), 0.98, 0.075, "Mat_WornWood", major_segs=12, minor_segs=4)
    # 3 riveted rusted-iron hoops
    for hz, hr in ((0.42, 1.13), (1.60, 1.31), (2.78, 1.13)):
        b.add_cylinder((0, 0, hz), hr, hr, 0.24, "Mat_RustedIron", segments=12, cap_ends=False)
        b.add_ring((0, 0, hz), hr, 0.045, "Mat_RustedIron", major_segs=12, minor_segs=4)
        for i in range(6):
            ang = math.tau * i / 6.0
            b.add_box((math.cos(ang) * (hr + 0.03), math.sin(ang) * (hr + 0.03), hz), (0.09, 0.09, 0.09), "Mat_AgedBronze", rot_deg=(0, 0, math.degrees(ang)))
    return b.build_object(col)


def make_barrel_broken(col):
    b = PropBuilder("Barrel_Wood_Broken")
    # Lower shattered base half + snapped outward-splayed oak staves + sprung iron hoop
    b.add_cylinder((0, 0, 0.42), 1.04, 1.15, 0.84, "Mat_WornWood", segments=10, bevel=0.03)
    b.add_ring((0, 0, 0.45), 1.13, 0.055, "Mat_RustedIron", major_segs=10, minor_segs=4)
    # Remaining jagged vertical & tilted staves
    for i in range(8):
        ang = math.tau * i / 8.0
        ca, sa = math.cos(ang), math.sin(ang)
        h = 1.15 + (i % 3) * 0.58
        tilt = 14.0 if i % 2 == 0 else -6.0
        b.add_box(
            (ca * 1.10, sa * 1.10, 0.65 + h * 0.42),
            (0.46, 0.14, h),
            "Mat_WornWood",
            rot_deg=(tilt, 0, math.degrees(ang) + 90),
            bevel=0.02,
        )
    # Sprung bent iron hoop & collapsed wooden lid lying beside it
    b.add_ring((0.35, -0.45, 1.15), 1.18, 0.05, "Mat_RustedIron", major_segs=10, minor_segs=4, rot_deg=(28, -18, 12))
    b.add_cylinder((-0.85, -1.15, 0.16), 0.92, 0.92, 0.14, "Mat_WornWood", segments=10, rot_deg=(12, -8, 25))
    return b.build_object(col)


def make_barrel_fragments(col):
    b = PropBuilder("Barrel_Wood_Fragments")
    staves = [
        ((-1.2, -0.5, 0.10), (0.42, 1.65, 0.14), (4, 8, 24)),
        ((0.1, -0.9, 0.12), (0.44, 1.45, 0.14), (-6, 12, -32)),
        ((1.1, 0.2, 0.10), (0.38, 1.72, 0.14), (8, -6, 62)),
        ((-0.4, 0.8, 0.14), (0.85, 0.72, 0.14), (10, -14, 15)),
    ]
    for pos, sz, rot in staves:
        b.add_box(pos, sz, "Mat_WornWood", rot_deg=rot, bevel=0.02)
    b.add_box((0.55, 0.95, 0.09), (1.35, 0.18, 0.08), "Mat_RustedIron", rot_deg=(0, 6, -28))
    return b.build_object(col)


def make_crate_intact(col):
    b = PropBuilder("Crate_Wood_Intact")
    # Recessed wooden plank cube (2.9 studs)
    s = 2.90
    b.add_box((0, 0, s * 0.5), (s - 0.18, s - 0.18, s - 0.18), "Mat_WornWood", bevel=0.03)
    # 12 heavy beveled wooden outer frame beams + 4 diagonal cross braces
    frame_t = 0.26
    half = s * 0.5 - frame_t * 0.5
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.add_box((sx * half, sy * half, s * 0.5), (frame_t, frame_t, s), "Mat_WornWood", bevel=0.025)
    for sz in (frame_t * 0.5, s - frame_t * 0.5):
        for sy in (-1, 1):
            b.add_box((0, sy * half, sz), (s, frame_t, frame_t), "Mat_WornWood", bevel=0.02)
        for sx in (-1, 1):
            b.add_box((sx * half, 0, sz), (frame_t, s, frame_t), "Mat_WornWood", bevel=0.02)
    # Diagonal braces on all 4 side faces
    for ang in (0, 90, 180, 270):
        rad = math.radians(ang)
        cx, cy = math.sin(rad) * (s * 0.5 - 0.07), -math.cos(rad) * (s * 0.5 - 0.07)
        b.add_box((cx, cy, s * 0.5), (s * 1.12, 0.16, 0.24), "Mat_WornWood", rot_deg=(0, 45, ang), bevel=0.02)
    # Rusted iron corner brackets on all 8 corners
    for sx in (-1, 1):
        for sy in (-1, 1):
            for sz in (0.18, s - 0.18):
                b.add_box((sx * (s * 0.5 - 0.12), sy * (s * 0.5 - 0.12), sz), (0.34, 0.34, 0.34), "Mat_RustedIron", bevel=0.02)
    return b.build_object(col)


def make_crate_broken(col):
    b = PropBuilder("Crate_Wood_Broken")
    # Smashed open crate bottom + two intact walls + shattered spilled front boards
    b.add_box((0, 0, 0.14), (2.8, 2.8, 0.28), "Mat_WornWood", bevel=0.02)
    b.add_box((0, 1.25, 1.32), (2.8, 0.24, 2.35), "Mat_WornWood", bevel=0.03)
    b.add_box((-1.25, 0.0, 1.18), (0.24, 2.75, 2.05), "Mat_WornWood", rot_deg=(0, -8, 0), bevel=0.03)
    b.add_box((1.28, 0.25, 0.92), (0.24, 2.15, 1.55), "Mat_WornWood", rot_deg=(6, 14, 0), bevel=0.03)
    # Collapsed splintered slats & iron corner straps on the floor
    for pos, sz, rot in (
        ((0.25, -1.45, 0.12), (2.25, 0.42, 0.14), (6, -4, 18)),
        ((-0.65, -0.85, 0.32), (1.85, 0.38, 0.14), (-16, 12, -26)),
        ((0.45, 0.15, 0.42), (1.55, 0.35, 0.14), (22, 18, 42)),
    ):
        b.add_box(pos, sz, "Mat_WornWood", rot_deg=rot, bevel=0.02)
    for sx in (-1, 1):
        b.add_box((sx * 1.28, 1.28, 0.22), (0.34, 0.34, 0.34), "Mat_RustedIron", bevel=0.02)
    return b.build_object(col)


def make_crate_fragments(col):
    b = PropBuilder("Crate_Wood_Fragments")
    pieces = [
        ((-1.1, -0.4, 0.08), (1.85, 0.36, 0.12), "Mat_WornWood", (0, 4, 18)),
        ((0.4, -0.8, 0.09), (1.55, 0.32, 0.12), "Mat_WornWood", (6, -5, -34)),
        ((0.9, 0.5, 0.08), (1.72, 0.38, 0.12), "Mat_WornWood", (-4, 8, 52)),
        ((-0.6, 0.8, 0.12), (0.85, 0.72, 0.14), "Mat_WornWood", (8, -10, -15)),
        ((0.0, 0.1, 0.16), (0.36, 0.36, 0.32), "Mat_RustedIron", (12, 20, 35)),
    ]
    for pos, sz, mat, rot in pieces:
        b.add_box(pos, sz, mat, rot_deg=rot, bevel=0.02)
    return b.build_object(col)


def make_amphora_tall(col):
    b = PropBuilder("Amphora_Clay_Tall")
    profile = [
        (0.48, 0.00),
        (0.76, 0.45),
        (0.92, 1.25),
        (0.84, 1.95),
        (0.46, 2.45),
        (0.44, 2.82),
        (0.62, 3.05),
        (0.56, 3.12),
    ]
    b.add_lathe(profile, segments=12, mat="Mat_TerracottaClay")
    # Twin curved clay handles from shoulder to neck
    for sx in (-1, 1):
        b.add_ring((sx * 0.68, 0, 2.38), 0.34, 0.085, "Mat_TerracottaClay", major_segs=10, minor_segs=5, rot_deg=(90, 0, 0))
    return b.build_object(col)


def make_amphora_round(col):
    b = PropBuilder("Amphora_Clay_Round")
    profile = [
        (0.54, 0.00),
        (0.92, 0.52),
        (1.06, 1.12),
        (0.86, 1.72),
        (0.54, 2.02),
        (0.68, 2.22),
    ]
    b.add_lathe(profile, segments=12, mat="Mat_TerracottaClay")
    b.add_ring((0, 0, 1.98), 0.58, 0.06, "Mat_AgedBronze", major_segs=12, minor_segs=4)
    return b.build_object(col)


def make_amphora_broken(col):
    b = PropBuilder("Amphora_Clay_Broken")
    # Half-shattered terracotta pot base + fallen neck + ceramic shards
    profile = [(0.48, 0.00), (0.82, 0.48), (0.94, 1.05)]
    b.add_lathe(profile, segments=10, mat="Mat_TerracottaClay", cap_top=False)
    # Jagged ceramic wall teeth rising unevenly around the break
    for i in range(6):
        ang = math.tau * i / 6.0
        b.add_wedge(
            (math.cos(ang) * 0.88, math.sin(ang) * 0.88, 1.22 + (i % 2) * 0.25),
            (0.56, 0.12, 0.55 + (i % 3) * 0.22),
            "Mat_TerracottaClay",
            rot_deg=(0, 0, math.degrees(ang) + 90),
        )
    # Fallen neck ring & 3 terracotta shards beside base
    b.add_cylinder((1.05, -0.55, 0.38), 0.46, 0.58, 0.65, "Mat_TerracottaClay", segments=10, rot_deg=(78, 18, 35))
    for pos, rot in (((-0.95, -0.75, 0.08), (8, -12, 42)), ((0.25, -1.15, 0.07), (-10, 6, -24)), ((-0.75, 0.85, 0.09), (14, 10, 88))):
        b.add_box(pos, (0.62, 0.48, 0.10), "Mat_TerracottaClay", rot_deg=rot, bevel=0.02)
    return b.build_object(col)


def make_amphora_fragments(col):
    b = PropBuilder("Amphora_Clay_Fragments")
    shards = [
        ((-0.85, -0.35, 0.08), (0.72, 0.55, 0.10), (10, -8, 22)),
        ((0.45, -0.65, 0.09), (0.68, 0.48, 0.10), (-12, 14, -40)),
        ((0.75, 0.55, 0.12), (0.65, 0.62, 0.10), (16, 12, 68)),
        ((-0.45, 0.72, 0.08), (0.58, 0.44, 0.10), (-8, -14, 110)),
        ((0.05, 0.05, 0.22), (0.52, 0.48, 0.34), (42, 18, 15)),
    ]
    for pos, sz, rot in shards:
        b.add_box(pos, sz, "Mat_TerracottaClay", rot_deg=rot, bevel=0.02)
    return b.build_object(col)


def make_brazier_stone_square(col):
    b = PropBuilder("Brazier_Stone_Square")
    # Stepped carved Gothic square stone pedestal (3.6 x 3.6 x 2.6 studs)
    b.add_box((0, 0, 0.25), (3.85, 3.85, 0.50), "Mat_StoneTrim", bevel=0.06)
    b.add_box((0, 0, 0.72), (3.15, 3.15, 0.46), "Mat_DarkStone", bevel=0.05, taper_top=(0.82, 0.82))
    b.add_box((0, 0, 1.55), (2.25, 2.25, 1.25), "Mat_DarkStone", bevel=0.05)
    b.add_box((0, 0, 2.38), (3.10, 3.10, 0.46), "Mat_StoneTrim", bevel=0.06, taper_bot=(0.76, 0.76))
    # Square wrought-iron fire cage basket atop pedestal
    cage_z = 2.62
    b.add_box((0, 0, cage_z + 0.14), (2.85, 2.85, 0.28), "Mat_RustedIron", bevel=0.03)
    # 4 corner angled iron posts + top iron rim
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.add_box((sx * 1.46, sy * 1.46, cage_z + 0.72), (0.20, 0.20, 1.28), "Mat_RustedIron", rot_deg=(sy * -10, sx * 10, 0), bevel=0.02)
            b.add_spike((sx * 1.58, sy * 1.58, cage_z + 1.32), (sx * 0.2, sy * 0.2, 1), 0.34, 0.10, "Mat_AgedBronze", sides=4)
    for sx in (-1, 1):
        b.add_box((sx * 1.56, 0, cage_z + 1.24), (0.18, 3.25, 0.20), "Mat_RustedIron", bevel=0.02)
        b.add_box((0, sx * 1.56, cage_z + 1.24), (3.25, 0.18, 0.20), "Mat_RustedIron", bevel=0.02)
        # Side vertical basket bars
        for k in (-0.85, 0.0, 0.85):
            b.add_box((sx * 1.48, k, cage_z + 0.72), (0.12, 0.12, 1.05), "Mat_RustedIron", rot_deg=(0, sx * 10, 0))
            b.add_box((k, sx * 1.48, cage_z + 0.72), (0.12, 0.12, 1.05), "Mat_RustedIron", rot_deg=(sx * -10, 0, 0))
    # Glowing ember coal mound nestled inside the basket (ready for Roblox Fire/PointLight)
    b.add_box((0, 0, cage_z + 0.42), (2.25, 2.25, 0.42), "Mat_EmberGlow", taper_top=(0.76, 0.76), bevel=0.08)
    for idx, (cx, cy) in enumerate(((-0.45, -0.35), (0.48, -0.22), (0.05, 0.46), (-0.38, 0.32))):
        b.add_stone_chunk((cx, cy, cage_z + 0.65), (0.55, 0.48, 0.36), "Mat_EmberGlow" if idx % 2 == 0 else "Mat_RustedIron", seed=500 + idx)
    return b.build_object(col)


def make_floor_grate_square(col):
    b = PropBuilder("Floor_Grate_Square")
    # Recessed square stone ventilation grate (6.4 x 6.4 x 0.36 studs) with worn crossed iron bars
    outer = 6.40
    rim = 0.78
    h = 0.32
    # 4 beveled stone border curbs framing the sunken grate opening
    for sy in (-1, 1):
        b.add_box((0, sy * (outer * 0.5 - rim * 0.5), h * 0.5), (outer, rim, h), "Mat_StoneTrim", bevel=0.05)
    for sx in (-1, 1):
        b.add_box((sx * (outer * 0.5 - rim * 0.5), 0, h * 0.5), (rim, outer - rim * 2.0, h), "Mat_StoneTrim", bevel=0.05)
    # Dark recessed pit backing plate so the grate reads deep even when laid flat on arena tiles
    b.add_box((0, 0, 0.04), (outer - rim * 1.8, outer - rim * 1.8, 0.08), "Mat_DarkStone")
    # Inner wrought-iron frame + crossed bars (slightly worn/bent bars for Gothic character)
    inner = outer - rim * 2.0
    for sx in (-1, 1):
        b.add_box((sx * (inner * 0.5 - 0.10), 0, 0.22), (0.20, inner, 0.16), "Mat_RustedIron")
        b.add_box((0, sx * (inner * 0.5 - 0.10), 0.22), (inner, 0.20, 0.16), "Mat_RustedIron")
    for i in range(5):
        off = -1.80 + i * 0.90
        bend = (0, 2.5, 0) if i == 2 else (0, 0, 0)
        b.add_box((off, 0, 0.22), (0.14, inner - 0.15, 0.14), "Mat_RustedIron", rot_deg=bend, bevel=0.015)
        b.add_box((0, off, 0.20), (inner - 0.15, 0.14, 0.12), "Mat_RustedIron", bevel=0.015)
    return b.build_object(col)


def make_loot_chest_pair(col):
    """Builds Loot_Chest_Base (origin at bottom center 0,0,0) and Loot_Chest_Lid (origin right on
    the rear hinge at (0, +1.05, 1.50) so scripts can rotate the lid cleanly around X to open!)."""
    w, d, base_h = 3.80, 2.20, 1.50
    hinge_y = d * 0.5 - 0.05
    hinge_z = base_h

    # --- 1. Base Mesh ---
    base = PropBuilder("Loot_Chest_Base")
    # Main dark-oak chest box
    base.add_box((0, 0, base_h * 0.5), (w, d, base_h), "Mat_WornWood", bevel=0.05)
    # Recessed interior shadow well (slight lip rim around top perimeter)
    for sy in (-1, 1):
        base.add_box((0, sy * (d * 0.5 - 0.10), base_h + 0.04), (w, 0.20, 0.12), "Mat_AgedBronze", bevel=0.02)
    for sx in (-1, 1):
        base.add_box((sx * (w * 0.5 - 0.10), 0, base_h + 0.04), (0.20, d, 0.12), "Mat_AgedBronze", bevel=0.02)
    # Heavy aged-bronze corner straps, lower skirt band & side carrying rings
    base.add_box((0, 0, 0.14), (w + 0.10, d + 0.10, 0.26), "Mat_AgedBronze", bevel=0.03)
    for sx in (-1, 1):
        for sy in (-1, 1):
            base.add_box((sx * (w * 0.5 - 0.08), sy * (d * 0.5 - 0.08), base_h * 0.5), (0.34, 0.34, base_h + 0.04), "Mat_AgedBronze", bevel=0.03)
        # Side wrought-iron carrying handles
        base.add_box((sx * (w * 0.5 + 0.05), 0, base_h * 0.56), (0.14, 0.44, 0.44), "Mat_RustedIron", bevel=0.02)
        base.add_ring((sx * (w * 0.5 + 0.16), 0, base_h * 0.44), 0.24, 0.055, "Mat_RustedIron", major_segs=10, minor_segs=4, rot_deg=(0, 90, 0))
    # Two vertical bronze reinforcing straps + ornate front lock plate
    for sx in (-0.95, 0.95):
        base.add_box((sx, 0, base_h * 0.5), (0.26, d + 0.12, base_h + 0.02), "Mat_AgedBronze", bevel=0.02)
    base.add_box((0, -(d * 0.5 + 0.06), base_h * 0.72), (0.68, 0.16, 0.72), "Mat_AgedBronze", bevel=0.03)
    base.add_box((0, -(d * 0.5 + 0.13), base_h * 0.68), (0.14, 0.08, 0.28), "Mat_RustedIron")  # keyhole
    # Rear iron hinge knuckles on base
    for sx in (-0.95, 0.95):
        base.add_cylinder((sx, hinge_y + 0.06, hinge_z), 0.11, 0.11, 0.34, "Mat_RustedIron", segments=8, rot_deg=(0, 90, 0))
    base_obj = base.build_object(col, ground_pivot=True)

    # --- 2. Articulated Lid Mesh (pivot at exact rear hinge (0, hinge_y, hinge_z)) ---
    lid = PropBuilder("Loot_Chest_Lid")
    # Arched barrel-vault oak lid constructed from 5 faceted beveled staves along a half-arch
    lid_r = d * 0.50
    for k in range(5):
        a = math.radians(-72 + k * 36)  # -72..+72 deg across Y-Z arch
        ly = math.sin(a) * (lid_r * 0.82)
        lz = hinge_z + 0.04 + math.cos(a) * (lid_r * 0.78)
        lid.add_box((0, ly, lz), (w, 0.62, 0.24), "Mat_WornWood", rot_deg=(-math.degrees(a), 0, 0), bevel=0.02)
    # Solid arched end caps on left & right of lid
    for sx in (-1, 1):
        lid.add_box((sx * (w * 0.5 - 0.10), 0, hinge_z + 0.44), (0.24, d * 0.96, 0.82), "Mat_AgedBronze", taper_top=(1.0, 0.68), bevel=0.04)
    # Matching bronze reinforcing arch straps across the lid + front latch hasp
    for sx in (-0.95, 0.95):
        for k in range(5):
            a = math.radians(-72 + k * 36)
            ly = math.sin(a) * (lid_r * 0.87)
            lz = hinge_z + 0.04 + math.cos(a) * (lid_r * 0.83)
            lid.add_box((sx, ly, lz), (0.28, 0.65, 0.14), "Mat_AgedBronze", rot_deg=(-math.degrees(a), 0, 0), bevel=0.015)
    # Front bronze clasp tongue hanging over the keyhole
    lid.add_box((0, -(d * 0.5 + 0.07), hinge_z + 0.08), (0.34, 0.14, 0.52), "Mat_AgedBronze", bevel=0.02)
    # Rear hinge leaf attached to lid
    for sx in (-0.95, 0.95):
        lid.add_box((sx, hinge_y + 0.04, hinge_z + 0.16), (0.26, 0.12, 0.34), "Mat_RustedIron", bevel=0.02)

    lid_obj = lid.build_object(col, ground_pivot=False, custom_pivot=(0.0, hinge_y, hinge_z))
    # Position lid at its true closed hinge coordinate relative to base
    lid_obj.location = Vector((0.0, hinge_y, hinge_z))
    return base_obj, lid_obj


def main():
    reset_scene()
    col = bpy.data.collections.new("Set4_Dynamic")
    bpy.context.scene.collection.children.link(col)

    builders = [
        ("Barrel_Wood_Intact.fbx", make_barrel_intact, (-14, 5, 0)),
        ("Barrel_Wood_Broken.fbx", make_barrel_broken, (-10, 5, 0)),
        ("Barrel_Wood_Fragments.fbx", make_barrel_fragments, (-6, 5, 0)),
        ("Crate_Wood_Intact.fbx", make_crate_intact, (-1, 5, 0)),
        ("Crate_Wood_Broken.fbx", make_crate_broken, (4, 5, 0)),
        ("Crate_Wood_Fragments.fbx", make_crate_fragments, (9, 5, 0)),
        ("Amphora_Clay_Tall.fbx", make_amphora_tall, (-13, -3, 0)),
        ("Amphora_Clay_Round.fbx", make_amphora_round, (-10, -3, 0)),
        ("Amphora_Clay_Broken.fbx", make_amphora_broken, (-6, -3, 0)),
        ("Amphora_Clay_Fragments.fbx", make_amphora_fragments, (-2, -3, 0)),
        ("Brazier_Stone_Square.fbx", make_brazier_stone_square, (4, -3, 0)),
        ("Floor_Grate_Square.fbx", make_floor_grate_square, (11, -3, 0)),
    ]

    objs = []
    for fbx_name, fn, loc in builders:
        obj = fn(col)
        export_fbx_asset([obj], fbx_name, reset_loc=True)
        obj.location = Vector(loc)
        objs.append(obj)

    # Articulated Loot Chest: export base, lid (hinge pivot at origin), AND combined pair
    chest_base, chest_lid = make_loot_chest_pair(col)
    export_fbx_asset([chest_base], "Loot_Chest_Base.fbx", reset_loc=True)
    export_fbx_asset([chest_lid], "Loot_Chest_Lid.fbx", reset_loc=True)
    export_fbx_asset([chest_base, chest_lid], "Loot_Chest_Complete.fbx", reset_loc=False)

    # Place chest in showcase slightly open (22 deg around X) to demonstrate rear-hinge articulation!
    chest_offset = Vector((15, 5, 0))
    chest_base.location = chest_offset
    chest_lid.location = chest_offset + Vector((0.0, 1.05, 1.50))
    chest_lid.rotation_euler = (math.radians(-28), 0.0, 0.0)
    objs.extend([chest_base, chest_lid])

    render_set_showcase("Set4_Dynamic", objs, cam_loc=(1, -24, 15), look_at=(1, 1, 1.8))
    # Restore chest lid closed in saved .blend
    chest_lid.rotation_euler = (0.0, 0.0, 0.0)
    blend_path = os.path.join(BLEND_DIR, "Set4_Dynamic.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"SAVED {blend_path}")


if __name__ == "__main__":
    main()
