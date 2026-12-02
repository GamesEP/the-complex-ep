"""
Builds, rigs (16 bones), animates, renders and exports Centinela Gárgola (`gargoyle`, Aerial /
Harasser): a stone-grey and obsidian cathedral guardian with spiked brass-trimmed armor, crossed
chest chains, tattered crimson loincloth, horned demonic stone head with narrow glowing red eyes,
sharp talons on hands and feet, and massive articulated jagged folding mechanical-stone wings
(`Wing_L/R`, `WingTip_L/R`).

Run via:
    blender --background --python blender/animations/build_gothic_gargoyle.py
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

BASE = "EnemyGothicGargoyle"
SCALE = 1.24

ACCENTS = [
    ("GargoyleStone", (86, 90, 96), 0.34, 0.62, (0, 0, 0), 0.0),
    ("ObsidianPlate", (32, 34, 42), 0.72, 0.36, (0, 0, 0), 0.0),
    ("GargoyleBrass", (178, 138, 66), 0.88, 0.30, (0, 0, 0), 0.0),
    ("WingMembrane", (58, 48, 44), 0.14, 0.78, (0, 0, 0), 0.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.70)),
    ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.00)),
    ("Chest", "Spine", (0.0, 0.0, 3.00), (0.0, 0.0, 3.88)),
    ("Head", "Chest", (0.0, -0.06, 3.90), (0.0, -0.06, 4.64)),
    ("Wing_L", "Chest", (0.42, 0.42, 3.68), (2.25, 0.78, 4.46)),
    ("WingTip_L", "Wing_L", (2.25, 0.78, 4.46), (4.20, 0.42, 3.56)),
    ("Wing_R", "Chest", (-0.42, 0.42, 3.68), (-2.25, 0.78, 4.46)),
    ("WingTip_R", "Wing_R", (-2.25, 0.78, 4.46), (-4.20, 0.42, 3.56)),
    ("UpperArm_L", "Chest", (0.96, 0.0, 3.56), (1.02, -0.06, 2.68)),
    ("Forearm_L", "UpperArm_L", (1.02, -0.06, 2.68), (1.08, -0.28, 1.94)),
    ("UpperArm_R", "Chest", (-0.96, 0.0, 3.56), (-1.02, -0.06, 2.68)),
    ("Forearm_R", "UpperArm_R", (-1.02, -0.06, 2.68), (-1.08, -0.28, 1.94)),
    ("Thigh_L", "Root", (0.42, 0.0, 2.26), (0.44, 0.0, 1.24)),
    ("Shin_L", "Thigh_L", (0.44, 0.0, 1.24), (0.44, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.42, 0.0, 2.26), (-0.44, 0.0, 1.24)),
    ("Shin_R", "Thigh_R", (-0.44, 0.0, 1.24), (-0.44, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head", "Wing_L", "WingTip_L", "Wing_R", "WingTip_R"}


def euler_to(axis: Vector):
    return tuple(math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_euler())


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: belted obsidian waist, tattered Gothic crimson loincloth & dangling iron chain.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (0.94, 0.64, 0.54), "ObsidianPlate", taper_bot=(0.86, 0.90))
    b.add_box((0, 0, 2.28), (1.04, 0.72, 0.16), "GargoyleBrass")
    b.add_box((0, -0.37, 1.62), (0.58, 0.06, 1.12), "GothicCrimson", rot_deg=(-8, 0, 0), taper_bot=(0.86, 1.0))
    for x, ln in ((-0.22, 0.36), (-0.04, 0.44), (0.14, 0.32), (0.26, 0.38)):
        b.add_spike((x, -0.44, 1.06), (x * 0.25, -0.08, -1), ln, 0.09, "GothicBloodDark", sides=3)
    b.add_chain([(0, -0.40, 2.26), (0, -0.46, 1.72), (0, -0.44, 1.28)], link_len=0.10, link_w=0.065)
    for side in (-1, 1):
        b.add_box((side * 0.46, -0.06, 1.94), (0.12, 0.48, 0.54), "GargoyleStone", rot_deg=(0, side * 12, 0), taper_bot=(1.0, 0.78))

    # Torso: carved cathedral stone & obsidian cuirass with brass chevron trim and crossed chains.
    b.set_bone("Chest")
    b.add_box((0, 0, 3.32), (1.22, 0.78, 1.14), "GargoyleStone", taper_top=(1.14, 1.02), taper_bot=(0.76, 0.84))
    b.add_box((0, -0.38, 3.38), (0.96, 0.12, 0.74), "ObsidianPlate", taper_bot=(0.72, 0.88))
    b.add_box((0, -0.43, 3.52), (0.86, 0.05, 0.07), "GargoyleBrass")
    b.add_box((0, 0.38, 3.32), (1.04, 0.12, 0.98), "ObsidianPlate")
    # Crossed iron chains over the breastplate.
    b.add_chain([(-0.60, -0.36, 3.74), (0.0, -0.46, 3.24), (0.52, -0.36, 2.86)], link_len=0.11, link_w=0.07)
    b.add_chain([(0.60, -0.36, 3.74), (0.0, -0.46, 3.24), (-0.52, -0.36, 2.86)], link_len=0.11, link_w=0.07)

    # Head: fierce horned stone gargoyle visage with narrow glowing red eyes & fanged jaws!
    b.set_bone("Head")
    b.add_box((0, -0.08, 4.22), (0.62, 0.66, 0.62), "GargoyleStone", taper_top=(0.86, 0.88), taper_bot=(0.74, 0.82))
    # Angular gargoyle snout & lower fanged jaw.
    b.add_box((0, -0.40, 4.14), (0.42, 0.24, 0.24), "GargoyleStone", taper_front=(0.68, 0.78))
    b.add_box((0, -0.38, 3.96), (0.36, 0.22, 0.14), "ObsidianPlate", rot_deg=(12, 0, 0), taper_front=(0.66, 0.78))
    for fx in (-0.11, 0.11):
        b.add_spike((fx, -0.48, 4.06), (0, -0.1, -1), 0.13, 0.032, "SilverSteel", sides=3)
    # Narrow fierce glowing red visor/eyes under sharp brow ridges!
    for side in (-1, 1):
        b.add_box((side * 0.15, -0.40, 4.30), (0.16, 0.06, 0.06), "EmissiveRed", rot_deg=(0, 0, side * 14))
        b.add_box((side * 0.16, -0.41, 4.36), (0.20, 0.08, 0.06), "ObsidianPlate", rot_deg=(0, 0, side * 16))
        # Swept curved obsidian demon horns + pointed bat-like stone ears!
        b.add_spike((side * 0.22, -0.02, 4.50), (side * 0.48, 0.42, 1.0), 0.56, 0.10, "ObsidianPlate", sides=4)
        b.add_spike((side * 0.34, 0.06, 4.30), (side * 0.92, 0.32, 0.40), 0.38, 0.08, "GargoyleStone", sides=3)

    # Massive Articulated Jagged Folding Mechanical-Stone Wings (`Wing_L/R` + `WingTip_L/R`)!
    for side, w_inner, w_outer in ((-1, "Wing_R", "WingTip_R"), (1, "Wing_L", "WingTip_L")):
        root_p = Vector((side * 0.42, 0.42, 3.68))
        elbow_p = Vector((side * 2.25, 0.78, 4.46))
        tip_p = Vector((side * 4.20, 0.42, 3.56))

        # Inner wing arm spar + angular stone shoulder joint + upper wing-claw spur + inner membrane panels.
        b.set_bone(w_inner)
        b.add_sphere(root_p, 0.22, "ObsidianPlate", rings=5, segments=6)
        b.add_tube_path([root_p, elbow_p], 0.14, "ObsidianPlate", segments=5)
        b.add_tube_path([root_p + Vector((0, -0.05, 0.06)), elbow_p + Vector((0, -0.05, 0.06))], 0.06, "GargoyleStone", segments=4)
        # Sharp upward obsidian claw spur at the wing elbow!
        b.add_spike(elbow_p + Vector((0, 0, 0.06)), (side * 0.25, -0.20, 1.0), 0.54, 0.11, "ObsidianPlate", sides=4)
        # Inner wing polygonal ribs & faceted membranes stretching down from the spar.
        for frac, drop, mat in ((0.30, 1.45, "WingMembrane"), (0.62, 1.95, "WingMembrane"), (0.94, 2.25, "WingMembrane")):
            top_pt = root_p.lerp(elbow_p, frac)
            bot_pt = top_pt + Vector((side * -0.18, 0.18, -drop))
            b.add_tube_path([top_pt, bot_pt], 0.055, "ObsidianPlate", segments=4)
            mid = (top_pt + bot_pt) * 0.5 + Vector((side * 0.34, 0.04, 0.12))
            b.add_box(mid, (0.76, 0.06, drop * 0.88), mat, rot_deg=(8, side * -10, side * 12), taper_bot=(0.62, 1.0))
            b.add_spike(bot_pt, (side * -0.12, 0.10, -1), 0.36, 0.09, "ObsidianPlate", sides=3)

        # Outer wing tip spar + wide jagged razor bat-feathers / obsidian blades (`WingTip_L/R`)!
        b.set_bone(w_outer)
        b.add_tube_path([elbow_p, tip_p], 0.12, "ObsidianPlate", segments=5)
        b.add_spike(tip_p, (side * 0.90, -0.22, -0.35), 0.68, 0.11, "ObsidianPlate", sides=4)
        # 4 sweeping outer polygonal finger-ribs + ragged leather/stone wing panels!
        finger_targets = [
            Vector((side * 2.55, 0.88, 2.15)),
            Vector((side * 3.15, 0.78, 2.18)),
            Vector((side * 3.72, 0.64, 2.38)),
            Vector((side * 4.25, 0.48, 2.86)),
        ]
        for idx, ft in enumerate(finger_targets):
            start_pt = elbow_p.lerp(tip_p, 0.15 + idx * 0.26)
            b.add_tube_path([start_pt, ft], 0.052, "ObsidianPlate", segments=4)
            mid = (start_pt + ft) * 0.5 + Vector((side * 0.24, 0.04, 0.12))
            seg_h = (start_pt - ft).length
            b.add_box(
                mid,
                (0.68, 0.055, seg_h * 0.86),
                "WingMembrane",
                rot_deg=(6, side * (12 + idx * 5), side * -10),
                taper_bot=(0.48, 1.0),
            )
            b.add_spike(ft, (side * 0.24, 0.08, -1), 0.38, 0.08, "ObsidianPlate", sides=3)

    # Arms: spiked brass-trimmed pauldrons, chained forearms & razor-clawed gargoyle talons!
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.98, 0, 3.58), (0.74, 0.80, 0.46), "ObsidianPlate", rot_deg=(0, side * -20, 0), taper_top=(0.74, 0.82))
        b.add_box((side * 1.00, 0, 3.36), (0.78, 0.84, 0.07), "GargoyleBrass", rot_deg=(0, side * -20, 0))
        for y, d in ((-0.16, (side * 0.6, -0.25, 0.9)), (0.14, (side * 0.65, 0.25, 0.85))):
            b.add_spike((side * 1.12, y, 3.74), d, 0.36, 0.065, "GargoyleBrass", sides=4)
        b.add_box((side * 0.98, -0.02, 2.98), (0.34, 0.36, 0.72), "GargoyleStone")

        b.set_bone(fa)
        b.add_box((side * 1.02, -0.16, 2.34), (0.38, 0.42, 0.64), "ObsidianPlate", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.02, -0.16, 2.58), (0.42, 0.46, 0.07), "GargoyleBrass", rot_deg=(18, 0, 0))
        b.add_chain(
            [(side * 1.18, -0.14, 2.48), (side * 1.22, -0.22, 2.16)],
            link_len=0.09,
            link_w=0.055,
        )
        # Sharp 3-talon clawed gargoyle hand!
        hand = Vector((side * 1.08, -0.28, 1.94))
        b.add_box(hand, (0.26, 0.28, 0.24), "GargoyleStone")
        for cx in (-0.09, 0.0, 0.09):
            b.add_spike(hand + Vector((cx, -0.06, -0.10)), (cx * 0.9, -0.45, -1.0), 0.34, 0.042, "SilverSteel", sides=3)

    # Legs: faceted stone/obsidian greaves + sharp clawed gargoyle talon-boots, flush at Z = 0!
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.42, 0, 1.74), (0.42, 0.46, 0.94), "GargoyleStone")
        b.add_box((side * 0.44, -0.10, 1.80), (0.44, 0.30, 0.64), "ObsidianPlate", taper_bot=(0.84, 0.88))
        b.set_bone(sh)
        b.add_box((side * 0.44, -0.24, 1.24), (0.36, 0.22, 0.34), "ObsidianPlate", taper_front=(0.58, 0.68))
        b.add_box((side * 0.44, 0, 0.66), (0.38, 0.42, 0.92), "GargoyleStone", taper_bot=(0.80, 0.82))
        b.add_box((side * 0.44, -0.12, 0.16), (0.40, 0.64, 0.30), "ObsidianPlate", taper_front=(0.60, 0.70))
        # Razor front talons on the boots!
        for tx in (-0.12, 0.0, 0.12):
            b.add_spike((side * 0.44 + tx, -0.42, 0.10), (tx * 0.5, -1.0, -0.16), 0.32, 0.048, "SilverSteel", sides=3)

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def wings(inner_z, inner_y, tip_z):
    return {
        "Wing_L": (6, inner_y, inner_z),
        "WingTip_L": (0, 8, tip_z),
        "Wing_R": (6, -inner_y, -inner_z),
        "WingTip_R": (0, -8, -tip_z),
    }


def actions():
    # Hovering aerial beat (upstroke / downstroke) with predatory tucked legs!
    hover_up = P(
        Root=((0, 0, 0), (0, 0, 0.68)),
        Spine=(14, 0, 0), Chest=(8, 0, 0), Head=(-16, 0, 0),
        **wings(28, 12, -26),
        UpperArm_L=(-18, 0, -28), Forearm_L=(-42, 0, 0),
        UpperArm_R=(-18, 0, 28), Forearm_R=(-42, 0, 0),
        Thigh_L=(-32, 0, -8), Shin_L=(68, 0, 0), Thigh_R=(-18, 0, 8), Shin_R=(48, 0, 0),
    )
    hover_dn = P(
        Root=((0, 0, 0), (0, 0, 0.96)),
        Spine=(10, 0, 0), Chest=(4, 0, 0), Head=(-12, 0, 0),
        **wings(-22, -22, 18),
        UpperArm_L=(-12, 0, -34), Forearm_L=(-36, 0, 0),
        UpperArm_R=(-12, 0, 34), Forearm_R=(-36, 0, 0),
        Thigh_L=(-26, 0, -8), Shin_L=(56, 0, 0), Thigh_R=(-22, 0, 8), Shin_R=(52, 0, 0),
    )

    # Swooping aerial chase glide.
    glide_a = P(
        Root=((0, 0, 0), (0, 0, 0.85)),
        Spine=(28, 0, 0), Chest=(14, 0, 0), Head=(-32, 0, 0),
        **wings(22, 24, -22),
        UpperArm_L=(18, 0, -30), Forearm_L=(-26, 0, 0),
        UpperArm_R=(18, 0, 30), Forearm_R=(-26, 0, 0),
        Thigh_L=(-10, 0, -6), Shin_L=(62, 0, 0), Thigh_R=(6, 0, 6), Shin_R=(48, 0, 0),
    )
    glide_b = P(
        Root=((0, 0, 0), (0, 0, 1.05)),
        Spine=(24, 0, 0), Chest=(10, 0, 0), Head=(-28, 0, 0),
        **wings(-20, -14, 14),
        UpperArm_L=(12, 0, -36), Forearm_L=(-24, 0, 0),
        UpperArm_R=(12, 0, 36), Forearm_R=(-24, 0, 0),
        Thigh_L=(-16, 0, -6), Shin_L=(56, 0, 0), Thigh_R=(0, 0, 6), Shin_R=(44, 0, 0),
    )

    # Dive-bomb attack: folds wings back razor-tight, lunges talons forward, then snaps wings wide!
    dive_tuck = P(
        Root=((0, 0, 0), (0, 0, 1.20)),
        Spine=(38, 0, 0), Chest=(18, 0, 0), Head=(-38, 0, 0),
        **wings(42, 46, -48),
        UpperArm_L=(-56, 0, -16), Forearm_L=(-18, 0, 0),
        UpperArm_R=(-56, 0, 16), Forearm_R=(-18, 0, 0),
        Thigh_L=(16, 0, -4), Shin_L=(44, 0, 0), Thigh_R=(16, 0, 4), Shin_R=(44, 0, 0),
    )
    dive_slash = P(
        Root=((0, 0, 0), (0, -0.35, 0.36)),
        Spine=(18, 0, 0), Chest=(8, 0, 0), Head=(-16, 0, 0),
        **wings(-18, -32, 24),
        UpperArm_L=(-78, 0, -48), Forearm_L=(-8, 0, 0),
        UpperArm_R=(-78, 0, 48), Forearm_R=(-8, 0, 0),
        Thigh_L=(-46, 0, -10), Shin_L=(62, 0, 0), Thigh_R=(-46, 0, 10), Shin_R=(62, 0, 0),
    )

    # Mid-air ranged burst flare!
    fire_flare = P(
        Root=((0, 0, 0), (0, 0.14, 0.92)),
        Spine=(-8, 0, 0), Chest=(-10, 0, 0), Head=(-6, 0, 0),
        **wings(14, -26, 22),
        UpperArm_L=(-68, 0, -24), Forearm_L=(-14, 0, 0),
        UpperArm_R=(-68, 0, 24), Forearm_R=(-14, 0, 0),
        Thigh_L=(-24, 0, -6), Shin_L=(52, 0, 0), Thigh_R=(-16, 0, 6), Shin_R=(44, 0, 0),
    )

    flinch = P(
        Root=((0, 0, 0), (0, 0.24, 0.56)),
        Spine=(-18, 0, 0), Chest=(-18, 0, 0), Head=(-22, 0, 0),
        **wings(24, 28, -28),
        UpperArm_L=(22, 0, -42), Forearm_L=(-20, 0, 0),
        UpperArm_R=(22, 0, 42), Forearm_R=(-20, 0, 0),
        Thigh_L=(-12, 0, 0), Shin_L=(28, 0, 0), Thigh_R=(-12, 0, 0), Shin_R=(28, 0, 0),
    )
    crash = P(
        Root=((84, 0, 8), (0, -1.25, -1.78)),
        Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-22, 16, 0),
        **wings(-28, 36, -34),
        UpperArm_L=(-150, 0, -34), Forearm_L=(-12, 0, 0),
        UpperArm_R=(-155, 0, 34), Forearm_R=(-10, 0, 0),
        Thigh_L=(-10, 0, 0), Shin_L=(18, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(14, 0, 0),
    )

    return [
        ("Idle_Gargoyle", [(1, hover_up), (13, hover_dn), (25, hover_up)]),
        ("Walk_Gargoyle", [(1, glide_a), (11, glide_b), (21, glide_a)]),
        ("Dive_Gargoyle", [(1, hover_up), (9, dive_tuck), (16, dive_slash), (26, hover_dn), (34, hover_up)]),
        ("Fire_Gargoyle", [(1, hover_up), (7, fire_flare), (18, hover_dn), (25, hover_up)]),
        ("Hitstun", [(1, hover_up), (4, flinch), (17, hover_up)]),
        ("Death_Gargoyle", [(1, hover_up), (14, crash), (34, crash)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("GargoyleRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Gargoyle", 1, f"{BASE}_01_hero.png", (-6.2, -13.6, 5.2), (0.0, 0.0, 3.0)),
            ("Dive_Gargoyle", 16, f"{BASE}_02_dive.png", (-6.2, -13.6, 5.2), (0.0, 0.0, 2.8)),
            ("Fire_Gargoyle", 7, f"{BASE}_03_fire.png", (-8.8, -10.8, 4.8), (0.0, 0.0, 3.0)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_Gargoyle")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
