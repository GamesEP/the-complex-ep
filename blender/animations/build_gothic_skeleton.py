"""
Builds, rigs (12 bones), animates, renders and exports Esqueleto Despojo (`skeleton`), the fragile
1-hit fast swarmer summoned by El Nigromante del Osario (`Alzar de las Grietas`).

Run via:
    blender --background --python blender/animations/build_gothic_skeleton.py
"""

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

BASE = "EnemyGothicSkeleton"
SCALE = 0.96

ACCENTS = [
    ("BoneIvory", (214, 204, 178), 0.06, 0.60, (0, 0, 0), 0.0),
    ("NecroGreen", (74, 255, 134), 0.00, 0.08, (64, 245, 118), 14.0),
    ("RustedBlade", (112, 72, 54), 0.72, 0.56, (0, 0, 0), 0.0),
    ("GraveRag", (58, 42, 68), 0.04, 0.92, (0, 0, 0), 0.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.20), (0.0, 0.0, 2.50)),
    ("Spine", "Root", (0.0, 0.0, 2.22), (0.0, 0.0, 2.84)),
    ("Chest", "Spine", (0.0, 0.0, 2.84), (0.0, 0.0, 3.60)),
    ("Head", "Chest", (0.0, -0.06, 3.64), (0.0, -0.06, 4.32)),
    ("UpperArm_L", "Chest", (0.58, 0.0, 3.42), (0.64, -0.06, 2.58)),
    ("Forearm_L", "UpperArm_L", (0.64, -0.06, 2.58), (0.66, -0.24, 1.90)),
    ("UpperArm_R", "Chest", (-0.58, 0.0, 3.42), (-0.64, -0.06, 2.58)),
    ("Forearm_R", "UpperArm_R", (-0.64, -0.06, 2.58), (-0.66, -0.24, 1.90)),
    ("Thigh_L", "Root", (0.32, 0.0, 2.10), (0.34, 0.0, 1.12)),
    ("Shin_L", "Thigh_L", (0.34, 0.0, 1.12), (0.34, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.32, 0.0, 2.10), (-0.34, 0.0, 1.12)),
    ("Shin_R", "Thigh_R", (-0.34, 0.0, 1.12), (-0.34, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Pelvis & ragged loincloth
    b.set_bone("Spine")
    b.add_box((0, 0, 2.26), (0.64, 0.36, 0.30), "BoneIvory", taper_bot=(0.76, 0.8))
    b.add_box((0, 0, 2.56), (0.18, 0.18, 0.42), "BoneIvory")
    b.add_box((0, -0.22, 1.86), (0.38, 0.06, 0.66), "GraveRag", rot_deg=(-8, 0, 0), taper_bot=(0.62, 1.0))

    # Lean exposed ribcage
    b.set_bone("Chest")
    b.add_box((0, 0.06, 3.22), (0.20, 0.22, 0.80), "BoneIvory")
    for z in (2.96, 3.14, 3.32, 3.48):
        b.add_box((0, -0.06, z), (0.72, 0.42, 0.09), "BoneIvory", taper_front=(0.86, 0.9))
    b.add_box((0, 0.0, 3.54), (1.16, 0.30, 0.16), "GraveRag")
    b.add_box((0, -0.02, 3.44), (1.08, 0.16, 0.12), "BoneIvory")

    # Skull with glowing necromantic green eyes
    b.set_bone("Head")
    b.add_sphere(Vector((0, -0.06, 4.02)), 0.32, "BoneIvory", rings=5, segments=7)
    b.add_box((0, -0.14, 3.74), (0.28, 0.22, 0.20), "BoneIvory", taper_bot=(0.75, 0.8))
    for side in (-1, 1):
        b.add_box((side * 0.11, -0.35, 4.04), (0.09, 0.06, 0.08), "NecroGreen")

    # Bony arms + rusted grave cleaver in right hand
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_sphere(Vector((side * 0.58, 0.0, 3.42)), 0.14, "BoneIvory", rings=4, segments=6)
        b.add_box((side * 0.61, -0.02, 2.98), (0.16, 0.18, 0.82), "BoneIvory")
        b.set_bone(fa)
        b.add_box((side * 0.65, -0.14, 2.24), (0.15, 0.16, 0.68), "BoneIvory", rot_deg=(14, 0, 0))
        b.add_box((side * 0.66, -0.26, 1.90), (0.18, 0.20, 0.18), "BoneIvory")
        if side < 0:
            # Jagged rusted grave blade extending forward from right fist
            b.add_box((-0.66, -0.58, 1.86), (0.07, 0.78, 0.22), "RustedBlade", taper_front=(0.65, 0.55))
            b.add_spike((-0.66, -0.96, 1.86), (0, -1, 0.08), 0.36, 0.10, "IronHighlight", sides=4)

    # Slender bone legs flush at Z = 0
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.34, 0, 1.62), (0.18, 0.20, 0.92), "BoneIvory")
        b.set_bone(sh)
        b.add_box((side * 0.34, 0, 0.62), (0.16, 0.18, 0.94), "BoneIvory")
        b.add_box((side * 0.34, -0.10, 0.10), (0.22, 0.46, 0.20), "BoneIvory", taper_front=(0.5, 0.6))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def actions():
    idle_a = P(
        Root=((0, 0, 0), (0, 0, -0.16)),
        Spine=(18, 0, 0), Chest=(12, 0, 0), Head=(-22, 0, 0),
        UpperArm_R=(-22, 0, 22), Forearm_R=(-36, 0, 0),
        UpperArm_L=(-18, 0, -24), Forearm_L=(-42, 0, 0),
        Thigh_L=(-20, 0, -4), Shin_L=(36, 0, 0), Thigh_R=(-14, 0, 4), Shin_R=(28, 0, 0),
    )
    idle_b = P(
        Root=((0, 0, 0), (0, 0, -0.22)),
        Spine=(22, 6, 0), Chest=(14, -4, 0), Head=(-24, 8, 0),
        UpperArm_R=(-28, 0, 26), Forearm_R=(-44, 0, 0),
        UpperArm_L=(-22, 0, -28), Forearm_L=(-48, 0, 0),
        Thigh_L=(-24, 0, -4), Shin_L=(42, 0, 0), Thigh_R=(-18, 0, 4), Shin_R=(34, 0, 0),
    )

    def run(s):
        return P(
            Root=((0, s * 10, 0), (0, 0, -0.26)),
            Spine=(28, -s * 8, 0), Chest=(14, s * 6, 0), Head=(-28, 0, 0),
            UpperArm_R=(-52 if s > 0 else 28, 0, 22), Forearm_R=(-38, 0, 0),
            UpperArm_L=(28 if s > 0 else -52, 0, -22), Forearm_L=(-44, 0, 0),
            Thigh_L=(-s * 44, 0, -4), Shin_L=(18 if s > 0 else 72, 0, 0),
            Thigh_R=(s * 44, 0, 4), Shin_R=(72 if s > 0 else 18, 0, 0),
        )

    wind = P(
        Root=((0, -24, 0), (0, 0.10, -0.20)),
        Spine=(14, -18, 0), Chest=(8, -16, 0), Head=(-18, 16, 0),
        UpperArm_R=(-112, 0, 34), Forearm_R=(-28, 0, 0),
        UpperArm_L=(-20, 0, -34), Forearm_L=(-36, 0, 0),
        Thigh_L=(-24, 0, -4), Shin_L=(40, 0, 0), Thigh_R=(12, 0, 4), Shin_R=(20, 0, 0),
    )
    slash = P(
        Root=((0, 26, 0), (0, -0.24, -0.28)),
        Spine=(28, 22, 0), Chest=(16, 20, 0), Head=(-24, -20, 0),
        UpperArm_R=(-18, 0, -14), Forearm_R=(-12, 0, 0),
        UpperArm_L=(36, 0, -34), Forearm_L=(-20, 0, 0),
        Thigh_L=(-32, 0, -4), Shin_L=(48, 0, 0), Thigh_R=(20, 0, 4), Shin_R=(26, 0, 0),
    )
    flinch = P(Root=((0, 0, 0), (0, 0.24, -0.06)), Spine=(-16, 0, 0), Chest=(-16, 0, 0), Head=(-20, 0, 0))
    down = P(Root=((-86, 0, 0), (0, 1.32, -1.72)), UpperArm_R=(-40, 0, 56), UpperArm_L=(-34, 0, -56))

    return [
        ("Idle_Skeleton", [(1, idle_a), (20, idle_b), (39, idle_a)]),
        ("Walk_Skeleton", [(1, run(1)), (11, run(-1)), (21, run(1))]),
        ("Attack_Skeleton", [(1, idle_a), (9, wind), (14, slash), (24, idle_a)]),
        ("Hitstun", [(1, idle_a), (4, flinch), (15, idle_a)]),
        ("Death_Skeleton", [(1, idle_a), (16, down), (28, down)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("SkeletonRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Skeleton", 1, f"{BASE}_01_hero.png", (-4.8, -9.6, 3.8), (0.0, 0.0, 2.1)),
            ("Attack_Skeleton", 14, f"{BASE}_02_attack.png", (-7.2, -6.8, 3.6), (0.0, -0.2, 2.0)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_Skeleton")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
