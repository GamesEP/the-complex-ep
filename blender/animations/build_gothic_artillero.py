"""
Builds, rigs (13 bones), animates, renders and exports the Gothic Artillero (`area`): a hooded
plague-doctor gunner in olive plate and tattered green cloth, beaked mask with glowing toxic
goggles, a backpack of spiked bomb canisters and a glowing acid tank, a spiked toxic bomb in the
right hand and a mortar hand-cannon on the left forearm.

The mortar clip is split at `impact` (frame 17): the brace-and-aim plays through `areaWindup`,
the recoil through the `recover` that follows the launch.

Bone conventions as in build_gothic_detonante.py. The hand-cannon continues the
left forearm's axis, so a total arm pitch of -140 aims it ~50 degrees above the horizon.

Run via:
    blender --background --python blender/animations/build_gothic_artillero.py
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

BASE = "EnemyGothicArtillero"
# Config.ENEMY_KINDS.area is 5.2 studs tall; ~1.25x like the other gothic rigs.
SCALE = 1.30

ACCENTS = [
    ("PlagueOlive", (84, 98, 42), 0.50, 0.50, (0, 0, 0), 0.0),
    ("PlagueCloth", (40, 52, 32), 0.02, 0.90, (0, 0, 0), 0.0),
    ("PlagueLeather", (78, 72, 52), 0.15, 0.70, (0, 0, 0), 0.0),
    ("ToxicGlow", (132, 255, 64), 0.0, 0.1, (110, 255, 50), 13.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.68)),
    ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.00)),
    ("Chest", "Spine", (0.0, 0.0, 3.00), (0.0, 0.0, 3.86)),
    ("Head", "Chest", (0.0, -0.06, 3.88), (0.0, -0.06, 4.70)),
    ("UpperArm_L", "Chest", (0.98, 0.0, 3.50), (1.00, -0.06, 2.64)),
    ("Forearm_L", "UpperArm_L", (1.00, -0.06, 2.64), (1.04, -0.30, 1.94)),
    ("UpperArm_R", "Chest", (-0.98, 0.0, 3.50), (-1.00, -0.06, 2.64)),
    ("Forearm_R", "UpperArm_R", (-1.00, -0.06, 2.64), (-1.04, -0.30, 1.94)),
    ("Thigh_L", "Root", (0.44, 0.0, 2.26), (0.46, 0.0, 1.24)),
    ("Shin_L", "Thigh_L", (0.46, 0.0, 1.24), (0.46, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.44, 0.0, 2.26), (-0.46, 0.0, 1.24)),
    ("Shin_R", "Thigh_R", (-0.46, 0.0, 1.24), (-0.46, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: leather belt with pouches, vial, tattered cloth skirt.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.00, 0.68, 0.52), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.08, 0.76, 0.18), "PlagueLeather")
    b.add_box((0, -0.40, 2.30), (0.22, 0.06, 0.20), "CyberCable")
    for x in (-0.36, 0.36):
        b.add_box((x, -0.40, 2.20), (0.22, 0.12, 0.24), "PlagueLeather")
    b.add_cylinder((0.54, -0.20, 2.08), 0.08, 0.08, 0.26, "ToxicGlow", segments=6)
    b.add_cylinder((0.54, -0.20, 2.24), 0.05, 0.05, 0.08, "CyberCable", segments=6)
    for x, y, rot, ln in ((0, -0.38, (-8, 0, 0), 1.10), (0, 0.38, (8, 0, 0), 1.20), (-0.44, -0.10, (0, -8, 0), 0.92),
                          (0.44, -0.10, (0, 8, 0), 0.92)):
        w = 0.48 if x == 0 else 0.10
        d = 0.06 if x == 0 else 0.46
        b.add_box((x, y, 2.20 - ln * 0.5), (w, d, ln), "PlagueCloth", rot_deg=rot, taper_bot=(0.72, 0.9))
    for x in (-0.16, 0.12):
        b.add_spike((x, -0.42, 1.66), (x * 0.4, -0.05, -1), 0.30, 0.07, "PlagueCloth", sides=3)

    # Torso: olive plate under a layered cowl, bandolier, backpack of bombs and the acid tank.
    b.set_bone("Chest")
    b.add_box((0, 0, 3.28), (1.18, 0.78, 1.10), "PlagueOlive", taper_top=(1.10, 1.0), taper_bot=(0.80, 0.86))
    b.add_box((0, -0.38, 3.20), (0.70, 0.08, 0.62), "PlagueLeather", taper_bot=(0.70, 0.9))
    b.add_tube_path([(-0.56, -0.36, 3.74), (-0.10, -0.46, 3.30), (0.40, -0.44, 2.82), (0.56, -0.30, 2.70)], 0.05, "PlagueLeather")
    for t in (0.25, 0.45, 0.65):
        p = Vector((-0.56, -0.36, 3.74)).lerp(Vector((0.40, -0.44, 2.82)), t)
        b.add_cylinder(p + Vector((0, -0.06, 0)), 0.05, 0.05, 0.14, "ToxicGlow", segments=6)
    b.add_box((0, 0, 3.80), (1.30, 0.94, 0.30), "PlagueCloth", taper_top=(0.70, 0.80))
    b.add_box((0, -0.36, 3.56), (0.96, 0.18, 0.44), "PlagueCloth", rot_deg=(-10, 0, 0), taper_bot=(0.62, 1.0))
    for x in (-0.30, 0.0, 0.28):
        b.add_spike((x, -0.44, 3.38), (x * 0.3, -0.15, -1), 0.30, 0.08, "PlagueCloth", sides=3)
    # Backpack frame.
    b.add_box((0, 0.60, 3.30), (0.92, 0.46, 1.04), "PlagueLeather")
    b.add_box((0, 0.84, 3.30), (0.96, 0.06, 1.08), "ForgedIron")
    for x, z, h in ((-0.34, 4.04, 0.62), (0.0, 4.12, 0.74), (0.34, 4.04, 0.62)):
        b.add_cylinder((x, 0.62, z), 0.17, 0.19, h, "ForgedIron", segments=8)
        b.add_cylinder((x, 0.62, z - h * 0.30), 0.20, 0.20, 0.07, "PlagueOlive", segments=8)
        b.add_spike((x, 0.62, z + h * 0.5), (0, 0, 1), 0.28, 0.07, "IronHighlight", sides=4)
        b.add_cylinder((x, 0.62, z + h * 0.12), 0.18, 0.18, 0.06, "ToxicGlow", segments=8)
    b.add_chain([(-0.34, 0.44, 4.20), (0.0, 0.42, 4.30), (0.34, 0.44, 4.20)], link_len=0.10, link_w=0.07)
    b.add_cylinder((0.60, 0.62, 3.34), 0.17, 0.17, 0.66, "ToxicGlow", segments=8)
    for z in (3.04, 3.64):
        b.add_cylinder((0.60, 0.62, z), 0.20, 0.20, 0.07, "CyberCable", segments=8)
    for pts in (((-0.26, 0.86, 3.70), (-0.40, 0.98, 4.20), (-0.44, 0.96, 4.60)),
                ((0.56, 0.86, 3.70), (0.70, 0.94, 4.10), (0.72, 0.90, 4.44))):
        b.add_tube_path(pts, 0.06, "ForgedIron")
        b.add_cylinder(pts[-1], 0.09, 0.08, 0.10, "IronHighlight", segments=6)

    # Head: hood, leather plague mask, long beak, round toxic goggles, breathing hose.
    b.set_bone("Head")
    b.add_box((0, 0.04, 4.26), (0.82, 0.86, 0.88), "PlagueCloth", taper_top=(0.66, 0.78))
    b.add_box((0, 0.20, 4.60), (0.40, 0.40, 0.30), "PlagueCloth", rot_deg=(20, 0, 0), taper_top=(0.3, 0.3))
    b.add_box((0, -0.28, 4.22), (0.58, 0.30, 0.58), "PlagueLeather", taper_bot=(0.80, 0.90))
    b.add_box((0, -0.70, 4.02), (0.22, 0.72, 0.24), "PlagueLeather", rot_deg=(26, 0, 0), taper_front=(0.18, 0.28))
    b.add_box((0, -0.50, 4.10), (0.26, 0.10, 0.28), "CyberCable", rot_deg=(26, 0, 0))
    for side in (-1, 1):
        b.add_cylinder((side * 0.16, -0.44, 4.32), 0.12, 0.12, 0.08, "CyberCable", rot_deg=(90, 0, 0), segments=10)
        b.add_cylinder((side * 0.16, -0.48, 4.32), 0.09, 0.09, 0.04, "ToxicGlow", rot_deg=(90, 0, 0), segments=10)
    b.add_tube_path([(0.10, -0.50, 4.00), (0.30, -0.42, 3.86), (0.42, -0.30, 3.82)], 0.04, "ForgedIron")

    # Arms: spiked olive pauldrons with brass trim. Right holds the spiked toxic bomb, left wears
    # the mortar hand-cannon.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.00, 0, 3.58), (0.76, 0.86, 0.48), "PlagueOlive", rot_deg=(0, side * -18, 0), taper_top=(0.74, 0.82))
        b.add_box((side * 1.02, 0, 3.36), (0.80, 0.90, 0.06), "CyberCable", rot_deg=(0, side * -18, 0))
        for y, d in ((-0.24, (side * 0.6, -0.3, 0.8)), (0.0, (side * 0.6, 0, 0.9)), (0.24, (side * 0.6, 0.3, 0.8)),
                     (-0.06, (side * 1.0, 0, 0.3))):
            b.add_spike((side * 1.14, y, 3.72), d, 0.30, 0.06, "IronHighlight", sides=4)
        b.add_box((side * 0.98, -0.02, 2.96), (0.36, 0.38, 0.70), "PlagueCloth")

        b.set_bone(fa)
        b.add_box((side * 1.02, -0.16, 2.34), (0.38, 0.42, 0.62), "PlagueOlive", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.02, -0.16, 2.58), (0.42, 0.46, 0.06), "CyberCable", rot_deg=(18, 0, 0))
        b.add_box((side * 1.04, -0.32, 1.96), (0.28, 0.30, 0.28), "DarkUndersuit")
        if side < 0:
            bomb = Vector((-1.04, -0.42, 1.74))
            b.add_sphere(bomb, 0.26, "ForgedIron", rings=6, segments=8)
            for k in range(10):
                theta = math.tau * k / 6
                phi = math.radians(55 if k < 6 else -30)
                d = Vector((math.cos(theta) * math.cos(phi), math.sin(theta) * math.cos(phi), math.sin(phi)))
                if k >= 6:
                    d = Vector((math.cos(theta + 0.5), math.sin(theta + 0.5), -0.5))
                b.add_spike(bomb + d.normalized() * 0.22, d, 0.20, 0.05, "IronHighlight", sides=4)
            b.add_ring(bomb, 0.27, 0.03, "ToxicGlow", segments=10)
            b.add_cylinder(bomb + Vector((0, 0, 0.28)), 0.06, 0.05, 0.10, "ToxicGlow", segments=6)
        else:
            # Mortar hand-cannon continuing the forearm's own axis past the fist, so wherever the
            # forearm points the barrel points: housing, drum, barrel, muzzle, glowing cell.
            hand = Vector((1.04, -0.30, 1.94))
            axis = (hand - Vector((1.00, -0.06, 2.64))).normalized()
            rot = tuple(math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(axis).to_euler())
            b.add_cylinder(hand + axis * 0.10, 0.22, 0.22, 0.42, "ForgedIron", rot_deg=rot, segments=8)
            b.add_box(hand + axis * 0.10 + Vector((0.20, 0, 0)), (0.14, 0.30, 0.30), "PlagueOlive", rot_deg=rot)
            b.add_cylinder(hand + axis * 0.62, 0.15, 0.17, 0.70, "ForgedIron", rot_deg=rot, segments=8)
            b.add_cylinder(hand + axis * 1.00, 0.21, 0.19, 0.12, "CyberCable", rot_deg=rot, segments=8)
            b.add_cylinder(hand + axis * 1.04, 0.12, 0.12, 0.06, "ToxicGlow", rot_deg=rot, segments=8)
            b.add_box(hand + axis * 0.12 + Vector((0, -0.24, 0)), (0.10, 0.08, 0.32), "ToxicGlow", rot_deg=rot)
            for t in (0.40, 0.80):
                b.add_cylinder(hand + axis * t, 0.19, 0.19, 0.05, "CyberCable", rot_deg=rot, segments=8)

    # Legs: cloth trousers, olive greaves, iron boots, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.42, 0.46, 0.94), "PlagueCloth")
        b.add_box((side * 0.46, -0.10, 1.80), (0.44, 0.30, 0.66), "PlagueOlive", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.36, 0.22, 0.32), "PlagueLeather", taper_front=(0.70, 0.76))
        b.add_spike((side * 0.46, -0.30, 1.30), (side * 0.1, -0.8, 0.5), 0.22, 0.05, "IronHighlight", sides=4)
        b.add_box((side * 0.46, 0, 0.66), (0.42, 0.46, 0.92), "PlagueOlive", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.46, -0.24, 0.66), (0.12, 0.06, 0.80), "CyberCable")
        b.add_box((side * 0.46, -0.12, 0.16), (0.46, 0.80, 0.32), "ForgedIron", taper_front=(0.58, 0.68))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def gunner(cannon_pitch=-8, cannon_fore=-62, bomb_pitch=-22, bomb_out=10, bomb_fore=-74):
    """Left arm carries the cannon at the hip; right arm cradles the bomb at the chest."""
    return {
        "UpperArm_L": (cannon_pitch, 0, -6),
        "Forearm_L": (cannon_fore, 0, 0),
        "UpperArm_R": (bomb_pitch, 0, bomb_out),
        "Forearm_R": (bomb_fore, 0, 0),
    }


def legs(tl, sl, tr, sr):
    return {"Thigh_L": (tl, 0, 0), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 0), "Shin_R": (sr, 0, 0)}


def actions():
    hunch = dict(Spine=(10, 0, 0), Chest=(8, 0, 0), Head=(-4, 0, 0))
    idle_a = P(**hunch, **gunner(), **legs(-4, 8, -4, 8))
    idle_b = P(Root=((0, 0, 0), (0, 0, -0.04)), Spine=(12, 3, 0), Chest=(10, 0, 0), Head=(-8, -6, 4),
               **gunner(-10, -66, -24, 12, -80), **legs(-6, 12, -6, 12))

    def step(s):
        return P(Root=((0, s * 5, 0), (0, 0, -0.10)), Spine=(12, -s * 5, 0), Chest=(8, s * 4, 0), Head=(-6, 0, 0),
                 **gunner(-8 + s * 6, -62, -22 - s * 8, 10, -74), **legs(-s * 30, 14, s * 26, 34))

    def passing(s):
        return P(Root=((0, 0, 0), (0, 0, 0.0)), **hunch, **gunner(),
                 **legs(-4 if s > 0 else -30, 60 if s < 0 else 10, -30 if s > 0 else -4, 60 if s > 0 else 10))

    stance = legs(-30, 40, 22, 48)
    aim = P(Root=((0, 0, 0), (0, 0.04, -0.30)), Spine=(4, 8, 0), Chest=(-6, 6, 0), Head=(-14, -6, 0),
            **gunner(-84, -54, 6, 34, -60), **stance)
    aim_hold = P(Root=((0, 0, 0), (0, 0.04, -0.32)), Spine=(4, 8, 0), Chest=(-6, 6, 0), Head=(-16, -6, 0),
                 **gunner(-86, -54, 6, 36, -60), **stance)
    kick = P(Root=((0, 0, 0), (0, 0.22, -0.26)), Spine=(-6, 8, 0), Chest=(-12, 6, 0), Head=(-20, -6, 0),
             **gunner(-100, -62, 14, 40, -50), **stance)
    settle = P(Root=((0, 0, 0), (0, 0.08, -0.22)), Spine=(4, 4, 0), Chest=(-2, 3, 0), Head=(-10, -4, 0),
               **gunner(-66, -54, -4, 24, -66), **legs(-20, 30, 14, 34))

    flinch = P(Root=((0, 0, 0), (0, 0.22, -0.06)), Spine=(-14, 0, 0), Chest=(-16, 0, 0), Head=(-18, 0, 0),
               **gunner(14, -44, 10, 30, -40), **legs(4, 10, 4, 10))
    sag = P(Root=((0, 0, 0), (0, 0.10, -0.70)), Spine=(24, 0, 0), Chest=(12, 0, 0), Head=(16, 0, 0),
            **gunner(-6, -10, -4, 20, -20), **legs(-60, 96, -54, 90))
    down = P(Root=((-84, -6, 0), (0, 1.40, -1.80)), Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-10, -10, 0),
             **gunner(-40, -10, -50, 60, -16), **legs(-24, 26, -12, 16))

    return [
        ("Idle_Artillero", [(1, idle_a), (25, idle_b), (49, idle_a)]),
        ("Walk_Artillero", [(1, step(1)), (8, passing(1)), (15, step(-1)), (22, passing(-1)), (29, step(1))]),
        ("Mortar", [(1, idle_a), (12, aim), (17, aim_hold), (19, kick), (26, settle), (35, idle_a)]),
        ("Hitstun", [(1, idle_a), (4, flinch), (19, idle_a)]),
        ("Death_Artillero", [(1, idle_a), (12, sag), (26, down), (41, down)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("ArtilleroRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Artillero", 1, f"{BASE}_01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
            ("Mortar", 17, f"{BASE}_02_mortar_aim.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.4)),
            ("Walk_Artillero", 1, f"{BASE}_03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.2)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Mortar")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
