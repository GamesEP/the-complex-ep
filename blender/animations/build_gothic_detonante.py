"""
Builds, rigs (13 bones, with a `Bomb` bone on the head so the caged bomb trembles on its own),
animates, renders and exports the Gothic Detonante (`exploder`): a stocky rust-orange bomber with
a caged glowing core in its chest, a barred furnace visor, a lit caged bomb on its head, dynamite
on its right shoulder, brass charges on its left, a claw gauntlet and a dynamite detonator.

Bone conventions (see gothic_rig_lib.bake_actions): up bones lean forward on +pitch; arm and leg
bones point down, so -pitch swings them forward and the LEFT side opens outward on -roll (the
right on +roll). Root keys may carry a world-space offset `((p, y, r), (dx, dy, dz))`, -dy forward.

Run via:
    blender --background --python blender/animations/build_gothic_detonante.py
Outputs `EnemyGothicDetonante_{Detailed.blend,Detailed.fbx,Roblox.glb}` and renders.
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

BASE = "EnemyGothicDetonante"
# Config.ENEMY_KINDS.exploder is 4.0 studs tall; the gothic rigs run ~1.25x their hitbox.
SCALE = 1.06

ACCENTS = [
    ("RustOrange", (200, 116, 40), 0.62, 0.48, (0, 0, 0), 0.0),
    ("RustDark", (112, 60, 24), 0.58, 0.55, (0, 0, 0), 0.0),
    ("DynamiteRed", (176, 34, 30), 0.05, 0.62, (0, 0, 0), 0.0),
    ("EmberGlow", (255, 104, 34), 0.0, 0.1, (255, 96, 28), 14.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.00), (0.0, 0.0, 2.28)),
    ("Spine", "Root", (0.0, 0.0, 2.02), (0.0, 0.0, 2.60)),
    ("Chest", "Spine", (0.0, 0.0, 2.60), (0.0, 0.0, 3.44)),
    ("Head", "Chest", (0.0, -0.04, 3.46), (0.0, -0.04, 4.10)),
    ("Bomb", "Head", (0.0, 0.02, 4.12), (0.0, 0.02, 4.66)),
    ("UpperArm_L", "Chest", (1.00, 0.0, 3.16), (1.04, -0.04, 2.40)),
    ("Forearm_L", "UpperArm_L", (1.04, -0.04, 2.40), (1.08, -0.20, 1.76)),
    ("UpperArm_R", "Chest", (-1.00, 0.0, 3.16), (-1.04, -0.04, 2.40)),
    ("Forearm_R", "UpperArm_R", (-1.04, -0.04, 2.40), (-1.08, -0.20, 1.76)),
    ("Thigh_L", "Root", (0.42, 0.0, 1.92), (0.44, 0.0, 1.04)),
    ("Shin_L", "Thigh_L", (0.44, 0.0, 1.04), (0.44, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.42, 0.0, 1.92), (-0.44, 0.0, 1.04)),
    ("Shin_R", "Thigh_R", (-0.44, 0.0, 1.04), (-0.44, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head", "Bomb"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: belt, rope coil, pocket watch, tattered loincloth.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.08), (1.10, 0.74, 0.52), "DarkUndersuit", taper_bot=(0.90, 0.90))
    b.add_box((0, 0, 1.94), (1.20, 0.82, 0.18), "RustDark")
    b.add_box((0, -0.43, 1.94), (0.26, 0.08, 0.22), "CyberCable")
    b.add_box((0, -0.38, 1.40), (0.46, 0.06, 0.98), "CloakDark", rot_deg=(-6, 0, 0), taper_bot=(0.70, 0.90))
    b.add_spike((-0.12, -0.42, 0.94), (-0.1, -0.05, -1), 0.30, 0.08, "CloakDark", sides=3)
    b.add_spike((0.10, -0.42, 0.96), (0.1, -0.05, -1), 0.24, 0.07, "CloakBrown", sides=3)
    for k in range(3):
        b.add_ring((0.50, -0.40, 1.58 - k * 0.05), 0.20 - k * 0.02, 0.035, "CloakBrown", rot_deg=(90, 0, 8 * k), segments=9)
    b.add_cylinder((-0.42, -0.45, 1.70), 0.14, 0.14, 0.06, "CyberCable", rot_deg=(90, 0, 0), segments=10)
    b.add_cylinder((-0.42, -0.49, 1.70), 0.10, 0.10, 0.04, "SilverSteel", rot_deg=(90, 0, 0), segments=10)
    b.add_chain([(-0.30, -0.44, 1.90), (-0.38, -0.47, 1.80)], link_len=0.08, link_w=0.05, mat_name="CyberCable")
    for side in (-1, 1):
        b.add_cylinder((side * 0.60, -0.08, 1.86), 0.11, 0.11, 0.22, "ForgedIron", segments=8)
        b.add_box((side * 0.60, -0.08, 1.99), (0.08, 0.08, 0.06), "CyberCable")

    # Torso: rust barrel, the caged ember core, crossing chains, dynamite and brass charges.
    b.set_bone("Chest")
    b.add_box((0, 0, 2.94), (1.40, 0.92, 1.10), "RustOrange", taper_top=(1.08, 1.0), taper_bot=(0.86, 0.90))
    b.add_box((0, 0.40, 2.96), (1.30, 0.20, 1.00), "RustDark")
    for z in (2.56, 3.34):
        b.add_box((0, 0, z), (1.44, 0.96, 0.07), "RustDark")
    b.add_box((0, -0.52, 2.88), (0.88, 0.20, 0.72), "ForgedIron")
    b.add_box((0, -0.57, 2.88), (0.66, 0.14, 0.54), "EmissiveHotCore")
    b.add_box((0, -0.60, 2.88), (0.36, 0.10, 0.30), "EmberGlow")
    for x in (-0.30, -0.15, 0.0, 0.15, 0.30):
        b.add_box((x, -0.66, 2.88), (0.05, 0.05, 0.70), "ForgedIron")
    for z in (2.70, 3.06):
        b.add_box((0, -0.66, z), (0.84, 0.05, 0.05), "ForgedIron")
    for x, z, d in ((-0.44, 3.24, (-0.5, -0.3, 0.8)), (0.44, 3.24, (0.5, -0.3, 0.8)), (-0.46, 2.52, (-0.6, -0.3, -0.6)),
                    (0.46, 2.52, (0.6, -0.3, -0.6)), (0, 3.26, (0, -0.4, 1))):
        b.add_spike((x, -0.60, z), d, 0.26, 0.05, "IronHighlight", sides=4)
    for side in (-1, 1):
        b.add_chain([(side * 0.66, -0.44, 3.40), (side * 0.40, -0.66, 3.22), (side * 0.30, -0.70, 3.20)], link_len=0.11, link_w=0.07)
    b.add_chain([(-0.70, -0.40, 2.50), (0.0, -0.58, 2.40), (0.70, -0.40, 2.50)], link_len=0.11, link_w=0.07)
    b.add_cylinder((0, 0, 3.44), 0.50, 0.42, 0.18, "RustDark", segments=8)

    # Dynamite bundle strapped over the right shoulder, fuses lit.
    for i, (dx, dy) in enumerate(((0, 0), (0.18, 0.02), (-0.18, 0.02), (0.09, 0.17), (-0.09, 0.17))):
        base = Vector((-0.66 + dx, 0.30 + dy, 3.66))
        b.add_cylinder(base, 0.09, 0.09, 0.66, "DynamiteRed", rot_deg=(-12, 0, 22), segments=7)
        top = base + Vector((0.12, -0.06, 0.32))
        b.add_tube_path([top, top + Vector((0.04, -0.02, 0.12)), top + Vector((0.10, 0.02, 0.18))], 0.018, "CloakBrown")
        if i < 3:
            spark = top + Vector((0.10, 0.02, 0.18))
            for d in ((0, 0, 1), (0.8, 0, 0.5), (-0.7, 0.2, 0.5), (0, -0.8, 0.4)):
                b.add_spike(spark, d, 0.10, 0.025, "FurnaceGold", sides=3)
    b.add_box((-0.62, 0.36, 3.56), (0.56, 0.46, 0.10), "RustDark", rot_deg=(-12, 0, 22))
    b.add_box((-0.66, 0.36, 3.84), (0.56, 0.46, 0.10), "RustDark", rot_deg=(-12, 0, 22))

    # Brass charges over the left shoulder.
    for dx, dy in ((0.0, 0.0), (0.24, 0.10)):
        base = Vector((0.58 + dx, 0.34 + dy, 3.70))
        b.add_cylinder(base, 0.14, 0.14, 0.56, "CyberCable", rot_deg=(-10, 0, -20), segments=8)
        b.add_cylinder(base + Vector((-0.10, -0.05, 0.28)), 0.15, 0.12, 0.08, "RustDark", rot_deg=(-10, 0, -20), segments=8)
        tip = base + Vector((-0.12, -0.06, 0.34))
        b.add_tube_path([tip, tip + Vector((-0.04, 0, 0.14))], 0.018, "CloakBrown")
        for d in ((0, 0, 1), (-0.8, 0, 0.4), (0.6, -0.4, 0.5)):
            b.add_spike(tip + Vector((-0.04, 0, 0.14)), d, 0.09, 0.022, "FurnaceGold", sides=3)

    # Head: rust bucket helm with a barred furnace visor.
    b.set_bone("Head")
    b.add_box((0, -0.02, 3.80), (0.68, 0.72, 0.68), "RustOrange", taper_top=(0.86, 0.88))
    b.add_box((0, -0.04, 4.10), (0.74, 0.78, 0.08), "RustDark")
    b.add_box((0, -0.35, 3.76), (0.56, 0.10, 0.50), "DarkUndersuit")
    b.add_box((0, -0.38, 3.82), (0.46, 0.06, 0.16), "EmberGlow")
    for x in (-0.14, 0.0, 0.14):
        b.add_box((x, -0.38, 3.62), (0.08, 0.06, 0.06), "EmissiveHotCore")
    for x in (-0.20, -0.08, 0.08, 0.20):
        b.add_box((x, -0.42, 3.76), (0.04, 0.05, 0.44), "ForgedIron")
    for z in (3.90, 3.70):
        b.add_box((0, -0.42, z), (0.50, 0.05, 0.04), "ForgedIron")
    for side in (-1, 1):
        b.add_box((side * 0.37, -0.02, 3.78), (0.08, 0.40, 0.40), "RustDark")
        b.add_box((side * 0.42, -0.02, 3.78), (0.06, 0.12, 0.12), "CyberCable")

    # Caged bomb on the head, fuse burning.
    b.set_bone("Bomb")
    b.add_cylinder((0, 0.02, 4.17), 0.22, 0.26, 0.10, "ForgedIron", segments=8)
    b.add_sphere((0, 0.02, 4.44), 0.25, "EmissiveHotCore", rings=6, segments=8)
    for z, r in ((4.30, 0.25), (4.44, 0.29), (4.58, 0.25)):
        b.add_ring((0, 0.02, z), r, 0.025, "ForgedIron", segments=10)
    for a in (0, 45, 90, 135):
        b.add_ring((0, 0.02, 4.44), 0.29, 0.022, "ForgedIron", rot_deg=(90, 0, a), segments=12)
    fuse = [Vector((0, 0.02, 4.70)), Vector((0.05, 0.04, 4.82)), Vector((0.12, 0.0, 4.88))]
    b.add_tube_path(fuse, 0.026, "CloakBrown")
    for d in ((0, 0, 1), (0.8, 0, 0.4), (-0.6, 0.3, 0.6), (0.2, -0.8, 0.5), (0.3, 0.7, 0.4)):
        b.add_spike(fuse[-1], d, 0.13, 0.028, "FurnaceGold", sides=3)

    # Arms. Right: spiked iron pauldron and claw gauntlet. Left: rust pauldron and detonator.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.98, -0.02, 2.78), (0.40, 0.42, 0.70), "DarkUndersuit")
        if side < 0:
            b.add_box((-1.02, 0, 3.26), (0.72, 0.82, 0.50), "ForgedIron", rot_deg=(0, 18, 0), taper_top=(0.70, 0.80))
            b.add_box((-1.04, 0, 3.04), (0.62, 0.72, 0.12), "RustOrange", rot_deg=(0, 14, 0))
            for x, y, d, ln in ((-0.86, 0.0, (-0.2, 0, 1), 0.46), (-1.06, -0.18, (-0.5, -0.3, 0.8), 0.40),
                                (-1.06, 0.18, (-0.5, 0.3, 0.8), 0.40), (-1.24, 0.0, (-0.9, 0, 0.5), 0.36),
                                (-0.92, -0.26, (-0.1, -0.6, 0.7), 0.30)):
                b.add_spike((x, y, 3.42), d, ln, 0.07, "IronHighlight", sides=4)
        else:
            b.add_box((1.02, 0, 3.24), (0.72, 0.80, 0.48), "RustOrange", rot_deg=(0, -18, 0), taper_top=(0.74, 0.84))
            b.add_box((1.06, 0, 3.02), (0.64, 0.72, 0.12), "RustDark", rot_deg=(0, -14, 0))
            for y in (-0.24, 0.0, 0.24):
                b.add_box((1.30, y, 3.20), (0.06, 0.08, 0.08), "CyberCable")

        b.set_bone(fa)
        if side < 0:
            b.add_box((-1.06, -0.12, 2.10), (0.46, 0.48, 0.66), "ForgedIron", rot_deg=(12, 0, 0), taper_bot=(0.82, 0.84))
            b.add_box((-1.06, -0.12, 2.36), (0.50, 0.52, 0.08), "RustOrange", rot_deg=(12, 0, 0))
            for z in (2.0, 2.22):
                b.add_spike((-1.28, -0.10, z), (-1, 0.2, 0.3), 0.24, 0.05, "IronHighlight", sides=4)
            b.add_box((-1.08, -0.24, 1.70), (0.38, 0.38, 0.30), "DarkUndersuit")
            for dx in (-0.12, 0.0, 0.12):
                b.add_spike((-1.08 + dx, -0.36, 1.60), (dx, -0.45, -1), 0.34, 0.05, "IronHighlight", sides=4)
        else:
            b.add_box((1.06, -0.12, 2.10), (0.44, 0.46, 0.62), "RustOrange", rot_deg=(12, 0, 0), taper_bot=(0.82, 0.84))
            b.add_box((1.06, -0.12, 2.34), (0.48, 0.50, 0.08), "RustDark", rot_deg=(12, 0, 0))
            b.add_box((1.08, -0.24, 1.70), (0.38, 0.38, 0.30), "DarkUndersuit")
            # Detonator: four dynamite sticks in an iron frame with a glowing coil, held forward.
            for dx, dz in ((-0.07, -0.07), (0.07, -0.07), (-0.07, 0.07), (0.07, 0.07)):
                b.add_cylinder((1.08 + dx, -0.50, 1.66 + dz), 0.07, 0.07, 0.60, "DynamiteRed", rot_deg=(90, 0, 0), segments=7)
            for y in (-0.30, -0.70):
                b.add_box((1.08, y, 1.66), (0.36, 0.06, 0.36), "ForgedIron")
            b.add_ring((1.08, -0.50, 1.66), 0.21, 0.03, "EmberGlow", rot_deg=(90, 0, 0), segments=8)
            b.add_box((1.08, -0.78, 1.66), (0.14, 0.10, 0.14), "EmissiveRed")

    # Legs: dark trousers, rust greaves and iron boots, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.48), (0.50, 0.54, 0.86), "DarkUndersuit")
        b.add_box((side * 0.46, -0.12, 1.52), (0.52, 0.36, 0.66), "RustDark", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.44, -0.26, 1.02), (0.42, 0.22, 0.34), "RustOrange", taper_front=(0.70, 0.75))
        b.add_spike((side * 0.44, -0.34, 1.08), (side * 0.1, -0.8, 0.5), 0.24, 0.06, "IronHighlight", sides=4)
        b.add_box((side * 0.44, 0, 0.58), (0.48, 0.52, 0.80), "RustOrange", taper_bot=(0.88, 0.90))
        b.add_box((side * 0.44, -0.27, 0.58), (0.14, 0.06, 0.70), "RustDark")
        b.add_box((side * 0.44, -0.12, 0.15), (0.54, 0.88, 0.30), "ForgedIron", taper_front=(0.60, 0.70))
        b.add_box((side * 0.44, -0.44, 0.16), (0.46, 0.20, 0.22), "RustDark", taper_front=(0.50, 0.60))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def arms(pitch, out, fore, pitch_r=None, out_r=None, fore_r=None):
    """Symmetric arm helper: `out` opens both arms sideways (negative roll on the left)."""
    return {
        "UpperArm_L": (pitch, 0, -out),
        "Forearm_L": (fore, 0, 0),
        "UpperArm_R": (pitch if pitch_r is None else pitch_r, 0, out if out_r is None else out_r),
        "Forearm_R": (fore if fore_r is None else fore_r, 0, 0),
    }


def actions():
    idle_a = P(Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-6, 0, 0), **arms(-4, 10, -18))
    idle_b = P(Root=((0, 0, 0), (0, 0, -0.04)), Spine=(9, 0, 0), Chest=(6, 0, 0), Head=(-10, 0, 0), Bomb=(4, 0, 5),
               **arms(-6, 13, -24))

    lean = dict(Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-16, 0, 0))
    run_a = P(Root=((0, -6, 0), (0, 0, -0.16)), Bomb=(6, 0, -6), **lean,
              Thigh_L=(-42, 0, 0), Shin_L=(16, 0, 0), Thigh_R=(32, 0, 0), Shin_R=(50, 0, 0),
              **arms(36, 10, -38, pitch_r=-46, fore_r=-58))
    run_b = P(Root=((0, 0, 0), (0, 0, -0.02)), Bomb=(-4, 0, 0), **lean,
              Thigh_L=(4, 0, 0), Shin_L=(12, 0, 0), Thigh_R=(-22, 0, 0), Shin_R=(72, 0, 0),
              **arms(-4, 10, -46))
    run_c = P(Root=((0, 6, 0), (0, 0, -0.16)), Bomb=(6, 0, 6), **lean,
              Thigh_R=(-42, 0, 0), Shin_R=(16, 0, 0), Thigh_L=(32, 0, 0), Shin_L=(50, 0, 0),
              **arms(-46, 10, -58, pitch_r=36, fore_r=-38))
    run_d = P(Root=((0, 0, 0), (0, 0, -0.02)), Bomb=(-4, 0, 0), **lean,
              Thigh_R=(4, 0, 0), Shin_R=(12, 0, 0), Thigh_L=(-22, 0, 0), Shin_L=(72, 0, 0),
              **arms(-4, 10, -46))

    # Fuse: hunch, throw the arms up and out, tremble, then flare open at the brink.
    hunch = dict(Root=((0, 0, 0), (0, 0, -0.22)), Spine=(22, 0, 0), Chest=(14, 0, 0), Head=(10, 0, 0),
                 Thigh_L=(-24, 0, 0), Shin_L=(40, 0, 0), Thigh_R=(-24, 0, 0), Shin_R=(40, 0, 0))
    fuse = [(1, idle_a), (7, P(**hunch, **arms(-24, 72, -52)))]
    for i, f in enumerate(range(9, 20, 2)):
        s = 1 if i % 2 == 0 else -1
        shake = dict(hunch)
        shake["Root"] = ((0, 0, 0), (s * 0.05, 0, -0.22))
        shake["Spine"] = (22, s * 6, 0)
        shake["Head"] = (10, 0, s * 8)
        fuse.append((f, P(**shake, Bomb=(s * 10, 0, s * 12), **arms(-24, 78 + s * 8, -52 - s * 10))))
    brink = P(Root=((0, 0, 0), (0, 0, -0.06)), Spine=(-10, 0, 0), Chest=(-12, 0, 0), Head=(-22, 0, 0), Bomb=(-14, 0, 0),
              Thigh_L=(-10, 0, 6), Shin_L=(16, 0, 0), Thigh_R=(-10, 0, -6), Shin_R=(16, 0, 0), **arms(-40, 110, -20))
    fuse += [(21, brink), (25, brink)]

    flinch = P(Root=((0, 0, 0), (0, 0.22, -0.06)), Spine=(-16, 0, 0), Chest=(-18, 0, 0), Head=(-20, 0, 0), Bomb=(-14, 0, 8),
               **arms(20, 30, -30))

    slump = P(Root=((0, 0, 0), (0, 0.10, -0.62)), Spine=(22, 0, 0), Chest=(12, 0, 0), Head=(20, 0, 0), Bomb=(16, 0, 0),
              Thigh_L=(-56, 0, 8), Shin_L=(96, 0, 0), Thigh_R=(-50, 0, -8), Shin_R=(90, 0, 0), **arms(-10, 26, -20))
    down = P(Root=((-84, 4, 0), (0, 1.30, -1.52)), Spine=(-6, 0, 0), Chest=(-4, 0, 0), Head=(-14, 8, 0), Bomb=(-36, 0, 24),
             Thigh_L=(-26, 0, 10), Shin_L=(30, 0, 0), Thigh_R=(-14, 0, -12), Shin_R=(18, 0, 0), **arms(-30, 70, -14))

    return [
        ("Idle_Detonante", [(1, idle_a), (21, idle_b), (41, idle_a)]),
        ("Run_Detonante", [(1, run_a), (6, run_b), (11, run_c), (16, run_d), (21, run_a)]),
        ("Fuse", fuse),
        ("Hitstun", [(1, idle_a), (4, flinch), (17, idle_a)]),
        ("Death_Detonante", [(1, idle_a), (10, slump), (24, down), (37, down)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("DetonanteRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Detonante", 1, f"{BASE}_01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.2)),
            ("Run_Detonante", 1, f"{BASE}_02_run.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.0)),
            ("Fuse", 21, f"{BASE}_03_fuse.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.3)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Fuse")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
