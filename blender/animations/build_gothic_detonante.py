"""
Builds, rigs (13 bones, with a `Bomb` bone on the head driving the blazing iron fire-brazier crown
so it shakes and flares during `Fuse`), animates, renders and exports the Gothic Portador de Pólvora
(`exploder` — replaces dynamite/siren Detonante): an agile dark-iron & rust-crimson fanatic carrying
a huge iron-banded wooden powder keg with glowing runes and burning fuses strapped across his back,
a blazing fire-brazier crown atop his crusader helmet, wrapped torso chains, a spiked iron hand-bomb
with lit fuse in his right hand, and a blazing wooden torch in his left hand.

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
    ("KegWood", (118, 72, 40), 0.08, 0.80, (0, 0, 0), 0.0),
    ("RustTabard", (166, 56, 30), 0.08, 0.82, (0, 0, 0), 0.0),
    ("TorchBrass", (196, 148, 56), 0.86, 0.32, (0, 0, 0), 0.0),
    ("EmberGlow", (255, 118, 32), 0.0, 0.10, (255, 108, 26), 14.5),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.00), (0.0, 0.0, 2.28)),
    ("Spine", "Root", (0.0, 0.0, 2.02), (0.0, 0.0, 2.60)),
    ("Chest", "Spine", (0.0, 0.0, 2.60), (0.0, 0.0, 3.44)),
    ("Head", "Chest", (0.0, -0.04, 3.46), (0.0, -0.04, 4.10)),
    ("Bomb", "Head", (0.0, 0.0, 4.12), (0.0, 0.0, 4.72)),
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

    # Waist: iron-chained belt, leather powder pouches & tattered crimson-rust fanatic tabard.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.08), (1.06, 0.72, 0.52), "DarkUndersuit", taper_bot=(0.90, 0.90))
    b.add_box((0, 0, 1.94), (1.16, 0.80, 0.18), "CloakDark")
    b.add_chain([(-0.62, -0.34, 2.00), (0.0, -0.46, 1.94), (0.62, -0.34, 2.00)], link_len=0.11, link_w=0.075)
    # Tattered crimson-rust battle tabard hanging in front & back.
    b.add_box((0, -0.39, 1.38), (0.54, 0.06, 1.04), "RustTabard", rot_deg=(-7, 0, 0), taper_bot=(0.74, 0.90))
    for x in (-0.18, 0.0, 0.18):
        b.add_spike((x, -0.45, 0.88), (x * 0.35, -0.06, -1), 0.32, 0.09, "RustTabard", sides=3)
    b.add_box((0, 0.38, 1.46), (0.76, 0.06, 0.90), "RustTabard", rot_deg=(8, 0, 0), taper_bot=(0.82, 0.90))
    # Leather powder pouches slung at both hips.
    for side in (-1, 1):
        b.add_box((side * 0.54, -0.22, 1.76), (0.24, 0.24, 0.28), "CloakBrown", rot_deg=(0, side * 10, 0))
        b.add_box((side * 0.54, -0.22, 1.90), (0.26, 0.26, 0.07), "CloakDark", rot_deg=(0, side * 10, 0))

    # Torso: tattered rust-red tabard over dark iron, wrapped binding chains, AND HUGE WOODEN POWDER KEG on back!
    b.set_bone("Chest")
    b.add_box((0, 0, 2.94), (1.28, 0.86, 1.08), "ForgedIron", taper_top=(1.08, 1.0), taper_bot=(0.84, 0.88))
    b.add_box((0, -0.44, 2.94), (0.86, 0.08, 0.96), "RustTabard", taper_bot=(0.78, 1.0))
    b.add_box((0, -0.47, 3.04), (0.40, 0.05, 0.54), "EmberGlow", taper_bot=(0.35, 1.0))
    # Heavy forged-iron chains binding the massive powder keg across the chest!
    b.add_chain([(-0.68, -0.42, 3.36), (0.0, -0.52, 2.90), (0.66, -0.40, 2.52)], link_len=0.12, link_w=0.08)
    b.add_chain([(0.68, -0.42, 3.36), (0.0, -0.54, 2.90), (-0.66, -0.40, 2.52)], link_len=0.12, link_w=0.08)
    b.add_chain([(-0.66, -0.44, 2.58), (0.0, -0.52, 2.52), (0.66, -0.44, 2.58)], link_len=0.11, link_w=0.075)
    b.add_cylinder((0, 0, 3.44), 0.48, 0.42, 0.18, "CloakDark", segments=8)

    # MASSIVE IRON-BANDED WOODEN POWDER KEG (Barril de Pólvora) strapped diagonally across the back!
    keg_c = Vector((-0.14, 0.88, 3.36))
    keg_rot = (22, -24, 0)
    # Bulged barrel body (two tapered cylinders joined at the middle + iron hoops + end caps).
    b.add_cylinder(keg_c, 0.64, 0.56, 0.78, "KegWood", rot_deg=keg_rot, segments=10)
    b.add_cylinder(keg_c + Vector((0.18, -0.16, -0.34)), 0.56, 0.64, 0.78, "KegWood", rot_deg=keg_rot, segments=10)
    # Heavy forged-iron barrel hoops.
    for off, rad in (((-0.12, 0.10, 0.24), 0.62), ((0.03, -0.02, -0.04), 0.67), ((0.22, -0.18, -0.42), 0.61)):
        b.add_cylinder(keg_c + Vector(off), rad, rad, 0.10, "ForgedIron", rot_deg=keg_rot, segments=10)
    # Glowing carved ember runes on the side of the powder keg (matches concept art!).
    for rz, rx in ((3.26, -0.76), (3.00, -0.68), (3.44, -0.60)):
        b.add_box((rx, 0.96, rz), (0.08, 0.20, 0.16), "EmberGlow", rot_deg=(0, -24, 18))
    # Two curved sparking fuses shooting out of the powder keg!
    fuse1 = [keg_c + Vector((-0.24, 0.22, 0.44)), keg_c + Vector((-0.34, 0.32, 0.72)), keg_c + Vector((-0.44, 0.30, 0.90))]
    b.add_tube_path(fuse1, 0.032, "CloakBrown")
    for d in ((0, 0, 1), (0.8, 0, 0.5), (-0.7, 0.2, 0.6), (0.2, -0.8, 0.4)):
        b.add_spike(fuse1[-1], d, 0.18, 0.04, "FurnaceGold", sides=3)
    fuse2 = [keg_c + Vector((-0.56, 0.14, -0.08)), keg_c + Vector((-0.86, 0.18, 0.08)), keg_c + Vector((-1.02, 0.14, 0.28))]
    b.add_tube_path(fuse2, 0.028, "CloakBrown")
    for d in ((0, 0, 1), (-0.8, 0.2, 0.5), (0.5, -0.6, 0.5)):
        b.add_spike(fuse2[-1], d, 0.15, 0.035, "EmberGlow", sides=3)

    # Head: dark-iron medieval crusader great-helm with brass vertical noseguard & fiery orange eye-slit.
    b.set_bone("Head")
    b.add_cylinder((0, -0.02, 3.80), 0.35, 0.32, 0.70, "ForgedIron", segments=8)
    b.add_box((0, -0.35, 3.88), (0.44, 0.06, 0.09), "EmberGlow")
    b.add_box((0, -0.38, 3.78), (0.08, 0.06, 0.60), "TorchBrass")
    b.add_box((0, -0.37, 3.88), (0.46, 0.04, 0.035), "TorchBrass")
    for x in (-0.14, -0.07, 0.07, 0.14):
        b.add_box((x, -0.36, 3.64), (0.035, 0.05, 0.18), "DarkUndersuit")

    # Blazing Wrought-Iron Fire-Brazier Crown atop the helmet (`Bomb` bone shakes wildly during Fuse!).
    b.set_bone("Bomb")
    b.add_cylinder((0, 0.0, 4.18), 0.28, 0.38, 0.14, "ForgedIron", segments=8)
    b.add_ring((0, 0.0, 4.30), 0.36, 0.032, "ForgedIron", segments=8)
    b.add_ring((0, 0.0, 4.50), 0.42, 0.032, "ForgedIron", segments=8)
    for k in range(8):
        ang = math.tau * k / 8
        bx, by = math.cos(ang) * 0.34, math.sin(ang) * 0.34
        tx, ty = math.cos(ang) * 0.42, math.sin(ang) * 0.42
        b.add_tube_path([(bx, by, 4.16), (tx, ty, 4.56)], 0.032, "ForgedIron")
        b.add_spike((tx, ty, 4.56), (math.cos(ang) * 0.3, math.sin(ang) * 0.3, 1), 0.16, 0.035, "IronHighlight", sides=4)
    # Glowing coal core & sculpted multi-tongue blazing crown flames!
    b.add_cylinder((0, 0.0, 4.34), 0.28, 0.30, 0.22, "EmberGlow", segments=8)
    for fx, fy, ln, mat in (
        (0.0, 0.0, 0.72, "FurnaceGold"),
        (-0.14, -0.06, 0.52, "EmberGlow"),
        (0.14, -0.06, 0.50, "EmberGlow"),
        (-0.08, 0.14, 0.56, "EmissiveHotCore"),
        (0.10, 0.12, 0.48, "EmissiveRed"),
    ):
        b.add_spike((fx, fy, 4.42), (fx * 0.6, fy * 0.6 + 0.15, 1), ln, 0.14, mat, sides=4)

    # Arms: spiked dark-iron pauldrons, chainmail upper-arms; RIGHT holds spiked hand-bomb, LEFT holds blazing torch!
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.98, -0.02, 2.78), (0.38, 0.40, 0.68), "IronHighlight")
        b.add_box((side * 1.02, 0, 3.26), (0.74, 0.82, 0.48), "ForgedIron", rot_deg=(0, side * -18, 0), taper_top=(0.72, 0.82))
        b.add_box((side * 1.04, 0, 3.04), (0.68, 0.76, 0.08), "TorchBrass", rot_deg=(0, side * -14, 0))
        for y, ln in ((-0.20, 0.34), (0.0, 0.46), (0.20, 0.34)):
            b.add_spike((side * 1.16, y, 3.42), (side * 0.5, y * 0.6, 1), ln, 0.065, "IronHighlight", sides=4)

        b.set_bone(fa)
        b.add_box((side * 1.06, -0.12, 2.10), (0.44, 0.46, 0.64), "ForgedIron", rot_deg=(12, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.06, -0.12, 2.34), (0.48, 0.50, 0.07), "TorchBrass", rot_deg=(12, 0, 0))
        b.add_box((side * 1.08, -0.24, 1.70), (0.34, 0.36, 0.28), "DarkUndersuit")

        if side < 0:
            # RIGHT HAND: Spiked Cast-Iron Medieval Hand-Bomb with burning fuse & sparks!
            bc = Vector((-1.14, -0.44, 1.56))
            b.add_sphere(bc, 0.30, "ForgedIron", rings=6, segments=8)
            for dx, dy, dz in ((1, 0, 0), (-1, 0, 0), (0, -1, 0), (0, 1, 0), (0.7, -0.7, -0.5), (-0.7, -0.7, -0.5)):
                d = Vector((dx, dy, dz)).normalized()
                b.add_spike(bc + d * 0.24, d, 0.16, 0.055, "IronHighlight", sides=4)
            b.add_cylinder(bc + Vector((0, 0, 0.28)), 0.11, 0.11, 0.12, "TorchBrass", segments=6)
            bfuse = [bc + Vector((0, 0, 0.34)), bc + Vector((-0.08, -0.06, 0.52)), bc + Vector((-0.18, -0.10, 0.62))]
            b.add_tube_path(bfuse, 0.025, "CloakBrown")
            for d in ((0, 0, 1), (-0.8, 0, 0.4), (0.6, -0.6, 0.5)):
                b.add_spike(bfuse[-1], d, 0.14, 0.032, "FurnaceGold", sides=3)
        else:
            # LEFT HAND: Blazing Medieval Wooden Torch with iron fire-basket & sculpted flames!
            th = Vector((1.08, -0.42, 1.72))
            t_rot = (56, 0, -10)
            b.add_cylinder(th + Vector((0.04, -0.22, 0.14)), 0.06, 0.075, 1.15, "KegWood", rot_deg=t_rot, segments=6)
            tip = th + Vector((0.12, -0.66, 0.44))
            b.add_cylinder(tip, 0.14, 0.18, 0.24, "ForgedIron", rot_deg=t_rot, segments=8)
            b.add_sphere(tip + Vector((0.02, -0.10, 0.08)), 0.16, "EmberGlow", rings=5, segments=6)
            for fx, fy, ln, mat in (
                (0.0, 0.0, 0.62, "FurnaceGold"),
                (0.08, -0.08, 0.44, "EmberGlow"),
                (-0.08, -0.06, 0.46, "EmissiveHotCore"),
            ):
                b.add_spike(tip + Vector((fx, -0.08 + fy, 0.10)), (fx * 0.4, -0.25, 1), ln, 0.12, mat, sides=4)

    # Legs: dark armored greaves, sharp knee plates & iron sabatons, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.48), (0.48, 0.52, 0.86), "DarkUndersuit")
        b.add_box((side * 0.46, -0.12, 1.52), (0.50, 0.34, 0.66), "ForgedIron", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.44, -0.26, 1.02), (0.40, 0.22, 0.34), "ForgedIron", taper_front=(0.68, 0.74))
        b.add_spike((side * 0.44, -0.34, 1.08), (side * 0.1, -0.8, 0.5), 0.22, 0.055, "IronHighlight", sides=4)
        b.add_box((side * 0.44, 0, 0.58), (0.46, 0.50, 0.80), "ForgedIron", taper_bot=(0.88, 0.90))
        b.add_box((side * 0.44, -0.26, 0.58), (0.12, 0.06, 0.68), "TorchBrass")
        b.add_box((side * 0.44, -0.12, 0.15), (0.52, 0.86, 0.30), "DarkUndersuit", taper_front=(0.60, 0.70))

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
    idle_a = P(Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-6, 0, 0), **arms(-12, 14, -26, pitch_r=-4, fore_r=-16))
    idle_b = P(Root=((0, 0, 0), (0, 0, -0.04)), Spine=(9, 0, 0), Chest=(6, 0, 0), Head=(-10, 0, 0), Bomb=(4, 0, 5),
               **arms(-16, 16, -32, pitch_r=-6, fore_r=-22))

    lean = dict(Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-16, 0, 0))
    run_a = P(Root=((0, -6, 0), (0, 0, -0.16)), Bomb=(6, 0, -6), **lean,
              Thigh_L=(-42, 0, 0), Shin_L=(16, 0, 0), Thigh_R=(32, 0, 0), Shin_R=(50, 0, 0),
              **arms(-38, 14, -46, pitch_r=30, fore_r=-30))
    run_b = P(Root=((0, 0, 0), (0, 0, -0.02)), Bomb=(-4, 0, 0), **lean,
              Thigh_L=(4, 0, 0), Shin_L=(12, 0, 0), Thigh_R=(-22, 0, 0), Shin_R=(72, 0, 0),
              **arms(-28, 12, -48, pitch_r=6, fore_r=-34))
    run_c = P(Root=((0, 6, 0), (0, 0, -0.16)), Bomb=(6, 0, 6), **lean,
              Thigh_R=(-42, 0, 0), Shin_R=(16, 0, 0), Thigh_L=(32, 0, 0), Shin_L=(50, 0, 0),
              **arms(-48, 14, -54, pitch_r=-36, fore_r=-46))
    run_d = P(Root=((0, 0, 0), (0, 0, -0.02)), Bomb=(-4, 0, 0), **lean,
              Thigh_R=(4, 0, 0), Shin_R=(12, 0, 0), Thigh_L=(-22, 0, 0), Shin_L=(72, 0, 0),
              **arms(-28, 12, -48, pitch_r=6, fore_r=-34))

    # Fuse: hunch, raise torch & bomb high, tremble wildly, then flare open at the brink!
    hunch = dict(Root=((0, 0, 0), (0, 0, -0.22)), Spine=(22, 0, 0), Chest=(14, 0, 0), Head=(10, 0, 0),
                 Thigh_L=(-24, 0, 0), Shin_L=(40, 0, 0), Thigh_R=(-24, 0, 0), Shin_R=(40, 0, 0))
    fuse = [(1, idle_a), (7, P(**hunch, **arms(-28, 72, -52)))]
    for i, f in enumerate(range(9, 20, 2)):
        s = 1 if i % 2 == 0 else -1
        shake = dict(hunch)
        shake["Root"] = ((0, 0, 0), (s * 0.05, 0, -0.22))
        shake["Spine"] = (22, s * 6, 0)
        shake["Head"] = (10, 0, s * 8)
        fuse.append((f, P(**shake, Bomb=(s * 10, 0, s * 12), **arms(-28, 78 + s * 8, -52 - s * 10))))
    brink = P(Root=((0, 0, 0), (0, 0, -0.06)), Spine=(-10, 0, 0), Chest=(-12, 0, 0), Head=(-22, 0, 0), Bomb=(-14, 0, 0),
              Thigh_L=(-10, 0, 6), Shin_L=(16, 0, 0), Thigh_R=(-10, 0, -6), Shin_R=(16, 0, 0), **arms(-44, 110, -20))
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
            ("Idle_Detonante", 1, f"{BASE}_01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.3)),
            ("Run_Detonante", 1, f"{BASE}_02_run.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.1)),
            ("Fuse", 21, f"{BASE}_03_fuse.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Fuse")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
