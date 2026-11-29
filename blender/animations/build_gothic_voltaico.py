"""
Builds, rigs (13 bones), animates, renders and exports the Gothic Voltaico (`contact`): a navy and
gold spiked knight with a crowned cage helm burning electric blue, an arc-reactor core in its
chest, twin Tesla coils on its back and gold trident claws on both hands.

Clips: crackling idle, a fast hunched glide, the surge windup (`contactWindup`: coil tight, then
flare the arms open and roar) and the surge stride (`contactActive`, looped while the aura is up).

Bone conventions as in build_gothic_detonante.py. The claws continue each forearm's axis, so they
point wherever the forearm points.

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
    ("VoltNavy", (36, 44, 120), 0.70, 0.34, (0, 0, 0), 0.0),
    ("VoltDark", (18, 20, 50), 0.50, 0.55, (0, 0, 0), 0.0),
    ("VoltGold", (214, 162, 56), 0.92, 0.26, (0, 0, 0), 0.0),
    ("ArcGlow", (150, 214, 255), 0.0, 0.08, (120, 200, 255), 15.0),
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

    # Waist: gold belt, spiked navy faulds, cables.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.00, 0.68, 0.52), "VoltDark", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.08, 0.76, 0.16), "VoltGold")
    b.add_box((0, -0.40, 2.30), (0.24, 0.06, 0.22), "ArcGlow")
    for x, y, rot in ((0, -0.36, (-8, 0, 0)), (-0.44, -0.08, (0, -10, 6)), (0.44, -0.08, (0, 10, -6)), (0, 0.36, (8, 0, 0))):
        w, d = (0.56, 0.08) if x == 0 else (0.10, 0.50)
        b.add_box((x, y, 1.92), (w, d, 0.62), "VoltNavy", rot_deg=rot, taper_bot=(0.80, 1.0))
        b.add_box((x, y * 1.08, 1.62), (w * 1.02, d * 1.1, 0.05), "VoltGold", rot_deg=rot)
    for side in (-1, 1):
        b.add_spike((side * 0.52, -0.10, 2.00), (side, -0.2, 0.1), 0.22, 0.05, "VoltGold", sides=4)
    b.add_tube_path([(-0.40, -0.30, 2.40), (-0.50, -0.20, 2.10), (-0.40, 0.10, 1.96)], 0.04, "ForgedIron")

    # Torso: navy cuirass with gold trim, arc reactor, neck cables, Tesla coils on the back.
    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.22, 0.80, 1.12), "VoltNavy", taper_top=(1.10, 1.0), taper_bot=(0.78, 0.84))
    b.add_box((0, 0.38, 3.30), (1.12, 0.12, 1.02), "VoltDark")
    for z in (2.80, 3.82):
        b.add_box((0, 0, z), (1.26 if z > 3 else 0.98, 0.84, 0.06), "VoltGold")
    b.add_cylinder((0, -0.42, 3.30), 0.34, 0.34, 0.10, "VoltGold", rot_deg=(90, 0, 0), segments=12)
    b.add_cylinder((0, -0.46, 3.30), 0.27, 0.27, 0.08, "ArcGlow", rot_deg=(90, 0, 0), segments=12)
    for k in range(8):
        ang = math.tau * k / 8
        b.add_box((math.cos(ang) * 0.24, -0.50, 3.30 + math.sin(ang) * 0.24), (0.07, 0.04, 0.12), "VoltDark",
                  rot_deg=(0, -math.degrees(ang) + 90, 0))
    b.add_cylinder((0, -0.52, 3.30), 0.10, 0.10, 0.04, "SilverSteel", rot_deg=(90, 0, 0), segments=8)
    for side in (-1, 1):
        for z in (3.00, 3.60):
            b.add_spike((side * 0.60, -0.30, z), (side, -0.4, 0.2), 0.24, 0.05, "VoltGold", sides=4)
    for r, z in ((0.50, 3.86), (0.44, 3.94)):
        b.add_ring((0, -0.02, z), r, 0.05, "ForgedIron", segments=12)
    for side in (-1, 1):
        base = Vector((side * 0.54, 0.60, 3.66))
        axis = Vector((side * 0.48, 0.12, 1.0)).normalized()
        rot = euler_to(axis)
        b.add_cylinder(base, 0.18, 0.16, 0.30, "ForgedIron", rot_deg=rot, segments=8)
        b.add_cylinder(base + axis * 0.62, 0.13, 0.11, 1.00, "SilverSteel", rot_deg=rot, segments=8)
        for t in (0.34, 0.56, 0.78, 1.00):
            b.add_cylinder(base + axis * t, 0.22, 0.22, 0.05, "ArcGlow", rot_deg=rot, segments=10)
        b.add_cylinder(base + axis * 1.16, 0.16, 0.06, 0.12, "VoltGold", rot_deg=rot, segments=8)
        b.add_spike(base + axis * 1.20, axis, 0.34, 0.06, "VoltGold", sides=4)
        b.add_tube_path([base + Vector((0, -0.10, -0.10)), Vector((side * 0.40, 0.30, 3.40)), Vector((side * 0.30, -0.10, 3.70))],
                        0.04, "ForgedIron")

    # Head: crowned cage helm, electric visor behind gold bars.
    b.set_bone("Head")
    b.add_box((0, -0.04, 4.26), (0.66, 0.72, 0.74), "VoltNavy", taper_top=(0.88, 0.90))
    b.add_box((0, -0.38, 4.22), (0.48, 0.06, 0.50), "ArcGlow")
    for x in (-0.18, -0.09, 0.0, 0.09, 0.18):
        b.add_box((x, -0.43, 4.22), (0.035, 0.05, 0.54), "VoltGold")
    for z in (4.02, 4.44):
        b.add_box((0, -0.43, z), (0.54, 0.05, 0.05), "VoltGold")
    b.add_box((0, -0.04, 4.62), (0.74, 0.80, 0.08), "VoltGold")
    for k in range(8):
        ang = math.tau * k / 8 + math.pi / 8
        x, y = math.cos(ang) * 0.30, -0.04 + math.sin(ang) * 0.32
        b.add_spike((x, y, 4.64), (x * 0.5, (y + 0.04) * 0.5, 1), 0.30, 0.05, "VoltGold", sides=4)
    b.add_spike((0, -0.04, 4.64), (0, 0, 1), 0.50, 0.08, "VoltGold", sides=4)

    # Arms: gold-rimmed spiked pauldrons, navy gauntlets and trident claws along the forearm axis.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.00, 0, 3.60), (0.76, 0.84, 0.48), "VoltNavy", rot_deg=(0, side * -18, 0), taper_top=(0.74, 0.82))
        b.add_box((side * 1.02, 0, 3.38), (0.80, 0.88, 0.06), "VoltGold", rot_deg=(0, side * -18, 0))
        for y, d, ln in ((-0.26, (side * 0.6, -0.3, 0.8), 0.34), (0.0, (side * 0.5, 0, 1), 0.42), (0.26, (side * 0.6, 0.3, 0.8), 0.34),
                         (-0.10, (side * 1, -0.1, 0.3), 0.30), (0.12, (side * 1, 0.1, 0.3), 0.30)):
            b.add_spike((side * 1.16, y, 3.74), d, ln, 0.06, "VoltGold", sides=4)
        b.add_box((side * 0.98, -0.02, 2.98), (0.36, 0.38, 0.70), "VoltDark")

        b.set_bone(fa)
        b.add_box((side * 1.02, -0.16, 2.34), (0.40, 0.44, 0.62), "VoltNavy", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.02, -0.16, 2.60), (0.44, 0.48, 0.06), "VoltGold", rot_deg=(18, 0, 0))
        b.add_box((side * 1.22, -0.16, 2.34), (0.04, 0.10, 0.40), "ArcGlow", rot_deg=(18, 0, 0))
        for z in (2.24, 2.46):
            b.add_spike((side * 1.20, -0.14, z), (side, 0.2, 0.3), 0.22, 0.04, "VoltGold", sides=4)
        hand = Vector((side * 1.04, -0.28, 1.96))
        axis = (hand - Vector((side * 1.00, -0.06, 2.66))).normalized()
        b.add_box(hand + axis * 0.10, (0.30, 0.32, 0.28), "VoltDark", rot_deg=euler_to(axis))
        b.add_box(hand + axis * 0.26, (0.56, 0.14, 0.08), "VoltGold", rot_deg=euler_to(axis))
        b.add_box(hand + axis * 0.26, (0.16, 0.16, 0.10), "ArcGlow", rot_deg=euler_to(axis))
        lateral = Vector((1, 0, 0))
        for off, ln in ((0.0, 0.96), (-0.22, 0.70), (0.22, 0.70)):
            root = hand + axis * 0.30 + lateral * off
            d = (axis + lateral * off * 1.6).normalized()
            b.add_spike(root, d, ln, 0.07, "VoltGold", sides=4)

    # Legs: navy greaves with gold trim and spiked knees, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.42, 0.46, 0.94), "VoltDark")
        b.add_box((side * 0.46, -0.10, 1.80), (0.44, 0.30, 0.66), "VoltNavy", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.36, 0.22, 0.32), "VoltGold", taper_front=(0.70, 0.76))
        b.add_spike((side * 0.46, -0.30, 1.30), (side * 0.1, -0.8, 0.5), 0.26, 0.05, "VoltGold", sides=4)
        b.add_box((side * 0.46, 0, 0.66), (0.42, 0.46, 0.92), "VoltNavy", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.46, -0.24, 0.66), (0.10, 0.06, 0.80), "VoltGold")
        b.add_spike((side * 0.62, 0, 0.80), (side, 0.1, 0.3), 0.22, 0.05, "VoltGold", sides=4)
        b.add_box((side * 0.46, -0.12, 0.16), (0.46, 0.80, 0.32), "VoltDark", taper_front=(0.58, 0.68))
        b.add_box((side * 0.46, -0.44, 0.14), (0.40, 0.18, 0.22), "VoltGold", taper_front=(0.4, 0.6))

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
    idle_a = P(Root=((0, 0, 0), (0, 0, -0.10)), **prowl, **arms(-22, 26, -40), **legs(-14, 22, -8, 18))
    twitch = P(Root=((0, 0, 0), (0, 0, -0.12)), Spine=(13, 4, 0), Chest=(7, 0, 0), Head=(-6, 10, 12),
               **arms(-26, 30, -52, pitch_r=-18, out_r=22, fore_r=-34), **legs(-14, 22, -8, 18))
    idle_c = P(Root=((0, 0, 0), (0, 0, -0.14)), Spine=(14, 0, 0), Chest=(9, 0, 0), Head=(-10, -4, -4),
               **arms(-24, 28, -44), **legs(-16, 26, -10, 22))

    lean = dict(Spine=(20, 0, 0), Chest=(8, 0, 0), Head=(-18, 0, 0))

    def glide(s):
        return P(Root=((0, s * 6, 0), (0, 0, -0.30)), **lean, **arms(38, 30, -14),
                 **legs(-34 * s, 14 if s > 0 else 56, 34 * s, 56 if s > 0 else 14))

    def glide_pass(s):
        return P(Root=((0, 0, 0), (0, 0, -0.14)), **lean, **arms(32, 28, -18),
                 **legs(-8 if s > 0 else -26, 20 if s > 0 else 76, -26 if s > 0 else -8, 76 if s > 0 else 20))

    coil = P(Root=((0, 0, 0), (0, 0.06, -0.32)), Spine=(28, 0, 0), Chest=(14, 0, 0), Head=(12, 0, 0),
             **arms(-34, -6, -104), **legs(-30, 48, -24, 44))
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
