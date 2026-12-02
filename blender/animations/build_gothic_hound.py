"""
Builds, rigs (15-bone quadruped rig), animates, renders and exports Sabueso Autómata (`hound`,
Swarm / Fast Pressure): a low-poly mechanical-gothic iron and oxidized-bronze quadruped beast with
an exposed spiked spine burning with orange furnace flames, circular bronze shoulder gear joints,
a heavy hanging collar chain, an angular armored wolf head with glowing ember eyes and an open
hinged glowing-fanged jaw, angular mechanical legs with sharp claws, and a segmented steel tail.

Run via:
    blender --background --python blender/animations/build_gothic_hound.py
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

BASE = "EnemyGothicHound"
SCALE = 1.08

ACCENTS = [
    ("HoundIron", (58, 56, 64), 0.84, 0.36, (0, 0, 0), 0.0),
    ("HoundBronze", (142, 102, 58), 0.86, 0.34, (0, 0, 0), 0.0),
    ("FurnaceFire", (255, 110, 28), 0.00, 0.10, (255, 96, 22), 14.5),
    ("FireCore", (255, 208, 72), 0.00, 0.08, (255, 192, 58), 16.0),
]

# Quadruped 15-bone armature facing -Y (consistent with every other Gothic rig!).
BONES = [
    ("Root", None, (0.0, 0.10, 1.88), (0.0, 0.10, 2.24)),
    ("Spine", "Root", (0.0, 0.55, 1.88), (0.0, -0.15, 2.02)),
    ("Chest", "Spine", (0.0, -0.15, 2.02), (0.0, -0.95, 2.18)),
    ("Neck", "Chest", (0.0, -0.95, 2.18), (0.0, -1.48, 2.34)),
    ("Head", "Neck", (0.0, -1.48, 2.34), (0.0, -2.18, 2.28)),
    ("Jaw", "Head", (0.0, -1.56, 2.12), (0.0, -2.16, 1.96)),
    ("Tail", "Root", (0.0, 1.08, 1.92), (0.0, 2.10, 2.36)),
    ("FrontLeg_L", "Chest", (0.64, -0.78, 1.88), (0.68, -0.84, 0.96)),
    ("FrontPaw_L", "FrontLeg_L", (0.68, -0.84, 0.96), (0.70, -1.00, 0.0)),
    ("FrontLeg_R", "Chest", (-0.64, -0.78, 1.88), (-0.68, -0.84, 0.96)),
    ("FrontPaw_R", "FrontLeg_R", (-0.68, -0.84, 0.96), (-0.70, -1.00, 0.0)),
    ("BackLeg_L", "Root", (0.56, 0.86, 1.84), (0.60, 1.12, 0.96)),
    ("BackPaw_L", "BackLeg_L", (0.60, 1.12, 0.96), (0.60, 0.92, 0.0)),
    ("BackLeg_R", "Root", (-0.56, 0.86, 1.84), (-0.60, 1.12, 0.96)),
    ("BackPaw_R", "BackLeg_R", (-0.60, 1.12, 0.96), (-0.60, 0.92, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Neck", "Head", "Jaw", "Tail"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Rear pelvis & haunches (`Root` bone).
    b.set_bone("Root")
    b.add_box((0, 0.72, 1.84), (0.98, 0.92, 0.76), "HoundIron", taper_back=(0.82, 0.84))
    b.add_box((0, 0.78, 2.20), (0.42, 0.74, 0.14), "HoundBronze")
    # Exposed metallic vertebrae along rear spine.
    for sy in (0.48, 0.78):
        b.add_spike((0, sy, 2.26), (0, 0.25, 1), 0.34, 0.08, "HoundIron", sides=4)

    # Lean waist & exposed fiery mechanical ribcage (`Spine` bone).
    b.set_bone("Spine")
    b.add_box((0, 0.14, 1.88), (0.86, 0.74, 0.72), "DarkUndersuit")
    b.add_box((0, 0.14, 2.24), (0.54, 0.68, 0.18), "HoundIron")
    for sy in (-0.06, 0.14, 0.34):
        b.add_box((0, sy, 1.94), (0.94, 0.10, 0.56), "HoundIron")
        b.add_spike((0, sy, 2.34), (0, 0.15, 1), 0.48, 0.095, "FurnaceFire", sides=4)

    # Broad armored mechanical hound chest, bronze gear shoulder-hubs & BLAZING DORSAL FURNACE SPIKES!
    b.set_bone("Chest")
    b.add_box((0, -0.62, 2.02), (1.22, 1.06, 0.98), "HoundIron", taper_front=(0.94, 0.96), taper_back=(0.82, 0.84))
    b.add_box((0, -0.62, 2.52), (0.96, 0.88, 0.22), "HoundBronze", taper_top=(0.74, 0.84))
    # Blazing furnace core glow between shoulder armor plates + towering fiery jagged spine spikes!
    b.add_box((0, -0.58, 2.58), (0.42, 0.78, 0.18), "FireCore")
    dorsal_spikes = [
        (0.0, -0.96, 2.62, (0, -0.12, 1), 0.62, 0.10, "HoundIron"),
        (0.0, -0.68, 2.66, (0, 0.05, 1), 0.96, 0.13, "FurnaceFire"),
        (0.0, -0.40, 2.62, (0, 0.18, 1), 0.84, 0.12, "FireCore"),
        (-0.26, -0.66, 2.58, (-0.34, 0.05, 1), 0.68, 0.095, "FurnaceFire"),
        (0.26, -0.66, 2.58, (0.34, 0.05, 1), 0.68, 0.095, "FurnaceFire"),
        (-0.34, -0.42, 2.54, (-0.42, 0.16, 1), 0.52, 0.085, "HoundBronze"),
        (0.34, -0.42, 2.54, (0.42, 0.16, 1), 0.52, 0.085, "HoundBronze"),
    ]
    for sx, sy, sz, sdir, slen, srad, smat in dorsal_spikes:
        b.add_spike((sx, sy, sz), sdir, slen, srad, smat, sides=4)
    # Circular mechanical bronze shoulder gear-rings on left & right flanks!
    for side in (-1, 1):
        b.add_cylinder((side * 0.64, -0.74, 1.98), 0.34, 0.34, 0.16, "HoundBronze", rot_deg=(0, 90, 0), segments=10)
        b.add_cylinder((side * 0.71, -0.74, 1.98), 0.16, 0.16, 0.10, "ForgedIron", rot_deg=(0, 90, 0), segments=8)
    # Heavy rusted collar chain dangling beneath chest (matches concept art!).
    b.add_chain([(0, -1.16, 1.84), (-0.12, -1.04, 1.24), (0.0, -0.62, 0.84)], link_len=0.11, link_w=0.07, mat_name="ForgedIron")

    # Armored chainmail neck & iron collar (`Neck` bone).
    b.set_bone("Neck")
    b.add_box((0, -1.24, 2.24), (0.76, 0.56, 0.66), "DarkUndersuit", rot_deg=(-12, 0, 0))
    b.add_ring((0, -1.20, 2.24), 0.44, 0.065, "HoundBronze", rot_deg=(78, 0, 0), segments=10)
    for k in range(5):
        ang = math.radians(-80 + k * 40)
        b.add_spike((math.sin(ang) * 0.44, -1.22, 2.28 + math.cos(ang) * 0.42), (math.sin(ang), -0.2, math.cos(ang)), 0.24, 0.05, "IronHighlight", sides=4)

    # Fierce low-poly mechanical wolf skull (`Head` bone) + glowing eyes + pointed metal ears!
    b.set_bone("Head")
    b.add_box((0, -1.68, 2.38), (0.74, 0.68, 0.54), "HoundIron", taper_front=(0.76, 0.82))
    # Angular metallic wolf upper snout.
    b.add_box((0, -2.14, 2.34), (0.48, 0.54, 0.32), "HoundIron", taper_front=(0.56, 0.70))
    b.add_box((0, -2.16, 2.48), (0.28, 0.50, 0.08), "HoundBronze", taper_front=(0.50, 0.80))
    # Glowing fiery wolf eyes under angry brow plates + sharp pointed metal wolf ears!
    for side in (-1, 1):
        b.add_box((side * 0.22, -1.96, 2.46), (0.16, 0.14, 0.09), "FireCore", rot_deg=(0, side * 14, side * -18))
        b.add_box((side * 0.24, -1.94, 2.54), (0.20, 0.18, 0.06), "HoundIron", rot_deg=(0, side * 14, side * -18))
        b.add_spike((side * 0.26, -1.52, 2.62), (side * 0.28, 0.12, 1.0), 0.48, 0.12, "HoundIron", sides=3)
        b.add_spike((side * 0.25, -1.56, 2.62), (side * 0.24, 0.08, 1.0), 0.34, 0.07, "HoundBronze", sides=3)
    # Upper metallic glowing fangs!
    for fx in (-0.16, -0.06, 0.06, 0.16):
        b.add_spike((fx, -2.26 + abs(fx) * 0.5, 2.18), (0, -0.10, -1), 0.18, 0.036, "FireCore", sides=3)

    # Hinged blazing mechanical lower jaw (`Jaw` bone)!
    b.set_bone("Jaw")
    b.add_box((0, -1.98, 1.98), (0.44, 0.62, 0.18), "HoundBronze", rot_deg=(-18, 0, 0), taper_front=(0.58, 0.80))
    b.add_box((0, -1.96, 2.08), (0.32, 0.46, 0.10), "FurnaceFire", rot_deg=(-18, 0, 0))
    for fx in (-0.14, 0.0, 0.14):
        b.add_spike((fx, -2.20 + abs(fx) * 0.4, 2.02), (0, -0.15, 1), 0.16, 0.034, "FireCore", sides=3)

    # Articulated armored wolf tail curving fiercely upward (`Tail` bone).
    b.set_bone("Tail")
    b.add_tube_path([(0, 1.08, 1.92), (0, 1.54, 1.98), (0, 1.94, 2.24), (0, 2.12, 2.52)], 0.14, "HoundIron", segments=5)
    b.add_spike((0, 2.12, 2.50), (0, 0.55, 0.85), 0.36, 0.11, "HoundBronze", sides=4)

    # Front mechanical armored legs & 3-clawed steel paws (`FrontLeg_L/R`, `FrontPaw_L/R`)!
    for side, leg, paw in ((-1, "FrontLeg_R", "FrontPaw_R"), (1, "FrontLeg_L", "FrontPaw_L")):
        b.set_bone(leg)
        b.add_box((side * 0.66, -0.80, 1.44), (0.34, 0.40, 0.94), "HoundIron", rot_deg=(-6, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 0.68, -0.82, 1.46), (0.38, 0.34, 0.24), "HoundBronze")
        b.set_bone(paw)
        b.add_box((side * 0.70, -0.92, 0.56), (0.30, 0.32, 0.88), "HoundBronze", rot_deg=(10, 0, 0), taper_bot=(0.78, 0.82))
        b.add_box((side * 0.70, -0.96, 0.78), (0.34, 0.36, 0.12), "HoundIron", rot_deg=(10, 0, 0))
        b.add_box((side * 0.70, -1.04, 0.14), (0.36, 0.48, 0.26), "HoundIron", taper_front=(0.72, 0.78))
        for cx in (-0.11, 0.0, 0.11):
            b.add_spike((side * 0.70 + cx, -1.26, 0.10), (cx * 0.5, -1.0, -0.18), 0.30, 0.044, "SilverSteel", sides=3)

    # Hind angular hound legs & clawed paws (`BackLeg_L/R`, `BackPaw_L/R`)!
    for side, leg, paw in ((-1, "BackLeg_R", "BackPaw_R"), (1, "BackLeg_L", "BackPaw_L")):
        b.set_bone(leg)
        b.add_box((side * 0.58, 0.96, 1.44), (0.36, 0.48, 0.94), "HoundIron", rot_deg=(18, 0, 0), taper_bot=(0.76, 0.78))
        b.add_box((side * 0.62, 0.92, 1.64), (0.14, 0.38, 0.38), "HoundBronze")
        b.set_bone(paw)
        b.add_box((side * 0.60, 1.00, 0.54), (0.28, 0.30, 0.90), "HoundIron", rot_deg=(-14, 0, 0), taper_bot=(0.78, 0.82))
        b.add_box((side * 0.60, 0.86, 0.14), (0.34, 0.46, 0.26), "HoundBronze", taper_front=(0.72, 0.78))
        for cx in (-0.10, 0.0, 0.10):
            b.add_spike((side * 0.60 + cx, 0.66, 0.10), (cx * 0.4, -1.0, -0.18), 0.26, 0.04, "SilverSteel", sides=3)

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def actions():
    # Snarling predatory crouch idle: jaw breathing open/closed, tail wagging high, paws planted on floor (Z >= 0).
    idle_a = P(
        Root=((0, 0, 0), (0, 0, 0.04)),
        Spine=(3, 0, 0), Chest=(-4, 0, 0), Neck=(-6, 0, 0), Head=(8, 0, 0), Jaw=(-14, 0, 0), Tail=(10, 0, 0),
        FrontLeg_L=(6, 0, 0), FrontPaw_L=(-10, 0, 0), FrontLeg_R=(10, 0, 0), FrontPaw_R=(-14, 0, 0),
        BackLeg_L=(-8, 0, 0), BackPaw_L=(12, 0, 0), BackLeg_R=(-5, 0, 0), BackPaw_R=(8, 0, 0),
    )
    idle_b = P(
        Root=((0, 0, 0), (0, 0, 0.00)),
        Spine=(5, 0, 0), Chest=(-6, 0, 0), Neck=(-10, 6, 0), Head=(12, -6, 0), Jaw=(-26, 0, 0), Tail=(18, 12, 0),
        FrontLeg_L=(10, 0, 0), FrontPaw_L=(-16, 0, 0), FrontLeg_R=(14, 0, 0), FrontPaw_R=(-20, 0, 0),
        BackLeg_L=(-12, 0, 0), BackPaw_L=(16, 0, 0), BackLeg_R=(-9, 0, 0), BackPaw_R=(13, 0, 0),
    )

    # High-speed quadruped bounding gallop — keeps horizontal spine & chest level so front legs/snout
    # NEVER dip below Z = 0 on the gathered tuck or extended stride!
    gal_ext = P(
        Root=((-5, 0, 0), (0, 0, 0.34)),
        Spine=(-8, 0, 0), Chest=(4, 0, 0), Neck=(-6, 0, 0), Head=(12, 0, 0), Jaw=(-24, 0, 0), Tail=(-12, 0, 0),
        FrontLeg_L=(-44, 0, 0), FrontPaw_L=(28, 0, 0), FrontLeg_R=(-34, 0, 0), FrontPaw_R=(22, 0, 0),
        BackLeg_L=(38, 0, 0), BackPaw_L=(-24, 0, 0), BackLeg_R=(30, 0, 0), BackPaw_R=(-18, 0, 0),
    )
    gal_tuck = P(
        Root=((3, 0, 0), (0, 0, 0.24)),
        Spine=(6, 0, 0), Chest=(-6, 0, 0), Neck=(-10, 0, 0), Head=(8, 0, 0), Jaw=(-16, 0, 0), Tail=(20, 0, 0),
        FrontLeg_L=(34, 0, 0), FrontPaw_L=(-48, 0, 0), FrontLeg_R=(40, 0, 0), FrontPaw_R=(-54, 0, 0),
        BackLeg_L=(-36, 0, 0), BackPaw_L=(46, 0, 0), BackLeg_R=(-28, 0, 0), BackPaw_R=(38, 0, 0),
    )

    # Savage leaping bite — taut above-floor coil -> airborne lunge -> chomp snap.
    coil = P(
        Root=((4, 0, 0), (0, 0.18, 0.12)),
        Spine=(7, 0, 0), Chest=(-8, 0, 0), Neck=(-14, 0, 0), Head=(10, 0, 0), Jaw=(-36, 0, 0), Tail=(26, 0, 0),
        FrontLeg_L=(28, 0, 0), FrontPaw_L=(-48, 0, 0), FrontLeg_R=(28, 0, 0), FrontPaw_R=(-48, 0, 0),
        BackLeg_L=(-34, 0, 0), BackPaw_L=(48, 0, 0), BackLeg_R=(-34, 0, 0), BackPaw_R=(48, 0, 0),
    )
    lunge = P(
        Root=((-10, 0, 0), (0, -0.38, 0.48)),
        Spine=(-12, 0, 0), Chest=(4, 0, 0), Neck=(-4, 0, 0), Head=(14, 0, 0), Jaw=(-42, 0, 0), Tail=(-16, 0, 0),
        FrontLeg_L=(-58, 0, 0), FrontPaw_L=(30, 0, 0), FrontLeg_R=(-58, 0, 0), FrontPaw_R=(30, 0, 0),
        BackLeg_L=(46, 0, 0), BackPaw_L=(-24, 0, 0), BackLeg_R=(46, 0, 0), BackPaw_R=(-24, 0, 0),
    )
    snap = P(
        Root=((-4, 0, 0), (0, -0.42, 0.22)),
        Spine=(-4, 0, 0), Chest=(0, 0, 0), Neck=(6, 0, 0), Head=(18, 0, 0), Jaw=(6, 0, 0), Tail=(8, 0, 0),
        FrontLeg_L=(-24, 0, 0), FrontPaw_L=(18, 0, 0), FrontLeg_R=(-24, 0, 0), FrontPaw_R=(18, 0, 0),
        BackLeg_L=(14, 0, 0), BackPaw_L=(-10, 0, 0), BackLeg_R=(14, 0, 0), BackPaw_R=(-10, 0, 0),
    )

    flinch = P(
        Root=((-8, 0, 0), (0, 0.22, 0.16)),
        Spine=(-8, 0, 0), Chest=(-6, 0, 0), Neck=(-18, 10, 0), Head=(-12, 12, 0), Jaw=(-30, 0, 0), Tail=(-14, 0, 0),
        FrontLeg_L=(-18, 0, 0), FrontPaw_L=(16, 0, 0), FrontLeg_R=(-14, 0, 0), FrontPaw_R=(12, 0, 0),
        BackLeg_L=(8, 0, 0), BackPaw_L=(-10, 0, 0), BackLeg_R=(8, 0, 0), BackPaw_R=(-10, 0, 0),
    )
    fallen = P(
        Root=((0, 0, 88), (0, 0.0, -1.26)),
        Spine=(14, 0, 0), Chest=(8, 0, 0), Neck=(16, 0, 0), Head=(12, 0, 0), Jaw=(-20, 0, 0), Tail=(-12, 0, 0),
        FrontLeg_L=(-24, 0, 0), FrontPaw_L=(18, 0, 0), FrontLeg_R=(18, 0, 0), FrontPaw_R=(-14, 0, 0),
        BackLeg_L=(28, 0, 0), BackPaw_L=(-22, 0, 0), BackLeg_R=(-14, 0, 0), BackPaw_R=(12, 0, 0),
    )

    return [
        ("Idle_Hound", [(1, idle_a), (16, idle_b), (31, idle_a)]),
        ("Walk_Hound", [(1, gal_ext), (8, gal_tuck), (15, gal_ext)]),
        ("Bite_Hound", [(1, idle_a), (7, coil), (13, lunge), (17, snap), (26, idle_a)]),
        ("Hitstun", [(1, idle_a), (4, flinch), (15, idle_a)]),
        ("Death_Hound", [(1, idle_a), (14, fallen), (30, fallen)]),
    ]


def verify_floor_clearance(arm_obj, mesh_obj, acts):
    scene = bpy.context.scene
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for name in ("Idle_Hound", "Walk_Hound", "Bite_Hound", "Hitstun"):
        act = acts[name]
        arm_obj.animation_data.action = act
        f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
        worst_z = 999.0
        worst_f = f0
        for f in range(f0, f1 + 1):
            scene.frame_set(f)
            depsgraph.update()
            eval_obj = mesh_obj.evaluated_get(depsgraph)
            me = eval_obj.to_mesh()
            mat = eval_obj.matrix_world
            min_z = min((mat @ v.co).z for v in me.vertices)
            eval_obj.to_mesh_clear()
            if min_z < worst_z:
                worst_z = min_z
                worst_f = f
        print(f"[FLOOR_CHECK] {name}: min_z = {worst_z:.4f} (at frame {worst_f})")


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("HoundRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    verify_floor_clearance(arm_obj, mesh_obj, acts)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Hound", 1, f"{BASE}_01_hero.png", (-5.4, -7.8, 3.2), (0.0, -0.3, 1.5)),
            ("Bite_Hound", 13, f"{BASE}_02_pounce.png", (-6.2, -7.2, 3.2), (0.0, -0.5, 1.7)),
            ("Walk_Hound", 1, f"{BASE}_03_gallop.png", (-7.6, -5.2, 3.0), (0.0, -0.2, 1.5)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_Hound")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
