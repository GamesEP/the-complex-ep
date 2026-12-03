"""
Set 3: Detalles a Nivel del Suelo (Referencia 3) — Gothic Arena Modular Pack.
Builds, renders a showcase sheet, saves `.blend`, and exports 7 triangulated `.fbx` files:
  1. Rug_Ritual_Long.fbx
  2. Rug_Ritual_Wide.fbx
  3. Candles_Cluster_Small.fbx
  4. Candles_Cluster_Large.fbx
  5. Candelabra_Standing_3Arm.fbx
  6. Rubble_Brick_Mound.fbx
  7. Floor_Cracked_Slab.fbx

Run via:
    blender --background --python blender/arena_pack/build_set3_ground.py
"""

import math
import os
import random
import sys

import bmesh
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


def _build_tattered_rug(name: str, width: float, length: float, seed: int, col):
    """Ultra-thin stylized crimson ritual carpet with irregular torn edges, fringes & subtle folds."""
    rng = random.Random(seed)
    b = PropBuilder(name)
    nx, ny = 8, 12
    thick = 0.055

    # Build a gently undulating double-sided thin cloth grid with frayed end cuts
    top_grid = []
    bot_grid = []
    for iy in range(ny + 1):
        v = iy / ny
        row_t, row_b = [], []
        for ix in range(nx + 1):
            u = ix / nx
            x = (u - 0.5) * width
            y = (v - 0.5) * length
            # Irregular torn edge indents on front/back ends & slight side frays
            if iy == 0:
                y += rng.uniform(0.0, 0.95) * (0.4 + 0.6 * abs(math.sin(u * math.pi * 3.0)))
            elif iy == ny:
                y -= rng.uniform(0.0, 1.05) * (0.4 + 0.6 * abs(math.cos(u * math.pi * 2.5)))
            if ix == 0:
                x += rng.uniform(0.0, 0.22)
            elif ix == nx:
                x -= rng.uniform(0.0, 0.22)
            # Subtle realistic carpet wave ripples (max 0.05 stud height so collision is unaffected)
            fold = 0.025 * math.sin(u * math.pi * 2.0 + v * 5.0) * math.sin(v * math.pi)
            z_top = max(0.02, thick + fold)
            row_t.append(b.bm.verts.new(Vector((x, y, z_top))))
            row_b.append(b.bm.verts.new(Vector((x, y, 0.0))))
        top_grid.append(row_t)
        bot_grid.append(row_b)

    mi_cloth = b._mat_idx("Mat_CrimsonCloth")
    mi_trim = b._mat_idx("Mat_AgedBronze")
    for iy in range(ny):
        for ix in range(nx):
            is_border = ix == 0 or ix == nx - 1 or iy == 1 or iy == ny - 2
            mi = mi_trim if is_border else mi_cloth
            f_top = b.bm.faces.new((top_grid[iy][ix], top_grid[iy][ix + 1], top_grid[iy + 1][ix + 1], top_grid[iy + 1][ix]))
            f_top.material_index = mi
            f_bot = b.bm.faces.new((bot_grid[iy][ix], bot_grid[iy + 1][ix], bot_grid[iy + 1][ix + 1], bot_grid[iy][ix + 1]))
            f_bot.material_index = mi_cloth
    # Stitch outer rim edges cleanly (watertight thin mesh)
    for ix in range(nx):
        for r_t, r_b, flip in ((top_grid[0], bot_grid[0], False), (top_grid[ny], bot_grid[ny], True)):
            quad = (r_b[ix], r_b[ix + 1], r_t[ix + 1], r_t[ix]) if not flip else (r_b[ix + 1], r_b[ix], r_t[ix], r_t[ix + 1])
            f = b.bm.faces.new(quad)
            f.material_index = mi_cloth
    for iy in range(ny):
        for col_i, flip in ((0, True), (nx, False)):
            quad = (
                (bot_grid[iy][col_i], bot_grid[iy + 1][col_i], top_grid[iy + 1][col_i], top_grid[iy][col_i])
                if not flip
                else (bot_grid[iy + 1][col_i], bot_grid[iy][col_i], top_grid[iy][col_i], top_grid[iy + 1][col_i])
            )
            f = b.bm.faces.new(quad)
            f.material_index = mi_trim

    # Torn fringe tassels attached seamlessly to the actual indented cloth ends
    for end_row, end_y in ((top_grid[0], -1), (top_grid[ny], 1)):
        for ix in range(1, nx):
            anchor = end_row[ix].co
            flen = rng.uniform(0.45, 0.95)
            b.add_wedge(
                (anchor.x, anchor.y + end_y * (flen * 0.38), 0.025),
                (width / nx * 0.62, flen, 0.045),
                "Mat_AgedBronze" if ix % 2 == 0 else "Mat_CrimsonCloth",
                rot_deg=(0, 0, 0 if end_y > 0 else 180),
            )
    return b.build_object(col)


def make_rug_long(col):
    return _build_tattered_rug("Rug_Ritual_Long", width=4.6, length=13.2, seed=101, col=col)


def make_rug_wide(col):
    return _build_tattered_rug("Rug_Ritual_Wide", width=6.4, length=8.4, seed=102, col=col)


def _add_melted_candle(b: PropBuilder, x: float, y: float, z0: float, radius: float, height: float, seed: int):
    rng = random.Random(seed)
    # Main slightly-tapered candle cylinder with subtle beveled melted crown
    b.add_cylinder((x, y, z0 + height * 0.5), radius * 1.08, radius * 0.94, height, "Mat_CandleWax", segments=8, bevel=0.025)
    # Pooled melted wax puddle around base
    b.add_cylinder((x, y, z0 + 0.04), radius * 1.55, radius * 1.15, 0.08, "Mat_CandleWax", segments=8)
    # 2-3 vertical wax drip beads down the side
    for d in range(3):
        ang = rng.uniform(0, math.tau)
        drip_h = rng.uniform(height * 0.25, height * 0.68)
        dx, dy = x + math.cos(ang) * radius * 0.96, y + math.sin(ang) * radius * 0.96
        b.add_cylinder((dx, dy, z0 + height - drip_h * 0.5 - 0.04), radius * 0.22, radius * 0.16, drip_h, "Mat_CandleWax", segments=5)
    # Dark burnt wick + subtle ember tip
    b.add_cylinder((x, y, z0 + height + 0.09), 0.022, 0.015, 0.18, "Mat_RustedIron", segments=5)
    b.add_sphere((x, y, z0 + height + 0.20), 0.045, "Mat_EmberGlow", u_segs=5, v_segs=4, scale=(0.8, 0.8, 1.5))


def make_candles_small(col):
    b = PropBuilder("Candles_Cluster_Small")
    specs = [
        (0.0, 0.0, 0.24, 1.45, 201),
        (-0.46, -0.22, 0.20, 0.98, 202),
        (0.44, -0.18, 0.22, 1.16, 203),
        (-0.18, 0.45, 0.19, 0.72, 204),
        (0.32, 0.36, 0.18, 0.62, 205),
    ]
    for x, y, r, h, s in specs:
        _add_melted_candle(b, x, y, 0.0, r, h, s)
    return b.build_object(col)


def make_candles_large(col):
    b = PropBuilder("Candles_Cluster_Large")
    specs = [
        (0.0, 0.05, 0.28, 1.85, 211),
        (-0.56, -0.16, 0.24, 1.38, 212),
        (0.58, -0.12, 0.23, 1.52, 213),
        (-0.28, 0.52, 0.21, 1.12, 214),
        (0.36, 0.48, 0.22, 0.92, 215),
        (-0.78, 0.32, 0.18, 0.68, 216),
        (0.12, -0.56, 0.20, 0.78, 217),
    ]
    for x, y, r, h, s in specs:
        _add_melted_candle(b, x, y, 0.0, r, h, s)
    return b.build_object(col)


def make_candelabra_standing(col):
    b = PropBuilder("Candelabra_Standing_3Arm")
    # Scrolled tripod wrought-iron feet
    for i in range(3):
        ang = math.tau * i / 3.0
        ca, sa = math.cos(ang), math.sin(ang)
        deg = math.degrees(ang)
        b.add_box((ca * 0.62, sa * 0.62, 0.32), (1.15, 0.18, 0.22), "Mat_RustedIron", rot_deg=(0, 22, deg), bevel=0.02)
        b.add_box((ca * 1.12, sa * 1.12, 0.10), (0.34, 0.24, 0.20), "Mat_AgedBronze", rot_deg=(0, 0, deg), bevel=0.02)
    # Central iron pillar with ornate lathe-like bronze knops
    b.add_cylinder((0, 0, 2.85), 0.16, 0.12, 5.10, "Mat_RustedIron", segments=8)
    for kz, kr in ((0.65, 0.32), (2.40, 0.26), (4.65, 0.30)):
        b.add_sphere((0, 0, kz), kr, "Mat_AgedBronze", u_segs=8, v_segs=5, scale=(1.0, 1.0, 0.65))

    # Central top saucer & candle
    b.add_cylinder((0, 0, 5.48), 0.22, 0.40, 0.18, "Mat_RustedIron", segments=8)
    _add_melted_candle(b, 0.0, 0.0, 5.56, 0.16, 1.05, 230)

    # 3 curved gothic wrought-iron branch arms with candle drip pans & candles
    for i in range(3):
        ang = math.tau * i / 3.0 + math.radians(30)
        ca, sa = math.cos(ang), math.sin(ang)
        deg = math.degrees(ang)
        # Diagonal lower sweep + vertical riser up to saucer
        b.add_box((ca * 0.52, sa * 0.52, 4.68), (0.98, 0.12, 0.14), "Mat_RustedIron", rot_deg=(0, -18, deg))
        b.add_box((ca * 0.96, sa * 0.96, 5.02), (0.14, 0.14, 0.56), "Mat_RustedIron", rot_deg=(0, 0, deg))
        # Scroll flourish beneath arm
        b.add_ring((ca * 0.45, sa * 0.45, 4.38), 0.22, 0.045, "Mat_AgedBronze", major_segs=8, minor_segs=4, rot_deg=(90, 0, deg))
        b.add_cylinder((ca * 0.96, sa * 0.96, 5.32), 0.18, 0.36, 0.16, "Mat_RustedIron", segments=8)
        _add_melted_candle(b, ca * 0.96, sa * 0.96, 5.40, 0.14, 0.85 + 0.08 * i, 231 + i)
    return b.build_object(col)


def make_rubble_brick_mound(col):
    b = PropBuilder("Rubble_Brick_Mound")
    rng = random.Random(301)
    # Low beveled gravel base mound
    b.add_cylinder((0, 0, 0.18), 2.55, 1.35, 0.36, "Mat_DarkStone", segments=9, bevel=0.05)
    # 16 scattered fractured Gothic bricks & masonry chunks piled organically
    for i in range(16):
        ang = rng.uniform(0, math.tau)
        dist = rng.uniform(0.15, 2.25)
        is_brick = i % 3 != 0
        sz = (
            (rng.uniform(0.65, 1.15), rng.uniform(0.32, 0.52), rng.uniform(0.22, 0.36))
            if is_brick
            else (rng.uniform(0.45, 0.85), rng.uniform(0.42, 0.78), rng.uniform(0.35, 0.62))
        )
        z = max(sz[2] * 0.45, 0.36 * (1.0 - dist / 2.6) + rng.uniform(0.0, 0.35))
        mat = "Mat_StoneTrim" if i % 4 == 0 else "Mat_DarkStone"
        b.add_stone_chunk(
            (math.cos(ang) * dist, math.sin(ang) * dist, z),
            sz,
            mat,
            seed=310 + i,
            rot_deg=(rng.uniform(-22, 22), rng.uniform(-22, 22), rng.uniform(0, 180)),
        )
    return b.build_object(col)


def make_floor_cracked_slab(col):
    b = PropBuilder("Floor_Cracked_Slab")
    # Ultra-thin (0.14 stud) cracked Gothic flagstone cluster with crisp bevels & fracture seams
    slabs = [
        ((-1.25, -0.95, 0.06), (2.15, 1.75, 0.12), "Mat_DarkStone", (0, 2, 3)),
        ((1.15, -1.05, 0.065), (2.05, 1.65, 0.13), "Mat_StoneTrim", (2, -1, -4)),
        ((-1.35, 1.02, 0.06), (1.95, 1.85, 0.12), "Mat_StoneTrim", (-2, 1, 5)),
        ((0.95, 0.98, 0.055), (2.25, 1.72, 0.11), "Mat_DarkStone", (1, 2, -2)),
        ((0.05, 0.02, 0.045), (1.35, 1.15, 0.09), "Mat_DarkStone", (3, -2, 18)),
    ]
    for idx, (pos, sz, mat, rot) in enumerate(slabs):
        b.add_stone_chunk(pos, sz, mat, seed=401 + idx, rot_deg=rot)
    # Small loose stone chips tucked along the fracture gaps
    for idx, (px, py) in enumerate(((-0.2, -0.8), (0.35, 0.15), (-0.75, 0.25), (1.05, -0.10), (-0.15, 1.15))):
        b.add_stone_chunk((px, py, 0.06), (0.32, 0.26, 0.12), "Mat_StoneTrim", seed=420 + idx, rot_deg=(0, 0, idx * 41))
    return b.build_object(col)


def main():
    reset_scene()
    col = bpy.data.collections.new("Set3_Ground")
    bpy.context.scene.collection.children.link(col)

    builders = [
        ("Rug_Ritual_Long.fbx", make_rug_long, (-10, 0, 0)),
        ("Rug_Ritual_Wide.fbx", make_rug_wide, (-2, 0, 0)),
        ("Candles_Cluster_Small.fbx", make_candles_small, (5, -3, 0)),
        ("Candles_Cluster_Large.fbx", make_candles_large, (9, -3, 0)),
        ("Candelabra_Standing_3Arm.fbx", make_candelabra_standing, (7, 3, 0)),
        ("Rubble_Brick_Mound.fbx", make_rubble_brick_mound, (14, -2, 0)),
        ("Floor_Cracked_Slab.fbx", make_floor_cracked_slab, (15, 4, 0)),
    ]

    objs = []
    for fbx_name, fn, loc in builders:
        obj = fn(col)
        export_fbx_asset([obj], fbx_name, reset_loc=True)
        obj.location = Vector(loc)
        objs.append(obj)

    render_set_showcase("Set3_Ground", objs, cam_loc=(3, -22, 15), look_at=(3, 0, 1.5))
    blend_path = os.path.join(BLEND_DIR, "Set3_Ground.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"SAVED {blend_path}")


if __name__ == "__main__":
    main()
