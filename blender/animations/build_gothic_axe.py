"""
Builds, rigs (14 bones), animates (6 detailed 30 FPS actions), renders, and exports
the Gothic-Cyberpunk Heavy Executioner Axe (`EnemyGothicAxe`) from Reference Image 3.

Outputs in `blender/animations/`:
  - `EnemyGothicAxe_Detailed.blend`
  - `EnemyGothicAxe_Detailed.fbx`
  - `EnemyGothicAxe_Roblox.glb` (1 single MeshPart with embedded PBR palette textures!)
  - `renders/EnemyGothicAxe_{01_hero,02_cleave_impact,03_axe_throw}.png`
"""

import math
import os
import sys
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_rig_lib import (
    GothicMeshBuilder,
    bake_actions,
    build_armature,
    carry_clearance,
    export_all_formats,
    local_xform,
    render_showcase_poses,
    reset_scene,
)

SCALE = 1.32  # Towering heavy executioner matching 1.3x Gothic Sentinel & Mace!


def build_axe_executioner():
    reset_scene()
    col = bpy.data.collections.new("EnemyGothicAxe")
    bpy.context.scene.collection.children.link(col)

    b = GothicMeshBuilder("EnemyGothicAxe")

    # =========================================================================
    # 1. SPINE (Heavy belt, gothic buckle, spiked hip tassets, dark loincloth)
    # =========================================================================
    b.set_bone("Spine")
    b.add_box((0, 0.0, 2.38), (1.20, 0.80, 0.48), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0.0, 2.40), (1.28, 0.86, 0.22), "ForgedIron")
    b.add_box((0, -0.44, 2.40), (0.34, 0.14, 0.30), "IronHighlight", taper_bot=(0.60, 0.78))
    b.add_spike((0, -0.44, 2.54), (0, -0.2, 1), 0.16, 0.08, "IronHighlight", sides=4)

    # Dark tattered executioner loincloth (front & back)
    b.add_box((0, -0.40, 1.56), (0.50, 0.08, 1.48), "CloakDark", rot_deg=(-4, 0, 0), taper_bot=(0.82, 0.90))
    b.add_spike((-0.14, -0.44, 0.88), (-0.04, -0.05, -1), 0.38, 0.10, "CloakDark", sides=3)
    b.add_spike((0.14, -0.44, 0.92), (0.04, -0.05, -1), 0.32, 0.09, "CloakBrown", sides=3)
    b.add_box((0, 0.40, 1.62), (0.58, 0.08, 1.36), "CloakDark", rot_deg=(6, 0, 0), taper_bot=(0.84, 0.90))

    # Spiked crimson hip tassets
    for side in (-1, 1):
        b.add_box((side * 0.62, -0.18, 1.98), (0.36, 0.50, 0.64), "GothicCrimson", rot_deg=(0, side * 14, side * -12), taper_bot=(0.94, 0.90))
        b.add_box((side * 0.64, -0.20, 2.00), (0.38, 0.52, 0.08), "ForgedIron", rot_deg=(0, side * 14, side * -12))
        b.add_spike((side * 0.76, -0.16, 1.84), (side * 0.9, -0.15, 0.25), 0.30, 0.065, "IronHighlight", sides=4)
        b.add_spike((side * 0.74, -0.18, 2.16), (side * 0.9, -0.15, 0.30), 0.26, 0.06, "IronHighlight", sides=4)

    # =========================================================================
    # 2. CHEST (Armored gothic rib-cuirass + twin dorsal exhaust chimneys & chains!)
    # =========================================================================
    b.set_bone("Chest")
    b.add_box((0, 0.02, 3.22), (1.52, 0.98, 1.24), "DarkUndersuit", taper_top=(1.12, 1.04), taper_bot=(0.78, 0.82))
    # Heavy sculpted gothic crimson rib-plate breastplate (matches Reference Image 3!)
    b.add_box((0, -0.40, 3.30), (1.36, 0.30, 1.00), "GothicCrimson", taper_top=(1.08, 0.88), taper_bot=(0.74, 0.84))
    b.add_box((0, -0.53, 3.30), (0.20, 0.14, 0.96), "ForgedIron", taper_bot=(0.68, 0.80))
    for i, z_rib in enumerate((2.90, 3.16, 3.42, 3.66)):
        w_rib = 0.88 + i * 0.14
        for side in (-1, 1):
            b.add_box(
                (side * w_rib * 0.34, -0.50, z_rib),
                (w_rib * 0.54, 0.12, 0.10),
                "IronHighlight" if i % 2 == 0 else "GothicBloodDark",
                rot_deg=(0, side * -14, side * 12),
            )
    # Armored back carapace
    b.add_box((0, 0.44, 3.28), (1.34, 0.28, 1.08), "GothicBloodDark", taper_top=(1.10, 0.90), taper_bot=(0.76, 0.84))
    # Heavy armored neck collar / gorget
    b.add_cylinder((0, -0.02, 3.92), 0.62, 0.56, 0.30, "ForgedIron", segments=8)

    # SIGNATURE TWIN DORSAL INDUSTRIAL EXHAUST / CHIMNEY PIPES + CHAINS (Reference Image 3!)
    for side, pipe_h, tilt_y in ((-1, 1.48, -16), (1, 1.72, 14)):
        p_base = Vector((side * 0.54, 0.42, 3.74))
        p_mid, r_pipe = local_xform(p_base, (12, tilt_y, 0), (0, 0, pipe_h * 0.5))
        b.add_cylinder(p_mid, 0.15, 0.13, pipe_h, "ForgedIron", rot_deg=r_pipe, segments=6)
        p_cap, r_cap = local_xform(p_base, (12, tilt_y, 0), (0, 0, pipe_h))
        b.add_cylinder(p_cap, 0.18, 0.16, 0.16, "IronHighlight", rot_deg=r_cap, segments=6)
        # Glowing furnace ember vent inside top of exhaust pipe
        p_em, _ = local_xform(p_base, (12, tilt_y, 0), (0, 0, pipe_h + 0.04))
        b.add_cylinder(p_em, 0.10, 0.09, 0.08, "EmissiveRed", rot_deg=r_cap, segments=6)
    # Secondary back spear-fin spike next to left exhaust (matches Reference Image 3 silhouette!)
    b.add_spike((0.36, 0.46, 3.96), (0.08, 0.14, 0.98), 1.38, 0.11, "IronHighlight", sides=4)
    # Chains draped from dorsal exhausts to shoulders
    b.add_chain([(-0.62, 0.48, 4.42), (-0.98, 0.24, 4.02), (-1.18, 0.04, 3.84)], link_len=0.13, link_w=0.075, mat_name="ForgedIron")
    b.add_chain([(0.64, 0.48, 4.54), (1.02, 0.24, 4.06), (1.22, 0.04, 3.84)], link_len=0.13, link_w=0.075, mat_name="ForgedIron")

    # Rear short chained war-banner tail (`Cloak_Tail` bone for secondary animation!)
    b.set_bone("Cloak_Tail")
    b.add_box((0, 0.62, 2.86), (0.90, 0.09, 1.56), "CloakDark", rot_deg=(10, 0, 0), taper_top=(0.82, 1.0), taper_bot=(1.08, 1.0))

    # =========================================================================
    # 3. HEAD (Crowned Dark-Iron Helm + vertical grill + glowing red visor slit!)
    # =========================================================================
    b.set_bone("Head")
    # Faceted dark-iron medieval executioner helm
    b.add_box((0, -0.02, 4.40), (0.74, 0.80, 0.84), "ForgedIron", taper_top=(0.88, 0.88), taper_front=(0.84, 0.90))
    # Angular armored brow visor hood
    b.add_box((0, -0.34, 4.56), (0.78, 0.30, 0.22), "IronHighlight", rot_deg=(10, 0, 0), taper_front=(0.74, 0.80))
    # Blazing crimson horizontal cyber-visor eye slit!
    b.add_box((0, -0.43, 4.44), (0.58, 0.12, 0.09), "EmissiveHotCore", taper_front=(0.88, 0.85))
    b.add_box((0, -0.45, 4.44), (0.48, 0.08, 0.055), "FurnaceGold")
    # Vertical iron faceplate grill bars under the glowing slit
    b.add_box((0, -0.38, 4.18), (0.58, 0.18, 0.36), "DarkUndersuit", taper_bot=(0.82, 0.84))
    for gx in (-0.18, -0.06, 0.06, 0.18):
        b.add_box((gx, -0.45, 4.18), (0.055, 0.08, 0.38), "IronHighlight")
    # 5-pronged dark iron Gothic Crown spikes on top of the helm!
    b.add_spike((0, -0.26, 4.78), (0, -0.18, 0.98), 0.56, 0.095, "ForgedIron", sides=4)
    for side in (-1, 1):
        b.add_spike((side * 0.22, -0.20, 4.76), (side * 0.28, -0.10, 0.95), 0.52, 0.085, "IronHighlight", sides=4)
        b.add_spike((side * 0.34, 0.04, 4.72), (side * 0.45, 0.16, 0.88), 0.46, 0.08, "ForgedIron", sides=4)

    # =========================================================================
    # 4. ARMS (Massive jagged multi-spiked crimson pauldrons + spiked gauntlets)
    # =========================================================================
    for side, u_bone, f_bone in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(u_bone)
        # Towering layered crimson spiked pauldrons (3 tiers!)
        b.add_box((side * 1.16, -0.02, 3.68), (0.82, 0.96, 0.58), "GothicCrimson", rot_deg=(0, side * -22, 0), taper_top=(0.82, 0.86))
        b.add_box((side * 1.24, -0.02, 3.30), (0.72, 0.84, 0.38), "GothicBloodDark", rot_deg=(0, side * -16, 0))
        b.add_box((side * 1.18, -0.02, 3.70), (0.84, 0.98, 0.10), "ForgedIron", rot_deg=(0, side * -22, 0))
        # Fierce radial iron/crimson spikes bursting out of both pauldrons!
        b.add_spike((side * 1.12, -0.02, 3.92), (side * 0.55, 0.05, 0.85), 0.78, 0.10, "IronHighlight", sides=4)
        b.add_spike((side * 1.44, -0.04, 3.72), (side * 0.86, 0.0, 0.48), 0.66, 0.09, "GothicCrimson", sides=4)
        b.add_spike((side * 1.48, -0.04, 3.36), (side * 0.94, 0.0, 0.18), 0.52, 0.08, "IronHighlight", sides=4)
        b.add_spike((side * 1.28, -0.34, 3.66), (side * 0.65, -0.60, 0.46), 0.44, 0.075, "ForgedIron", sides=4)
        # Armored chainmail/iron upper arm
        b.add_box((side * 1.12, -0.02, 2.86), (0.42, 0.44, 0.62), "DarkUndersuit")

        b.set_bone(f_bone)
        # Heavy spiked crimson vambrace + clawed gauntlet
        b.add_box((side * 1.12, -0.14, 2.34), (0.44, 0.48, 0.68), "GothicCrimson", rot_deg=(16, 0, side * -4), taper_bot=(0.84, 0.86))
        b.add_box((side * 1.14, -0.14, 2.48), (0.46, 0.50, 0.10), "IronHighlight", rot_deg=(16, 0, side * -4))
        for z_fs in (2.22, 2.46):
            b.add_spike((side * 1.32, -0.10, z_fs), (side * 0.90, 0.18, 0.34), 0.40, 0.065, "IronHighlight", sides=4)
        b.add_box((side * 1.10, -0.34, 1.94), (0.34, 0.38, 0.32), "DarkUndersuit")
        b.add_box((side * 1.10, -0.40, 1.96), (0.36, 0.16, 0.24), "ForgedIron")

    # =========================================================================
    # 5. ENORMOUS GOTHIC CATHEDRAL BATTLE-AXE (`Axe` bone, child of `Forearm_R`)
    # =========================================================================
    b.set_bone("Axe")
    a_o = Vector((-1.10, -0.46, 1.94))
    a_rot = (22.0, 14.0, -16.0)  # Local -Y points forward-down into ready cleave stance!

    # Long reinforced iron battle-axe haft + spiked pommel
    p, r = local_xform(a_o, a_rot, (0, 0.66, 0))
    b.add_box(p, (0.14, 1.38, 0.15), "DarkUndersuit", rot_deg=r)
    p, r = local_xform(a_o, a_rot, (0, -1.04, 0))
    b.add_box(p, (0.16, 2.08, 0.17), "ForgedIron", rot_deg=r)
    p, r = local_xform(a_o, a_rot, (0, 1.44, 0))
    b.add_box(p, (0.22, 0.30, 0.22), "IronHighlight", rot_deg=r, taper_back=(0.20, 0.20))
    for y_c in (0.96, 0.26, -0.42, -1.16, -1.78):
        p, r = local_xform(a_o, a_rot, (0, y_c, 0))
        b.add_box(p, (0.22, 0.12, 0.23), "IronHighlight", rot_deg=r)

    # Top thrusting cathedral spear-spike!
    p, r = local_xform(a_o, a_rot, (0, -2.54, 0))
    b.add_box(p, (0.16, 0.96, 0.28), "IronHighlight", rot_deg=r, taper_front=(0.10, 0.08))
    p, r = local_xform(a_o, a_rot, (0, -2.38, 0))
    b.add_box(p, (0.19, 0.44, 0.10), "EmissiveHotCore", rot_deg=r, taper_front=(0.25, 0.25))

    # Central heavy gothic axe socket hub
    p, r = local_xform(a_o, a_rot, (0, -1.94, 0))
    b.add_box(p, (0.28, 0.72, 0.44), "ForgedIron", rot_deg=r)

    # MASSIVE BEARDED CRESCENT GOTHIC AXE BLADE (extends in local -Z downward, glowing serrated edge!)
    # Upper & lower sweeping gothic blade body
    p, r = local_xform(a_o, a_rot, (0, -1.92, -0.58))
    b.add_box(p, (0.13, 1.24, 0.92), "GothicCrimson", rot_deg=r, taper_top=(0.90, 0.56), taper_bot=(0.85, 1.38))
    # Cathedral gothic window arch tracery ribs embossed on both sides of the axe blade!
    for y_arch in (-1.64, -1.92, -2.20):
        p, r = local_xform(a_o, a_rot, (0, y_arch, -0.56))
        b.add_box(p, (0.19, 0.09, 0.72), "ForgedIron", rot_deg=r)
    p, r = local_xform(a_o, a_rot, (0, -1.92, -0.84))
    b.add_box(p, (0.18, 1.32, 0.12), "ForgedIron", rot_deg=r)
    # Curved top & bottom crescent horns flaring out past the blade body
    p, r = local_xform(a_o, a_rot, (0, -2.56, -0.88), (-32, 0, 0))
    b.add_box(p, (0.11, 0.58, 0.46), "GothicCrimson", rot_deg=r, taper_front=(0.25, 0.25))
    p, r = local_xform(a_o, a_rot, (0, -1.26, -0.90), (34, 0, 0))
    b.add_box(p, (0.11, 0.64, 0.48), "GothicCrimson", rot_deg=r, taper_back=(0.22, 0.22))

    # BLAZING MOLTEN-CRIMSON SERRATED CUTTING EDGE along the entire crescent sweep!
    p, r = local_xform(a_o, a_rot, (0, -1.92, -1.08))
    b.add_box(p, (0.10, 1.62, 0.24), "EmissiveHotCore", rot_deg=r, taper_bot=(0.25, 0.92))
    for y_s in (-2.50, -2.22, -1.92, -1.62, -1.34):
        sp_b, _ = local_xform(a_o, a_rot, (0, y_s, -1.14))
        sp_t, _ = local_xform(a_o, a_rot, (0, y_s, -1.38))
        b.add_spike(sp_b, sp_t - sp_b, 0.24, 0.075, "FurnaceGold", sides=4)

    # Rear counterweight executioner beak-spike on opposite side of axe head (+Z)!
    p, r = local_xform(a_o, a_rot, (0, -1.94, 0.56), (12, 0, 0))
    b.add_box(p, (0.14, 0.44, 0.72), "ForgedIron", rot_deg=r, taper_top=(0.22, 0.20))
    p, r = local_xform(a_o, a_rot, (0, -1.94, 0.58), (12, 0, 0))
    b.add_box(p, (0.17, 0.14, 0.46), "EmissiveRed", rot_deg=r, taper_top=(0.25, 0.25))

    # Heavy iron chains wrapped from axe blade back to shaft (matches Reference Image 3!)
    p_c0, _ = local_xform(a_o, a_rot, (0.12, -1.78, -0.58))
    p_c1, _ = local_xform(a_o, a_rot, (0.14, -1.16, -0.30))
    p_c2, _ = local_xform(a_o, a_rot, (0.08, -0.64, -0.06))
    b.add_chain([p_c0, p_c1, p_c2], link_len=0.13, link_w=0.075, mat_name="IronHighlight")

    # =========================================================================
    # 6. LEGS (Heavy spiked crimson thigh cuisses, horned knees, boots)
    # =========================================================================
    for side, t_bone, s_bone in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(t_bone)
        b.add_box((side * 0.50, 0.0, 1.72), (0.48, 0.52, 0.94), "DarkUndersuit")
        b.add_box((side * 0.52, -0.08, 1.74), (0.52, 0.40, 0.82), "GothicCrimson", taper_bot=(0.88, 0.90))
        b.add_box((side * 0.72, -0.02, 1.74), (0.12, 0.42, 0.74), "ForgedIron")

        b.set_bone(s_bone)
        # Horned dark-iron & crimson knee guard
        b.add_box((side * 0.52, -0.24, 1.24), (0.42, 0.28, 0.38), "ForgedIron", taper_front=(0.72, 0.76))
        b.add_spike((side * 0.52, -0.30, 1.34), (side * 0.14, -0.70, 0.70), 0.34, 0.07, "IronHighlight", sides=4)
        # Flared gothic shin greave + heavy spiked steel boot flush at Z = 0.000
        b.add_box((side * 0.52, 0.02, 0.68), (0.48, 0.50, 0.92), "GothicCrimson", taper_top=(0.86, 0.88), taper_bot=(1.04, 1.02))
        b.add_box((side * 0.52, -0.24, 0.68), (0.20, 0.14, 0.84), "ForgedIron")
        b.add_spike((side * 0.70, 0.02, 0.72), (side * 0.90, 0.18, 0.32), 0.28, 0.055, "IronHighlight", sides=4)
        b.add_box((side * 0.52, -0.12, 0.18), (0.54, 0.84, 0.36), "ForgedIron", taper_top=(0.84, 0.84))
        b.add_box((side * 0.52, -0.32, 0.18), (0.42, 0.40, 0.22), "GothicCrimson", taper_front=(0.56, 0.60))

    mesh_obj, v_cnt, t_cnt, min_z = b.finish(col, scale_factor=SCALE)

    # =========================================================================
    # 7. 14-BONE RIG
    # =========================================================================
    bone_specs = [
        ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.70)),
        ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.05)),
        ("Chest", "Spine", (0.0, 0.0, 3.05), (0.0, 0.0, 3.92)),
        ("Head", "Chest", (0.0, -0.02, 3.94), (0.0, -0.02, 4.86)),
        ("Cloak_Tail", "Chest", (0.0, 0.54, 3.58), (0.0, 0.74, 2.15)),
        ("UpperArm_L", "Chest", (1.12, -0.02, 3.56), (1.12, -0.08, 2.66)),
        ("Forearm_L", "UpperArm_L", (1.12, -0.08, 2.66), (1.10, -0.34, 1.94)),
        ("UpperArm_R", "Chest", (-1.12, -0.02, 3.56), (-1.12, -0.08, 2.66)),
        ("Forearm_R", "UpperArm_R", (-1.12, -0.08, 2.66), (-1.10, -0.34, 1.94)),
        ("Axe", "Forearm_R", (-1.10, -0.46, 1.94), (-1.45, -2.55, 1.15)),
        ("Thigh_L", "Root", (0.50, 0.0, 2.26), (0.52, 0.0, 1.24)),
        ("Shin_L", "Thigh_L", (0.52, 0.0, 1.24), (0.52, 0.0, 0.0)),
        ("Thigh_R", "Root", (-0.50, 0.0, 2.26), (-0.52, 0.0, 1.24)),
        ("Shin_R", "Thigh_R", (-0.52, 0.0, 1.24), (-0.52, 0.0, 0.0)),
    ]
    arm_obj = build_armature("AxeRig", bone_specs, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)

    # =========================================================================
    # 8. 6 DETAILED EXECUTIONER ANIMATIONS (30 FPS)
    # =========================================================================
    up_bones = {"Root", "Spine", "Chest", "Head"}
    guard = {
        "Root": ((0, 0, 0), (0, 0, -0.06)),
        "Spine": (5, -8, 0),
        "Chest": (4, -8, 0),
        "Head": (-6, 14, 0),
        "Cloak_Tail": (6, 0, 0),
        "Thigh_L": (-14, 0, 3),
        "Shin_L": (18, 0, 0),
        "Thigh_R": (-8, 0, -3),
        "Shin_R": (12, 0, 0),
        "UpperArm_L": (4, -8, 10),
        "Forearm_L": (-16, -6, 0),
        "UpperArm_R": (8, 8, -12),
        "Forearm_R": (-14, 4, 0),
        "Axe": (10, 0, 0),
    }

    action_defs = [
        ("Idle_Axe", [
            (1, guard),
            (31, {**guard, "Root": ((0, 0, 0), (0, 0, -0.11)), "Spine": (8, -10, 0), "Chest": (6, -10, 0), "Head": (-9, 18, 0), "UpperArm_R": (12, 10, -14), "Axe": (14, 0, 0)}),
            (61, guard),
        ]),
        ("Walk_Axe", [
            (1, {"Root": ((0, 0, 0), (0, 0, -0.10)), "Spine": (7, 10, 3), "Chest": (6, -14, -3), "Head": (-9, 8, 0), "Cloak_Tail": (12, 0, 4), "Thigh_L": (-28, 0, 2), "Shin_L": (10, 0, 0), "Thigh_R": (20, 0, -2), "Shin_R": (28, 0, 0), "UpperArm_L": (12, -8, 10), "Forearm_L": (-16, -4, 0), "UpperArm_R": (-12, 6, -12), "Forearm_R": (-14, 4, 0), "Axe": (12, 0, 0)}),
            (9, {"Root": ((0, 0, 0), (0, 0, 0.04)), "Spine": (5, 0, 0), "Chest": (4, 0, 0), "Head": (-6, 0, 0), "Cloak_Tail": (8, 0, 0), "Thigh_L": (4, 0, 2), "Shin_L": (8, 0, 0), "Thigh_R": (-26, 0, -2), "Shin_R": (44, 0, 0), "UpperArm_L": (-8, -8, 10), "Forearm_L": (-18, -4, 0), "UpperArm_R": (4, 8, -12), "Forearm_R": (-14, 4, 0), "Axe": (8, 0, 0)}),
            (18, {"Root": ((0, 0, 0), (0, 0, -0.10)), "Spine": (7, -10, -3), "Chest": (6, 14, 3), "Head": (-9, -8, 0), "Cloak_Tail": (12, 0, -4), "Thigh_L": (20, 0, 2), "Shin_L": (28, 0, 0), "Thigh_R": (-28, 0, -2), "Shin_R": (10, 0, 0), "UpperArm_L": (-18, -10, 12), "Forearm_L": (-20, -6, 0), "UpperArm_R": (14, 10, -14), "Forearm_R": (-10, 4, 0), "Axe": (14, 0, 0)}),
            (26, {"Root": ((0, 0, 0), (0, 0, 0.04)), "Spine": (5, 0, 0), "Chest": (4, 0, 0), "Head": (-6, 0, 0), "Cloak_Tail": (8, 0, 0), "Thigh_L": (-26, 0, 2), "Shin_L": (44, 0, 0), "Thigh_R": (4, 0, -2), "Shin_R": (8, 0, 0), "UpperArm_L": (-6, -8, 10), "Forearm_L": (-18, -4, 0), "UpperArm_R": (-4, 8, -12), "Forearm_R": (-14, 4, 0), "Axe": (10, 0, 0)}),
            (35, {"Root": ((0, 0, 0), (0, 0, -0.10)), "Spine": (7, 10, 3), "Chest": (6, -14, -3), "Head": (-9, 8, 0), "Cloak_Tail": (12, 0, 4), "Thigh_L": (-28, 0, 2), "Shin_L": (10, 0, 0), "Thigh_R": (20, 0, -2), "Shin_R": (28, 0, 0), "UpperArm_L": (12, -8, 10), "Forearm_L": (-16, -4, 0), "UpperArm_R": (-12, 6, -12), "Forearm_R": (-14, 4, 0), "Axe": (12, 0, 0)}),
        ]),
        ("Attack_Cleave", [
            (1, guard),
            (13, {"Root": ((0, 0, 0), (0, 0.22, -0.18)), "Spine": (-8, -24, -4), "Chest": (-12, -28, -4), "Head": (16, 46, 0), "Cloak_Tail": (16, 16, 8), "Thigh_L": (-26, 0, 4), "Shin_L": (30, 0, 0), "Thigh_R": (16, 0, -4), "Shin_R": (20, 0, 0), "UpperArm_L": (-28, -22, 16), "Forearm_L": (-24, -14, 0), "UpperArm_R": (-82, -32, -28), "Forearm_R": (-34, -10, 0), "Axe": (-26, 0, -14)}),
            (20, {"Root": ((0, 0, 0), (0, -0.44, -0.22)), "Spine": (14, 16, 4), "Chest": (14, 22, 6), "Head": (-22, -34, 0), "Cloak_Tail": (14, -18, -10), "Thigh_L": (16, 0, 3), "Shin_L": (20, 0, 0), "Thigh_R": (-36, 0, -3), "Shin_R": (40, 0, 0), "UpperArm_L": (18, 18, 26), "Forearm_L": (-12, 8, 0), "UpperArm_R": (-42, 34, 12), "Forearm_R": (-14, 14, 0), "Axe": (-12, 16, 12)}),
            (31, {"Root": ((0, 0, 0), (0, -0.32, -0.16)), "Spine": (10, 12, 2), "Chest": (10, 16, 4), "Head": (-16, -24, 0), "Cloak_Tail": (10, -10, -6), "Thigh_L": (10, 0, 3), "Shin_L": (18, 0, 0), "Thigh_R": (-28, 0, -3), "Shin_R": (32, 0, 0), "UpperArm_L": (10, 10, 18), "Forearm_L": (-14, 4, 0), "UpperArm_R": (-28, 24, 8), "Forearm_R": (-12, 10, 0), "Axe": (-6, 10, 8)}),
            (45, guard),
        ]),
        ("Axe_Throw", [
            (1, guard),
            # Deep archer/javelin rear coil before hurling the battle-axe!
            (16, {"Root": ((0, 0, 0), (0, 0.24, -0.14)), "Spine": (-12, -30, -4), "Chest": (-14, -34, -4), "Head": (18, 56, 0), "Cloak_Tail": (10, 20, 8), "Thigh_L": (-28, 0, 4), "Shin_L": (28, 0, 0), "Thigh_R": (22, 0, -4), "Shin_R": (26, 0, 0), "UpperArm_L": (-56, -28, 14), "Forearm_L": (-14, -12, 0), "UpperArm_R": (-122, -36, -32), "Forearm_R": (-40, -10, 0), "Axe": (-30, 0, -10)}),
            # Explosive forward whip release!
            (23, {"Root": ((0, 0, 0), (0, -0.46, -0.20)), "Spine": (18, 22, 4), "Chest": (18, 26, 6), "Head": (-26, -42, 0), "Cloak_Tail": (16, -20, -10), "Thigh_L": (22, 0, 4), "Shin_L": (22, 0, 0), "Thigh_R": (-38, 0, -4), "Shin_R": (42, 0, 0), "UpperArm_L": (22, 20, 24), "Forearm_L": (-16, 10, 0), "UpperArm_R": (-36, 26, 10), "Forearm_R": (8, 12, 0), "Axe": (24, 10, 8)}),
            (39, guard),
        ]),
        ("Hitstun", [
            (1, guard),
            (6, {"Root": ((0, 0, 0), (0, 0.28, -0.14)), "Spine": (-16, 12, 5), "Chest": (-22, 16, 5), "Head": (-22, -16, -5), "Cloak_Tail": (-8, -8, 0), "Thigh_L": (-20, 0, 8), "Shin_L": (24, 0, 0), "Thigh_R": (10, 0, -8), "Shin_R": (20, 0, 0), "UpperArm_L": (-24, 18, 28), "Forearm_L": (-16, 10, 0), "UpperArm_R": (-28, -18, -28), "Forearm_R": (-18, -10, 0), "Axe": (-12, 0, 0)}),
            (21, guard),
        ]),
        ("Death_Axe", [
            (1, guard),
            (17, {"Root": ((8, 0, 0), (0, 0.40, -0.84)), "Spine": (18, -6, 0), "Chest": (20, -6, 0), "Head": (12, 4, 0), "Cloak_Tail": (-6, 0, 0), "Thigh_L": (-64, 0, 6), "Shin_L": (68, 0, 0), "Thigh_R": (6, 0, -6), "Shin_R": (88, 0, 0), "UpperArm_L": (-10, -10, 16), "Forearm_L": (-14, -6, 0), "UpperArm_R": (12, -6, -18), "Forearm_R": (10, 0, 0), "Axe": (18, 0, 0)}),
            (35, {"Root": ((-86, 6, 0), (0, 1.54, -1.84)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -10, 0), "Cloak_Tail": (-4, 0, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (8, 0, 0), "UpperArm_L": (-10, 16, 42), "Forearm_L": (-14, 12, 0), "UpperArm_R": (-14, -18, -46), "Forearm_R": (-12, -10, 0), "Axe": (20, -10, 0)}),
            (43, {"Root": ((-87, 6, 0), (0, 1.56, -1.86)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -12, 0), "Cloak_Tail": (-4, 0, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (6, 0, 0), "UpperArm_L": (-8, 16, 44), "Forearm_L": (-12, 12, 0), "UpperArm_R": (-12, -18, -48), "Forearm_R": (-10, -10, 0), "Axe": (22, -12, 0)}),
        ]),
    ]

    # Arm open so the carried axe head hangs beside the leg, not through it
    # (avg 18 -> 1 body-cutting tris/frame across idle, walk and hitstun; probe_weapon_clearance.py).
    action_defs = carry_clearance(action_defs, guard, {"UpperArm_R": (0, 0, 20)}, {"Idle_Axe", "Walk_Axe", "Hitstun"})
    actions = bake_actions(arm_obj, action_defs, up_bones, scale_factor=SCALE)

    render_showcase_poses(
        arm_obj,
        actions,
        [
            (None, 1, "EnemyGothicAxe_01_hero.png", (-5.4, -11.2, 4.2), (0.0, 0.0, 2.6)),
            ("Attack_Cleave", 20, "EnemyGothicAxe_02_cleave_impact.png", (-5.6, -11.0, 4.2), (0.0, 0.0, 2.4)),
            ("Axe_Throw", 16, "EnemyGothicAxe_03_axe_throw.png", (-5.6, -11.2, 4.4), (0.0, 0.0, 2.7)),
        ],
        cam_scale=SCALE,
    )

    export_all_formats("EnemyGothicAxe", arm_obj, mesh_obj, actions, default_action="Attack_Cleave")
    xs = [v.co.x for v in mesh_obj.data.vertices]
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"EnemyGothicAxe DONE: verts={v_cnt}, tris={t_cnt}, W={max(xs)-min(xs):.3f}, H={max(zs)-min(zs):.3f}, Z_min={min(zs):.4f}")


if __name__ == "__main__":
    build_axe_executioner()
