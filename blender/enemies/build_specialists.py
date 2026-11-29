"""
Builds the 4 Specialist Enemy Archetypes in Blender 5.3 using `tactical_kit.py`:

  1. EnemyArea      (Artillero — 5.2 studs, olive-slate tactical soldier + twin dorsal mortars)
  2. EnemyContact   (Voltaico — 4.8 studs, indigo electro-sprinter + twin Tesla coils + arc prongs)
  3. EnemyExploder  (Detonante — 4.0 studs, compact orange demo-runner + chest C4 + back TNT bundle)
  4. EnemyGrabber   (Coloso — 6.2 studs, hulking muscular purple juggernaut + mutagen tanks + claws)

Run via:
    blender --background --python blender/enemies/build_specialists.py
"""

import math
import os
import sys
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from tactical_kit import (
    PartBuilder,
    STD_PIVOTS,
    reset_scene,
    create_rig_hierarchy,
    add_soldier_head_base,
    add_soldier_torso_base,
    add_soldier_leg_base,
    add_soldier_arm_base,
    add_tactical_pauldron,
    local_xform,
    finalize_and_export,
)


# ---------------------------------------------------------------------------
# 1. ARTILLERO (EnemyArea — 5.2 studs)
# ---------------------------------------------------------------------------
def build_enemy_area():
    reset_scene()
    scale = Vector((1.04, 1.04, 1.04))
    col, body, groups = create_rig_hierarchy("EnemyArea", scale_vec=scale)
    all_meshes = []

    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorOlive", "ArmorDarkOlive", "EmissiveAmber", style="artillery", antenna=True)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorOlive", "ArmorDarkOlive", "EmissiveLime", chest_style="tactical", pack_style="mortar", hazard_belt=True)
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        add_soldier_leg_base(lp, None, side, "ArmorOlive", "ArmorDarkOlive", knee_mat="ArmorOlive")
        all_meshes.append(lp.build_object(STD_PIVOTS[key], groups[key], col, scale))

    # Left Arm: Tactical Holographic Mortar Targeting Gauntlet
    la = PartBuilder("LeftArm_Mesh")
    le = PartBuilder("LeftArm_Emissive")
    l_hand = add_soldier_arm_base(la, +1, "ArmorOlive", "ArmorDarkOlive", accent_mat="HazardYellow", accent_mode="hazard", stance="combat", bracer=True)
    la.add_box(l_hand + Vector((0.02, -0.14, 0.14)), (0.38, 0.48, 0.08), "ChassisGunmetal", rot_deg=(12, 0, -10), bevel=0.012)
    le.add_box(l_hand + Vector((0.02, -0.14, 0.20)), (0.30, 0.38, 0.05), "EmissiveLime", rot_deg=(12, 0, -10), bevel=0.008)
    all_meshes += [
        la.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale),
        le.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale),
    ]

    # Right Arm: Mortar Targeting Stabilizer Pod
    ra = PartBuilder("RightArm_Mesh")
    re = PartBuilder("RightArm_Emissive")
    r_hand = add_soldier_arm_base(ra, -1, "ArmorOlive", "ArmorDarkOlive", accent_mat="SteelLight", accent_mode="trim", stance="combat")
    ra.add_box(r_hand + Vector((0.0, -0.34, 0.02)), (0.34, 0.84, 0.34), "SteelMedium", bevel=0.024)
    ra.add_box(r_hand + Vector((0.0, -0.34, 0.22)), (0.20, 0.56, 0.09), "ArmorDarkOlive", bevel=0.012)
    re.add_cylinder(r_hand + Vector((0.0, -0.80, 0.02)), 0.12, 0.12, 0.14, "EmissiveAmber", rot_deg=(90, 0, 0), segments=10, bevel=0.008)
    all_meshes += [
        ra.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
        re.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
    ]

    finalize_and_export("EnemyArea", all_meshes, render_scale=1.06, center_z=2.65)


# ---------------------------------------------------------------------------
# 2. VOLTAICO (EnemyContact — 4.8 studs)
# ---------------------------------------------------------------------------
def build_enemy_contact():
    reset_scene()
    scale = Vector((0.96, 0.96, 0.96))
    col, body, groups = create_rig_hierarchy("EnemyContact", scale_vec=scale)
    all_meshes = []

    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorIndigo", "ArmorDarkIndigo", "EmissiveVoltYellow", style="electro", antenna=False)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorIndigo", "ArmorDarkIndigo", "EmissiveCyan", chest_style="orb_core", pack_style="tesla")
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        le = PartBuilder(f"{sname}_Emissive")
        add_soldier_leg_base(lp, le, side, "ArmorIndigo", "ArmorDarkIndigo", shin_glow_mat="EmissiveCyan")
        all_meshes += [
            lp.build_object(STD_PIVOTS[key], groups[key], col, scale),
            le.build_object(STD_PIVOTS[key], groups[key], col, scale),
        ]

    # Twin Arms with Forearm Tesla Arc Discharge Prongs
    for sname, side, key in [("LeftArm", +1, "leftArm"), ("RightArm", -1, "rightArm")]:
        ap = PartBuilder(f"{sname}_Mesh")
        ae = PartBuilder(f"{sname}_Emissive")
        hand = add_soldier_arm_base(ap, side, "ArmorIndigo", "ArmorDarkIndigo", accent_mat="Copper", accent_mode="trim", stance="combat", bulk=0.95)
        # Copper emitter cuff + twin glowing electric arc prongs extending forward (-Y)
        ap.add_cylinder(hand + Vector((0, -0.05, 0)), 0.17, 0.17, 0.24, "Copper", rot_deg=(90, 0, 0), segments=8, bevel=0.01)
        ae.add_box(hand + Vector((0, -0.62, 0.11)), (0.09, 1.05, 0.09), "EmissiveCyan", bevel=0.008, taper_front=(0.45, 0.45))
        ae.add_box(hand + Vector((0, -0.54, -0.11)), (0.08, 0.88, 0.08), "EmissiveVoltYellow", bevel=0.008, taper_front=(0.45, 0.45))
        all_meshes += [
            ap.build_object(STD_PIVOTS[key], groups[key], col, scale),
            ae.build_object(STD_PIVOTS[key], groups[key], col, scale),
        ]

    finalize_and_export("EnemyContact", all_meshes, render_scale=1.0, center_z=2.45)


# ---------------------------------------------------------------------------
# 3. DETONANTE (EnemyExploder — 4.0 studs)
# ---------------------------------------------------------------------------
def build_enemy_exploder():
    reset_scene()
    # Compact fast runner (~4.05 studs tall to top of beacon)
    scale = Vector((0.86, 0.86, 0.80))
    col, body, groups = create_rig_hierarchy("EnemyExploder", scale_vec=scale)
    all_meshes = []

    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorOrange", "ArmorDarkOrange", "EmissiveAmber", style="exploder", antenna=False)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorOrange", "ArmorDarkOrange", "EmissiveAmber", chest_style="c4_satchel", pack_style="tnt_bundle")
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        add_soldier_leg_base(lp, None, side, "ArmorOrange", "ArmorDarkOrange")
        all_meshes.append(lp.build_object(STD_PIVOTS[key], groups[key], col, scale))

    for sname, side, key in [("LeftArm", +1, "leftArm"), ("RightArm", -1, "rightArm")]:
        ap = PartBuilder(f"{sname}_Mesh")
        hand = add_soldier_arm_base(ap, side, "ArmorOrange", "ArmorDarkOrange", accent_mat="HazardYellow", accent_mode="hazard", stance="sprint", bulk=0.90)
        # Small glowing detonator switch clutched in right hand (-X)
        if side == -1:
            ae = PartBuilder("RightArm_Emissive")
            ap.add_box(hand + Vector((0, -0.06, 0.04)), (0.14, 0.14, 0.24), "StrapDark", bevel=0.012)
            ae.add_sphere(hand + Vector((0, -0.06, 0.19)), 0.07, "EmissiveRedAlert")
            all_meshes.append(ae.build_object(STD_PIVOTS[key], groups[key], col, scale))
        all_meshes.append(ap.build_object(STD_PIVOTS[key], groups[key], col, scale))

    finalize_and_export("EnemyExploder", all_meshes, render_scale=0.86, center_z=2.0)


# ---------------------------------------------------------------------------
# 4. COLOSO (EnemyGrabber — 6.2 studs hulking tactical bio-juggernaut!)
# ---------------------------------------------------------------------------
def build_enemy_grabber():
    reset_scene()
    # Wide, towering juggernaut (~6.2 studs tall, heavy muscular armored silhouette)
    scale = Vector((1.34, 1.28, 1.24))
    col, body, groups = create_rig_hierarchy("EnemyGrabber", scale_vec=scale)
    all_meshes = []

    # Low-set armored juggernaut helmet with heavy jaw guard & angry magenta visor
    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorPurple", "ArmorDarkPurple", "EmissiveMagenta", style="containment", antenna=False)
    # Extra heavy steel juggernaut chin/jaw plate
    hp.add_box((0, -0.49, 4.10), (0.48, 0.24, 0.24), "SteelMedium", rot_deg=(12, 0, 0), bevel=0.025, taper_bot=(0.82, 0.85))
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    # Hulking muscular armored torso with bulging traps, glowing chest vein & twin mutagen canisters
    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorPurple", "ArmorDarkPurple", "EmissiveMagenta", chest_style="tactical", pack_style="none")
    # Bulging armored trapezius ridge framing the head
    tp.add_box((0, 0.08, 3.86), (1.36, 0.72, 0.36), "ArmorPurple", rot_deg=(-12, 0, 0), bevel=0.04, taper_top=(0.74, 0.78))
    # Glowing vertical mutagen chest vein
    te.add_box((0, -0.58, 3.22), (0.14, 0.08, 0.62), "EmissiveMagenta", rot_deg=(-8, 0, 0), bevel=0.012)
    # Twin dorsal glowing magenta mutagen tanks with steel end caps
    for side in (-1, 1):
        tp.add_box((side * 0.34, 0.50, 3.32), (0.38, 0.36, 0.86), "GrabberDark", bevel=0.025)
        te.add_cylinder((side * 0.34, 0.72, 3.36), 0.20, 0.20, 0.94, "EmissiveMagenta", segments=10, bevel=0.012)
        for zc in (2.88, 3.84):
            tp.add_cylinder((side * 0.34, 0.72, zc), 0.23, 0.23, 0.14, "SteelMedium", segments=10, bevel=0.01)
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    # Heavy juggernaut legs
    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        add_soldier_leg_base(lp, None, side, "ArmorDarkPurple", "GrabberDark", knee_mat="ArmorPurple")
        all_meshes.append(lp.build_object(STD_PIVOTS[key], groups[key], col, scale))

    # Colossal muscular arms + oversized armored grappling forearms & glowing magenta claws!
    for sname, side, key in [("LeftArm", +1, "leftArm"), ("RightArm", -1, "rightArm")]:
        ap = PartBuilder(f"{sname}_Mesh")
        ae = PartBuilder(f"{sname}_Emissive")
        ap.add_sphere((side * 0.96, 0.0, 3.52), 0.32, "ArmorPurple")
        add_tactical_pauldron(ap, side, "ArmorPurple", "ArmorDarkPurple", accent_mat="SteelMedium", accent_mode="trim", bulk=1.22)
        # Massive sculpted upper arm & forearm reaching forward to grab
        ap.add_loft(
            [
                (side * 1.04, 0.00, 3.50, 0.30, 0.30),
                (side * 1.20, -0.10, 3.06, 0.28, 0.29),
                (side * 1.24, -0.26, 2.66, 0.25, 0.25),
            ],
            "ArmorDarkPurple",
            segments=10,
            squircle=0.18,
        )
        ap.add_box((side * 1.28, -0.10, 2.62), (0.34, 0.30, 0.30), "GrabberDark", rot_deg=(24, 0, 0), bevel=0.03)
        # Oversized armored crushing forearm gauntlet
        ap.add_box((side * 1.22, -0.78, 2.52), (0.48, 0.96, 0.48), "GrabberDark", rot_deg=(-10, 0, side * 8), bevel=0.04, taper_back=(0.82, 0.82))
        ap.add_box((side * 1.26, -0.76, 2.74), (0.30, 0.72, 0.14), "ArmorPurple", rot_deg=(-10, 0, side * 8), bevel=0.02)
        # 3 Glowing magenta articulated grapple claws curling slightly inward!
        claw_orig = Vector((side * 1.12, -1.32, 2.48))
        claw_rot = (0, 0, side * 24)
        for z_off in (-0.14, 0.0, 0.14):
            p, r = local_xform(claw_orig, claw_rot, (0, -0.24, z_off))
            ae.add_box(p, (0.14, 0.56, 0.10), "EmissiveMagenta", rot_deg=r, bevel=0.012, taper_front=(0.35, 0.45))
        # Opposable thumb claw on inner side
        p, r = local_xform(claw_orig, (0, 0, side * 42), (side * -0.18, -0.12, -0.06))
        ae.add_box(p, (0.12, 0.42, 0.10), "EmissiveMagenta", rot_deg=r, bevel=0.012, taper_front=(0.35, 0.45))

        all_meshes += [
            ap.build_object(STD_PIVOTS[key], groups[key], col, scale),
            ae.build_object(STD_PIVOTS[key], groups[key], col, scale),
        ]

    finalize_and_export("EnemyGrabber", all_meshes, render_scale=1.32, center_z=3.1)


def main():
    build_enemy_area()
    build_enemy_contact()
    build_enemy_exploder()
    build_enemy_grabber()


if __name__ == "__main__":
    main()
