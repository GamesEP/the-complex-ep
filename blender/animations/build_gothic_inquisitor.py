"""
Builds, rigs (13 bones), animates, renders and exports El Inquisidor Sombrío (`inquisitor`,
Stealth / Flanker): a sleek, agile shadow assassin in faceted obsidian-black and deep dark-violet
plate, wearing a deep hood over a sharp pale Plague Doctor beak mask with glowing violet eyes,
dangling belt keys, a long cloak split into jagged black & violet polygonal strips (`Cloak`), and
long razor blades integrated directly into both armored forearms.

Run via:
    blender --background --python blender/animations/build_gothic_inquisitor.py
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

BASE = "EnemyGothicInquisitor"
SCALE = 1.24

ACCENTS = [
    ("ShadowObsidian", (22, 18, 30), 0.56, 0.42, (0, 0, 0), 0.0),
    ("UmbralViolet", (88, 44, 128), 0.42, 0.48, (0, 0, 0), 0.0),
    ("PlagueBone", (178, 174, 186), 0.14, 0.64, (0, 0, 0), 0.0),
    ("VoidViolet", (214, 78, 255), 0.00, 0.08, (198, 56, 255), 15.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.68)),
    ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.00)),
    ("Chest", "Spine", (0.0, 0.0, 3.00), (0.0, 0.0, 3.84)),
    ("Head", "Chest", (0.0, -0.04, 3.86), (0.0, -0.04, 4.60)),
    ("Cloak", "Chest", (0.0, 0.42, 3.74), (0.0, 0.78, 1.32)),
    ("UpperArm_L", "Chest", (0.88, 0.0, 3.56), (0.94, -0.06, 2.70)),
    ("Forearm_L", "UpperArm_L", (0.94, -0.06, 2.70), (1.02, -0.26, 1.98)),
    ("UpperArm_R", "Chest", (-0.88, 0.0, 3.56), (-0.94, -0.06, 2.70)),
    ("Forearm_R", "UpperArm_R", (-0.94, -0.06, 2.70), (-1.02, -0.26, 1.98)),
    ("Thigh_L", "Root", (0.40, 0.0, 2.26), (0.42, 0.0, 1.24)),
    ("Shin_L", "Thigh_L", (0.42, 0.0, 1.24), (0.42, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.40, 0.0, 2.26), (-0.42, 0.0, 1.24)),
    ("Shin_R", "Thigh_R", (-0.42, 0.0, 1.24), (-0.42, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: lean faceted shadow belt, ragged violet-black split tabard & hanging skeleton keys!
    b.set_bone("Spine")
    b.add_box((0, 0, 2.48), (0.86, 0.58, 0.52), "ShadowObsidian", taper_bot=(0.86, 0.90))
    b.add_box((0, 0, 2.30), (0.94, 0.66, 0.16), "UmbralViolet")
    b.add_box((0, -0.35, 2.30), (0.20, 0.06, 0.18), "IronHighlight")
    # Ragged pointed assassin loincloth tabard.
    b.add_box((0, -0.33, 1.62), (0.46, 0.06, 1.18), "UmbralViolet", rot_deg=(-6, 0, 0), taper_bot=(0.76, 1.0))
    for x, ln in ((-0.16, 0.42), (0.0, 0.52), (0.16, 0.36)):
        b.add_spike((x, -0.39, 1.04), (x * 0.25, -0.08, -1), ln, 0.09, "ShadowObsidian", sides=3)
    # Dangling iron skeleton keys on thin hip chains!
    for side in (-1, 1):
        b.add_box((side * 0.42, -0.06, 1.94), (0.11, 0.48, 0.56), "ShadowObsidian", rot_deg=(0, side * 10, 0), taper_bot=(1.0, 0.72))
        b.add_chain(
            [(side * 0.30, -0.34, 2.26), (side * 0.34, -0.38, 1.88)],
            link_len=0.08,
            link_w=0.045,
            mat_name="IronHighlight",
        )
        b.add_cylinder((side * 0.34, -0.39, 1.72), 0.024, 0.024, 0.28, "SilverSteel", segments=4)
        b.add_ring((side * 0.34, -0.39, 1.88), 0.055, 0.016, "SilverSteel", rot_deg=(90, 0, 0), segments=6)

    # Torso: sleek layered geometric chevron black & dark-violet shadow cuirass.
    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.08, 0.68, 1.08), "ShadowObsidian", taper_top=(1.12, 1.0), taper_bot=(0.76, 0.84))
    b.add_box((0, 0.33, 3.30), (0.96, 0.10, 0.96), "ShadowObsidian")
    for z, w, mat in ((3.58, 0.94, "UmbralViolet"), (3.30, 0.82, "ShadowObsidian"), (3.04, 0.70, "UmbralViolet")):
        b.add_box((0, -0.36, z), (w, 0.09, 0.20), mat, taper_bot=(0.78, 1.0))
        b.add_box((0, -0.40, z - 0.05), (w * 0.62, 0.04, 0.045), "ShadowObsidian")

    # Long shredded polygonal cape split into 6 sweeping black & dark-violet ribbons (`Cloak` bone)!
    b.set_bone("Cloak")
    b.add_box((0, 0.42, 3.38), (1.16, 0.08, 0.88), "ShadowObsidian", rot_deg=(12, 0, 0), taper_bot=(1.24, 1.0))
    strip_specs = [
        (-0.70, 2.24, 1.56, "ShadowObsidian", -14),
        (-0.42, 2.10, 1.76, "UmbralViolet", -8),
        (-0.14, 2.28, 1.48, "ShadowObsidian", -3),
        (0.14, 2.14, 1.72, "UmbralViolet", 3),
        (0.42, 2.26, 1.52, "ShadowObsidian", 8),
        (0.70, 2.12, 1.66, "UmbralViolet", 14),
    ]
    for sx, sz, slen, smat, sroll in strip_specs:
        b.add_box((sx, 0.56 + abs(sx) * 0.14, sz), (0.20, 0.055, slen), smat, rot_deg=(14, 0, sroll), taper_bot=(0.42, 1.0))
        b.add_spike(
            (sx * 1.15, 0.70 + abs(sx) * 0.18, sz - slen * 0.50),
            (sx * 0.28, 0.26, -1),
            0.46,
            0.095,
            smat,
            sides=3,
        )

    # Head: sharp pointed dark assassin hood + long Plague Doctor beak mask + glowing violet eyes!
    b.set_bone("Head")
    # Deep pointed faceted hood framing the face.
    b.add_box((0, 0.04, 4.24), (0.66, 0.74, 0.72), "ShadowObsidian", taper_top=(0.68, 0.80), taper_bot=(0.94, 0.94))
    b.add_spike((0, 0.22, 4.54), (0, 0.55, 1.0), 0.44, 0.26, "ShadowObsidian", sides=4)
    b.add_box((0, -0.32, 4.26), (0.58, 0.08, 0.60), "UmbralViolet", taper_top=(0.62, 1.0))
    # Pale aged-bone Plague Doctor mask & long curved downward-angled sharp beak!
    b.add_box((0, -0.34, 4.22), (0.44, 0.18, 0.44), "PlagueBone", taper_bot=(0.76, 0.86))
    b.add_spike((0, -0.40, 4.18), (0, -0.88, -0.48), 0.66, 0.15, "PlagueBone", sides=4)
    b.add_box((0, -0.46, 4.20), (0.04, 0.24, 0.05), "ShadowObsidian", rot_deg=(28, 0, 0))
    # Twin piercing glowing violet-magenta Plague Doctor lens eyes!
    for side in (-1, 1):
        b.add_cylinder((side * 0.13, -0.44, 4.30), 0.08, 0.08, 0.06, "ShadowObsidian", rot_deg=(90, 0, 0), segments=8)
        b.add_cylinder((side * 0.13, -0.46, 4.30), 0.058, 0.058, 0.05, "VoidViolet", rot_deg=(90, 0, 0), segments=8)

    # Arms: layered faceted dark-violet pauldrons + LONG INTEGRATED DUAL FOREARM ASSASSIN BLADES!
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.90, 0, 3.58), (0.60, 0.68, 0.36), "ShadowObsidian", rot_deg=(0, side * -24, 0), taper_top=(0.66, 0.78))
        b.add_box((side * 0.94, 0, 3.40), (0.64, 0.72, 0.07), "UmbralViolet", rot_deg=(0, side * -24, 0))
        b.add_box((side * 0.90, -0.02, 3.00), (0.30, 0.32, 0.68), "ShadowObsidian")

        b.set_bone(fa)
        b.add_box((side * 0.96, -0.16, 2.34), (0.34, 0.38, 0.66), "UmbralViolet", rot_deg=(18, 0, 0), taper_bot=(0.78, 0.80))
        b.add_box((side * 0.96, -0.16, 2.58), (0.38, 0.42, 0.06), "ShadowObsidian", rot_deg=(18, 0, 0))
        b.add_box((side * 1.02, -0.26, 1.98), (0.22, 0.24, 0.24), "ShadowObsidian")
        # Integrated outer-forearm razor blade extending straight past the wrist along forearm axis!
        mount = Vector((side * 1.12, -0.18, 2.26))
        blade_dir = Vector((side * 0.10, -0.34, -0.94)).normalized()
        b.add_box(mount, (0.10, 0.18, 0.56), "ShadowObsidian", rot_deg=(20, 0, 0))
        b.add_spike(mount + blade_dir * 0.22, blade_dir, 1.48, 0.12, "SilverSteel", sides=4)
        # Subtle glowing violet fuller stripe running down the assassin blade!
        b.add_spike(mount + blade_dir * 0.24 + Vector((side * 0.04, 0, 0)), blade_dir, 1.12, 0.045, "VoidViolet", sides=3)

    # Legs: sleek faceted obsidian & dark-violet greaves with sharp pointed knee plates, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.40, 0, 1.74), (0.36, 0.40, 0.94), "ShadowObsidian")
        b.add_box((side * 0.42, -0.10, 1.80), (0.38, 0.26, 0.62), "UmbralViolet", taper_bot=(0.82, 0.86))
        b.set_bone(sh)
        b.add_box((side * 0.42, -0.22, 1.24), (0.32, 0.20, 0.34), "UmbralViolet", taper_front=(0.50, 0.62))
        b.add_box((side * 0.42, 0, 0.66), (0.36, 0.40, 0.92), "ShadowObsidian", taper_bot=(0.82, 0.84))
        b.add_box((side * 0.42, -0.21, 0.70), (0.07, 0.045, 0.68), "UmbralViolet")
        b.add_box((side * 0.42, -0.12, 0.16), (0.40, 0.76, 0.32), "ShadowObsidian", taper_front=(0.50, 0.62))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def actions():
    # Low crouched predatory assassin stance, forearm blades angled wide and ready.
    idle_a = P(
        Root=((0, 0, 0), (0, 0, -0.22)),
        Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-20, 0, 0), Cloak=(18, 0, 0),
        UpperArm_R=(14, 0, 34), Forearm_R=(-36, 0, 0),
        UpperArm_L=(10, 0, -34), Forearm_L=(-36, 0, 0),
        Thigh_L=(-24, 0, -8), Shin_L=(40, 0, 0), Thigh_R=(-18, 0, 8), Shin_R=(34, 0, 0),
    )
    idle_b = P(
        Root=((0, 0, 0), (0, 0, -0.28)),
        Spine=(22, 0, 0), Chest=(12, 0, 0), Head=(-22, 8, 0), Cloak=(24, 0, 0),
        UpperArm_R=(18, 0, 38), Forearm_R=(-42, 0, 0),
        UpperArm_L=(14, 0, -38), Forearm_L=(-42, 0, 0),
        Thigh_L=(-28, 0, -8), Shin_L=(46, 0, 0), Thigh_R=(-22, 0, 8), Shin_R=(40, 0, 0),
    )

    # Low silent assassin sprint with blades swept back!
    def sprint(s):
        return P(
            Root=((0, s * 8, 0), (0, 0, -0.34)),
            Spine=(28, 0, 0), Chest=(12, 0, 0), Head=(-30, 0, 0), Cloak=(34, 0, s * 10),
            UpperArm_R=(44 + s * 10, 0, 30), Forearm_R=(-16, 0, 0),
            UpperArm_L=(44 - s * 10, 0, -30), Forearm_L=(-16, 0, 0),
            Thigh_L=(-42 * s, 0, -6), Shin_L=(18 if s > 0 else 72, 0, 0),
            Thigh_R=(42 * s, 0, 6), Shin_R=(72 if s > 0 else 18, 0, 0),
        )

    # Twin forearm-blade ambush flurry: right cross-slash -> left cross-slash -> scissor X-rip!
    slash_r = P(
        Root=((0, 32, 0), (0, -0.26, -0.26)),
        Spine=(24, 24, 0), Chest=(12, 22, 0), Head=(-22, -26, 0), Cloak=(34, 0, -16),
        UpperArm_R=(-84, 0, -24), Forearm_R=(-18, 0, 0),
        UpperArm_L=(36, 0, -42), Forearm_L=(-20, 0, 0),
        Thigh_L=(-32, 0, -6), Shin_L=(46, 0, 0), Thigh_R=(16, 0, 6), Shin_R=(24, 0, 0),
    )
    slash_l = P(
        Root=((0, -32, 0), (0, -0.30, -0.26)),
        Spine=(24, -24, 0), Chest=(12, -22, 0), Head=(-22, 26, 0), Cloak=(34, 0, 16),
        UpperArm_L=(-84, 0, 24), Forearm_L=(-18, 0, 0),
        UpperArm_R=(36, 0, 42), Forearm_R=(-20, 0, 0),
        Thigh_R=(-32, 0, 6), Shin_R=(46, 0, 0), Thigh_L=(16, 0, -6), Shin_L=(24, 0, 0),
    )
    x_rip = P(
        Root=((0, 0, 0), (0, -0.20, -0.20)),
        Spine=(14, 0, 0), Chest=(6, 0, 0), Head=(-14, 0, 0), Cloak=(42, 0, 0),
        UpperArm_R=(-58, 0, 68), Forearm_R=(-12, 0, 0),
        UpperArm_L=(-58, 0, -68), Forearm_L=(-12, 0, 0),
        Thigh_L=(-24, 0, -10), Shin_L=(38, 0, 0), Thigh_R=(-24, 0, 10), Shin_R=(38, 0, 0),
    )

    # Shadow Vanish crouch (curls cloak tight before teleporting in dark violet smoke!).
    vanish = P(
        Root=((0, 0, 0), (0, 0.10, -0.58)),
        Spine=(34, 0, 0), Chest=(18, 0, 0), Head=(12, 0, 0), Cloak=(-12, 0, 0),
        UpperArm_R=(-48, 0, -28), Forearm_R=(-78, 0, 0),
        UpperArm_L=(-48, 0, 28), Forearm_L=(-78, 0, 0),
        Thigh_L=(-56, 0, -4), Shin_L=(88, 0, 0), Thigh_R=(-56, 0, 4), Shin_R=(88, 0, 0),
    )

    flinch = P(
        Root=((0, 0, 0), (0, 0.24, -0.10)),
        Spine=(-16, 0, 0), Chest=(-18, 0, 0), Head=(-22, 0, 0), Cloak=(28, 0, 0),
        UpperArm_R=(22, 0, 40), Forearm_R=(-24, 0, 0),
        UpperArm_L=(22, 0, -40), Forearm_L=(-24, 0, 0),
        Thigh_L=(-8, 0, 0), Shin_L=(18, 0, 0), Thigh_R=(-8, 0, 0), Shin_R=(18, 0, 0),
    )
    fallen = P(
        Root=((82, 0, 8), (0, -1.28, -1.78)),
        Spine=(6, 0, 0), Chest=(2, 0, 0), Head=(-22, 16, 0), Cloak=(6, 0, 0),
        UpperArm_R=(-152, 0, 34), Forearm_R=(-10, 0, 0),
        UpperArm_L=(-146, 0, -34), Forearm_L=(-12, 0, 0),
        Thigh_L=(-10, 0, 0), Shin_L=(16, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(12, 0, 0),
    )

    return [
        ("Idle_Inquisitor", [(1, idle_a), (21, idle_b), (41, idle_a)]),
        ("Walk_Inquisitor", [(1, sprint(1)), (9, sprint(-1)), (17, sprint(1))]),
        ("ShadowSlash_Inquisitor", [(1, idle_a), (6, slash_r), (12, slash_l), (18, x_rip), (28, idle_a)]),
        ("Vanish_Inquisitor", [(1, idle_a), (8, vanish), (16, vanish)]),
        ("Hitstun", [(1, idle_a), (4, flinch), (17, idle_a)]),
        ("Death_Inquisitor", [(1, idle_a), (14, fallen), (34, fallen)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("InquisitorRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Inquisitor", 1, f"{BASE}_01_hero.png", (-5.2, -10.6, 4.0), (0.0, 0.0, 2.3)),
            ("ShadowSlash_Inquisitor", 6, f"{BASE}_02_slash.png", (-5.2, -10.6, 4.0), (0.0, 0.0, 2.3)),
            ("Walk_Inquisitor", 1, f"{BASE}_03_sprint.png", (-7.4, -8.4, 3.6), (0.0, 0.0, 2.2)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_Inquisitor")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
