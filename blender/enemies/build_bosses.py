"""
Builds all 4 Bosses of The Complex in Blender 5.3 using `tactical_kit.py`:

  1. BossOh        (OH — TITÁN DEL SECTOR, 11.0 studs, crimson dreadnought + Titanic Seismic Maul)
  2. BossMy        (MY — FILO DEL SECTOR, 9.0 studs, agile violet photonic assassin + wings + twin blades)
  3. BossGon       (GON — NÚCLEO DE CONTENCIÓN, 10.2 studs, emerald containment colossus + gravity cannons)
  4. BossOhMyGon   (OHMYGON — FUSIÓN DEL COMPLEJO, 12.2 studs, fused final boss combining Oh + My + Gon)

Run via:
    blender --background --python blender/enemies/build_bosses.py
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
    local_xform,
    finalize_and_export,
)
from build_sentinels_and_hunters import add_seismic_mace_geometry


def add_photonic_scythe_blade(pb: PartBuilder, em: PartBuilder, origin: Vector, rot_deg, glow_mat: str, length: float = 2.65):
    """Oversized sleek forearm photonic energy blade for Boss My & Boss OhMyGon."""
    # Forearm emitter mount housing
    p, r = local_xform(origin, rot_deg, (0, -0.12, 0.04))
    pb.add_box(p, (0.28, 0.56, 0.34), "ChassisGunmetal", rot_deg=r, bevel=0.022)
    p, r = local_xform(origin, rot_deg, (0, -0.34, 0.08))
    pb.add_box(p, (0.20, 0.32, 0.24), "SteelLight", rot_deg=r, bevel=0.015)

    # Slept metallic spine + long razor-sharp glowing photonic scythe edge
    y_end = -0.32 - length
    spine_pts = [(-0.28, 0.16), (y_end * 0.84, 0.12), (y_end * 0.96, -0.04), (-0.28, 0.0)]
    pb.add_polygon_extrude(spine_pts, 0.11, "YZ", origin, "SteelLight", rot_deg=rot_deg, bevel=0.012)

    edge_pts = [
        (-0.26, 0.02),
        (y_end * 0.88, -0.02),
        (y_end - 0.38, -0.18),
        (y_end * 0.72, -0.30),
        (-0.26, -0.22),
    ]
    em.add_polygon_extrude(edge_pts, 0.065, "YZ", origin, glow_mat, rot_deg=rot_deg, bevel=0.01)


def add_gravity_cannon(pb: PartBuilder, em: PartBuilder, origin: Vector, rot_deg):
    """Heavy forearm gravity & containment emitter cannon for Boss Gon."""
    p, r = local_xform(origin, rot_deg, (0, -0.68, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.30, 0.34, 1.48, "ArmorDarkEmerald", rot_deg=r, segments=10, bevel=0.018)
    p, r = local_xform(origin, rot_deg, (0, -0.52, 0))
    pb.add_box(p, (0.58, 0.82, 0.52), "ArmorEmerald", rot_deg=r, bevel=0.028)
    p, r = local_xform(origin, rot_deg, (0, -1.16, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.36, 0.36, 0.16, "HazardYellow", rot_deg=r, segments=10, bevel=0.012)
    p, r = local_xform(origin, rot_deg, (0, -1.44, 0), (90, 0, 0))
    em.add_cylinder(p, 0.34, 0.34, 0.18, "EmissiveLime", rot_deg=r, segments=10, bevel=0.012)
    p, _ = local_xform(origin, rot_deg, (0, -1.52, 0))
    em.add_sphere(p, 0.22, "EmissiveEmerald")


# ---------------------------------------------------------------------------
# 1. BOSS OH — TITÁN DEL SECTOR (~11.0 studs)
# ---------------------------------------------------------------------------
def build_boss_oh():
    reset_scene()
    scale = Vector((2.24, 2.18, 2.20))
    col, body, groups = create_rig_hierarchy("BossOh", scale_vec=scale)
    all_meshes = []

    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "BossCrimson", "ChassisGunmetal", "EmissiveReactorHot", style="dreadnought", antenna=False)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "BossCrimson", "ChassisGunmetal", "EmissiveVisor", chest_style="reactor_titan", pack_style="exhaust_stacks", hazard_belt=True)
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        add_soldier_leg_base(lp, None, side, "BossCrimson", "ChassisGunmetal", knee_mat="HazardYellow")
        all_meshes.append(lp.build_object(STD_PIVOTS[key], groups[key], col, scale))

    # Left Arm: Colossal Crushing Siege Gauntlet with Glowing Knuckles
    la = PartBuilder("LeftArm_Mesh")
    le = PartBuilder("LeftArm_Emissive")
    l_hand = add_soldier_arm_base(la, +1, "BossCrimson", "ChassisGunmetal", accent_mat="HazardYellow", accent_mode="hazard", stance="combat", bracer=True, bulk=1.18)
    la.add_box(l_hand + Vector((0.0, -0.14, 0.0)), (0.46, 0.62, 0.46), "SteelMedium", rot_deg=(-8, 0, 0), bevel=0.035)
    le.add_box(l_hand + Vector((0.0, -0.46, -0.02)), (0.38, 0.14, 0.20), "EmissiveVisor", bevel=0.015)
    all_meshes += [
        la.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale),
        le.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale),
    ]

    # Right Arm: Titanic Seismic Maul
    ra = PartBuilder("RightArm_Mesh")
    r_hand = add_soldier_arm_base(ra, -1, "BossCrimson", "ChassisGunmetal", accent_mat="HazardYellow", accent_mode="hazard", stance="combat", bulk=1.18)
    all_meshes.append(ra.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale))

    maul_m = PartBuilder("Maul_Mesh")
    maul_e = PartBuilder("Maul_Emissive")
    add_seismic_mace_geometry(
        maul_m,
        maul_e,
        r_hand + Vector((0.0, -0.58, 0.0)),
        (8, 0, -4),
        scale=1.08,
        glow_mat="EmissiveVisor",
        tip_mat="EmissiveReactorHot",
    )
    all_meshes += [
        maul_m.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
        maul_e.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
    ]

    finalize_and_export("BossOh", all_meshes, render_scale=2.25, center_z=5.4)


# ---------------------------------------------------------------------------
# 2. BOSS MY — FILO DEL SECTOR (~9.0 studs)
# ---------------------------------------------------------------------------
def build_boss_my():
    reset_scene()
    scale = Vector((1.70, 1.70, 1.80))
    col, body, groups = create_rig_hierarchy("BossMy", scale_vec=scale)
    all_meshes = []

    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorViolet", "ArmorDarkViolet", "EmissiveCyan", style="assassin", antenna=False)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorViolet", "ArmorDarkViolet", "EmissiveCyan", chest_style="tactical", pack_style="photonic_wings")
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        le = PartBuilder(f"{sname}_Emissive")
        add_soldier_leg_base(lp, le, side, "ArmorViolet", "ArmorDarkViolet", shin_glow_mat="EmissiveCyan" if side > 0 else "EmissiveMagenta")
        all_meshes += [
            lp.build_object(STD_PIVOTS[key], groups[key], col, scale),
            le.build_object(STD_PIVOTS[key], groups[key], col, scale),
        ]

    # Twin Oversized Forearm Photonic Scythe-Blades (Cyan left, Magenta right)
    for sname, side, key, glow in [("LeftArm", +1, "leftArm", "EmissiveCyan"), ("RightArm", -1, "rightArm", "EmissiveMagenta")]:
        ap = PartBuilder(f"{sname}_Mesh")
        hand = add_soldier_arm_base(ap, side, "ArmorViolet", "ArmorDarkViolet", accent_mat="SteelLight", accent_mode="trim", stance="combat", bulk=0.96)
        all_meshes.append(ap.build_object(STD_PIVOTS[key], groups[key], col, scale))

        bp = PartBuilder(f"{sname}_BladeMesh")
        be = PartBuilder(f"{sname}_BladeEmissive")
        add_photonic_scythe_blade(bp, be, hand, (6, 0, side * 6), glow, length=2.65)
        all_meshes += [
            bp.build_object(STD_PIVOTS[key], groups[key], col, scale),
            be.build_object(STD_PIVOTS[key], groups[key], col, scale),
        ]

    finalize_and_export("BossMy", all_meshes, render_scale=2.05, center_z=4.6)


# ---------------------------------------------------------------------------
# 3. BOSS GON — NÚCLEO DE CONTENCIÓN (~10.2 studs)
# ---------------------------------------------------------------------------
def build_boss_gon():
    reset_scene()
    scale = Vector((2.10, 2.08, 2.04))
    col, body, groups = create_rig_hierarchy("BossGon", scale_vec=scale)
    all_meshes = []

    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorEmerald", "ArmorDarkEmerald", "EmissiveEmerald", style="containment", antenna=False)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorEmerald", "ArmorDarkEmerald", "EmissiveEmerald", chest_style="gravity_ring", pack_style="containment_pylons", hazard_belt=True)
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        add_soldier_leg_base(lp, None, side, "ArmorEmerald", "ArmorDarkEmerald", knee_mat="HazardYellow")
        all_meshes.append(lp.build_object(STD_PIVOTS[key], groups[key], col, scale))

    # Twin Heavy Forearm Gravity Emitter Cannons
    for sname, side, key in [("LeftArm", +1, "leftArm"), ("RightArm", -1, "rightArm")]:
        ap = PartBuilder(f"{sname}_Mesh")
        hand = add_soldier_arm_base(ap, side, "ArmorEmerald", "ArmorDarkEmerald", accent_mat="HazardYellow", accent_mode="hazard", stance="combat", bulk=1.15)
        all_meshes.append(ap.build_object(STD_PIVOTS[key], groups[key], col, scale))

        cp = PartBuilder(f"{sname}_CannonMesh")
        ce = PartBuilder(f"{sname}_CannonEmissive")
        add_gravity_cannon(cp, ce, hand + Vector((0, 0.15, 0)), (0, 0, side * 4))
        all_meshes += [
            cp.build_object(STD_PIVOTS[key], groups[key], col, scale),
            ce.build_object(STD_PIVOTS[key], groups[key], col, scale),
        ]

    finalize_and_export("BossGon", all_meshes, render_scale=2.20, center_z=5.2)


# ---------------------------------------------------------------------------
# 4. BOSS OHMYGON — FUSIÓN DEL COMPLEJO (~12.2 studs)
# ---------------------------------------------------------------------------
def build_boss_ohmygon():
    reset_scene()
    scale = Vector((2.38, 2.34, 2.40))
    col, body, groups = create_rig_hierarchy("BossOhMyGon", scale_vec=scale)
    all_meshes = []

    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "BossCrimson", "ChassisGunmetal", "EmissiveRedAlert", style="triad", antenna=False)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "BossCrimson", "ChassisGunmetal", "EmissiveGold", chest_style="tri_core", pack_style="fusion_back", hazard_belt=False)
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        le = PartBuilder(f"{sname}_Emissive")
        add_soldier_leg_base(lp, le, side, "BossCrimson", "ChassisGunmetal", knee_glow_mat="EmissiveGold")
        all_meshes += [
            lp.build_object(STD_PIVOTS[key], groups[key], col, scale),
            le.build_object(STD_PIVOTS[key], groups[key], col, scale),
        ]

    # Left Arm (My): Violet Pauldron + Oversized Cyan Photonic Energy Blade
    la = PartBuilder("LeftArm_Mesh")
    l_hand = add_soldier_arm_base(la, +1, "ArmorViolet", "ArmorDarkViolet", accent_mat="SteelLight", accent_mode="trim", stance="combat", bulk=1.12)
    all_meshes.append(la.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale))

    lb_m = PartBuilder("LeftFusionBlade_Mesh")
    lb_e = PartBuilder("LeftFusionBlade_Emissive")
    add_photonic_scythe_blade(lb_m, lb_e, l_hand, (6, 0, 6), "EmissiveCyan", length=2.70)
    all_meshes += [
        lb_m.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale),
        lb_e.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale),
    ]

    # Right Arm (Oh): Crimson Pauldron + Titanic Fusion Seismic Maul
    ra = PartBuilder("RightArm_Mesh")
    r_hand = add_soldier_arm_base(ra, -1, "BossCrimson", "ChassisGunmetal", accent_mat="HazardYellow", accent_mode="hazard", stance="combat", bulk=1.18)
    all_meshes.append(ra.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale))

    rm_m = PartBuilder("FusionMaul_Mesh")
    rm_e = PartBuilder("FusionMaul_Emissive")
    add_seismic_mace_geometry(
        rm_m,
        rm_e,
        r_hand + Vector((0.0, -0.58, 0.0)),
        (8, 0, -4),
        scale=1.10,
        glow_mat="EmissiveGold",
        tip_mat="EmissiveRedAlert",
    )
    all_meshes += [
        rm_m.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
        rm_e.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
    ]

    finalize_and_export("BossOhMyGon", all_meshes, render_scale=2.70, center_z=6.2)


def main():
    build_boss_oh()
    build_boss_my()
    build_boss_gon()
    build_boss_ohmygon()


if __name__ == "__main__":
    main()
