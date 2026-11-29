"""
Builds, rigs (15 bones — with independent `Sword_L` and `Sword_R`!), animates (6 detailed
30 FPS actions), renders, and exports the Gothic-Cyberpunk Dual-Blade Assassin
(`EnemyGothicDual`) from Reference Image 2.

Outputs in `blender/animations/`:
  - `EnemyGothicDual_Detailed.blend`
  - `EnemyGothicDual_Detailed.fbx`
  - `EnemyGothicDual_Roblox.glb` (1 single MeshPart with embedded PBR palette textures!)
  - `renders/EnemyGothicDual_{01_hero,02_cross_slash,03_tornado_spin}.png`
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

SCALE = 1.28  # Agile sleek gothic assassin matching 1.3x EnemyMelee height!


def build_dual_assassin():
    reset_scene()
    col = bpy.data.collections.new("EnemyGothicDual")
    bpy.context.scene.collection.children.link(col)

    b = GothicMeshBuilder("EnemyGothicDual")

    # =========================================================================
    # 1. SPINE (Sleek waist, gothic belt, spiked tassets, tattered loincloth)
    # =========================================================================
    b.set_bone("Spine")
    b.add_box((0, 0.0, 2.38), (0.96, 0.64, 0.44), "DarkUndersuit", taper_bot=(0.86, 0.88))
    b.add_box((0, 0.0, 2.40), (1.02, 0.68, 0.20), "ForgedIron")
    # Pointed gothic buckle skull-crest
    b.add_box((0, -0.36, 2.40), (0.28, 0.14, 0.28), "IronHighlight", taper_bot=(0.45, 0.70))
    b.add_spike((0, -0.36, 2.52), (0, -0.2, 1), 0.18, 0.08, "SilverSteel", sides=4)

    # Tattered central brown loincloth
    b.add_box((0, -0.32, 1.56), (0.40, 0.07, 1.46), "CloakBrown", rot_deg=(-4, 0, 0), taper_bot=(0.68, 0.85))
    b.add_spike((-0.10, -0.35, 0.90), (-0.06, -0.05, -1), 0.42, 0.09, "CloakDark", sides=3)
    b.add_spike((0.10, -0.35, 0.92), (0.06, -0.05, -1), 0.36, 0.08, "CloakBrown", sides=3)

    # Sharp spiked crimson hip tassets
    for side in (-1, 1):
        b.add_box((side * 0.50, -0.14, 1.98), (0.28, 0.44, 0.62), "GothicCrimson", rot_deg=(0, side * 14, side * -12), taper_bot=(0.84, 0.86))
        b.add_box((side * 0.54, -0.16, 1.98), (0.30, 0.46, 0.07), "IronHighlight", rot_deg=(0, side * 14, side * -12))
        for z_sp in (1.76, 2.02, 2.24):
            b.add_spike((side * 0.60, -0.14, z_sp), (side * 0.9, -0.15, 0.25), 0.28, 0.06, "IronHighlight", sides=4)

    # =========================================================================
    # 2. CHEST (Ribbed gothic breastplate, gold cyber-cables, dark neck scarf)
    # =========================================================================
    b.set_bone("Chest")
    b.add_box((0, 0.02, 3.16), (1.22, 0.78, 1.18), "DarkUndersuit", taper_top=(1.14, 1.04), taper_bot=(0.76, 0.80))
    # Sculpted crimson gothic cuirass with vertical iron sternum spine + 4 rib arches
    b.add_box((0, -0.32, 3.24), (1.06, 0.24, 0.96), "GothicCrimson", taper_top=(1.10, 0.88), taper_bot=(0.70, 0.82))
    b.add_box((0, -0.43, 3.24), (0.14, 0.12, 0.94), "IronHighlight", taper_bot=(0.65, 0.75))
    for i, z_rib in enumerate((2.86, 3.10, 3.34, 3.56)):
        w_rib = 0.72 + i * 0.12
        for side in (-1, 1):
            b.add_box(
                (side * w_rib * 0.34, -0.41, z_rib),
                (w_rib * 0.56, 0.10, 0.09),
                "IronHighlight" if i % 2 == 0 else "ForgedIron",
                rot_deg=(0, side * -14, side * 12),
            )
    # Iconic gold cyber-cables curving into the ribs on both sides (matches Reference Image 2!)
    for side in (-1, 1):
        b.add_tube_path(
            [
                (side * 0.54, -0.26, 3.06),
                (side * 0.68, -0.12, 2.94),
                (side * 0.52, 0.14, 2.74),
            ],
            radius=0.045,
            mat_name="CyberCable",
            segments=4,
        )
    # Rear armored spine plates + tattered brown neck scarf collar
    b.add_box((0, 0.36, 3.22), (1.04, 0.22, 1.02), "GothicBloodDark", taper_top=(1.12, 0.90), taper_bot=(0.74, 0.82))
    b.add_cylinder((0, -0.02, 3.80), 0.46, 0.40, 0.28, "CloakBrown", segments=7)

    # =========================================================================
    # 3. FLOWING TATTERED RIBBONS (`Cloak_Tail` bone — signature Reference 2 look!)
    # =========================================================================
    b.set_bone("Cloak_Tail")
    # 4 dynamic layered dark-brown tattered cloth ribbons trailing behind back & shoulders!
    ribbon_defs = [
        # (points, widths, mat)
        ([(0.12, 0.42, 3.68), (0.48, 0.86, 3.36), (1.08, 1.44, 3.16), (1.76, 1.98, 3.04)], 0.26, "CloakBrown"),
        ([(-0.08, 0.44, 3.52), (0.34, 0.94, 2.92), (0.88, 1.56, 2.52), (1.52, 2.10, 2.34)], 0.22, "CloakDark"),
        ([(-0.24, 0.44, 3.42), (-0.42, 0.86, 2.54), (-0.64, 1.24, 1.72), (-0.82, 1.52, 1.12)], 0.20, "CloakDark"),
        ([(0.22, 0.44, 3.36), (0.42, 0.88, 2.48), (0.64, 1.28, 1.68), (0.82, 1.54, 1.18)], 0.18, "CloakBrown"),
    ]
    for pts, w_base, r_mat in ribbon_defs:
        for i in range(len(pts) - 1):
            p0, p1 = Vector(pts[i]), Vector(pts[i + 1])
            mid = (p0 + p1) * 0.5
            seg = p1 - p0
            seg_len = seg.length
            rot_q = Vector((0, 0, 1)).rotation_difference(seg.normalized())
            rot_e = tuple(math.degrees(v) for v in rot_q.to_euler())
            w_cur = w_base * (1.0 - i * 0.22)
            b.add_box(mid, (w_cur, 0.05, seg_len * 1.06), r_mat, rot_deg=rot_e, taper_top=(0.70, 0.85))

    # =========================================================================
    # 4. HEAD (Sleek Beaked Silver-Steel Crown-Helm + blazing red Y-visor!)
    # =========================================================================
    b.set_bone("Head")
    # Angular metallic silver-steel helmet dome + downward gothic beak mask!
    b.add_box((0, -0.02, 4.34), (0.62, 0.74, 0.72), "SilverSteel", taper_top=(0.76, 0.82), taper_front=(0.68, 0.84))
    # Sharp downward-pointed faceplate beak (iconic Reference Image 2 profile!)
    b.add_box((0, -0.34, 4.14), (0.42, 0.34, 0.58), "SilverSteel", rot_deg=(-14, 0, 0), taper_front=(0.24, 0.72), taper_bot=(0.28, 0.55))
    # Recessed dark crimson-iron face cheeks under the silver beak
    b.add_box((0, -0.22, 4.16), (0.58, 0.42, 0.46), "GothicCrimson", taper_bot=(0.76, 0.80))
    # Blazing glowing red Y / V-shaped cyber-visor!
    for side in (-1, 1):
        b.add_box((side * 0.15, -0.43, 4.38), (0.24, 0.10, 0.08), "EmissiveHotCore", rot_deg=(0, side * -18, side * 18))
    b.add_box((0, -0.46, 4.30), (0.07, 0.10, 0.18), "EmissiveRed")

    # Swept-back silver crown blade-horns erupting dramatically from the helmet!
    b.add_spike((0, -0.08, 4.66), (0, 0.58, 0.88), 0.76, 0.11, "SilverSteel", sides=4)
    for side in (-1, 1):
        b.add_spike((side * 0.16, -0.04, 4.62), (side * 0.34, 0.52, 0.86), 0.70, 0.095, "SilverSteel", sides=4)
        b.add_spike((side * 0.28, 0.08, 4.48), (side * 0.52, 0.58, 0.64), 0.58, 0.085, "IronHighlight", sides=4)
        b.add_spike((side * 0.26, 0.18, 4.28), (side * 0.42, 0.72, 0.36), 0.44, 0.075, "ForgedIron", sides=4)

    # =========================================================================
    # 5. ARMS (Huge winged back-shoulder fin spikes + spiked crimson bracers!)
    # =========================================================================
    for side, u_bone, f_bone in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(u_bone)
        # Sleek tiered crimson pauldrons
        b.add_box((side * 0.96, -0.02, 3.58), (0.64, 0.78, 0.44), "GothicCrimson", rot_deg=(0, side * -22, 0), taper_top=(0.76, 0.84))
        b.add_box((side * 1.06, -0.02, 3.28), (0.52, 0.64, 0.28), "GothicBloodDark", rot_deg=(0, side * -16, 0))
        b.add_box((side * 0.98, -0.02, 3.60), (0.66, 0.80, 0.08), "IronHighlight", rot_deg=(0, side * -22, 0))

        # SIGNATURE WING-LIKE BACK-SHOULDER BLADE SPIKES (5 sweeping jagged fins per shoulder!)
        b.add_spike((side * 0.88, 0.12, 3.74), (side * 0.44, 0.32, 0.90), 1.18, 0.11, "GothicCrimson", sides=4)
        b.add_spike((side * 1.04, 0.08, 3.64), (side * 0.66, 0.26, 0.72), 0.98, 0.095, "IronHighlight", sides=4)
        b.add_spike((side * 1.16, 0.02, 3.48), (side * 0.82, 0.18, 0.48), 0.76, 0.085, "GothicCrimson", sides=4)
        b.add_spike((side * 1.18, -0.06, 3.24), (side * 0.92, 0.08, 0.22), 0.54, 0.075, "ForgedIron", sides=4)
        # Upper arm sleeve
        b.add_box((side * 0.94, -0.02, 2.86), (0.34, 0.36, 0.62), "DarkUndersuit")

        b.set_bone(f_bone)
        # Spiked crimson-and-iron forearm vambrace + gauntlet fist
        b.add_box((side * 0.98, -0.14, 2.34), (0.34, 0.38, 0.66), "GothicCrimson", rot_deg=(16, 0, side * -6), taper_bot=(0.78, 0.80))
        b.add_box((side * 1.00, -0.14, 2.48), (0.36, 0.40, 0.08), "IronHighlight", rot_deg=(16, 0, side * -6))
        for z_fs in (2.22, 2.44):
            b.add_spike((side * 1.12, -0.10, z_fs), (side * 0.88, 0.24, 0.34), 0.34, 0.055, "IronHighlight", sides=4)
        b.add_box((side * 1.02, -0.32, 1.94), (0.28, 0.32, 0.28), "DarkUndersuit")

    # =========================================================================
    # 6. TWIN JAGGED GLOWING SWORDS (`Sword_R` + `Sword_L`)
    # =========================================================================
    b.set_bone("Sword_R")
    b.add_faceted_blade(Vector((-1.02, -0.44, 1.94)), (24.0, 14.0, -14.0), length=2.42, width=0.34, thickness=0.095, guard_w=0.66)

    b.set_bone("Sword_L")
    b.add_faceted_blade(Vector((1.02, -0.44, 1.94)), (24.0, -14.0, 14.0), length=2.42, width=0.34, thickness=0.095, guard_w=0.66)

    # =========================================================================
    # 7. LEGS (Agile spiked crimson armor greaves & pointed gothic sabatons)
    # =========================================================================
    for side, t_bone, s_bone in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(t_bone)
        b.add_box((side * 0.44, 0.0, 1.72), (0.40, 0.44, 0.94), "DarkUndersuit")
        b.add_box((side * 0.46, -0.08, 1.74), (0.44, 0.34, 0.82), "GothicCrimson", taper_bot=(0.84, 0.86))
        b.add_spike((side * 0.64, -0.04, 1.78), (side * 0.9, -0.1, 0.35), 0.28, 0.055, "IronHighlight", sides=4)

        b.set_bone(s_bone)
        # Razor gothic knee guard + upward spike
        b.add_box((side * 0.46, -0.22, 1.24), (0.36, 0.26, 0.34), "ForgedIron", taper_front=(0.65, 0.72))
        b.add_spike((side * 0.46, -0.28, 1.32), (side * 0.15, -0.75, 0.65), 0.34, 0.065, "IronHighlight", sides=4)
        # Tapered crimson shin greave + pointed armored boot flush at Z = 0.000
        b.add_box((side * 0.46, 0.02, 0.66), (0.40, 0.44, 0.92), "GothicCrimson", taper_top=(0.86, 0.88), taper_bot=(0.80, 0.82))
        b.add_box((side * 0.46, -0.20, 0.66), (0.16, 0.12, 0.84), "IronHighlight")
        b.add_spike((side * 0.62, 0.02, 0.72), (side * 0.9, 0.2, 0.35), 0.26, 0.05, "IronHighlight", sides=4)
        b.add_box((side * 0.46, -0.12, 0.16), (0.44, 0.78, 0.32), "ForgedIron", taper_front=(0.55, 0.65))
        b.add_box((side * 0.46, -0.32, 0.16), (0.34, 0.36, 0.20), "GothicCrimson", taper_front=(0.28, 0.50))

    mesh_obj, v_cnt, t_cnt, min_z = b.finish(col, scale_factor=SCALE)

    # =========================================================================
    # 8. 15-BONE RIG (`Sword_L` + `Sword_R` independent wrists!)
    # =========================================================================
    bone_specs = [
        ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.68)),
        ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.00)),
        ("Chest", "Spine", (0.0, 0.0, 3.00), (0.0, 0.0, 3.88)),
        ("Head", "Chest", (0.0, -0.02, 3.90), (0.0, -0.02, 4.82)),
        ("Cloak_Tail", "Chest", (0.0, 0.42, 3.58), (0.50, 1.55, 2.40)),
        ("UpperArm_L", "Chest", (0.94, -0.02, 3.52), (0.96, -0.08, 2.64)),
        ("Forearm_L", "UpperArm_L", (0.96, -0.08, 2.64), (1.02, -0.32, 1.94)),
        ("Sword_L", "Forearm_L", (1.02, -0.44, 1.94), (1.28, -2.50, 1.10)),
        ("UpperArm_R", "Chest", (-0.94, -0.02, 3.52), (-0.96, -0.08, 2.64)),
        ("Forearm_R", "UpperArm_R", (-0.96, -0.08, 2.64), (-1.02, -0.32, 1.94)),
        ("Sword_R", "Forearm_R", (-1.02, -0.44, 1.94), (-1.28, -2.50, 1.10)),
        ("Thigh_L", "Root", (0.44, 0.0, 2.26), (0.46, 0.0, 1.24)),
        ("Shin_L", "Thigh_L", (0.46, 0.0, 1.24), (0.46, 0.0, 0.0)),
        ("Thigh_R", "Root", (-0.44, 0.0, 2.26), (-0.46, 0.0, 1.24)),
        ("Shin_R", "Thigh_R", (-0.46, 0.0, 1.24), (-0.46, 0.0, 0.0)),
    ]
    arm_obj = build_armature("DualRig", bone_specs, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)

    # =========================================================================
    # 9. 6 DETAILED DUAL-BLADE ASSASSIN ANIMATIONS (30 FPS)
    # =========================================================================
    up_bones = {"Root", "Spine", "Chest", "Head"}
    # Signature Reference Image 2 combat stance (low crouch, right blade sweeping low, left blade raised high!)
    guard = {
        "Root": ((0, 0, 0), (0, 0, -0.22)),
        "Spine": (10, -10, 0),
        "Chest": (8, -10, 0),
        "Head": (-14, 18, 0),
        "Cloak_Tail": (10, -10, 6),
        "Thigh_L": (-28, 0, 8),
        "Shin_L": (36, 0, 0),
        "Thigh_R": (-10, 0, -10),
        "Shin_R": (24, 0, 0),
        "UpperArm_L": (-64, 24, 34),
        "Forearm_L": (-22, 12, 0),
        "Sword_L": (-14, 10, 8),
        "UpperArm_R": (10, -16, -24),
        "Forearm_R": (-14, -8, 0),
        "Sword_R": (8, -6, -8),
    }

    action_defs = [
        ("Idle_Dual", [
            (1, guard),
            (29, {**guard, "Root": ((0, 0, 0), (0, 0, -0.14)), "Spine": (7, -6, 0), "Chest": (5, -6, 0), "Cloak_Tail": (16, -16, 10), "UpperArm_L": (-70, 28, 38), "UpperArm_R": (6, -12, -28)}),
            (57, guard),
        ]),
        ("Walk_Dual", [
            (1, {"Root": ((0, 0, 0), (0, 0, -0.18)), "Spine": (14, 12, 3), "Chest": (12, -16, -3), "Head": (-20, 8, 0), "Cloak_Tail": (16, 6, 6), "Thigh_L": (-36, 0, 4), "Shin_L": (14, 0, 0), "Thigh_R": (28, 0, -4), "Shin_R": (38, 0, 0), "UpperArm_L": (18, 12, 18), "Forearm_L": (-24, 8, 0), "Sword_L": (6, 0, 0), "UpperArm_R": (-28, -14, -18), "Forearm_R": (-24, -8, 0), "Sword_R": (6, 0, 0)}),
            (8, {"Root": ((0, 0, 0), (0, 0, -0.04)), "Spine": (10, 0, 0), "Chest": (8, 0, 0), "Head": (-14, 0, 0), "Cloak_Tail": (12, 0, 0), "Thigh_L": (6, 0, 4), "Shin_L": (10, 0, 0), "Thigh_R": (-34, 0, -4), "Shin_R": (54, 0, 0), "UpperArm_L": (-10, 14, 20), "Forearm_L": (-26, 8, 0), "Sword_L": (8, 0, 0), "UpperArm_R": (10, -14, -20), "Forearm_R": (-22, -8, 0), "Sword_R": (8, 0, 0)}),
            (15, {"Root": ((0, 0, 0), (0, 0, -0.18)), "Spine": (14, -12, -3), "Chest": (12, 16, 3), "Head": (-20, -8, 0), "Cloak_Tail": (16, -6, -6), "Thigh_L": (28, 0, 4), "Shin_L": (38, 0, 0), "Thigh_R": (-36, 0, -4), "Shin_R": (14, 0, 0), "UpperArm_L": (-28, 14, 18), "Forearm_L": (-24, 8, 0), "Sword_L": (6, 0, 0), "UpperArm_R": (18, -12, -18), "Forearm_R": (-24, -8, 0), "Sword_R": (6, 0, 0)}),
            (22, {"Root": ((0, 0, 0), (0, 0, -0.04)), "Spine": (10, 0, 0), "Chest": (8, 0, 0), "Head": (-14, 0, 0), "Cloak_Tail": (12, 0, 0), "Thigh_L": (-34, 0, 4), "Shin_L": (54, 0, 0), "Thigh_R": (6, 0, -4), "Shin_R": (10, 0, 0), "UpperArm_L": (10, 14, 20), "Forearm_L": (-22, 8, 0), "Sword_L": (8, 0, 0), "UpperArm_R": (-10, -14, -20), "Forearm_R": (-26, -8, 0), "Sword_R": (8, 0, 0)}),
            (29, {"Root": ((0, 0, 0), (0, 0, -0.18)), "Spine": (14, 12, 3), "Chest": (12, -16, -3), "Head": (-20, 8, 0), "Cloak_Tail": (16, 6, 6), "Thigh_L": (-36, 0, 4), "Shin_L": (14, 0, 0), "Thigh_R": (28, 0, -4), "Shin_R": (38, 0, 0), "UpperArm_L": (18, 12, 18), "Forearm_L": (-24, 8, 0), "Sword_L": (6, 0, 0), "UpperArm_R": (-28, -14, -18), "Forearm_R": (-24, -8, 0), "Sword_R": (6, 0, 0)}),
        ]),
        ("Attack_CrossSlash", [
            (1, guard),
            # Flare both blades wide out to the sides!
            (10, {"Root": ((0, 0, 0), (0, 0.20, -0.14)), "Spine": (-8, 0, 0), "Chest": (-12, 0, 0), "Head": (16, 0, 0), "Cloak_Tail": (8, 0, 0), "Thigh_L": (-24, 0, 8), "Shin_L": (28, 0, 0), "Thigh_R": (16, 0, -8), "Shin_R": (22, 0, 0), "UpperArm_L": (-48, 42, 42), "Forearm_L": (-22, 18, 0), "Sword_L": (-18, 12, 10), "UpperArm_R": (-48, -42, -42), "Forearm_R": (-22, -18, 0), "Sword_R": (-18, -12, -10)}),
            # Explosive twin X-slash crossing forward across chest!
            (17, {"Root": ((0, 0, 0), (0, -0.46, -0.26)), "Spine": (18, 0, 0), "Chest": (16, 0, 0), "Head": (-26, 0, 0), "Cloak_Tail": (20, 0, 0), "Thigh_L": (18, 0, 6), "Shin_L": (24, 0, 0), "Thigh_R": (-36, 0, -6), "Shin_R": (44, 0, 0), "UpperArm_L": (-44, -36, -12), "Forearm_L": (-18, -18, 0), "Sword_L": (-22, -18, -12), "UpperArm_R": (-44, 36, 12), "Forearm_R": (-18, 18, 0), "Sword_R": (-22, 18, 12)}),
            # Rip outward twin scissor follow-through!
            (27, {"Root": ((0, 0, 0), (0, -0.34, -0.16)), "Spine": (10, 0, 0), "Chest": (8, 0, 0), "Head": (-14, 0, 0), "Cloak_Tail": (16, 0, 0), "Thigh_L": (-22, 0, 8), "Shin_L": (28, 0, 0), "Thigh_R": (12, 0, -8), "Shin_R": (20, 0, 0), "UpperArm_L": (-36, 48, 52), "Forearm_L": (-10, 14, 0), "Sword_L": (-12, 14, 12), "UpperArm_R": (-36, -48, -52), "Forearm_R": (-10, -14, 0), "Sword_R": (-12, -14, -12)}),
            (43, guard),
        ]),
        ("Tornado_Spin", [
            # Full 360-degree dual-blade tornado whirl, arms straight out and blades pointing sideways.
            # Arm values were solved by aiming each bone at a world direction, not hand-tuned: raising
            # only the upper arm left the forearm and sword at their rest heading (forward and down), so
            # the two blades crossed low in front of the body instead of sweeping out.
            (1, {"Root": ((0, 0, 0), (0, 0, -0.20)), "Spine": (12, 0, 0), "Chest": (10, 0, 0), "Head": (-16, 0, 0), "Cloak_Tail": (20, -22, 14), "Thigh_L": (-24, 0, -10), "Shin_L": (32, 0, 0), "Thigh_R": (20, 0, 10), "Shin_R": (28, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
            (7, {"Root": ((0, 90, 0), (0, 0, -0.20)), "Spine": (12, 0, 0), "Chest": (10, 0, 0), "Head": (-16, 0, 0), "Cloak_Tail": (22, -24, 16), "Thigh_L": (-24, 0, -10), "Shin_L": (32, 0, 0), "Thigh_R": (20, 0, 10), "Shin_R": (28, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
            (13, {"Root": ((0, 180, 0), (0, 0, -0.20)), "Spine": (12, 0, 0), "Chest": (10, 0, 0), "Head": (-16, 0, 0), "Cloak_Tail": (20, -22, 14), "Thigh_L": (-24, 0, -10), "Shin_L": (32, 0, 0), "Thigh_R": (20, 0, 10), "Shin_R": (28, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
            (19, {"Root": ((0, 270, 0), (0, 0, -0.20)), "Spine": (12, 0, 0), "Chest": (10, 0, 0), "Head": (-16, 0, 0), "Cloak_Tail": (22, -24, 16), "Thigh_L": (-24, 0, -10), "Shin_L": (32, 0, 0), "Thigh_R": (20, 0, 10), "Shin_R": (28, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
            (25, {"Root": ((0, 360, 0), (0, 0, -0.20)), "Spine": (12, 0, 0), "Chest": (10, 0, 0), "Head": (-16, 0, 0), "Cloak_Tail": (20, -22, 14), "Thigh_L": (-24, 0, -10), "Shin_L": (32, 0, 0), "Thigh_R": (20, 0, 10), "Shin_R": (28, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
        ]),
        ("Hitstun", [
            (1, guard),
            (5, {"Root": ((0, 0, 0), (0, 0.30, -0.14)), "Spine": (-16, 12, 6), "Chest": (-22, 16, 6), "Head": (-22, -16, -6), "Cloak_Tail": (-8, -10, 0), "Thigh_L": (-20, 0, 8), "Shin_L": (24, 0, 0), "Thigh_R": (10, 0, -8), "Shin_R": (20, 0, 0), "UpperArm_L": (-26, 20, 32), "Forearm_L": (-18, 12, 0), "Sword_L": (-10, 0, 0), "UpperArm_R": (-30, -20, -32), "Forearm_R": (-18, -12, 0), "Sword_R": (-10, 0, 0)}),
            (21, guard),
        ]),
        ("Death_Dual", [
            (1, guard),
            (16, {"Root": ((8, 0, 0), (0, 0.38, -0.82)), "Spine": (18, -6, 0), "Chest": (20, -6, 0), "Head": (12, 4, 0), "Cloak_Tail": (-4, 0, 0), "Thigh_L": (-64, 0, 6), "Shin_L": (68, 0, 0), "Thigh_R": (6, 0, -6), "Shin_R": (86, 0, 0), "UpperArm_L": (10, 10, 18), "Forearm_L": (10, 0, 0), "Sword_L": (14, 0, 0), "UpperArm_R": (10, -10, -18), "Forearm_R": (10, 0, 0), "Sword_R": (14, 0, 0)}),
            (34, {"Root": ((-86, 6, 0), (0, 1.50, -1.82)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -10, 0), "Cloak_Tail": (-4, 0, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (8, 0, 0), "UpperArm_L": (-10, 16, 44), "Forearm_L": (-12, 10, 0), "Sword_L": (18, 12, 0), "UpperArm_R": (-12, -16, -44), "Forearm_R": (-12, -10, 0), "Sword_R": (18, -12, 0)}),
            (41, {"Root": ((-87, 6, 0), (0, 1.52, -1.84)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -12, 0), "Cloak_Tail": (-4, 0, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (6, 0, 0), "UpperArm_L": (-8, 16, 46), "Forearm_L": (-10, 10, 0), "Sword_L": (20, 14, 0), "UpperArm_R": (-10, -16, -46), "Forearm_R": (-10, -10, 0), "Sword_R": (20, -14, 0)}),
        ]),
    ]

    # Both arms open so the lowered blades hang beside the legs, not through them
    # (avg 32 -> 4 body-cutting tris/frame across idle, walk and hitstun; probe_weapon_clearance.py).
    action_defs = carry_clearance(
        action_defs,
        guard,
        {"UpperArm_R": (0, 0, 20), "UpperArm_L": (0, 0, -20)},
        {"Idle_Dual", "Walk_Dual", "Hitstun"},
    )
    actions = bake_actions(arm_obj, action_defs, up_bones, scale_factor=SCALE)

    render_showcase_poses(
        arm_obj,
        actions,
        [
            ("Idle_Dual", 1, "EnemyGothicDual_01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
            ("Attack_CrossSlash", 17, "EnemyGothicDual_02_cross_slash.png", (-5.0, -10.2, 4.0), (0.0, 0.0, 2.3)),
            ("Tornado_Spin", 1, "EnemyGothicDual_03_tornado_spin.png", (-5.4, -10.6, 4.6), (0.0, 0.0, 2.3)),
        ],
        cam_scale=SCALE,
    )

    export_all_formats("EnemyGothicDual", arm_obj, mesh_obj, actions, default_action="Attack_CrossSlash")
    xs = [v.co.x for v in mesh_obj.data.vertices]
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"EnemyGothicDual DONE: verts={v_cnt}, tris={t_cnt}, W={max(xs)-min(xs):.3f}, H={max(zs)-min(zs):.3f}, Z_min={min(zs):.4f}")


if __name__ == "__main__":
    build_dual_assassin()
