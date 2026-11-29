"""
Builds the remaining 3 Sentinel variants + standalone Battle-Axe + all 4 Ranged Hunter variants
in Blender 5.3 using `tactical_kit.py`:

  1. EnemyMeleeDual       (Centinela Doble Espada)
  2. EnemyMeleeAxe        (Centinela Hacha — all axe parts prefixed `Axe*`)
  3. EnemyBattleAxe       (Standalone thrown/embedded plasma battle-axe prop)
  4. EnemyMeleeMace       (Centinela Mazo Sísmico)
  5. EnemyRanged          (Cazador Rifle de Plasma)
  6. EnemyRangedShotgun   (Cazador Escopeta de Energía)
  7. EnemyRangedCarbine   (Cazador Cañón de Plasma)
  8. EnemyRangedMinigun   (Cazador Metralleta Rotativa)

Run via:
    blender --background --python blender/enemies/build_sentinels_and_hunters.py
"""

import math
import os
import sys
import bpy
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


# ---------------------------------------------------------------------------
# Weapon Builders
# ---------------------------------------------------------------------------
def add_cyber_sword(hilt_pb, body_pb, tip_pb, edge_pb, origin: Vector, rot_deg, glow_mat: str, blade_len: float = 2.05):
    """Builds a sculpted tactical cyber-sword along local -Y from `origin`."""
    p, r = local_xform(origin, rot_deg, (0, 0.06, 0), (90, 0, 0))
    hilt_pb.add_cylinder(p, 0.08, 0.088, 0.56, "UndersuitFabric", rot_deg=r, segments=8, bevel=0.008)
    p, r = local_xform(origin, rot_deg, (0, 0.39, 0), (90, 0, 0))
    hilt_pb.add_cylinder(p, 0.13, 0.10, 0.18, "SteelMedium", rot_deg=r, segments=8, bevel=0.012)
    p, r = local_xform(origin, rot_deg, (0, -0.25, 0))
    hilt_pb.add_box(p, (0.21, 0.21, 0.52), "ArmorDarkCrimson", rot_deg=r, bevel=0.02)
    p, r = local_xform(origin, rot_deg, (0, -0.33, 0.33), (-28, 0, 0))
    hilt_pb.add_box(p, (0.14, 0.18, 0.32), "SteelLight", rot_deg=r, bevel=0.014, taper_top=(0.7, 0.7))
    p, r = local_xform(origin, rot_deg, (0, -0.33, -0.33), (28, 0, 0))
    hilt_pb.add_box(p, (0.14, 0.18, 0.34), "SteelLight", rot_deg=r, bevel=0.014, taper_bot=(0.7, 0.7))

    y_end = -0.36 - blade_len
    spine_pts = [(-0.36, 0.17), (y_end, 0.13), (y_end + 0.06, 0.02), (-0.36, 0.03)]
    body_pb.add_polygon_extrude(spine_pts, 0.125, "YZ", origin, "ChassisGunmetal", rot_deg=rot_deg, bevel=0.01)
    for k in range(3):
        vy = -0.78 - k * (blade_len * 0.28)
        pv, rv = local_xform(origin, rot_deg, (0, vy, 0.15))
        body_pb.add_box(pv, (0.15, 0.14, 0.05), "SteelMedium", rot_deg=rv, bevel=0.005)

    body_pts = [(-0.36, 0.06), (y_end - 0.02, 0.04), (y_end - 0.10, -0.16), (-0.36, -0.19)]
    body_pb.add_polygon_extrude(body_pts, 0.088, "YZ", origin, "SteelLight", rot_deg=rot_deg, bevel=0.012)

    tip_pts = [(y_end + 0.02, 0.13), (y_end - 0.24, 0.07), (y_end - 0.62, -0.13), (y_end - 0.08, -0.16)]
    tip_pb.add_polygon_extrude(tip_pts, 0.078, "YZ", origin, "SteelLight", rot_deg=rot_deg, bevel=0.01)

    edge_pts = [(-0.36, -0.17), (y_end - 0.10, -0.14), (y_end - 0.61, -0.135), (y_end - 0.12, -0.24), (-0.36, -0.27)]
    edge_pb.add_polygon_extrude(edge_pts, 0.052, "YZ", origin, glow_mat, rot_deg=rot_deg, bevel=0.008)


def add_battle_axe_geometry(pb: PartBuilder, em: PartBuilder, origin: Vector, rot_deg, scale: float = 1.0):
    """
    Sculpted industrial plasma bearded battle-axe (shared between EnemyMeleeAxe & EnemyBattleAxe).
    Shaft extends along local Y (pommel +Y, axe head -Y), crescent blade sweeps toward -Z,
    rear armor-piercing war-pick spikes toward +Z.
    """
    s = scale
    # Cylindrical haft + pommel cap + pommel spike + grip bands
    p, r = local_xform(origin, rot_deg, (0, -0.15 * s, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.10 * s, 0.10 * s, 3.20 * s, "ChassisGunmetal", rot_deg=r, segments=10, bevel=0.008)
    p, r = local_xform(origin, rot_deg, (0, 1.48 * s, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.17 * s, 0.14 * s, 0.24 * s, "SteelMedium", rot_deg=r, segments=8, bevel=0.014)
    p, r = local_xform(origin, rot_deg, (0, 1.68 * s, 0))
    pb.add_box(p, (0.14 * s, 0.24 * s, 0.14 * s), "SteelLight", rot_deg=r, bevel=0.015, taper_back=(0.3, 0.3))
    p, r = local_xform(origin, rot_deg, (0, 0.72 * s, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.13 * s, 0.13 * s, 0.14 * s, "HazardYellow", rot_deg=r, segments=10, bevel=0.008)
    p, r = local_xform(origin, rot_deg, (0, -0.05 * s, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.13 * s, 0.13 * s, 0.14 * s, "SteelLight", rot_deg=r, segments=10, bevel=0.008)

    # Inlaid glowing plasma shaft conduit
    p, r = local_xform(origin, rot_deg, (0, -0.58 * s, 0))
    em.add_box(p, (0.22 * s, 1.55 * s, 0.065 * s), "EmissiveAxe", rot_deg=r, bevel=0.008)

    # Armored head socket collar + cheek plates + forward spear finial
    p, r = local_xform(origin, rot_deg, (0, -1.28 * s, -0.02 * s))
    pb.add_box(p, (0.34 * s, 0.76 * s, 0.44 * s), "ArmorDarkCrimson", rot_deg=r, bevel=0.025)
    p, r = local_xform(origin, rot_deg, (0, -1.28 * s, -0.10 * s), (45, 0, 0))
    pb.add_box(p, (0.40 * s, 0.42 * s, 0.30 * s), "SteelMedium", rot_deg=r, bevel=0.018)
    p, r = local_xform(origin, rot_deg, (0, -1.86 * s, 0))
    pb.add_box(p, (0.16 * s, 0.44 * s, 0.18 * s), "SteelLight", rot_deg=r, bevel=0.014, taper_front=(0.25, 0.25))

    # Sculpted bearded crescent battle-axe head (extruded sleek contour in YZ plane!)
    blade_pts = [
        (-0.96 * s, -0.22 * s),
        (-1.60 * s, -0.22 * s),
        (-2.14 * s, -0.78 * s),
        (-1.82 * s, -1.16 * s),
        (-1.28 * s, -1.24 * s),
        (-0.62 * s, -1.14 * s),
        (-0.36 * s, -0.72 * s),
        (-0.84 * s, -0.48 * s),
    ]
    pb.add_polygon_extrude(blade_pts, 0.14 * s, "YZ", origin, "SteelLight", rot_deg=rot_deg, bevel=0.018)
    # Dark crimson fuller inlay on axe face
    fuller_pts = [
        (-1.02 * s, -0.42 * s),
        (-1.54 * s, -0.42 * s),
        (-1.74 * s, -0.82 * s),
        (-1.28 * s, -0.88 * s),
        (-0.82 * s, -0.78 * s),
    ]
    pb.add_polygon_extrude(fuller_pts, 0.18 * s, "YZ", origin, "ArmorDarkCrimson", rot_deg=rot_deg, bevel=0.012)

    # Swept glowing orange plasma cutting arc tracing the full crescent edge!
    edge_pts = [
        (-2.14 * s, -0.78 * s),
        (-2.22 * s, -0.92 * s),
        (-1.86 * s, -1.30 * s),
        (-1.28 * s, -1.39 * s),
        (-0.56 * s, -1.28 * s),
        (-0.30 * s, -0.82 * s),
        (-0.40 * s, -0.74 * s),
        (-0.66 * s, -1.12 * s),
        (-1.28 * s, -1.22 * s),
        (-1.80 * s, -1.14 * s),
    ]
    em.add_polygon_extrude(edge_pts, 0.08 * s, "YZ", origin, "EmissiveAxe", rot_deg=rot_deg, bevel=0.01)

    # Rear curved armor-piercing war-pick + hazard collar
    p, r = local_xform(origin, rot_deg, (0, -1.24 * s, 0.28 * s))
    pb.add_box(p, (0.24 * s, 0.34 * s, 0.16 * s), "HazardYellow", rot_deg=r, bevel=0.014)
    pick_pts = [
        (-1.38 * s, 0.32 * s),
        (-1.10 * s, 0.32 * s),
        (-0.96 * s, 0.68 * s),
        (-0.74 * s, 0.96 * s),
        (-1.12 * s, 0.80 * s),
    ]
    pb.add_polygon_extrude(pick_pts, 0.12 * s, "YZ", origin, "SteelLight", rot_deg=rot_deg, bevel=0.012)


def add_seismic_mace_geometry(pb: PartBuilder, em: PartBuilder, origin: Vector, rot_deg, scale: float = 1.0, glow_mat="EmissiveMace", tip_mat="EmissiveMace"):
    """Heavy sculpted seismic crusher mace: banded haft + octagonal spiked head + molten core."""
    s = scale
    # Banded cylindrical shaft + pommel
    p, r = local_xform(origin, rot_deg, (0, -0.20 * s, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.11 * s, 0.11 * s, 3.10 * s, "ChassisGunmetal", rot_deg=r, segments=10, bevel=0.008)
    p, r = local_xform(origin, rot_deg, (0, 1.38 * s, 0), (90, 0, 0))
    pb.add_cylinder(p, 0.18 * s, 0.15 * s, 0.24 * s, "SteelMedium", rot_deg=r, segments=8, bevel=0.014)
    p, r = local_xform(origin, rot_deg, (0, -0.96 * s, 0), (0, 45, 0))
    pb.add_box(p, (0.48 * s, 0.26 * s, 0.48 * s), "ArmorDarkCrimson", rot_deg=r, bevel=0.02)

    # Octagonal heavy layered crusher head
    head_y = -1.62 * s
    p, r = local_xform(origin, rot_deg, (0, head_y, 0))
    pb.add_box(p, (0.94 * s, 1.18 * s, 0.94 * s), "SteelMedium", rot_deg=r, bevel=0.03)
    p, r = local_xform(origin, rot_deg, (0, head_y, 0), (0, 45, 0))
    pb.add_box(p, (0.94 * s, 1.18 * s, 0.94 * s), "ArmorDarkCrimson", rot_deg=r, bevel=0.03)

    # Rear & front hazard retention rings
    for dy in (0.42 * s, -0.42 * s):
        p, r = local_xform(origin, rot_deg, (0, head_y + dy, 0), (0, 45, 0))
        pb.add_box(p, (1.04 * s, 0.18 * s, 1.04 * s), "HazardYellow", rot_deg=r, bevel=0.015)

    # Glowing molten kinetic core ring
    p, r = local_xform(origin, rot_deg, (0, head_y, 0), (0, 22.5, 0))
    em.add_box(p, (1.10 * s, 0.26 * s, 1.10 * s), glow_mat, rot_deg=r, bevel=0.015)

    # 4 radial steel pyramid spikes
    for sp_idx in range(4):
        ang = sp_idx * 90.0
        rad_rot = (0, ang, 0)
        dx = math.sin(math.radians(ang)) * 0.72 * s
        dz = math.cos(math.radians(ang)) * 0.72 * s
        p, r = local_xform(origin, rot_deg, (dx, head_y, dz), rad_rot)
        pb.add_box(p, (0.24 * s, 0.24 * s, 0.44 * s), "SteelLight", rot_deg=r, bevel=0.014, taper_top=(0.25, 0.25))

    # Forward crown base + glowing seismic tip spike
    p, r = local_xform(origin, rot_deg, (0, head_y - 0.74 * s, 0), (0, 45, 0))
    pb.add_box(p, (0.42 * s, 0.28 * s, 0.42 * s), "SteelLight", rot_deg=r, bevel=0.018, taper_front=(0.6, 0.6))
    p, r = local_xform(origin, rot_deg, (0, head_y - 1.04 * s, 0), (0, 45, 0))
    em.add_box(p, (0.22 * s, 0.42 * s, 0.22 * s), tip_mat, rot_deg=r, bevel=0.012, taper_front=(0.2, 0.2))


# ---------------------------------------------------------------------------
# 1-4: SENTINELS (Dual, Axe, BattleAxe prop, Mace)
# ---------------------------------------------------------------------------
def build_sentinel_variant(model_name: str, weapon: str):
    reset_scene()
    col, body, groups = create_rig_hierarchy(model_name)
    all_meshes = []

    glow_map = {"dual": "EmissiveDual", "axe": "EmissiveAxe", "mace": "EmissiveMace"}
    blade_glow = glow_map[weapon]

    # Head
    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorCrimson", "ArmorDarkCrimson", "EmissiveVisor", style="assault", antenna=(weapon != "mace"))
    all_meshes += [hp.build_object(STD_PIVOTS["head"], groups["head"], col), he.build_object(STD_PIVOTS["head"], groups["head"], col)]

    # Torso
    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorCrimson", "ArmorDarkCrimson", "EmissiveVisor", chest_style="tactical", pack_style="thruster")
    all_meshes += [tp.build_object(STD_PIVOTS["torso"], groups["torso"], col), te.build_object(STD_PIVOTS["torso"], groups["torso"], col)]

    # Legs
    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        add_soldier_leg_base(lp, None, side, "ArmorCrimson", "ArmorDarkCrimson")
        all_meshes.append(lp.build_object(STD_PIVOTS[key], groups[key], col))

    # Left Arm
    la = PartBuilder("LeftArm_Mesh")
    l_hand = add_soldier_arm_base(
        la,
        side=+1,
        primary_mat="ArmorCrimson",
        dark_mat="ArmorDarkCrimson",
        accent_mat="HazardYellow",
        accent_mode="hazard",
        stance="combat",
        bracer=(weapon in ("axe", "mace")),
        bulk=1.05 if weapon == "mace" else 1.0,
    )
    all_meshes.append(la.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col))

    if weapon == "dual":
        lh = PartBuilder("LeftSword_Hilt")
        lb = PartBuilder("LeftBladeBody")
        lt = PartBuilder("LeftBladeTip")
        le = PartBuilder("LeftBladeEdge")
        add_cyber_sword(lh, lb, lt, le, l_hand, (8, 0, 8), blade_glow, blade_len=1.95)
        for p in (lh, lb, lt, le):
            all_meshes.append(p.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col))

    # Right Arm + Main Weapon
    ra = PartBuilder("RightArm_Mesh")
    r_hand = add_soldier_arm_base(
        ra,
        side=-1,
        primary_mat="ArmorCrimson",
        dark_mat="ArmorDarkCrimson",
        accent_mat="SteelLight",
        accent_mode="trim",
        stance="combat",
        bulk=1.08 if weapon in ("axe", "mace") else 1.0,
    )
    all_meshes.append(ra.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col))

    if weapon == "dual":
        rh = PartBuilder("Sword_Hilt")
        rb = PartBuilder("BladeBody")
        rt = PartBuilder("BladeTip")
        re = PartBuilder("BladeEdge")
        add_cyber_sword(rh, rb, rt, re, r_hand, (8, 0, -8), blade_glow, blade_len=1.95)
        for p in (rh, rb, rt, re):
            all_meshes.append(p.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col))
    elif weapon == "axe":
        # CRITICAL: All axe parts start with `Axe` so EnemyAnimator hides them on `AxeThrown`!
        ax_m = PartBuilder("Axe_Mesh")
        ax_e = PartBuilder("Axe_Emissive")
        add_battle_axe_geometry(ax_m, ax_e, r_hand + Vector((0.0, -0.55, 0.0)), (10, 0, -6), scale=0.95)
        all_meshes += [
            ax_m.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col),
            ax_e.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col),
        ]
    elif weapon == "mace":
        mc_m = PartBuilder("Mace_Mesh")
        mc_e = PartBuilder("Mace_Emissive")
        add_seismic_mace_geometry(mc_m, mc_e, r_hand + Vector((0.0, -0.55, 0.0)), (10, 0, -5), scale=0.95, glow_mat=blade_glow, tip_mat=blade_glow)
        all_meshes += [
            mc_m.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col),
            mc_e.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col),
        ]

    finalize_and_export(model_name, all_meshes)


def build_standalone_battle_axe():
    """Builds `EnemyBattleAxe` (standalone thrown/dropped battle-axe prop)."""
    reset_scene()
    scene = bpy.context.scene
    col = bpy.data.collections.new("EnemyBattleAxe")
    scene.collection.children.link(col)

    pivot = bpy.data.objects.new("Pivot", None)
    pivot.empty_display_type = "ARROWS"
    pivot.empty_display_size = 0.25
    col.objects.link(pivot)
    pivot.location = Vector((0.0, 0.0, 1.5))

    ax_m = PartBuilder("Axe_Mesh")
    ax_e = PartBuilder("Axe_Emissive")
    add_battle_axe_geometry(ax_m, ax_e, Vector((0.0, 0.0, 1.5)), (0, 0, 0), scale=1.0)
    meshes = [
        ax_m.build_object(Vector((0.0, 0.0, 1.5)), pivot, col),
        ax_e.build_object(Vector((0.0, 0.0, 1.5)), pivot, col),
    ]
    finalize_and_export("EnemyBattleAxe", meshes, render_scale=0.65, center_z=1.3)


# ---------------------------------------------------------------------------
# 5-8: RANGED HUNTERS (Rifle, Shotgun, Plasma Carbine, Rotary Minigun)
# ---------------------------------------------------------------------------
def add_hunter_weapon(gun_pb: PartBuilder, em_pb: PartBuilder, hand_pos: Vector, weapon: str, glow_mat: str):
    """Builds sculpted sci-fi energy firearms extending forward along -Y from right hand."""
    g_orig = hand_pos + Vector((0.06, -0.05, 0.02))
    g_rot = (0, 0, -4)

    if weapon == "rifle":
        # Precision plasma rail-rifle with stock, angled mag, cylindrical barrel, sniper scope & rail
        p, r = local_xform(g_orig, g_rot, (0, 0.42, -0.04))
        gun_pb.add_box(p, (0.20, 0.72, 0.30), "ChassisGunmetal", rot_deg=r, bevel=0.02, taper_back=(0.8, 0.78))
        p, r = local_xform(g_orig, g_rot, (0, -0.62, 0.02))
        gun_pb.add_box(p, (0.28, 1.65, 0.34), "SteelMedium", rot_deg=r, bevel=0.024)
        p, r = local_xform(g_orig, g_rot, (0, -0.60, -0.34), (-16, 0, 0))
        gun_pb.add_box(p, (0.16, 0.26, 0.48), "ArmorDarkBlue", rot_deg=r, bevel=0.015)
        p, r = local_xform(g_orig, g_rot, (0, -2.02, 0.06), (90, 0, 0))
        gun_pb.add_cylinder(p, 0.085, 0.095, 1.55, "ChassisGunmetal", rot_deg=r, segments=10, bevel=0.008)
        p, r = local_xform(g_orig, g_rot, (0, -1.35, 0.18))
        em_pb.add_box(p, (0.09, 2.35, 0.09), glow_mat, rot_deg=r, bevel=0.008)
        # Sniper optic scope + glowing objective lens
        p, r = local_xform(g_orig, g_rot, (0, -0.52, 0.34), (90, 0, 0))
        gun_pb.add_cylinder(p, 0.11, 0.10, 0.88, "ArmorDarkBlue", rot_deg=r, segments=10, bevel=0.01)
        p, r = local_xform(g_orig, g_rot, (0, -0.98, 0.34), (90, 0, 0))
        em_pb.add_cylinder(p, 0.09, 0.09, 0.08, glow_mat, rot_deg=r, segments=10, bevel=0.005)
        # Muzzle brake & glowing tip
        p, r = local_xform(g_orig, g_rot, (0, -2.84, 0.06))
        em_pb.add_box(p, (0.20, 0.22, 0.20), glow_mat, rot_deg=r, bevel=0.014)

    elif weapon == "shotgun":
        # Twin-barrel energy scattergun with heavy stock, top rail, glowing cyan pump & wide choke
        p, r = local_xform(g_orig, g_rot, (0, 0.38, -0.06))
        gun_pb.add_box(p, (0.28, 0.72, 0.34), "ChassisGunmetal", rot_deg=r, bevel=0.022)
        p, r = local_xform(g_orig, g_rot, (0, -0.58, 0.0))
        gun_pb.add_box(p, (0.44, 1.48, 0.38), "SteelMedium", rot_deg=r, bevel=0.026)
        p, r = local_xform(g_orig, g_rot, (0, -0.62, 0.23))
        gun_pb.add_box(p, (0.22, 1.24, 0.11), "ArmorDarkBlue", rot_deg=r, bevel=0.014)
        for bx in (-0.12, 0.12):
            p, r = local_xform(g_orig, g_rot, (bx, -1.66, 0.08), (90, 0, 0))
            gun_pb.add_cylinder(p, 0.10, 0.10, 1.15, "ChassisGunmetal", rot_deg=r, segments=10, bevel=0.008)
        p, r = local_xform(g_orig, g_rot, (0, -1.24, -0.14))
        em_pb.add_box(p, (0.48, 0.78, 0.18), glow_mat, rot_deg=r, bevel=0.014)
        p, r = local_xform(g_orig, g_rot, (0, -2.26, 0.08))
        gun_pb.add_box(p, (0.52, 0.22, 0.26), "ArmorDarkBlue", rot_deg=r, bevel=0.018)
        p, r = local_xform(g_orig, g_rot, (0, -2.40, 0.08))
        em_pb.add_box(p, (0.44, 0.12, 0.15), glow_mat, rot_deg=r, bevel=0.01)

    elif weapon == "plasma":
        # Heavy plasma cannon: contoured body, 3 cooling fins, glowing core, accelerator shroud & muzzle orb
        p, r = local_xform(g_orig, g_rot, (0, -0.64, 0.0))
        gun_pb.add_box(p, (0.54, 1.72, 0.56), "ArmorDarkBlue", rot_deg=r, bevel=0.032)
        p, r = local_xform(g_orig, g_rot, (0, -0.72, 0.04))
        em_pb.add_box(p, (0.62, 1.05, 0.24), glow_mat, rot_deg=r, bevel=0.014)
        for idx in range(3):
            p, r = local_xform(g_orig, g_rot, (0, -0.32 - idx * 0.34, 0.04))
            gun_pb.add_box(p, (0.70, 0.12, 0.42), "SteelMedium", rot_deg=r, bevel=0.012)
        p, r = local_xform(g_orig, g_rot, (0, -1.78, 0.02), (90, 0, 0))
        gun_pb.add_cylinder(p, 0.22, 0.26, 0.82, "SteelLight", rot_deg=r, segments=10, bevel=0.014)
        p, _ = local_xform(g_orig, g_rot, (0, -2.28, 0.02))
        em_pb.add_sphere(p, 0.22, glow_mat)

    elif weapon == "minigun":
        # Heavy 4-barrel rotary minigun: armored housing, carry handle, yellow ammo drum, clamp rings & muzzle cage
        m_orig = hand_pos + Vector((0.02, -0.10, -0.10))
        p, r = local_xform(m_orig, g_rot, (0, -0.58, 0.0))
        gun_pb.add_box(p, (0.56, 1.48, 0.54), "ChassisGunmetal", rot_deg=r, bevel=0.03)
        # Top carry handle
        p, r = local_xform(m_orig, g_rot, (0, -0.56, 0.40))
        gun_pb.add_box(p, (0.12, 0.88, 0.10), "SteelMedium", rot_deg=r, bevel=0.012)
        for dy in (-0.16, -0.96):
            p, r = local_xform(m_orig, g_rot, (0, dy, 0.30))
            gun_pb.add_box(p, (0.12, 0.12, 0.18), "SteelMedium", rot_deg=r, bevel=0.01)
        # Side yellow cylindrical ammo drum (-X side of receiver)
        p, r = local_xform(m_orig, g_rot, (-0.38, -0.52, -0.22), (90, 0, 0))
        gun_pb.add_cylinder(p, 0.34, 0.34, 0.58, "HazardYellow", rot_deg=r, segments=12, bevel=0.016)
        # 4 cylindrical rotary barrels
        for bx, bz in [(-0.12, 0.12), (0.12, 0.12), (-0.12, -0.12), (0.12, -0.12)]:
            p, r = local_xform(m_orig, g_rot, (bx, -2.06, bz), (90, 0, 0))
            gun_pb.add_cylinder(p, 0.068, 0.068, 1.85, "SteelLight", rot_deg=r, segments=8, bevel=0.005)
        # Dual blue barrel clamp rings
        for cy in (-1.75, -2.55):
            p, r = local_xform(m_orig, g_rot, (0, cy, 0), (90, 0, 0))
            gun_pb.add_cylinder(p, 0.25, 0.25, 0.20, "ArmorDarkBlue", rot_deg=r, segments=10, bevel=0.012)
        # Glowing amber muzzle flash cage
        p, r = local_xform(m_orig, g_rot, (0, -3.02, 0), (90, 0, 0))
        em_pb.add_cylinder(p, 0.21, 0.21, 0.16, glow_mat, rot_deg=r, segments=10, bevel=0.01)


def build_ranged_variant(model_name: str, weapon: str):
    reset_scene()
    scale = Vector((0.98, 0.98, 1.00)) if weapon == "minigun" else Vector((0.90, 0.90, 1.00))
    col, body, groups = create_rig_hierarchy(model_name, scale_vec=scale)
    all_meshes = []

    glow_mat = "EmissiveAmber" if weapon == "minigun" else ("EmissiveCyanSoft" if weapon == "plasma" else "EmissiveCyan")

    # Head (recon sniper helmet with antenna)
    hp = PartBuilder("Head_Helmet")
    he = PartBuilder("Head_Visor")
    add_soldier_head_base(hp, he, "ArmorBlue", "ArmorDarkBlue", glow_mat, style="recon", antenna=True)
    all_meshes += [
        hp.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
        he.build_object(STD_PIVOTS["head"], groups["head"], col, scale),
    ]

    # Torso (sleek cobalt recon vest + energy capacitor backpack)
    tp = PartBuilder("Torso_Armor")
    te = PartBuilder("Torso_Emissive")
    add_soldier_torso_base(tp, te, "ArmorBlue", "ArmorDarkBlue", glow_mat, chest_style="tactical", pack_style="capacitor")
    all_meshes += [
        tp.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
        te.build_object(STD_PIVOTS["torso"], groups["torso"], col, scale),
    ]

    # Legs
    for sname, side, key in [("LeftLeg", +1, "leftLeg"), ("RightLeg", -1, "rightLeg")]:
        lp = PartBuilder(f"{sname}_Mesh")
        add_soldier_leg_base(lp, None, side, "ArmorBlue", "ArmorDarkBlue")
        all_meshes.append(lp.build_object(STD_PIVOTS[key], groups[key], col, scale))

    # Left Support Arm (braced inward toward weapon foregrip)
    la = PartBuilder("LeftArm_Mesh")
    add_soldier_arm_base(
        la,
        side=+1,
        primary_mat="ArmorBlue",
        dark_mat="ArmorDarkBlue",
        accent_mat="HazardYellow" if weapon == "minigun" else "SteelLight",
        accent_mode="hazard" if weapon == "minigun" else "trim",
        stance="aim_left",
        bulk=1.08 if weapon == "minigun" else 0.92,
    )
    all_meshes.append(la.build_object(STD_PIVOTS["leftArm"], groups["leftArm"], col, scale))

    # Right Firing Arm + Energy Firearm
    ra = PartBuilder("RightArm_Mesh")
    r_hand = add_soldier_arm_base(
        ra,
        side=-1,
        primary_mat="ArmorBlue",
        dark_mat="ArmorDarkBlue",
        accent_mat="SteelLight",
        accent_mode="trim",
        stance="aim_right",
        bulk=1.08 if weapon == "minigun" else 0.92,
    )
    all_meshes.append(ra.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale))

    gun_pb = PartBuilder("Weapon_Mesh")
    gun_em = PartBuilder("Weapon_Emissive")
    add_hunter_weapon(gun_pb, gun_em, r_hand, weapon, glow_mat)
    all_meshes += [
        gun_pb.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
        gun_em.build_object(STD_PIVOTS["rightArm"], groups["rightArm"], col, scale),
    ]

    finalize_and_export(model_name, all_meshes)


def main():
    build_sentinel_variant("EnemyMeleeDual", "dual")
    build_sentinel_variant("EnemyMeleeAxe", "axe")
    build_standalone_battle_axe()
    build_sentinel_variant("EnemyMeleeMace", "mace")
    build_ranged_variant("EnemyRanged", "rifle")
    build_ranged_variant("EnemyRangedShotgun", "shotgun")
    build_ranged_variant("EnemyRangedCarbine", "plasma")
    build_ranged_variant("EnemyRangedMinigun", "minigun")


if __name__ == "__main__":
    main()
