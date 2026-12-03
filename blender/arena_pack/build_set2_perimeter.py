"""
Set 2: Decoración Perimetral y Verticalidad (Referencia 2) — Gothic Arena Modular Pack.
Builds, renders a showcase sheet, saves `.blend`, and exports 9 triangulated `.fbx` files:
  1. Banner_Gothic_Long.fbx
  2. Banner_Gothic_Medium.fbx
  3. Chain_Hanging_Catenary.fbx
  4. Chain_Hanging_Vertical.fbx
  5. Pedestal_Gothic.fbx
  6. Statue_Gargoyle_Crouched.fbx
  7. Statue_Headless_Knight.fbx
  8. Wall_Niche_Ossuary.fbx
  9. Wall_Gate_Arched_Bars.fbx

Run via:
    blender --background --python blender/arena_pack/build_set2_perimeter.py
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


def _build_banner(name: str, width: float, height: float, col):
    b = PropBuilder(name)
    # Iron suspension bar with ornamental finial tips & wall mounting rings
    bar_z = height - 0.25
    b.add_cylinder((0, 0, bar_z), 0.11, 0.11, width + 1.1, "Mat_RustedIron", segments=8, rot_deg=(0, 90, 0))
    for sx in (-1, 1):
        b.add_spike((sx * (width * 0.5 + 0.52), 0, bar_z), (sx, 0, 0), 0.42, 0.16, "Mat_AgedBronze", sides=4)
        b.add_ring((sx * (width * 0.38), 0.12, bar_z + 0.12), 0.18, 0.045, "Mat_RustedIron", major_segs=8, minor_segs=4, rot_deg=(90, 0, 0))
        b.add_box((sx * (width * 0.38), 0.26, bar_z + 0.18), (0.28, 0.22, 0.34), "Mat_RustedIron", bevel=0.02)

    # Wavy vertical cloth body composed of 5 softly undulating horizontal strips
    cloth_h = height - 1.85
    strips = 5
    seg_h = cloth_h / strips
    for i in range(strips):
        z_mid = bar_z - 0.15 - (i + 0.5) * seg_h
        wave_y = math.sin(i * 1.1) * 0.08
        tilt = math.cos(i * 1.1) * 3.5
        b.add_box((0, wave_y, z_mid), (width, 0.08, seg_h + 0.05), "Mat_CrimsonCloth", rot_deg=(tilt, 0, 0))
        # Faded bronze border trim stripes along left & right edges
        for sx in (-1, 1):
            b.add_box((sx * (width * 0.43), wave_y - 0.02, z_mid), (0.14, 0.07, seg_h + 0.04), "Mat_AgedBronze", rot_deg=(tilt, 0, 0))

    # Tattered / shredded bottom fringe tongues (asymmetric jagged cuts)
    tatter_z = bar_z - 0.15 - cloth_h
    tongues = [(-0.40, 1.35), (-0.20, 0.85), (0.0, 1.65), (0.22, 1.10), (0.41, 1.48)]
    for frac, ln in tongues:
        tx = frac * width
        b.add_wedge((tx, -0.02, tatter_z - ln * 0.5), (width * 0.21, 0.09, ln), "Mat_CrimsonCloth", rot_deg=(180, 0, 0))

    # Raised stylized Gothic heraldic shield + cross / crest relief in the upper-middle
    emblem_z = bar_z - cloth_h * 0.42
    b.add_box((0, -0.07, emblem_z), (width * 0.46, 0.07, width * 0.58), "Mat_AgedBronze", bevel=0.02, taper_bot=(0.55, 1.0))
    b.add_box((0, -0.105, emblem_z + 0.04), (width * 0.12, 0.06, width * 0.44), "Mat_StoneTrim")
    for sx in (-1, 1):
        b.add_box((sx * (width * 0.115), -0.105, emblem_z + 0.12), (width * 0.11, 0.055, width * 0.12), "Mat_StoneTrim")
    return b.build_object(col)


def make_banner_long(col):
    return _build_banner("Banner_Gothic_Long", width=3.2, height=11.5, col=col)


def make_banner_medium(col):
    return _build_banner("Banner_Gothic_Medium", width=2.35, height=6.6, col=col)


def make_chain_catenary(col):
    b = PropBuilder("Chain_Hanging_Catenary")
    # Heavy wall-to-wall hanging catenary chain spanning 12 studs across X, sagging 3.2 studs
    span = 12.0
    sag = 3.2
    anchor_z = 3.8
    for sx in (-1, 1):
        b.add_box((sx * (span * 0.5 + 0.18), 0, anchor_z), (0.36, 0.95, 0.95), "Mat_RustedIron", bevel=0.04)
        b.add_ring((sx * (span * 0.5 - 0.10), 0, anchor_z), 0.26, 0.07, "Mat_RustedIron", major_segs=10, minor_segs=5, rot_deg=(0, 90, 0))

    links = 19
    for i in range(links):
        t0 = i / links
        t1 = (i + 1) / links
        tm = (t0 + t1) * 0.5
        u0, u1, um = t0 * 2 - 1, t1 * 2 - 1, tm * 2 - 1
        x0, z0 = u0 * (span * 0.5), anchor_z - sag * (1.0 - u0 * u0)
        x1, z1 = u1 * (span * 0.5), anchor_z - sag * (1.0 - u1 * u1)
        xm, zm = um * (span * 0.5), anchor_z - sag * (1.0 - um * um)
        ang = math.degrees(math.atan2(z1 - z0, x1 - x0))
        twist = 90.0 if i % 2 == 1 else 0.0
        # Link local Z runs along tangent -> align Z with (x1-x0, 0, z1-z0)
        b.add_chain_link((xm, 0, zm), length=0.92, width=0.46, thick=0.11, mat="Mat_RustedIron", rot_deg=(twist, 90.0 - ang, 0))
    return b.build_object(col)


def make_chain_vertical(col):
    b = PropBuilder("Chain_Hanging_Vertical")
    height = 10.6
    # Top ceiling anchor bracket & ring
    b.add_box((0, 0, height), (0.95, 0.95, 0.30), "Mat_RustedIron", bevel=0.04)
    b.add_ring((0, 0, height - 0.32), 0.26, 0.075, "Mat_RustedIron", major_segs=10, minor_segs=5, rot_deg=(90, 0, 0))
    links = 13
    step = (height - 1.55) / links
    for i in range(links):
        zm = height - 0.72 - i * step
        yaw = 90.0 if i % 2 == 1 else 0.0
        b.add_chain_link((0, 0, zm), length=0.96, width=0.48, thick=0.12, mat="Mat_RustedIron", rot_deg=(0, 0, yaw))
    # Heavy bottom forged iron shackle / iron collar weight
    b.add_ring((0, 0, 0.65), 0.38, 0.095, "Mat_RustedIron", major_segs=10, minor_segs=5, rot_deg=(90, 0, 0))
    b.add_spike((0, 0, 0.30), (0, 0, -1), 0.30, 0.14, "Mat_RustedIron", sides=4)
    return b.build_object(col)


def make_pedestal_gothic(col):
    b = PropBuilder("Pedestal_Gothic")
    # Stepped molded Gothic rectangular pedestal (3.2 x 3.2 x 4.2 studs)
    b.add_box((0, 0, 0.30), (3.45, 3.45, 0.60), "Mat_StoneTrim", bevel=0.06)
    b.add_box((0, 0, 0.80), (2.95, 2.95, 0.44), "Mat_DarkStone", bevel=0.05, taper_top=(0.88, 0.88))
    b.add_box((0, 0, 2.25), (2.40, 2.40, 2.55), "Mat_DarkStone", bevel=0.05)
    # Recessed gothic pilasters & relief trim on all 4 sides
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.add_box((sx * 1.15, sy * 1.15, 2.25), (0.36, 0.36, 2.48), "Mat_StoneTrim", bevel=0.03)
    for ang in (0, 90, 180, 270):
        rad = math.radians(ang)
        b.add_box(
            (math.sin(rad) * 1.22, -math.cos(rad) * 1.22, 2.25),
            (0.95, 0.12, 1.55),
            "Mat_StoneTrim",
            rot_deg=(0, 0, ang),
            bevel=0.02,
        )
    # Upper cornice & top statue slab
    b.add_box((0, 0, 3.72), (2.90, 2.90, 0.42), "Mat_StoneTrim", bevel=0.05, taper_bot=(0.84, 0.84))
    b.add_box((0, 0, 4.08), (3.25, 3.25, 0.34), "Mat_StoneTrim", bevel=0.06)
    return b.build_object(col)


def make_statue_gargoyle(col):
    b = PropBuilder("Statue_Gargoyle_Crouched")
    # Low perched base plinth
    b.add_box((0, 0, 0.18), (2.45, 2.55, 0.36), "Mat_StoneTrim", bevel=0.05)
    # Crouched muscular haunches & clawed feet
    for sx in (-1, 1):
        b.add_box((sx * 0.68, -0.52, 0.56), (0.52, 0.88, 0.42), "Mat_DarkStone", bevel=0.05)
        b.add_box((sx * 0.68, 0.25, 1.05), (0.58, 1.15, 0.92), "Mat_DarkStone", rot_deg=(28, 0, sx * 8), bevel=0.06)
        for toe in (-0.16, 0.0, 0.16):
            b.add_spike((sx * 0.68 + toe, -0.92, 0.46), (0, -1, -0.25), 0.32, 0.07, "Mat_StoneTrim", sides=4)
    # Hunched Gothic stone torso & ribbed chest
    b.add_box((0, 0.05, 1.98), (1.42, 1.18, 1.55), "Mat_DarkStone", rot_deg=(-22, 0, 0), bevel=0.08, taper_bot=(0.74, 0.78))
    b.add_box((0, -0.45, 2.15), (1.05, 0.32, 0.95), "Mat_StoneTrim", rot_deg=(-22, 0, 0), bevel=0.05)
    # Forearms resting clenched on knees
    for sx in (-1, 1):
        b.add_box((sx * 0.84, -0.18, 2.18), (0.48, 0.52, 0.95), "Mat_StoneTrim", rot_deg=(18, sx * -14, 0), bevel=0.05)
        b.add_box((sx * 0.74, -0.62, 1.38), (0.42, 0.46, 1.05), "Mat_DarkStone", rot_deg=(-12, sx * 10, 0), bevel=0.05)
        b.add_box((sx * 0.66, -0.78, 0.82), (0.46, 0.52, 0.38), "Mat_StoneTrim", bevel=0.04)
    # Horned stone gargoyle head gazing downward menacingly
    b.add_box((0, -0.58, 3.05), (0.82, 0.95, 0.86), "Mat_StoneTrim", rot_deg=(24, 0, 0), bevel=0.07, taper_top=(0.82, 0.85))
    b.add_box((0, -0.98, 2.86), (0.48, 0.44, 0.40), "Mat_DarkStone", rot_deg=(24, 0, 0), bevel=0.04)
    for sx in (-1, 1):
        b.add_spike((sx * 0.34, -0.48, 3.42), (sx * 0.55, 0.45, 0.95), 0.92, 0.14, "Mat_StoneTrim", sides=4)
        b.add_spike((sx * 0.42, -0.42, 3.08), (sx * 0.85, 0.35, 0.25), 0.46, 0.09, "Mat_StoneTrim", sides=3)
    # Dramatic high-folded angular Gothic stone bat wings framing the silhouette
    for sx in (-1, 1):
        b.add_box((sx * 0.98, 0.62, 3.25), (0.34, 1.15, 2.25), "Mat_DarkStone", rot_deg=(-16, sx * -24, sx * -14), bevel=0.04)
        b.add_wedge((sx * 1.48, 0.82, 3.45), (0.28, 1.65, 2.65), "Mat_StoneTrim", rot_deg=(-12, sx * -32, sx * -22))
        b.add_spike((sx * 1.25, 0.68, 4.48), (sx * 0.35, 0.15, 1.0), 0.78, 0.12, "Mat_StoneTrim", sides=4)
    # Curled stone tail tucked behind plinth
    b.add_box((0, 0.95, 0.82), (0.32, 1.05, 0.34), "Mat_DarkStone", rot_deg=(-28, 0, 0), bevel=0.04)
    return b.build_object(col)


def make_statue_headless_knight(col):
    b = PropBuilder("Statue_Headless_Knight")
    # Statue base slab
    b.add_box((0, 0, 0.18), (2.40, 2.20, 0.36), "Mat_StoneTrim", bevel=0.05)
    # Armored medieval greaves & sabatons standing at solemn attention
    for sx in (-1, 1):
        b.add_box((sx * 0.48, -0.06, 0.56), (0.52, 0.92, 0.42), "Mat_RustedIron", bevel=0.05)
        b.add_box((sx * 0.48, 0.04, 1.48), (0.52, 0.58, 1.45), "Mat_DarkStone", bevel=0.05)
        b.add_box((sx * 0.48, -0.26, 1.82), (0.44, 0.24, 0.42), "Mat_StoneTrim", bevel=0.04)
        b.add_box((sx * 0.46, 0.04, 2.62), (0.54, 0.60, 1.10), "Mat_DarkStone", bevel=0.05)
    # Waist tassets & fluted Gothic breastplate
    b.add_box((0, 0.04, 3.18), (1.35, 0.88, 0.68), "Mat_RustedIron", bevel=0.05, taper_bot=(1.12, 1.08))
    b.add_box((0, 0.02, 4.18), (1.58, 1.02, 1.48), "Mat_StoneTrim", bevel=0.07, taper_bot=(0.78, 0.82))
    b.add_box((0, -0.50, 4.22), (0.28, 0.16, 1.25), "Mat_AgedBronze", bevel=0.03)
    # Empty armored gorget collar (headless knight — no helmet/head!)
    b.add_cylinder((0, 0.02, 5.02), 0.52, 0.44, 0.34, "Mat_RustedIron", segments=8, bevel=0.03)
    b.add_ring((0, 0.02, 5.18), 0.36, 0.07, "Mat_AgedBronze", major_segs=10, minor_segs=4)
    # Spiked Gothic layered pauldrons & gauntlets clasped over a grounded greatsword
    for sx in (-1, 1):
        b.add_box((sx * 1.08, 0.02, 4.66), (0.76, 0.94, 0.68), "Mat_RustedIron", rot_deg=(0, sx * -18, 0), bevel=0.05)
        b.add_box((sx * 0.96, -0.14, 3.85), (0.44, 0.48, 0.98), "Mat_DarkStone", rot_deg=(16, sx * 14, 0), bevel=0.04)
        b.add_box((sx * 0.42, -0.62, 3.32), (0.40, 0.44, 0.88), "Mat_RustedIron", rot_deg=(28, sx * -32, 0), bevel=0.04)
    # Vertical grounded Gothic greatsword planted in front of the armor
    b.add_box((0, -0.82, 1.65), (0.34, 0.12, 2.75), "Mat_StoneTrim", bevel=0.03)
    b.add_box((0, -0.82, 3.05), (1.42, 0.22, 0.24), "Mat_AgedBronze", bevel=0.03)
    b.add_cylinder((0, -0.82, 3.55), 0.10, 0.10, 0.85, "Mat_RustedIron", segments=6)
    b.add_sphere((0, -0.82, 4.02), 0.18, "Mat_AgedBronze", u_segs=6, v_segs=4)
    return b.build_object(col)


def _add_skull(b: PropBuilder, pos, scale: float = 1.0, rot_deg=(0.0, 0.0, 0.0)):
    p = Vector(pos)
    b.add_sphere(p + Vector((0, 0, 0.12 * scale)), 0.24 * scale, "Mat_BoneIvory", u_segs=7, v_segs=5, scale=(0.92, 1.05, 0.96), rot_deg=rot_deg)
    b.add_box(p + Vector((0, -0.14 * scale, -0.06 * scale)), (0.24 * scale, 0.20 * scale, 0.16 * scale), "Mat_BoneIvory", rot_deg=rot_deg, bevel=0.02 * scale)


def make_wall_niche_ossuary(col):
    b = PropBuilder("Wall_Niche_Ossuary")
    # Recessed pointed-arch stone niche frame (4.4 wide x 6.4 tall x 1.8 deep)
    b.add_box((0, 0.72, 3.10), (4.2, 0.36, 6.20), "Mat_DarkStone", bevel=0.04)  # rear backplate
    b.add_box((0, 0.0, 0.28), (4.6, 1.85, 0.56), "Mat_StoneTrim", bevel=0.05)   # bottom sill
    for sx in (-1, 1):
        b.add_box((sx * 1.95, 0.0, 2.45), (0.68, 1.75, 4.35), "Mat_StoneTrim", bevel=0.05)
    # Pointed stone arch top framing the niche
    for sx in (-1, 1):
        b.add_box((sx * 1.15, 0.0, 5.18), (2.35, 1.82, 0.68), "Mat_StoneTrim", rot_deg=(0, sx * 36, 0), bevel=0.05)
    b.add_box((0, -0.04, 5.92), (0.78, 1.92, 0.78), "Mat_StoneTrim", bevel=0.04)

    # 3 interior worn-wood ossuary shelves packed with stacked stylized skulls
    for shelf_z in (1.55, 2.95, 4.25):
        w = 3.25 if shelf_z < 4.0 else 2.55
        b.add_box((0, 0.05, shelf_z), (w, 1.35, 0.16), "Mat_WornWood", bevel=0.02)
        skull_xs = (-1.05, -0.35, 0.35, 1.05) if shelf_z < 4.0 else (-0.68, 0.0, 0.68)
        for idx, sx in enumerate(skull_xs):
            yaw = ((idx * 37) % 30) - 15
            _add_skull(b, (sx, -0.10 + (idx % 2) * 0.18, shelf_z + 0.28), scale=1.05, rot_deg=(4, 0, yaw))
            if idx % 2 == 0 and shelf_z < 4.0:
                _add_skull(b, (sx + 0.26, 0.06, shelf_z + 0.66), scale=0.92, rot_deg=(-8, 6, -yaw))
    return b.build_object(col)


def make_wall_gate_arched_bars(col):
    b = PropBuilder("Wall_Gate_Arched_Bars")
    # Recessed pointed-arch stone portal frame (6.6 wide x 8.2 tall x 1.6 deep)
    for sx in (-1, 1):
        b.add_box((sx * 2.85, 0, 2.75), (0.95, 1.65, 5.50), "Mat_StoneTrim", bevel=0.06)
        b.add_box((sx * 1.62, 0, 6.45), (3.45, 1.72, 0.92), "Mat_StoneTrim", rot_deg=(0, sx * 38, 0), bevel=0.06)
    b.add_box((0, -0.05, 7.62), (1.05, 1.82, 1.05), "Mat_StoneTrim", bevel=0.05)
    b.add_box((0, 0, 0.22), (6.4, 1.75, 0.44), "Mat_DarkStone", bevel=0.04)

    # Heavy arched wrought-iron portcullis bars
    for rz in (1.35, 3.15, 4.95):
        b.add_box((0, 0, rz), (4.85, 0.18, 0.20), "Mat_RustedIron", bevel=0.02)
    for i in range(7):
        px = -2.10 + i * 0.70
        arch_h = 5.45 + max(0.0, 1.85 * (1.0 - abs(px) / 2.55))
        b.add_box((px, 0, 0.44 + arch_h * 0.5), (0.16, 0.16, arch_h), "Mat_RustedIron")
    # Forged iron lock box in the middle
    b.add_box((0, -0.06, 3.15), (0.64, 0.26, 0.82), "Mat_AgedBronze", bevel=0.03)
    return b.build_object(col)


def main():
    reset_scene()
    col = bpy.data.collections.new("Set2_Perimeter")
    bpy.context.scene.collection.children.link(col)

    builders = [
        ("Banner_Gothic_Long.fbx", make_banner_long, (-18, 4, 0)),
        ("Banner_Gothic_Medium.fbx", make_banner_medium, (-13, 4, 0)),
        ("Chain_Hanging_Catenary.fbx", make_chain_catenary, (-3, 4, 0)),
        ("Chain_Hanging_Vertical.fbx", make_chain_vertical, (6, 4, 0)),
        ("Wall_Niche_Ossuary.fbx", make_wall_niche_ossuary, (12, 4, 0)),
        ("Wall_Gate_Arched_Bars.fbx", make_wall_gate_arched_bars, (20, 4, 0)),
        ("Pedestal_Gothic.fbx", make_pedestal_gothic, (-10, -6, 0)),
        ("Statue_Gargoyle_Crouched.fbx", make_statue_gargoyle, (-2, -6, 0)),
        ("Statue_Headless_Knight.fbx", make_statue_headless_knight, (6, -6, 0)),
    ]

    objs = []
    for fbx_name, fn, loc in builders:
        obj = fn(col)
        export_fbx_asset([obj], fbx_name, reset_loc=True)
        obj.location = Vector(loc)
        objs.append(obj)

    render_set_showcase("Set2_Perimeter", objs, cam_loc=(2, -30, 18), look_at=(2, 0, 4.5))
    blend_path = os.path.join(BLEND_DIR, "Set2_Perimeter.blend")
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"SAVED {blend_path}")


if __name__ == "__main__":
    main()
