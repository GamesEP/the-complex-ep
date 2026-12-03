"""
Builds, rigs (14 bones), animates, renders and exports El Nigromante del Osario (`necromancer`):
a floating skeletal lich in tattered royal-purple & charcoal cathedral robes, crown of horned
skulls, exposed bone ribcage & shoulder ossuary spikes, chained green-runed grimoire at the hip,
and a tall iron skull-totem staff in the left hand.

Run via:
    blender --background --python blender/animations/build_gothic_necromancer.py
"""

import math
import os
import sys

import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_rig_lib import (  # noqa: E402
    GothicMeshBuilder,
    bake_actions,
    build_armature,
    export_all_formats,
    render_showcase_poses,
    reset_scene,
)

BASE = "EnemyGothicNecromancer"
SCALE = 1.32

ACCENTS = [
    ("NecroPurple", (108, 46, 156), 0.04, 0.86, (0, 0, 0), 0.0),
    ("BoneIvory", (218, 208, 184), 0.06, 0.56, (0, 0, 0), 0.0),
    ("NecroGreen", (74, 255, 134), 0.00, 0.08, (64, 245, 118), 14.5),
    ("VoidViolet", (184, 72, 255), 0.00, 0.08, (168, 56, 255), 13.5),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.70)),
    ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.04)),
    ("Chest", "Spine", (0.0, 0.0, 3.04), (0.0, 0.0, 3.92)),
    ("Head", "Chest", (0.0, -0.04, 3.96), (0.0, -0.04, 4.78)),
    ("Cloak", "Chest", (0.0, 0.36, 3.68), (0.0, 0.48, 1.50)),
    ("UpperArm_L", "Chest", (0.94, 0.0, 3.58), (0.98, -0.06, 2.68)),
    ("Forearm_L", "UpperArm_L", (0.98, -0.06, 2.68), (1.02, -0.26, 1.98)),
    ("Staff", "Forearm_L", (1.02, -0.26, 1.98), (1.02, -0.26, 4.80)),
    ("UpperArm_R", "Chest", (-0.94, 0.0, 3.58), (-0.98, -0.06, 2.68)),
    ("Forearm_R", "UpperArm_R", (-0.98, -0.06, 2.68), (-1.04, -0.26, 1.98)),
    ("Thigh_L", "Root", (0.36, 0.0, 2.24), (0.38, 0.0, 1.24)),
    ("Shin_L", "Thigh_L", (0.38, 0.0, 1.24), (0.38, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.36, 0.0, 2.24), (-0.38, 0.0, 1.24)),
    ("Shin_R", "Thigh_R", (-0.38, 0.0, 1.24), (-0.38, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head", "Staff"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: tattered cathedral robe skirt, iron chain belt, and glowing runed Grimoire at hip!
    b.set_bone("Spine")
    b.add_box((0, 0, 2.48), (0.86, 0.60, 0.52), "DarkUndersuit", taper_bot=(0.86, 0.88))
    b.add_chain([(-0.48, -0.34, 2.34), (0.0, -0.40, 2.26), (0.48, -0.34, 2.34), (0.48, 0.34, 2.34), (-0.48, 0.34, 2.34)],
                link_len=0.11, link_w=0.065)
    # Tattered royal-purple & dark-charcoal lower robe panels
    for x, y, rot, mat, w, d, ln in (
        (0.0, -0.32, (-10, 0, 0), "NecroPurple", 0.56, 0.08, 1.48),
        (-0.36, -0.20, (-6, -12, 0), "DarkUndersuit", 0.42, 0.08, 1.38),
        (0.36, -0.20, (-6, 12, 0), "DarkUndersuit", 0.42, 0.08, 1.38),
    ):
        b.add_box((x, y, 2.24 - ln * 0.5), (w, d, ln), mat, rot_deg=rot, taper_bot=(0.66, 0.9))
    for x in (-0.28, 0.0, 0.28):
        b.add_spike((x, -0.40, 0.82), (x * 0.2, -0.1, -1.0), 0.34, 0.09, "NecroPurple", sides=3)

    # Chained Necromantic Grimoire strapped on the left-front hip!
    book_c = Vector((0.46, -0.42, 1.88))
    b.add_box(book_c, (0.46, 0.16, 0.58), "CloakBrown", rot_deg=(12, -16, -24))
    b.add_box(book_c + Vector((0.02, -0.02, 0.0)), (0.50, 0.10, 0.62), "ForgedIron", rot_deg=(12, -16, -24))
    b.add_box(book_c + Vector((-0.02, -0.09, 0.0)), (0.14, 0.04, 0.20), "NecroGreen", rot_deg=(12, -16, -24))
    # Hanging hip skull charm
    b.add_sphere(Vector((-0.44, -0.36, 2.04)), 0.15, "BoneIvory", rings=5, segments=6)

    # Chest: exposed skeletal ribcage, purple tattered cowl mantle, and protruding bone shoulder spikes!
    b.set_bone("Chest")
    b.add_box((0, 0.02, 3.30), (0.90, 0.62, 1.02), "DarkUndersuit", taper_top=(1.08, 1.0), taper_bot=(0.76, 0.82))
    # Skeletal ribcage + sternum
    b.add_box((0, -0.32, 3.36), (0.14, 0.10, 0.72), "BoneIvory")
    for z in (3.08, 3.24, 3.40, 3.56):
        b.add_box((0, -0.28, z), (0.76, 0.18, 0.08), "BoneIvory", taper_front=(0.94, 0.9))
    # Purple draped mantle & collar
    b.add_box((0, 0.0, 3.80), (1.28, 0.88, 0.34), "NecroPurple", taper_top=(0.70, 0.78))
    b.add_box((0, -0.36, 3.60), (0.94, 0.14, 0.36), "NecroPurple", rot_deg=(-12, 0, 0), taper_bot=(0.56, 1.0))
    # Protruding ossuary bone spikes rising behind both shoulders
    for side in (-1, 1):
        b.add_sphere(Vector((side * 0.44, -0.38, 3.62)), 0.12, "BoneIvory", rings=5, segments=6)
        b.add_spike((side * 0.62, 0.18, 3.84), (side * 0.55, 0.12, 0.85), 0.74, 0.09, "BoneIvory", sides=5)
        b.add_spike((side * 0.78, 0.24, 3.68), (side * 0.75, 0.18, 0.65), 0.58, 0.08, "BoneIvory", sides=5)

    # Long tattered royal-purple cloak (`Cloak` bone)
    b.set_bone("Cloak")
    b.add_box((0, 0.44, 2.50), (1.06, 0.10, 2.18), "NecroPurple", rot_deg=(7, 0, 0), taper_top=(0.82, 1.0), taper_bot=(1.22, 1.0))
    for x in (-0.42, -0.14, 0.14, 0.42):
        b.add_spike((x, 0.54, 1.44), (x * 0.25, 0.18, -1.0), 0.46, 0.11, "NecroPurple", sides=3)

    # Head: hooded skull lich with glowing necromantic green eyes and spiked crown of 3 mini-skulls!
    b.set_bone("Head")
    b.add_box((0, 0.06, 4.30), (0.82, 0.86, 0.88), "NecroPurple", taper_top=(0.68, 0.78))
    b.add_sphere(Vector((0, -0.22, 4.34)), 0.32, "BoneIvory", rings=6, segments=8)
    b.add_box((0, -0.30, 4.08), (0.30, 0.24, 0.26), "BoneIvory", taper_bot=(0.76, 0.82))
    # Glowing emerald eye sockets
    for side in (-1, 1):
        b.add_box((side * 0.12, -0.49, 4.36), (0.10, 0.06, 0.08), "NecroGreen")
    # Crown of 3 mini skulls + iron crown spikes
    for x, z, r in ((-0.26, 4.74, 0.14), (0.0, 4.82, 0.17), (0.26, 4.74, 0.14)):
        b.add_sphere(Vector((x, -0.22, z)), r, "BoneIvory", rings=5, segments=6)
        b.add_spike((x, -0.22, z + r), (x * 0.4, -0.1, 1.0), 0.28, 0.055, "IronHighlight", sides=4)

    # Skeletal arms draped in ragged purple sleeves + bony claws
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.94, 0.0, 3.54), (0.64, 0.72, 0.44), "NecroPurple", rot_deg=(0, side * -18, 0), taper_top=(0.72, 0.8))
        b.add_box((side * 0.96, -0.02, 2.94), (0.24, 0.26, 0.68), "BoneIvory")
        b.add_box((side * 0.98, 0.10, 2.86), (0.34, 0.10, 0.72), "DarkUndersuit", rot_deg=(12, 0, 0), taper_bot=(0.55, 1.0))

        b.set_bone(fa)
        b.add_box((side * 1.00, -0.14, 2.34), (0.22, 0.24, 0.62), "BoneIvory", rot_deg=(14, 0, 0))
        b.add_box((side * 1.04, -0.28, 1.98), (0.24, 0.28, 0.24), "BoneIvory")
        for f in (-0.08, 0.0, 0.08):
            b.add_spike((side * 1.04 + f, -0.34, 1.88), (side * 0.15, -0.5, -0.85), 0.24, 0.035, "BoneIvory", sides=4)

    # Tall Iron Skull-Totem Staff (`Staff` bone held in Left Hand)
    b.set_bone("Staff")
    sx, sy = 1.04, -0.28
    b.add_cylinder((sx, sy, 2.75), 0.055, 0.065, 4.30, "ForgedIron", segments=6)
    b.add_spike((sx, sy, 0.60), (0, 0, -1), 0.34, 0.08, "IronHighlight", sides=4)
    # Cluster of 3 horned skulls + glowing necromantic core at top of staff
    top = Vector((sx, sy, 4.92))
    b.add_sphere(top, 0.24, "VoidViolet", rings=5, segments=8)
    for dx, dy, dz, r in ((0.0, -0.06, 0.30, 0.24), (-0.24, 0.02, 0.02, 0.20), (0.24, 0.02, 0.02, 0.20)):
        c = top + Vector((dx, dy, dz))
        b.add_sphere(c, r, "BoneIvory", rings=5, segments=7)
        b.add_box(c + Vector((0, -r * 0.85, 0.02)), (r * 0.55, 0.05, r * 0.28), "NecroGreen")
        b.add_spike(c + Vector((dx * 0.6, 0, r * 0.7)), (dx * 1.4, -0.1, 1.0), 0.32, 0.055, "ForgedIron", sides=4)
    b.add_chain([(sx, sy, 4.58), (sx + 0.16, sy - 0.10, 4.10)], link_len=0.10, link_w=0.06)

    # Bandaged floating skeletal legs tucked beneath the robes (flush at Z = 0 in rest pose)
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.36, 0, 1.76), (0.24, 0.26, 0.94), "BoneIvory")
        b.set_bone(sh)
        b.add_box((side * 0.36, 0, 0.74), (0.22, 0.24, 0.96), "BoneIvory", taper_bot=(0.78, 0.80))
        b.add_box((side * 0.36, -0.10, 0.14), (0.26, 0.52, 0.28), "BoneIvory", taper_front=(0.48, 0.58))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def actions():
    hover_lo = P(
        Root=((0, 0, 0), (0, 0, 0.28)),
        Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-6, 0, 0), Cloak=(14, 0, 0),
        UpperArm_L=(-24, 0, -18), Forearm_L=(-24, 0, 0), Staff=(8, 0, -6),
        UpperArm_R=(-34, 0, 28), Forearm_R=(-36, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(26, 0, 0), Thigh_R=(-6, 0, 4), Shin_R=(14, 0, 0),
    )
    hover_hi = P(
        Root=((0, 0, 0), (0, 0, 0.50)),
        Spine=(2, 0, 0), Chest=(-2, 0, 0), Head=(-4, 6, 0), Cloak=(22, 0, 0),
        UpperArm_L=(-30, 0, -22), Forearm_L=(-28, 0, 0), Staff=(4, 0, -8),
        UpperArm_R=(-44, 0, 34), Forearm_R=(-42, 0, 0),
        Thigh_L=(-18, 0, -4), Shin_L=(32, 0, 0), Thigh_R=(-10, 0, 4), Shin_R=(20, 0, 0),
    )

    def glide(s):
        return P(
            Root=((0, s * 5, 0), (0, 0, 0.36 + 0.08 * s)),
            Spine=(14, 0, 0), Chest=(6, 0, 0), Head=(-14, 0, 0), Cloak=(28 + s * 6, 0, s * 6),
            UpperArm_L=(-22, 0, -20), Forearm_L=(-26, 0, 0), Staff=(14, 0, -4),
            UpperArm_R=(-24, 0, 32), Forearm_R=(-30, 0, 0),
            Thigh_L=(-18 - s * 8, 0, -4), Shin_L=(34, 0, 0),
            Thigh_R=(-10 + s * 8, 0, 4), Shin_R=(24, 0, 0),
        )

    # Alzar de las Grietas: raises skull staff high then plants it forcefully into the ground!
    sum_raise = P(
        Root=((0, 0, 0), (0, 0, 0.60)),
        Spine=(-10, 0, 0), Chest=(-12, 0, 0), Head=(-16, 0, 0), Cloak=(32, 0, 0),
        UpperArm_L=(-112, 0, -16), Forearm_L=(-16, 0, 0), Staff=(8, 0, -4),
        UpperArm_R=(-72, 0, 46), Forearm_R=(-20, 0, 0),
        Thigh_L=(-12, 0, -4), Shin_L=(22, 0, 0), Thigh_R=(-12, 0, 4), Shin_R=(22, 0, 0),
    )
    sum_plant = P(
        Root=((0, 0, 0), (0, -0.10, 0.10)),
        Spine=(22, 0, 0), Chest=(14, 0, 0), Head=(-14, 0, 0), Cloak=(24, 0, 0),
        UpperArm_L=(-42, 0, -14), Forearm_L=(-18, 0, 0), Staff=(26, 0, -4),
        UpperArm_R=(-60, 0, 28), Forearm_R=(-12, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(30, 0, 0), Thigh_R=(-16, 0, 4), Shin_R=(30, 0, 0),
    )

    # Descarga Necrótica / Vínculo de Hueso: thrusts claw forward channeling green/violet energy!
    cast_wind = P(
        Root=((0, 14, 0), (0, 0.06, 0.44)),
        Spine=(-6, 12, 0), Chest=(-6, 12, 0), Head=(-8, -10, 0), Cloak=(22, 0, -8),
        UpperArm_L=(-36, 0, -24), Forearm_L=(-24, 0, 0), Staff=(6, 0, -8),
        UpperArm_R=(-48, 0, 52), Forearm_R=(-54, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(24, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )
    cast_fire = P(
        Root=((0, -18, 0), (0, -0.12, 0.48)),
        Spine=(14, -14, 0), Chest=(10, -14, 0), Head=(-12, 14, 0), Cloak=(32, 0, 10),
        UpperArm_L=(-22, 0, -26), Forearm_L=(-20, 0, 0), Staff=(12, 0, -8),
        UpperArm_R=(-92, 0, 10), Forearm_R=(-10, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(28, 0, 0), Thigh_R=(-10, 0, 4), Shin_R=(20, 0, 0),
    )

    flinch = P(
        Root=((0, 0, 0), (0, 0.24, 0.24)),
        Spine=(-16, 0, 0), Chest=(-16, 0, 0), Head=(-18, 0, 0), Cloak=(12, 0, 0),
        UpperArm_L=(12, 0, -28), Forearm_L=(-22, 0, 0), Staff=(-12, 0, 0),
        UpperArm_R=(16, 0, 34), Forearm_R=(-22, 0, 0),
    )
    sag = P(
        Root=((0, 0, 0), (0, 0.14, -0.50)),
        Spine=(24, 0, 0), Chest=(14, 0, 0), Head=(18, 0, 0), Cloak=(8, 0, 0),
        UpperArm_L=(8, 0, -18), Forearm_L=(-14, 0, 0), Staff=(20, 0, 0),
        UpperArm_R=(8, 0, 18), Forearm_R=(-14, 0, 0),
        Thigh_L=(-48, 0, -4), Shin_L=(80, 0, 0), Thigh_R=(-44, 0, 4), Shin_R=(74, 0, 0),
    )
    down = P(
        Root=((-86, -8, 0), (0, 1.44, -1.80)),
        Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-10, -12, 0), Cloak=(4, 0, 0),
        UpperArm_L=(-36, 0, -52), Forearm_L=(-12, 0, 0), Staff=(30, 0, 0),
        UpperArm_R=(-36, 0, 52), Forearm_R=(-12, 0, 0),
        Thigh_L=(-20, 0, -4), Shin_L=(22, 0, 0), Thigh_R=(-12, 0, 4), Shin_R=(14, 0, 0),
    )

    return [
        ("Idle_Necromancer", [(1, hover_lo), (25, hover_hi), (49, hover_lo)]),
        ("Walk_Necromancer", [(1, glide(1)), (15, glide(-1)), (29, glide(1))]),
        ("Summon_Necromancer", [(1, hover_lo), (12, sum_raise), (20, sum_plant), (30, sum_plant), (40, hover_lo)]),
        ("Cast_Necromancer", [(1, hover_lo), (10, cast_wind), (18, cast_fire), (28, cast_fire), (38, hover_lo)]),
        ("Hitstun", [(1, hover_lo), (4, flinch), (19, hover_lo)]),
        ("Death_Necromancer", [(1, hover_lo), (12, sag), (26, down), (41, down)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("NecromancerRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Necromancer", 1, f"{BASE}_01_hero.png", (-5.2, -10.4, 4.4), (0.0, 0.0, 2.6)),
            ("Summon_Necromancer", 20, f"{BASE}_02_summon.png", (-8.0, -7.8, 4.2), (0.0, -0.2, 2.5)),
            ("Cast_Necromancer", 18, f"{BASE}_03_cast.png", (6.2, -9.2, 4.2), (0.0, -0.2, 2.5)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_Necromancer")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
