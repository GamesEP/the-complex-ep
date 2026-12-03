"""
Builds, rigs (13 bones), animates, renders and exports El Caballero de la Ventisca (`frostKnight`):
a heavy frosted-steel cathedral tank in icicle-crowned visored greathelm, jagged ice-spiked
pauldrons, crossed chest chains, a prominent glowing cyan crystal reliquary tank on his back
(weakpoint), and a massive iron-banded frost hand-mortar held forward.

Run via:
    blender --background --python blender/animations/build_gothic_frost_knight.py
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

BASE = "EnemyGothicFrostKnight"
SCALE = 1.46

ACCENTS = [
    ("FrostPlate", (196, 224, 242), 0.78, 0.26, (0, 0, 0), 0.0),
    ("GlacierIce", (126, 212, 248), 0.14, 0.14, (40, 140, 190), 2.5),
    ("FrostGlow", (76, 240, 255), 0.00, 0.08, (64, 232, 255), 15.0),
    ("FrostWood", (104, 72, 46), 0.06, 0.78, (0, 0, 0), 0.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.70)),
    ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.04)),
    ("Chest", "Spine", (0.0, 0.0, 3.04), (0.0, 0.0, 3.92)),
    ("Head", "Chest", (0.0, -0.04, 3.96), (0.0, -0.04, 4.78)),
    ("UpperArm_L", "Chest", (1.12, 0.0, 3.58), (1.14, -0.06, 2.68)),
    ("Forearm_L", "UpperArm_L", (1.14, -0.06, 2.68), (1.12, -0.34, 1.98)),
    ("UpperArm_R", "Chest", (-1.12, 0.0, 3.58), (-1.14, -0.06, 2.68)),
    ("Forearm_R", "UpperArm_R", (-1.14, -0.06, 2.68), (-1.10, -0.34, 1.98)),
    ("Mortar", "Forearm_R", (-0.80, -0.58, 2.02), (0.50, -0.78, 2.04)),
    ("Thigh_L", "Root", (0.50, 0.0, 2.28), (0.52, 0.0, 1.24)),
    ("Shin_L", "Thigh_L", (0.52, 0.0, 1.24), (0.52, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.50, 0.0, 2.28), (-0.52, 0.0, 1.24)),
    ("Shin_R", "Thigh_R", (-0.52, 0.0, 1.24), (-0.52, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: armored belt, dark tattered tabard + hanging front iron chain.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.52), (1.22, 0.86, 0.56), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.34), (1.30, 0.94, 0.22), "ForgedIron")
    b.add_box((0, -0.49, 2.34), (0.30, 0.08, 0.24), "FrostPlate")
    # Front and back ragged dark cloth tabards
    b.add_box((0, -0.44, 1.62), (0.64, 0.07, 1.24), "DarkUndersuit", rot_deg=(-5, 0, 0), taper_bot=(0.74, 0.9))
    b.add_box((0, 0.44, 1.66), (0.72, 0.07, 1.18), "DarkUndersuit", rot_deg=(6, 0, 0), taper_bot=(0.82, 0.9))
    for x in (-0.22, 0.0, 0.22):
        b.add_spike((x, -0.46, 1.04), (x * 0.2, -0.06, -1), 0.30, 0.08, "DarkUndersuit", sides=3)
    b.add_chain([(-0.22, -0.50, 2.24), (-0.12, -0.52, 1.62), (0.0, -0.52, 1.48), (0.12, -0.52, 1.62), (0.22, -0.50, 2.24)],
                link_len=0.11, link_w=0.07)

    # Chest: heavy faceted frost-steel breastplate, crossed chains, and massive glowing back Reliquary tank!
    b.set_bone("Chest")
    b.add_box((0, 0, 3.38), (1.44, 0.96, 1.16), "FrostPlate", taper_top=(1.12, 1.04), taper_bot=(0.80, 0.84))
    b.add_box((0, -0.46, 3.44), (1.06, 0.16, 0.82), "FrostPlate", taper_top=(1.08, 0.9), taper_bot=(0.72, 0.8))
    b.add_box((0, -0.54, 3.40), (0.16, 0.06, 0.72), "ForgedIron")
    # Criss-crossed heavy iron chains across breastplate
    b.add_chain([(-0.68, -0.46, 3.86), (-0.18, -0.58, 3.38), (0.48, -0.52, 2.86)], link_len=0.13, link_w=0.085)
    b.add_chain([(0.68, -0.46, 3.86), (0.18, -0.58, 3.38), (-0.48, -0.52, 2.86)], link_len=0.13, link_w=0.085)
    # Frosted gorget collar with icicle shards
    b.add_box((0, -0.06, 3.92), (1.10, 0.82, 0.24), "ForgedIron", taper_top=(0.82, 0.84))
    for x in (-0.36, 0.0, 0.36):
        b.add_spike((x, -0.52, 3.00), (x * 0.2, -0.2, -1), 0.30, 0.07, "GlacierIce", sides=4)

    # Back Crystal Reliquary Tank (prominent glowing cyan weakpoint mounted high on back!)
    tank_c = Vector((0.18, 0.86, 3.74))
    b.add_cylinder(tank_c, 0.44, 0.44, 1.24, "FrostGlow", rot_deg=(12, -8, 0), segments=8)
    for dz in (-0.58, 0.0, 0.58):
        b.add_cylinder(tank_c + Vector((0, dz * 0.18, dz)), 0.54, 0.54, 0.14, "FrostWood", rot_deg=(12, -8, 0), segments=8)
        b.add_cylinder(tank_c + Vector((0, dz * 0.18, dz)), 0.56, 0.56, 0.06, "ForgedIron", rot_deg=(12, -8, 0), segments=8)
    # 4 vertical iron cage ribs framing the glowing crystal core
    for k in range(4):
        ang = math.tau * k / 4 + math.pi / 4
        rx, ry = math.cos(ang) * 0.49, math.sin(ang) * 0.49
        b.add_box(tank_c + Vector((rx, ry, 0.0)), (0.09, 0.09, 1.26), "ForgedIron", rot_deg=(12, -8, 0))
    # Jagged glacier icicle crown bursting off the top & rim of the reliquary tank
    for k in range(6):
        ang = math.tau * k / 6
        dx, dy = math.cos(ang), math.sin(ang)
        b.add_spike(tank_c + Vector((dx * 0.42, dy * 0.42, 0.62)), (dx * 0.35, dy * 0.35, 1.0), 0.58, 0.11, "GlacierIce", sides=4)
    b.add_spike(tank_c + Vector((0.0, 0.0, 0.66)), (0.0, 0.15, 1.0), 0.72, 0.14, "GlacierIce", sides=4)

    # Head: icicle-crowned visored knight greathelm with glowing cyan eye slit!
    b.set_bone("Head")
    b.add_box((0, -0.04, 4.38), (0.76, 0.80, 0.82), "FrostPlate", taper_top=(0.90, 0.92), taper_front=(0.84, 0.94))
    b.add_box((0, -0.44, 4.26), (0.58, 0.12, 0.42), "ForgedIron", taper_front=(0.76, 0.88))
    # Glowing horizontal cyan visor slit
    b.add_box((0, -0.46, 4.46), (0.52, 0.10, 0.11), "FrostGlow")
    b.add_box((0, -0.48, 4.38), (0.08, 0.06, 0.44), "FrostPlate")
    # Jagged icicle crown encircling top of helmet
    for k in range(7):
        ang = math.tau * k / 7
        dx, dy = math.cos(ang), math.sin(ang)
        length = 0.56 if dy < -0.2 else 0.44
        b.add_spike((dx * 0.32, -0.04 + dy * 0.32, 4.74), (dx * 0.28, dy * 0.28, 1.0), length, 0.09, "GlacierIce", sides=4)

    # Arms: massive spiked frost-steel pauldrons + heavy gauntlets
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.18, 0, 3.68), (0.94, 1.02, 0.62), "FrostPlate", rot_deg=(0, side * -18, 0), taper_top=(0.78, 0.84))
        b.add_box((side * 1.22, 0, 3.40), (0.98, 1.06, 0.08), "ForgedIron", rot_deg=(0, side * -18, 0))
        # Glacier ice spikes bursting upward & outward from pauldrons
        for y, d, ln in ((-0.26, (side * 0.65, -0.25, 0.9), 0.52), (0.0, (side * 0.85, 0.0, 0.75), 0.62),
                         (0.26, (side * 0.65, 0.25, 0.9), 0.48), (0.0, (side * 1.0, 0.0, -0.35), 0.36)):
            b.add_spike((side * 1.38, y, 3.74), d, ln, 0.10, "GlacierIce", sides=4)
        b.add_box((side * 1.12, -0.02, 2.98), (0.44, 0.46, 0.72), "DarkUndersuit")

        b.set_bone(fa)
        b.add_box((side * 1.12, -0.18, 2.34), (0.48, 0.50, 0.68), "FrostPlate", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.86))
        b.add_spike((side * 1.28, -0.18, 2.40), (side * 0.9, -0.2, -0.4), 0.32, 0.07, "GlacierIce", sides=4)
        b.add_box((side * 1.10, -0.34, 1.96), (0.34, 0.36, 0.32), "ForgedIron")

    # Massive Frost Hand-Mortar (`Mortar` bone — held across front, muzzle pointing toward -Y/+X)
    b.set_bone("Mortar")
    m_base = Vector((-0.96, -0.64, 2.02))
    m_dir = Vector((0.88, -0.48, 0.02)).normalized()
    m_rot = tuple(math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(m_dir).to_euler())
    # Rear stock / slam butt
    b.add_cylinder(m_base - m_dir * 0.34, 0.22, 0.28, 0.48, "ForgedIron", rot_deg=m_rot, segments=8)
    # Main timber barrel body
    b.add_cylinder(m_base + m_dir * 0.55, 0.32, 0.38, 1.56, "FrostWood", rot_deg=m_rot, segments=8)
    # Heavy forged-iron barrel bands
    for dist in (0.06, 0.52, 0.98, 1.36):
        b.add_cylinder(m_base + m_dir * dist, 0.39, 0.39, 0.11, "ForgedIron", rot_deg=m_rot, segments=8)
    # Thick frosted steel bell muzzle + glowing cyan interior core
    b.add_cylinder(m_base + m_dir * 1.50, 0.42, 0.50, 0.34, "FrostPlate", rot_deg=m_rot, segments=8)
    b.add_cylinder(m_base + m_dir * 1.66, 0.32, 0.32, 0.10, "FrostGlow", rot_deg=m_rot, segments=8)
    # Hanging icicles along the underside & rim of the mortar barrel
    for dist, ln in ((0.30, 0.32), (0.76, 0.38), (1.22, 0.42), (1.52, 0.46)):
        b.add_spike(m_base + m_dir * dist + Vector((0, 0, -0.34)), (0.1, -0.1, -1.0), ln, 0.08, "GlacierIce", sides=4)
    b.add_spike(m_base + m_dir * 1.52 + Vector((0, 0, 0.38)), (0.2, -0.2, 1.0), 0.36, 0.08, "GlacierIce", sides=4)

    # Heavy armored frost-steel legs & spiked greaves, flush at Z = 0
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.50, 0, 1.74), (0.50, 0.54, 0.96), "DarkUndersuit")
        b.add_box((side * 0.52, -0.12, 1.80), (0.52, 0.34, 0.72), "FrostPlate", taper_bot=(0.84, 0.88))
        b.set_bone(sh)
        b.add_box((side * 0.52, -0.26, 1.24), (0.46, 0.28, 0.38), "FrostPlate", taper_front=(0.68, 0.76))
        b.add_spike((side * 0.52, -0.34, 1.26), (side * 0.25, -0.85, 0.45), 0.30, 0.07, "GlacierIce", sides=4)
        b.add_box((side * 0.52, 0, 0.66), (0.50, 0.54, 0.94), "FrostPlate", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.52, -0.14, 0.16), (0.56, 0.88, 0.32), "ForgedIron", taper_front=(0.60, 0.70))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def legs(tl, sl, tr, sr):
    return {"Thigh_L": (tl, 0, -6), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 6), "Shin_R": (sr, 0, 0)}


def actions():
    # Heavy braced tank stance carrying the frost mortar low across the waist.
    carry = dict(
        UpperArm_R=(-24, 0, 14), Forearm_R=(-34, 0, 0), Mortar=(0, 0, 14),
        UpperArm_L=(-36, 0, -18), Forearm_L=(-48, 0, 0),
    )
    idle_a = P(Spine=(8, 0, 0), Chest=(6, 0, 0), Head=(-6, 0, 0), **carry, **legs(-10, 16, -10, 16))
    idle_b = P(Root=((0, 0, 0), (0, 0, -0.06)), Spine=(10, 4, 0), Chest=(8, 0, 0), Head=(-8, -4, 0),
               UpperArm_R=(-28, 0, 16), Forearm_R=(-38, 0, 0), Mortar=(2, 0, 12),
               UpperArm_L=(-40, 0, -20), Forearm_L=(-52, 0, 0), **legs(-12, 20, -12, 20))

    def stomp(s):
        return P(Root=((0, s * 6, 0), (0, 0, -0.12)), Spine=(10, -s * 6, 0), Chest=(8, s * 4, 0), Head=(-8, 0, 0),
                 UpperArm_R=(-24 + s * 6, 0, 14), Forearm_R=(-34, 0, 0), Mortar=(0, 0, 14 - s * 4),
                 UpperArm_L=(-36 - s * 6, 0, -18), Forearm_L=(-48, 0, 0),
                 Thigh_L=(-s * 26, 0, -6), Shin_L=(14 if s > 0 else 44, 0, 0),
                 Thigh_R=(s * 26, 0, 6), Shin_R=(44 if s > 0 else 14, 0, 0))

    # Aliento de Glaciar: leans hard forward bracing mortar straight ahead, sweeping side to side!
    breath_l = P(Root=((0, -14, 0), (0, 0.04, -0.22)), Spine=(14, -10, 0), Chest=(8, -10, 0), Head=(-12, 12, 0),
                 UpperArm_R=(-58, 0, 10), Forearm_R=(-36, 0, 0), Mortar=(0, 0, 32),
                 UpperArm_L=(-66, 0, -8), Forearm_L=(-42, 0, 0), **legs(-24, 38, 12, 26))
    breath_r = P(Root=((0, 14, 0), (0, 0.04, -0.22)), Spine=(14, 10, 0), Chest=(8, 10, 0), Head=(-12, -12, 0),
                 UpperArm_R=(-58, 0, 10), Forearm_R=(-36, 0, 0), Mortar=(0, 0, 20),
                 UpperArm_L=(-66, 0, -8), Forearm_L=(-42, 0, 0), **legs(-24, 38, 12, 26))

    # Muro de Carámbanos: hoists mortar butt high, then slams it violently into the floor!
    wall_raise = P(Root=((0, 0, 0), (0, 0.06, 0.04)), Spine=(-10, 0, 0), Chest=(-12, 0, 0), Head=(-8, 0, 0),
                   UpperArm_R=(-110, 0, 18), Forearm_R=(-24, 0, 0), Mortar=(-32, 0, 0),
                   UpperArm_L=(-106, 0, -18), Forearm_L=(-24, 0, 0), **legs(-10, 18, -10, 18))
    wall_slam = P(Root=((0, 0, 0), (0, -0.14, -0.36)), Spine=(26, 0, 0), Chest=(18, 0, 0), Head=(-18, 0, 0),
                  UpperArm_R=(-26, 0, 12), Forearm_R=(-14, 0, 0), Mortar=(48, 0, 0),
                  UpperArm_L=(-30, 0, -12), Forearm_L=(-16, 0, 0), **legs(-34, 54, -22, 40))

    # Novas del Relicario: hunches forward exposing back crystal tank as frost shockwave bursts out!
    nova_charge = P(Root=((0, 0, 0), (0, 0.0, -0.34)), Spine=(32, 0, 0), Chest=(22, 0, 0), Head=(12, 0, 0),
                    UpperArm_R=(-10, 0, 38), Forearm_R=(-48, 0, 0), Mortar=(10, 0, 0),
                    UpperArm_L=(-10, 0, -38), Forearm_L=(-48, 0, 0), **legs(-28, 48, -28, 48))
    nova_burst = P(Root=((0, 0, 0), (0, 0.0, 0.06)), Spine=(-14, 0, 0), Chest=(-16, 0, 0), Head=(-18, 0, 0),
                   UpperArm_R=(-22, 0, 62), Forearm_R=(-18, 0, 0), Mortar=(0, 0, 18),
                   UpperArm_L=(-22, 0, -62), Forearm_L=(-18, 0, 0), **legs(-12, 18, -12, 18))

    flinch = P(Root=((0, 0, 0), (0, 0.22, -0.06)), Spine=(-14, 0, 0), Chest=(-14, 0, 0), Head=(-16, 0, 0),
               UpperArm_R=(12, 0, 26), Forearm_R=(-24, 0, 0), Mortar=(-10, 0, 0),
               UpperArm_L=(10, 0, -26), Forearm_L=(-24, 0, 0), **legs(4, 12, 4, 12))
    sag = P(Root=((0, 0, 0), (0, 0.10, -0.76)), Spine=(24, 0, 0), Chest=(14, 0, 0), Head=(18, 0, 0),
            UpperArm_R=(8, 0, 24), Forearm_R=(-16, 0, 0), Mortar=(18, 0, 0),
            UpperArm_L=(8, 0, -24), Forearm_L=(-16, 0, 0), **legs(-62, 98, -56, 92))
    down = P(Root=((-86, -6, 0), (0, 1.50, -1.92)), Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-10, -10, 0),
             UpperArm_R=(-36, 0, 48), Forearm_R=(-12, 0, 0), Mortar=(24, 0, 0),
             UpperArm_L=(-32, 0, -48), Forearm_L=(-12, 0, 0), **legs(-22, 24, -12, 14))

    return [
        ("Idle_FrostKnight", [(1, idle_a), (25, idle_b), (49, idle_a)]),
        ("Walk_FrostKnight", [(1, stomp(1)), (15, stomp(-1)), (29, stomp(1))]),
        ("Breath_FrostKnight", [(1, idle_a), (10, breath_l), (22, breath_r), (34, breath_l), (44, idle_a)]),
        ("WallSlam_FrostKnight", [(1, idle_a), (13, wall_raise), (20, wall_slam), (28, wall_slam), (38, idle_a)]),
        ("Nova_FrostKnight", [(1, idle_a), (10, nova_charge), (16, nova_burst), (28, idle_a)]),
        ("Hitstun", [(1, idle_a), (4, flinch), (19, idle_a)]),
        ("Death_FrostKnight", [(1, idle_a), (12, sag), (26, down), (41, down)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("FrostKnightRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_FrostKnight", 1, f"{BASE}_01_hero.png", (-5.4, -10.8, 4.4), (0.0, 0.0, 2.5)),
            ("Breath_FrostKnight", 12, f"{BASE}_02_breath.png", (-8.8, -7.2, 4.2), (0.0, -0.4, 2.4)),
            ("WallSlam_FrostKnight", 20, f"{BASE}_03_wallslam.png", (6.2, -9.4, 4.0), (0.0, -0.2, 2.3)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_FrostKnight")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
