"""
Builds, rigs (13 bones), animates, renders and exports the Gothic Coloso (`grabber`): a towering
violet iron golem wrapped in chains, with a crowned T-visor helm, cathedral-arch pauldrons, twin
smokestacks on its back and massive rune-lit gauntlet fists.

Clips cover every server phase of the grabber: heavy walk, the grab (coil -> lunge -> clamp),
the crushing hold, the bull-rush windup (shoulder dropped) and the rush charge.

Bone conventions as in build_gothic_detonante.py.

Run via:
    blender --background --python blender/animations/build_gothic_coloso.py
"""

import math
import os
import sys

import bpy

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

BASE = "EnemyGothicColoso"
# Config.ENEMY_KINDS.grabber is 6.2 studs tall; ~1.25x like the other gothic rigs.
SCALE = 1.54

ACCENTS = [
    ("ColossusViolet", (104, 56, 160), 0.55, 0.42, (0, 0, 0), 0.0),
    ("ColossusDark", (50, 28, 82), 0.50, 0.55, (0, 0, 0), 0.0),
    ("ColossusLilac", (156, 108, 210), 0.70, 0.30, (0, 0, 0), 0.0),
    ("VioletGlow", (236, 96, 255), 0.0, 0.1, (232, 84, 255), 13.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.30), (0.0, 0.0, 2.60)),
    ("Spine", "Root", (0.0, 0.0, 2.32), (0.0, 0.0, 2.90)),
    ("Chest", "Spine", (0.0, 0.0, 2.90), (0.0, 0.0, 3.90)),
    ("Head", "Chest", (0.0, -0.12, 3.92), (0.0, -0.12, 4.60)),
    ("UpperArm_L", "Chest", (1.34, 0.0, 3.62), (1.40, -0.02, 2.82)),
    ("Forearm_L", "UpperArm_L", (1.40, -0.02, 2.82), (1.46, -0.16, 1.90)),
    ("UpperArm_R", "Chest", (-1.34, 0.0, 3.62), (-1.40, -0.02, 2.82)),
    ("Forearm_R", "UpperArm_R", (-1.40, -0.02, 2.82), (-1.46, -0.16, 1.90)),
    ("Thigh_L", "Root", (0.54, 0.0, 2.20), (0.56, 0.0, 1.20)),
    ("Shin_L", "Thigh_L", (0.56, 0.0, 1.20), (0.56, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.54, 0.0, 2.20), (-0.56, 0.0, 1.20)),
    ("Shin_R", "Thigh_R", (-0.56, 0.0, 1.20), (-0.56, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: iron belt, faulds and hanging chains.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.44), (1.30, 0.94, 0.62), "ColossusDark", taper_bot=(0.90, 0.92))
    b.add_box((0, 0, 2.20), (1.46, 1.02, 0.24), "ForgedIron")
    b.add_box((0, -0.52, 2.20), (0.36, 0.08, 0.30), "VioletGlow")
    for side in (-1, 1):
        b.add_box((side * 0.48, -0.36, 1.92), (0.52, 0.14, 0.56), "ColossusViolet", rot_deg=(-8, 0, side * -6), taper_bot=(0.82, 1.0))
        b.add_box((side * 0.72, 0.0, 1.94), (0.14, 0.70, 0.56), "ColossusViolet", rot_deg=(0, side * 8, 0), taper_bot=(1.0, 0.82))
    for x, z in ((-0.20, 1.40), (0.06, 1.24), (0.30, 1.52)):
        b.add_chain([(x, -0.56, 2.10), (x + 0.02, -0.60, z)], link_len=0.18, link_w=0.12, mat_name="IronHighlight")

    # Torso: barrel cuirass, gothic arch plate, X chains, smokestacks, spiked back.
    b.set_bone("Chest")
    b.add_box((0, 0, 3.36), (2.00, 1.30, 1.32), "ColossusViolet", taper_top=(1.10, 1.0), taper_bot=(0.70, 0.80))
    b.add_box((0, 0.60, 3.40), (1.80, 0.30, 1.20), "ColossusDark", taper_bot=(0.76, 0.86))
    b.add_box((0, -0.66, 3.42), (1.30, 0.16, 0.98), "ColossusDark", taper_bot=(0.70, 0.80))
    for side in (-1, 1):
        b.add_box((side * 0.30, -0.72, 3.38), (0.30, 0.06, 0.62), "ColossusViolet", taper_top=(0.30, 1.0))
        b.add_box((side * 0.30, -0.74, 3.30), (0.10, 0.04, 0.34), "VioletGlow")
    b.add_box((0, -0.74, 3.86), (1.40, 0.10, 0.10), "ColossusLilac")
    b.add_chain([(-0.96, -0.72, 3.92), (0.0, -0.86, 3.30), (0.86, -0.74, 2.72)], link_len=0.22, link_w=0.15, mat_name="IronHighlight")
    b.add_chain([(0.96, -0.72, 3.92), (0.0, -0.88, 3.30), (-0.86, -0.74, 2.72)], link_len=0.22, link_w=0.15, mat_name="IronHighlight")
    b.add_cylinder((0, -0.06, 3.98), 0.58, 0.50, 0.22, "ColossusDark", segments=8)
    for side in (-1, 1):
        b.add_cylinder((side * 0.58, 0.66, 4.18), 0.22, 0.26, 0.96, "ForgedIron", segments=8)
        b.add_cylinder((side * 0.58, 0.66, 4.66), 0.28, 0.28, 0.08, "ColossusDark", segments=8)
        b.add_cylinder((side * 0.58, 0.66, 4.70), 0.16, 0.16, 0.04, "VioletGlow", segments=8)
        for k in range(4):
            ang = k * 1.5708 + 0.785
            b.add_spike((side * 0.58 + 0.26 * math.cos(ang), 0.66 + 0.26 * math.sin(ang), 4.64),
                        (0, 0, 1), 0.20, 0.04, "IronHighlight", sides=4)
    for z in (3.10, 3.46, 3.82):
        b.add_spike((0, 0.76, z), (0, 1, 0.5), 0.36, 0.08, "IronHighlight", sides=4)

    # Head: small crowned helm with a burning T-visor.
    b.set_bone("Head")
    b.add_box((0, -0.12, 4.26), (0.66, 0.72, 0.72), "ColossusViolet", taper_top=(0.88, 0.90))
    b.add_box((0, -0.46, 4.22), (0.52, 0.06, 0.56), "ColossusDark")
    b.add_box((0, -0.50, 4.36), (0.46, 0.06, 0.11), "VioletGlow")
    b.add_box((0, -0.50, 4.18), (0.12, 0.06, 0.30), "VioletGlow")
    b.add_box((0, -0.12, 4.60), (0.72, 0.78, 0.08), "ColossusLilac")
    for x, y, h in ((0, -0.42, 0.42), (-0.28, -0.40, 0.30), (0.28, -0.40, 0.30), (-0.32, 0.14, 0.26), (0.32, 0.14, 0.26),
                    (0, 0.22, 0.30)):
        b.add_spike((x, y, 4.62), (x * 0.4, 0, 1), h, 0.07, "ColossusLilac", sides=4)

    # Arms: cathedral pauldrons and huge rune gauntlets.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.40, 0, 3.86), (1.02, 1.12, 0.74), "ColossusViolet", rot_deg=(0, side * -10, 0), taper_top=(0.78, 0.84))
        b.add_box((side * 1.42, 0, 3.50), (1.08, 1.18, 0.12), "ColossusLilac", rot_deg=(0, side * -10, 0))
        b.add_box((side * 1.36, 0, 4.22), (0.80, 0.94, 0.08), "ColossusLilac", rot_deg=(0, side * -10, 0))
        b.add_box((side * 1.90, 0, 3.82), (0.08, 0.60, 0.56), "ColossusLilac", taper_top=(1.0, 0.30))
        b.add_box((side * 1.93, 0, 3.80), (0.06, 0.44, 0.44), "ColossusDark", taper_top=(1.0, 0.30))
        b.add_box((side * 1.96, 0, 3.74), (0.04, 0.05, 0.26), "VioletGlow")
        b.add_box((side * 1.96, 0, 3.80), (0.04, 0.24, 0.05), "VioletGlow")
        for y, z, d, ln in ((-0.34, 4.20, (side * 0.5, -0.3, 0.9), 0.52), (0.0, 4.26, (side * 0.4, 0, 1), 0.60),
                            (0.34, 4.20, (side * 0.5, 0.3, 0.9), 0.52), (-0.40, 3.86, (side * 1, -0.2, 0.3), 0.40),
                            (0.40, 3.86, (side * 1, 0.2, 0.3), 0.40)):
            b.add_spike((side * 1.62, y, z), d, ln, 0.09, "IronHighlight", sides=4)
        b.add_box((side * 1.40, 0, 3.08), (0.66, 0.70, 0.86), "ColossusDark")

        b.set_bone(fa)
        b.add_box((side * 1.46, -0.08, 2.30), (1.02, 1.06, 1.02), "ColossusViolet", taper_top=(0.90, 0.92))
        b.add_box((side * 1.46, -0.08, 2.84), (1.08, 1.12, 0.12), "ColossusLilac")
        b.add_box((side * 1.98, -0.08, 2.30), (0.06, 0.70, 0.70), "ColossusDark")
        b.add_box((side * 2.01, -0.08, 2.30), (0.04, 0.06, 0.50), "VioletGlow")
        b.add_box((side * 2.01, -0.08, 2.42), (0.04, 0.34, 0.05), "VioletGlow")
        b.add_box((side * 2.01, -0.20, 2.16), (0.04, 0.05, 0.18), "VioletGlow", rot_deg=(30, 0, 0))
        b.add_box((side * 2.01, 0.04, 2.16), (0.04, 0.05, 0.18), "VioletGlow", rot_deg=(-30, 0, 0))
        b.add_box((side * 1.46, -0.62, 2.32), (0.66, 0.06, 0.64), "ColossusDark")
        b.add_box((side * 1.46, -0.65, 2.32), (0.06, 0.04, 0.44), "VioletGlow")
        b.add_box((side * 1.46, -0.65, 2.40), (0.30, 0.04, 0.05), "VioletGlow")
        b.add_box((side * 1.46, -0.08, 1.80), (1.06, 1.10, 0.10), "ColossusLilac")
        for k in range(5):
            ang = k * 1.2566
            d = (math.cos(ang) * side, math.sin(ang), 0.2)
            b.add_spike((side * 1.46 + math.cos(ang) * 0.50 * side, -0.08 + math.sin(ang) * 0.50, 2.78), d, 0.32, 0.07,
                        "IronHighlight", sides=4)
        b.add_box((side * 1.48, -0.20, 1.56), (0.86, 0.86, 0.58), "ColossusDark", taper_bot=(0.92, 0.88))
        for dx in (-0.27, -0.09, 0.09, 0.27):
            b.add_box((side * 1.48 + dx, -0.62, 1.58), (0.16, 0.10, 0.20), "ColossusLilac")
            b.add_spike((side * 1.48 + dx, -0.66, 1.58), (0, -1, -0.15), 0.22, 0.05, "IronHighlight", sides=4)

    # Legs: pillar greaves and broad iron sabatons, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.56, 0, 1.72), (0.82, 0.88, 1.06), "ColossusDark")
        b.add_box((side * 0.58, -0.38, 1.76), (0.76, 0.16, 0.82), "ColossusViolet", taper_bot=(0.86, 1.0))
        b.set_bone(sh)
        b.add_box((side * 0.56, -0.44, 1.18), (0.58, 0.28, 0.46), "ColossusLilac", taper_front=(0.70, 0.76))
        b.add_box((side * 0.56, 0, 0.62), (0.86, 0.94, 0.92), "ColossusViolet", taper_bot=(0.90, 0.92))
        b.add_box((side * 0.56, -0.48, 0.62), (0.20, 0.06, 0.78), "ColossusDark")
        b.add_box((side * 0.56, -0.16, 0.16), (0.94, 1.26, 0.32), "ColossusDark", taper_front=(0.72, 0.80))
        for dx in (-0.24, 0.0, 0.24):
            b.add_box((side * 0.56 + dx, -0.78, 0.12), (0.16, 0.16, 0.18), "ForgedIron", taper_front=(0.4, 0.6))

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
    hunch = dict(Spine=(8, 0, 0), Chest=(6, 0, 0), Head=(-10, 0, 0))
    idle_a = P(**hunch, **arms(-4, 12, -20), **legs(-6, 10, -6, 10))
    idle_b = P(Root=((0, 0, 0), (0, 0, -0.06)), Spine=(10, 0, 0), Chest=(10, 0, 0), Head=(-14, 0, 0),
               **arms(-6, 16, -26), **legs(-8, 14, -8, 14))

    def step(s):
        return P(Root=((0, 0, s * 4), (s * 0.08, 0, -0.13)), Spine=(10, s * 6, 0), Chest=(8, -s * 4, 0), Head=(-12, 0, 0),
                 **arms(s * 16, 14, -24, pitch_r=-s * 16), **legs(-s * 28, 12, s * 24, 30))

    def passing(s):
        return P(Root=((0, 0, 0), (0, 0, -0.01)), **hunch, **arms(0, 14, -22),
                 **legs(-6 if s > 0 else -30, 60 if s < 0 else 10, -30 if s > 0 else -6, 60 if s > 0 else 10))

    # The grab: coil wide and low, lunge with the arms driving forward, clamp them shut.
    coil = P(Root=((0, 0, 0), (0, 0.10, -0.32)), Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-18, 0, 0),
             **arms(30, 60, -40), **legs(-34, 44, 18, 34))
    lunge = P(Root=((0, 0, 0), (0, -0.50, -0.20)), Spine=(28, 0, 0), Chest=(14, 0, 0), Head=(-24, 0, 0),
              **arms(-82, 22, -24), **legs(-52, 30, 32, 22))
    clamp = P(Root=((0, 0, 0), (0, -0.46, -0.22)), Spine=(24, 0, 0), Chest=(12, 0, 0), Head=(-20, 0, 0),
              **arms(-70, -10, -74), **legs(-46, 34, 28, 26))

    def squeeze(k):
        return P(Root=((0, 0, 0), (0, -0.20, -0.04 - 0.04 * k)), Spine=(16, (k - 0.5) * 8, 0), Chest=(8 + 8 * k, 0, 0),
                 Head=(-12 - 10 * k, 0, 0), **arms(-62 - 6 * k, -12 - 6 * k, -96 - 10 * k), **legs(-20, 26, -20, 26))

    # The bull rush: drop the right shoulder low and scrape a foot, then charge.
    drop = P(Root=((0, 0, 0), (0, 0.06, -0.42)), Spine=(30, -14, 0), Chest=(16, -20, 0), Head=(-28, 14, 0),
             **arms(30, 22, -50, pitch_r=-34, out_r=30, fore_r=-64), **legs(-44, 52, 30, 30))

    def scrape(s):
        pose = dict(drop)
        pose["Thigh_R"] = (30 + s * 10, 0, 0)
        pose["Shin_R"] = (30 + s * 16, 0, 0)
        pose["Root"] = ((0, 0, s * 2), (0, 0.06, -0.42))
        return pose

    def charge(s):
        return P(Root=((0, 0, s * 4), (0, 0, -0.26 if s > 0 else -0.14)), Spine=(34, -12, 0), Chest=(14, -16, 0),
                 Head=(-30, 12, 0), **arms(26 if s > 0 else -10, 20, -40, pitch_r=-36, out_r=30, fore_r=-64),
                 **legs(-46 * s, 20 if s > 0 else 70, 46 * s, 70 if s > 0 else 20))

    flinch = P(Root=((0, 0, 0), (0, 0.24, -0.08)), Spine=(-12, 0, 0), Chest=(-14, 0, 0), Head=(-18, 0, 0),
               **arms(16, 24, -30), **legs(4, 10, 4, 10))
    kneel = P(Root=((0, 0, 0), (0, 0.10, -0.92)), Spine=(30, 0, 0), Chest=(14, 0, 0), Head=(10, 0, 0),
              **arms(-20, 20, -30), **legs(-80, 110, -76, 106))
    prone = P(Root=((74, -4, 0), (0, -1.40, -1.72)), Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-30, 10, 0),
              **arms(-150, 40, -10), **legs(-10, 18, -6, 10))

    return [
        ("Idle_Coloso", [(1, idle_a), (25, idle_b), (49, idle_a)]),
        ("Walk_Coloso", [(1, step(1)), (9, passing(1)), (17, step(-1)), (25, passing(-1)), (33, step(1))]),
        ("Grab", [(1, idle_a), (13, coil), (19, lunge), (23, clamp), (29, clamp)]),
        ("Hold", [(1, squeeze(0)), (7, squeeze(1)), (13, squeeze(0.2)), (19, squeeze(0.9)), (25, squeeze(0))]),
        ("Rush_Windup", [(1, idle_a), (10, drop), (13, scrape(1)), (16, scrape(-1)), (19, scrape(1)), (22, drop)]),
        ("Rush", [(1, charge(1)), (5, charge(-1)), (9, charge(1))]),
        ("Hitstun", [(1, idle_a), (4, flinch), (19, idle_a)]),
        ("Death_Coloso", [(1, idle_a), (14, kneel), (30, prone), (45, prone)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("ColosoRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Coloso", 1, f"{BASE}_01_hero.png", (-5.4, -10.8, 4.2), (0.0, 0.0, 2.6)),
            ("Grab", 23, f"{BASE}_02_grab.png", (-7.6, -8.0, 3.8), (0.0, -0.4, 2.4)),
            ("Rush_Windup", 10, f"{BASE}_03_rush_windup.png", (-8.6, -6.6, 3.6), (0.0, 0.0, 2.2)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Grab")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
