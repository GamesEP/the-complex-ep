"""
Builds, rigs (12 bones), animates, renders and exports the Gothic Flagelante de Tormenta (`contact`,
replaces Tesla-coil Voltaico): a stocky navy-steel and iron penitent knight with a barred iron
cage-helm burning electric white-blue under a spiked iron halo-crown, a caged arc-core in the
chest, heavy draped chains, twin giant tilted amber-gold Gothic cage-lantern reliquaries on the
back, and dual gauntlet-mounted brass-and-iron lightning pincer-claws on both hands.

Clips: crackling idle, a fast hunched glide, the surge windup (`contactWindup`: coil tight, then
flare the arms open and roar) and the surge stride (`contactActive`, looped while the aura is up).

Run via:
    blender --background --python blender/animations/build_gothic_voltaico.py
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

BASE = "EnemyGothicVoltaico"
# Config.ENEMY_KINDS.contact is 4.8 studs tall; ~1.25x like the other gothic rigs.
SCALE = 1.20

ACCENTS = [
    ("StormNavy", (30, 44, 96), 0.66, 0.38, (0, 0, 0), 0.0),
    ("StormBrass", (192, 146, 56), 0.88, 0.30, (0, 0, 0), 0.0),
    ("LanternAmber", (255, 198, 92), 0.0, 0.10, (255, 178, 66), 13.0),
    ("ArcGlow", (158, 224, 255), 0.0, 0.08, (132, 212, 255), 16.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.68)),
    ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.00)),
    ("Chest", "Spine", (0.0, 0.0, 3.00), (0.0, 0.0, 3.88)),
    ("Head", "Chest", (0.0, -0.04, 3.90), (0.0, -0.04, 4.70)),
    ("UpperArm_L", "Chest", (0.98, 0.0, 3.52), (1.00, -0.06, 2.66)),
    ("Forearm_L", "UpperArm_L", (1.00, -0.06, 2.66), (1.04, -0.28, 1.96)),
    ("UpperArm_R", "Chest", (-0.98, 0.0, 3.52), (-1.00, -0.06, 2.66)),
    ("Forearm_R", "UpperArm_R", (-1.00, -0.06, 2.66), (-1.04, -0.28, 1.96)),
    ("Thigh_L", "Root", (0.44, 0.0, 2.26), (0.46, 0.0, 1.24)),
    ("Shin_L", "Thigh_L", (0.46, 0.0, 1.24), (0.46, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.44, 0.0, 2.26), (-0.46, 0.0, 1.24)),
    ("Shin_R", "Thigh_R", (-0.46, 0.0, 1.24), (-0.46, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def euler_to(axis: Vector):
    return tuple(math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(axis.normalized()).to_euler())


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: belted iron waist, tattered dark-navy penitent loincloth & waist chains.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.04, 0.70, 0.54), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.12, 0.78, 0.18), "ForgedIron")
    b.add_box((0, -0.41, 2.30), (0.24, 0.06, 0.22), "IronHighlight")
    # Tattered navy-blue loincloth tabard & side hip plates.
    b.add_box((0, -0.37, 1.64), (0.56, 0.07, 1.12), "StormNavy", rot_deg=(-7, 0, 0), taper_bot=(0.76, 1.0))
    for x in (-0.18, 0.0, 0.18):
        b.add_spike((x, -0.43, 1.08), (x * 0.35, -0.08, -1), 0.30, 0.09, "StormNavy", sides=3)
    for side in (-1, 1):
        b.add_box((side * 0.48, -0.06, 1.96), (0.14, 0.52, 0.56), "StormNavy", rot_deg=(0, side * 10, 0), taper_bot=(1.0, 0.80))
    # Heavy draped waist chains.
    b.add_chain([(-0.56, -0.32, 2.26), (-0.28, -0.46, 1.98), (0.28, -0.46, 1.98), (0.56, -0.32, 2.26)], link_len=0.12, link_w=0.075)

    # Torso: broad navy-steel cuirass, circular grated arc-core cage, chains & twin glowing amber cage-lanterns!
    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.28, 0.84, 1.14), "StormNavy", taper_top=(1.12, 1.0), taper_bot=(0.80, 0.86))
    b.add_box((0, 0.40, 3.30), (1.16, 0.14, 1.04), "ForgedIron")
    # Circular caged electric arc-core in the center of the chest (matches concept art!).
    b.add_cylinder((0, -0.44, 3.32), 0.38, 0.38, 0.12, "ForgedIron", rot_deg=(90, 0, 0), segments=12)
    b.add_cylinder((0, -0.47, 3.32), 0.30, 0.30, 0.10, "ArcGlow", rot_deg=(90, 0, 0), segments=12)
    for x in (-0.12, 0.0, 0.12):
        b.add_box((x, -0.53, 3.32), (0.045, 0.04, 0.62), "ForgedIron")
    for z in (3.20, 3.32, 3.44):
        b.add_box((0, -0.53, z), (0.62, 0.04, 0.045), "ForgedIron")
    # Crossed penitent chains linking the shoulders around the chest core.
    b.add_chain([(-0.68, -0.38, 3.74), (-0.34, -0.50, 3.42), (-0.42, -0.46, 2.94)], link_len=0.12, link_w=0.08)
    b.add_chain([(0.68, -0.38, 3.74), (0.34, -0.50, 3.42), (0.42, -0.46, 2.94)], link_len=0.12, link_w=0.08)

    # Twin giant tilted amber-gold Gothic cage-lanterns mounted on the back (replaces Tesla coils!).
    for side in (-1, 1):
        base = Vector((side * 0.60, 0.62, 3.74))
        axis = Vector((side * 0.42, 0.14, 1.0)).normalized()
        rot = euler_to(axis)
        # Iron mounting base & thick brass lower collar.
        b.add_cylinder(base, 0.26, 0.30, 0.24, "ForgedIron", rot_deg=rot, segments=8)
        # Huge glowing warm amber-gold octagonal lantern core!
        b.add_cylinder(base + axis * 0.56, 0.28, 0.32, 0.82, "LanternAmber", rot_deg=rot, segments=8)
        # Iron lantern cage bars surrounding the glowing amber lantern.
        perp1 = axis.cross(Vector((0, 1, 0))).normalized()
        perp2 = axis.cross(perp1).normalized()
        for k in range(6):
            ang = math.tau * k / 6
            bar_off = (perp1 * math.cos(ang) + perp2 * math.sin(ang)) * 0.31
            b.add_cylinder(base + axis * 0.56 + bar_off, 0.036, 0.036, 0.88, "ForgedIron", rot_deg=rot, segments=4)
        # Upper lantern dome roof & sharp iron lightning-rod finial spire.
        b.add_cylinder(base + axis * 1.04, 0.36, 0.14, 0.26, "ForgedIron", rot_deg=rot, segments=8)
        b.add_spike(base + axis * 1.14, axis, 0.48, 0.07, "ForgedIron", sides=4)
        # Hanging penitent chain dangling from each back lantern.
        b.add_chain(
            [
                base + axis * 0.90 + Vector((side * 0.24, -0.10, 0)),
                base + axis * 0.40 + Vector((side * 0.38, -0.06, -0.10)),
                base + Vector((side * 0.42, 0.0, -0.35)),
            ],
            link_len=0.11,
            link_w=0.065,
        )

    # Head: barred iron cage-helmet burning electric white-blue + wide spiked iron halo-crown!
    b.set_bone("Head")
    b.add_box((0, -0.04, 4.26), (0.68, 0.72, 0.76), "StormNavy", taper_top=(0.90, 0.92))
    b.add_box((0, -0.38, 4.24), (0.52, 0.08, 0.56), "ArcGlow")
    for x in (-0.22, -0.11, 0.0, 0.11, 0.22):
        b.add_box((x, -0.44, 4.24), (0.042, 0.05, 0.60), "ForgedIron")
    for z in (4.04, 4.18, 4.32, 4.46):
        b.add_box((0, -0.44, z), (0.56, 0.05, 0.042), "ForgedIron")
    # Spiked iron halo-crown raised above the cage helmet (iconic Flagelante silhouette!).
    b.add_ring((0, -0.04, 4.78), 0.44, 0.042, "ForgedIron", segments=10)
    for k in range(8):
        ang = math.tau * k / 8
        cx, cy = math.cos(ang) * 0.42, -0.04 + math.sin(ang) * 0.42
        b.add_cylinder((cx * 0.78, -0.04 + (cy + 0.04) * 0.78, 4.68), 0.032, 0.032, 0.20, "ForgedIron", segments=4)
        b.add_spike((cx, cy, 4.80), (cx * 0.65, (cy + 0.04) * 0.65, 1), 0.36, 0.048, "ForgedIron", sides=4)
    b.add_spike((0, -0.04, 4.66), (0, 0, 1), 0.66, 0.08, "ForgedIron", sides=4)

    # Arms: spiked navy-iron pauldrons, chained forearms & MASSIVE brass-and-iron dual-prong arc-tongs!
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.02, 0, 3.60), (0.80, 0.86, 0.50), "StormNavy", rot_deg=(0, side * -18, 0), taper_top=(0.74, 0.82))
        b.add_box((side * 1.04, 0, 3.36), (0.84, 0.90, 0.06), "ForgedIron", rot_deg=(0, side * -18, 0))
        for y, d, ln in (
            (-0.24, (side * 0.65, -0.3, 0.85), 0.38),
            (0.0, (side * 0.55, 0, 1), 0.46),
            (0.24, (side * 0.65, 0.3, 0.85), 0.38),
            (0.0, (side * 1, 0, 0.3), 0.34),
        ):
            b.add_spike((side * 1.20, y, 3.74), d, ln, 0.065, "IronHighlight", sides=4)
        b.add_box((side * 0.98, -0.02, 2.98), (0.38, 0.40, 0.70), "DarkUndersuit")

        b.set_bone(fa)
        b.add_box((side * 1.02, -0.16, 2.34), (0.44, 0.48, 0.64), "StormNavy", rot_deg=(18, 0, 0), taper_bot=(0.86, 0.88))
        b.add_box((side * 1.02, -0.16, 2.58), (0.48, 0.52, 0.07), "StormBrass", rot_deg=(18, 0, 0))
        for z in (2.22, 2.46):
            b.add_spike((side * 1.22, -0.14, z), (side, 0.15, 0.3), 0.24, 0.048, "IronHighlight", sides=4)
        # Hanging iron chain wrapped around each massive forearm gauntlet.
        b.add_chain(
            [(side * 1.22, -0.12, 2.48), (side * 1.28, -0.20, 2.08), (side * 1.20, -0.26, 1.72)],
            link_len=0.10,
            link_w=0.065,
        )
        # Massive Brass & Iron Arc-Tong Lightning Claws continuing forearm axis!
        hand = Vector((side * 1.04, -0.28, 1.96))
        axis = (hand - Vector((side * 1.00, -0.06, 2.66))).normalized()
        rot_a = euler_to(axis)
        b.add_box(hand + axis * 0.14, (0.46, 0.44, 0.40), "StormBrass", rot_deg=rot_a)
        b.add_box(hand + axis * 0.30, (0.50, 0.48, 0.12), "ForgedIron", rot_deg=rot_a)
        # Bright glowing electric-blue core nestled between the twin lightning pincer blades!
        b.add_sphere(hand + axis * 0.44, 0.20, "ArcGlow", rings=6, segments=8)
        # Twin wide curved forged-iron & brass pincer jaws framing the electric arc!
        lateral = Vector((1, 0, 0))
        for jaw in (-1, 1):
            base_j = hand + axis * 0.34 + lateral * (jaw * 0.24)
            dir_j = (axis + lateral * (jaw * 0.18)).normalized()
            b.add_box(base_j + dir_j * 0.32, (0.14, 0.28, 0.64), "StormBrass", rot_deg=euler_to(dir_j), taper_top=(0.65, 0.72))
            b.add_spike(base_j + dir_j * 0.60, (axis - lateral * (jaw * 0.14)).normalized(), 0.44, 0.085, "SilverSteel", sides=4)
            b.add_spike(base_j + dir_j * 0.18 + lateral * (jaw * 0.08), (lateral * jaw + axis * 0.2).normalized(), 0.20, 0.045, "ForgedIron", sides=4)

    # Legs: chunky dark-navy & iron armored greaves with bolted knee plates, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.44, 0.48, 0.94), "DarkUndersuit")
        b.add_box((side * 0.46, -0.10, 1.80), (0.46, 0.32, 0.66), "StormNavy", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.38, 0.24, 0.34), "ForgedIron", taper_front=(0.68, 0.74))
        b.add_box((side * 0.46, 0, 0.66), (0.44, 0.48, 0.92), "StormNavy", taper_bot=(0.88, 0.90))
        b.add_box((side * 0.46, -0.25, 0.66), (0.12, 0.06, 0.76), "ForgedIron")
        b.add_box((side * 0.46, -0.12, 0.16), (0.48, 0.82, 0.32), "DarkUndersuit", taper_front=(0.58, 0.68))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def arms(pitch, out, fore, pitch_r=None, out_r=None, fore_r=None):
    return {
        "UpperArm_L": (pitch, 0, -out),
        "Forearm_L": (fore, 0, 0),
        "UpperArm_R": (pitch if pitch_r is None else pitch_r, 0, out if out_r is None else out_r),
        "Forearm_R": (fore if fore_r is None else fore_r, 0, 0),
    }


def legs(tl, sl, tr, sr):
    return {"Thigh_L": (tl, 0, 0), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 0), "Shin_R": (sr, 0, 0)}


def actions():
    prowl = dict(Spine=(12, 0, 0), Chest=(6, 0, 0), Head=(-8, 0, 0))
    idle_a = P(Root=((0, 0, 0), (0, 0, -0.10)), **prowl, **arms(-22, 28, -40), **legs(-14, 22, -8, 18))
    twitch = P(Root=((0, 0, 0), (0, 0, -0.12)), Spine=(13, 4, 0), Chest=(7, 0, 0), Head=(-6, 10, 12),
               **arms(-26, 32, -52, pitch_r=-18, out_r=24, fore_r=-34), **legs(-14, 22, -8, 18))
    idle_c = P(Root=((0, 0, 0), (0, 0, -0.14)), Spine=(14, 0, 0), Chest=(9, 0, 0), Head=(-10, -4, -4),
               **arms(-24, 30, -44), **legs(-16, 26, -10, 22))

    lean = dict(Spine=(20, 0, 0), Chest=(8, 0, 0), Head=(-18, 0, 0))

    def glide(s):
        return P(Root=((0, s * 6, 0), (0, 0, -0.30)), **lean, **arms(38, 32, -14),
                 **legs(-34 * s, 14 if s > 0 else 56, 34 * s, 56 if s > 0 else 14))

    def glide_pass(s):
        return P(Root=((0, 0, 0), (0, 0, -0.14)), **lean, **arms(32, 30, -18),
                 **legs(-8 if s > 0 else -26, 20 if s > 0 else 76, -26 if s > 0 else -8, 76 if s > 0 else 20))

    coil = P(Root=((0, 0, 0), (0, 0.06, -0.32)), Spine=(28, 0, 0), Chest=(14, 0, 0), Head=(12, 0, 0),
             **arms(-34, -4, -102), **legs(-30, 48, -24, 44))
    flare = P(Root=((0, 0, 0), (0, 0, -0.10)), Spine=(-8, 0, 0), Chest=(-14, 0, 0), Head=(-24, 0, 0),
              **arms(-20, 96, -12), **legs(-12, 20, -12, 20))

    def surge(s):
        return P(Root=((0, s * 5, s * 3), (0, 0, -0.16)), Spine=(16, 0, 0), Chest=(4, 0, 0), Head=(-14, 0, s * 6),
                 **arms(-14, 82 + s * 8, -16 - s * 8, out_r=82 - s * 8),
                 **legs(-40 * s, 18 if s > 0 else 60, 40 * s, 60 if s > 0 else 18))

    flinch = P(Root=((0, 0, 0), (0, 0.22, -0.06)), Spine=(-14, 0, 0), Chest=(-16, 0, 0), Head=(-20, 0, 0),
               **arms(18, 36, -24), **legs(2, 10, 2, 10))
    kneel = P(Root=((0, 0, 0), (0, 0.08, -0.80)), Spine=(26, 0, 0), Chest=(12, 0, 0), Head=(18, 0, 0),
              **arms(-10, 24, -30), **legs(-72, 104, -66, 98))
    fallen = P(Root=((78, 0, 6), (0, -1.30, -1.78)), Spine=(6, 0, 0), Chest=(2, 0, 0), Head=(-26, 12, 0),
               **arms(-160, 30, -8), **legs(-10, 16, -4, 10))

    return [
        ("Idle_Voltaico", [(1, idle_a), (9, twitch), (13, idle_a), (25, idle_c), (41, idle_a)]),
        ("Walk_Voltaico", [(1, glide(1)), (6, glide_pass(1)), (11, glide(-1)), (16, glide_pass(-1)), (21, glide(1))]),
        ("Surge", [(1, idle_a), (8, coil), (16, flare), (17, flare)]),
        ("Surge_Active", [(1, surge(1)), (6, surge(0.2)), (11, surge(-1)), (16, surge(-0.2)), (21, surge(1))]),
        ("Hitstun", [(1, idle_a), (4, flinch), (17, idle_a)]),
        ("Death_Voltaico", [(1, idle_a), (11, kneel), (25, fallen), (39, fallen)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("VoltaicoRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Voltaico", 1, f"{BASE}_01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
            ("Surge", 16, f"{BASE}_02_surge_flare.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
            ("Walk_Voltaico", 1, f"{BASE}_03_glide.png", (-7.4, -8.0, 3.6), (0.0, 0.0, 2.2)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Surge")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
