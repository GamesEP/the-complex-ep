"""
Builds, rigs (13 bones), animates, renders and exports El Alquimista de la Peste (`area`,
replacing the old Artillero): a gothic plague doctor in wide-brimmed tattered hat, beaked leather
mask with glowing neon-green goggles, olive-charcoal alchemist duster coat, a prominent wooden
backpack rack carrying 3 oversized glowing green glass flasks (weakpoint!), coiled pressure hose,
and a two-handed ornate brass chemical sprayer with a hanging green glass lantern.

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
SCALE = 1.32

ACCENTS = [
    ("PlagueCoat", (66, 80, 48), 0.10, 0.82, (0, 0, 0), 0.0),
    ("AlchemistWood", (118, 76, 44), 0.06, 0.78, (0, 0, 0), 0.0),
    ("BrassSprayer", (206, 152, 54), 0.88, 0.28, (0, 0, 0), 0.0),
    ("ToxicGlow", (92, 255, 62), 0.00, 0.08, (78, 255, 48), 15.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.68)),
    ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.00)),
    ("Chest", "Spine", (0.0, 0.0, 3.00), (0.0, 0.0, 3.86)),
    ("Head", "Chest", (0.0, -0.06, 3.88), (0.0, -0.06, 4.72)),
    ("UpperArm_L", "Chest", (0.98, 0.0, 3.50), (1.00, -0.06, 2.64)),
    ("Forearm_L", "UpperArm_L", (1.00, -0.06, 2.64), (1.04, -0.32, 1.94)),
    ("UpperArm_R", "Chest", (-0.98, 0.0, 3.50), (-1.00, -0.06, 2.64)),
    ("Forearm_R", "UpperArm_R", (-1.00, -0.06, 2.64), (-1.04, -0.32, 1.94)),
    ("Sprayer", "Forearm_R", (-0.82, -0.46, 2.00), (0.60, -1.20, 1.98)),
    ("Thigh_L", "Root", (0.44, 0.0, 2.26), (0.46, 0.0, 1.24)),
    ("Shin_L", "Thigh_L", (0.46, 0.0, 1.24), (0.46, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.44, 0.0, 2.26), (-0.46, 0.0, 1.24)),
    ("Shin_R", "Thigh_R", (-0.46, 0.0, 1.24), (-0.46, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: leather alchemist belt, side chemical flask, tattered long olive duster coat tails.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.00, 0.68, 0.52), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.08, 0.76, 0.20), "AlchemistWood")
    b.add_box((0, -0.40, 2.30), (0.22, 0.06, 0.22), "BrassSprayer")
    # Hanging hip glass flask on right hip
    b.add_sphere(Vector((-0.62, -0.12, 2.02)), 0.22, "ToxicGlow", rings=6, segments=8)
    b.add_cylinder((-0.62, -0.12, 2.26), 0.07, 0.07, 0.14, "AlchemistWood", segments=6)
    b.add_ring(Vector((-0.62, -0.12, 2.02)), 0.23, 0.028, "ForgedIron", segments=8)
    # Tattered plague-doctor coat tails
    for x, y, rot, w, d, ln in (
        (-0.30, -0.36, (-8, -6, 0), 0.42, 0.07, 1.26),
        (0.30, -0.36, (-8, 6, 0), 0.42, 0.07, 1.26),
        (0.0, 0.38, (8, 0, 0), 0.96, 0.08, 1.34),
        (-0.48, 0.0, (0, -8, 0), 0.10, 0.58, 1.18),
        (0.48, 0.0, (0, 8, 0), 0.10, 0.58, 1.18),
    ):
        b.add_box((x, y, 2.22 - ln * 0.5), (w, d, ln), "PlagueCoat", rot_deg=rot, taper_bot=(0.76, 0.9))

    # Torso: leather apron straps, chain, and the iconic wooden backpack rack with 3 glowing green flasks!
    b.set_bone("Chest")
    b.add_box((0, 0, 3.28), (1.16, 0.78, 1.10), "PlagueCoat", taper_top=(1.08, 1.0), taper_bot=(0.82, 0.86))
    b.add_box((0, -0.40, 3.22), (0.76, 0.08, 0.78), "AlchemistWood", taper_bot=(0.80, 0.9))
    for side in (-1, 1):
        b.add_box((side * 0.36, -0.42, 3.36), (0.14, 0.07, 0.96), "CloakBrown")
        b.add_box((side * 0.36, -0.45, 3.52), (0.18, 0.06, 0.10), "BrassSprayer")
    b.add_chain([(-0.46, -0.44, 3.66), (0.04, -0.48, 3.24), (0.42, -0.42, 2.86)], link_len=0.10, link_w=0.065)
    b.add_box((0, 0, 3.80), (1.28, 0.92, 0.28), "PlagueCoat", taper_top=(0.74, 0.82))

    # Wooden Backpack Rack holding 3 oversized glowing neon-green flasks (WEAKPOINT!)
    for side in (-1, 1):
        b.add_box((side * 0.48, 0.72, 3.44), (0.10, 0.10, 1.56), "AlchemistWood", rot_deg=(8, 0, 0))
    for z in (2.82, 3.36, 3.92):
        b.add_box((0, 0.76 + (z - 3.44) * 0.12, z), (1.06, 0.08, 0.10), "AlchemistWood", rot_deg=(8, 0, 0))
    b.add_box((0, 0.62, 2.74), (1.04, 0.50, 0.10), "AlchemistWood")
    # 3 big glowing bulbous glass flasks sitting prominently inside the wooden rack!
    for x, z, r in ((-0.30, 3.74, 0.26), (0.28, 3.82, 0.30), (0.0, 3.22, 0.28)):
        fc = Vector((x, 0.68, z))
        b.add_sphere(fc, r, "ToxicGlow", rings=6, segments=8)
        b.add_cylinder(fc + Vector((0, 0.02, r + 0.16)), 0.08, 0.10, 0.30, "ToxicGlow", segments=7)
        b.add_cylinder(fc + Vector((0, 0.02, r + 0.32)), 0.09, 0.08, 0.10, "AlchemistWood", segments=7)
    # Coiled hose looping from backpack flask down toward sprayer
    b.add_tube_path([(-0.46, 0.66, 3.10), (-0.78, 0.24, 2.54), (-0.86, -0.24, 2.16), (-0.76, -0.52, 2.02)],
                    0.065, "ForgedIron", segments=6)

    # Head: iconic wide-brimmed gothic plague-doctor hat, leather beak mask, glowing neon-green goggles!
    b.set_bone("Head")
    # Hood/mask base
    b.add_box((0, -0.02, 4.22), (0.72, 0.76, 0.72), "CloakBrown", taper_top=(0.82, 0.86))
    # Long curved plague doctor beak
    b.add_box((0, -0.62, 4.04), (0.22, 0.82, 0.24), "AlchemistWood", rot_deg=(24, 0, 0), taper_front=(0.14, 0.22))
    b.add_box((0, -0.44, 4.12), (0.28, 0.10, 0.26), "BrassSprayer", rot_deg=(24, 0, 0))
    # Bright glowing neon-green round plague goggles
    for side in (-1, 1):
        b.add_cylinder((side * 0.17, -0.42, 4.30), 0.14, 0.14, 0.09, "BrassSprayer", rot_deg=(90, 0, 0), segments=10)
        b.add_cylinder((side * 0.17, -0.47, 4.30), 0.105, 0.105, 0.05, "ToxicGlow", rot_deg=(90, 0, 0), segments=10)
    # Wide-brimmed tattered witch-hunter / plague-doctor hat!
    b.add_cylinder((0, -0.02, 4.54), 0.96, 0.92, 0.08, "PlagueCoat", rot_deg=(6, 0, 0), segments=10)
    b.add_cylinder((0, 0.02, 4.92), 0.44, 0.24, 0.72, "PlagueCoat", rot_deg=(12, 0, 0), segments=8)
    b.add_cylinder((0, 0.0, 4.62), 0.46, 0.46, 0.10, "AlchemistWood", rot_deg=(8, 0, 0), segments=8)

    # Arms: layered olive-brown sleeves + heavy leather alchemist gloves
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.00, 0, 3.56), (0.72, 0.80, 0.46), "PlagueCoat", rot_deg=(0, side * -18, 0), taper_top=(0.74, 0.82))
        b.add_box((side * 0.98, -0.02, 2.96), (0.36, 0.38, 0.68), "PlagueCoat")
        b.set_bone(fa)
        b.add_box((side * 1.02, -0.16, 2.34), (0.38, 0.40, 0.62), "AlchemistWood", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.04, -0.32, 1.96), (0.28, 0.30, 0.28), "CloakBrown")

    # Ornate Brass Chemical Sprayer with hanging green glass lantern (`Sprayer` bone)
    b.set_bone("Sprayer")
    s_base = Vector((-0.82, -0.48, 2.00))
    s_dir = Vector((0.66, -0.75, -0.02)).normalized()
    s_rot = tuple(math.degrees(a) for a in Vector((0, 0, 1)).rotation_difference(s_dir).to_euler())
    b.add_cylinder(s_base, 0.14, 0.18, 0.54, "AlchemistWood", rot_deg=s_rot, segments=8)
    b.add_cylinder(s_base + s_dir * 0.66, 0.13, 0.15, 0.98, "BrassSprayer", rot_deg=s_rot, segments=8)
    for dist in (0.36, 0.82, 1.12):
        b.add_cylinder(s_base + s_dir * dist, 0.19, 0.19, 0.08, "ForgedIron", rot_deg=s_rot, segments=8)
    # Flared brass spray bell nozzle + glowing toxic mouth
    b.add_cylinder(s_base + s_dir * 1.32, 0.16, 0.32, 0.34, "BrassSprayer", rot_deg=s_rot, segments=8)
    b.add_cylinder(s_base + s_dir * 1.50, 0.24, 0.24, 0.06, "ToxicGlow", rot_deg=s_rot, segments=8)
    # Hanging green glass lantern suspended beneath the brass sprayer barrel!
    lant = s_base + s_dir * 0.84 + Vector((0, 0, -0.34))
    b.add_box(lant, (0.22, 0.22, 0.30), "ToxicGlow")
    b.add_box(lant + Vector((0, 0, 0.18)), (0.28, 0.28, 0.08), "BrassSprayer")
    b.add_box(lant + Vector((0, 0, -0.18)), (0.26, 0.26, 0.07), "BrassSprayer")

    # Legs: leather boots and dark trousers flush at Z = 0
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.40, 0.44, 0.94), "DarkUndersuit")
        b.set_bone(sh)
        b.add_box((side * 0.46, 0, 0.66), (0.40, 0.44, 0.92), "CloakBrown", taper_bot=(0.84, 0.86))
        b.add_box((side * 0.46, -0.12, 0.16), (0.44, 0.78, 0.32), "ForgedIron", taper_front=(0.56, 0.66))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def sprayer_hold(rp=-26, rf=-38, lp=-34, lf=-46, sp=10):
    return {
        "UpperArm_R": (rp, 0, 14),
        "Forearm_R": (rf, 0, 0),
        "Sprayer": (0, 0, sp),
        "UpperArm_L": (lp, 0, -14),
        "Forearm_L": (lf, 0, 0),
    }


def legs(tl, sl, tr, sr):
    return {"Thigh_L": (tl, 0, 0), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 0), "Shin_R": (sr, 0, 0)}


def actions():
    hunch = dict(Spine=(10, 0, 0), Chest=(8, 0, 0), Head=(-6, 0, 0))
    idle_a = P(**hunch, **sprayer_hold(), **legs(-6, 10, -6, 10))
    idle_b = P(Root=((0, 0, 0), (0, 0, -0.05)), Spine=(12, 4, 0), Chest=(10, 0, 0), Head=(-8, -6, 4),
               **sprayer_hold(-30, -42, -38, -50, 8), **legs(-8, 14, -8, 14))

    def step(s):
        return P(Root=((0, s * 5, 0), (0, 0, -0.10)), Spine=(12, -s * 5, 0), Chest=(8, s * 4, 0), Head=(-8, 0, 0),
                 **sprayer_hold(-26 + s * 6, -38, -34 - s * 6, -46, 10 - s * 4), **legs(-s * 30, 14, s * 26, 34))

    # Bombardeo de Viales (lobbing 3 vials in arc)
    stance = legs(-28, 38, 20, 44)
    aim = P(Root=((0, 0, 0), (0, 0.04, -0.26)), Spine=(4, 12, 0), Chest=(-6, 10, 0), Head=(-12, -10, 0),
            UpperArm_R=(-62, 0, 22), Forearm_R=(-22, 0, 0), Sprayer=(0, 0, 22),
            UpperArm_L=(-106, 0, -24), Forearm_L=(-32, 0, 0), **stance)
    kick = P(Root=((0, -14, 0), (0, -0.12, -0.24)), Spine=(14, -12, 0), Chest=(8, -12, 0), Head=(-12, 12, 0),
             UpperArm_R=(-26, 0, 14), Forearm_R=(-34, 0, 0), Sprayer=(0, 0, 10),
             UpperArm_L=(-36, 0, 12), Forearm_L=(-12, 0, 0), **stance)

    # Rociada de Miasma (sweeping brass chemical sprayer left-to-right!)
    spray_l = P(Root=((0, -18, 0), (0, 0.0, -0.22)), Spine=(14, -14, 0), Chest=(8, -12, 0), Head=(-12, 14, 0),
                **sprayer_hold(-54, -34, -62, -40, 26), **stance)
    spray_r = P(Root=((0, 18, 0), (0, 0.0, -0.22)), Spine=(14, 14, 0), Chest=(8, 12, 0), Head=(-12, -14, 0),
                **sprayer_hold(-54, -34, -62, -40, 14), **stance)

    flinch = P(Root=((0, 0, 0), (0, 0.22, -0.06)), Spine=(-14, 0, 0), Chest=(-16, 0, 0), Head=(-18, 0, 0),
               **sprayer_hold(12, -32, 10, -34, -6), **legs(4, 10, 4, 10))
    sag = P(Root=((0, 0, 0), (0, 0.10, -0.70)), Spine=(24, 0, 0), Chest=(12, 0, 0), Head=(16, 0, 0),
            **sprayer_hold(-6, -12, -4, -16, 16), **legs(-60, 96, -54, 90))
    down = P(Root=((-84, -6, 0), (0, 1.40, -1.80)), Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-10, -10, 0),
             **sprayer_hold(-40, -10, -44, -16, 20), **legs(-24, 26, -12, 16))

    return [
        ("Idle_Artillero", [(1, idle_a), (25, idle_b), (49, idle_a)]),
        ("Walk_Artillero", [(1, step(1)), (15, step(-1)), (29, step(1))]),
        ("Mortar", [(1, idle_a), (12, aim), (17, aim), (21, kick), (34, idle_a)]),
        ("Spray_Artillero", [(1, idle_a), (10, spray_l), (22, spray_r), (34, spray_l), (44, idle_a)]),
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
            ("Spray_Artillero", 12, f"{BASE}_02_spray.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.4)),
            ("Mortar", 17, f"{BASE}_03_vials.png", (6.0, -9.0, 3.8), (0.0, -0.2, 2.4)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Spray_Artillero")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
