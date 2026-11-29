"""
Builds a MORE DETAILED animated version of the single-mesh Gothic-Cyberpunk Sentinel
(`EnemyGothicSentinel_Anim_Detailed`) in Blender 5.3, saved inside `blender/animations/`.

Upgrades over the Simple 7-bone version (still strictly ONE low-poly mesh, ~1,750 tris!):
- 14-bone articulated rig with rigid per-segment vertex weights (zero armor warping!):
    Root -> Spine -> Chest -> Head
                           -> Cloak_Tail (secondary cloth follow-through!)
                           -> UpperArm_L -> Forearm_L (shield elbow articulation!)
                           -> UpperArm_R -> Forearm_R -> Sword (wrist/blade whip!)
         -> Thigh_L -> Shin_L (real knee bends!)
         -> Thigh_R -> Shin_R (real knee bends!)
- 6 detailed game animations @ 30 FPS with anticipation, knee/elbow bends, spine counter-twist,
  overshoot, follow-through, and cape secondary motion:
    1. `Idle_Detailed`  (60 frames, loop) — 2-stage breathing, vigilant head scan, subtle cloak sway
    2. `Walk_Detailed`  (32 frames, loop) — contact/down/passing/up knight march with knee bends & cape bob
    3. `Attack_Combo`   (48 frames)       — 2-hit diagonal slash + backhand cleave with wrist whip & follow-through
    4. `PhantomStep`    (36 frames)       — signature Sentinel predator crouch -> lightning dash -> ambush cut!
    5. `Hitstun`        (20 frames)       — sharp knockback flinch with knee absorption & guard recovery
    6. `Death_Detailed` (42 frames)       — stagger -> drop to one knee -> heavy collapse & cloak settle

Run via:
    blender --background --python blender/animations/build_gothic_sentinel_detailed_anim.py
"""

import math
import os
import sys
import bpy
from mathutils import Vector, Euler

ANIM_DIR = os.path.dirname(os.path.abspath(__file__))
ENEMIES_DIR = os.path.abspath(os.path.join(ANIM_DIR, "..", "enemies"))
if ENEMIES_DIR not in sys.path:
    sys.path.insert(0, ENEMIES_DIR)

from build_gothic_sentinel_simple import (
    reset_scene,
    RiggedSingleMeshBuilder,
    local_xform,
)

BLEND_OUT = os.path.join(ANIM_DIR, "EnemyGothicSentinel_Anim_Detailed.blend")
FBX_OUT = os.path.join(ANIM_DIR, "EnemyGothicSentinel_Anim_Detailed.fbx")
RENDER_DIR = os.path.join(ANIM_DIR, "renders")
os.makedirs(RENDER_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# 1. Single Mesh with 14-Segment Exact Rigid Vertex Groups
# ---------------------------------------------------------------------------
def build_detailed_mesh(col) -> bpy.types.Object:
    m = RiggedSingleMeshBuilder("EnemyGothicSentinel")

    # --- HEAD (Bone: Head) ---
    m.set_bone("Head")
    m.add_loft([(0, 0.01, 3.76, 0.24, 0.24), (0, -0.01, 4.06, 0.23, 0.24)], "DarkUndersuit", segments=6)
    m.add_loft(
        [(0, -0.08, 4.02, 0.16, 0.21), (0, -0.03, 4.30, 0.28, 0.34), (0, 0.01, 4.66, 0.27, 0.32), (0, 0.03, 4.80, 0.15, 0.18)],
        "DarkUndersuit",
        segments=6,
    )
    nose_pts = [(-0.43, 4.58), (-0.48, 4.42), (-0.42, 4.04), (-0.33, 4.08), (-0.33, 4.56)]
    m.add_polygon_extrude(nose_pts, 0.08, "YZ", (0, 0, 0), "ForgedIron")
    m.add_box((0, -0.41, 4.58), (0.32, 0.12, 0.15), "GothicCrimson", rot_deg=(-14, 0, 0), taper_top=(0.6, 0.7))

    for side in (-1, 1):
        m.add_box((side * 0.21, -0.35, 4.33), (0.18, 0.14, 0.13), "GothicCrimson", rot_deg=(12, side * 14, side * -28))
        m.add_box((side * 0.10, -0.40, 4.18), (0.06, 0.075, 0.28), "ForgedIron", rot_deg=(14, 0, side * -12), taper_bot=(0.7, 0.7))
        m.add_box((side * 0.21, -0.34, 4.18), (0.06, 0.075, 0.26), "GothicCrimson", rot_deg=(14, 0, side * -34), taper_bot=(0.7, 0.7))
        m.add_box((side * 0.16, -0.42, 4.52), (0.24, 0.11, 0.085), "ForgedIron", rot_deg=(-12, side * 18, side * -18))
        m.add_box((side * 0.14, -0.43, 4.44), (0.19, 0.06, 0.078), "EmissiveRed", rot_deg=(0, side * -22, side * -24))
        m.add_box((side * 0.12, -0.45, 4.43), (0.09, 0.04, 0.042), "EmissiveHotCore", rot_deg=(0, side * -22, side * -24))

    hood_grid = []
    for y_c, rx, z_bot, z_peak in [
        (-0.44, 0.44, 4.00, 4.92),
        (-0.16, 0.50, 3.94, 5.02),
        (0.18, 0.50, 3.92, 4.94),
        (0.46, 0.36, 3.88, 4.62),
        (0.64, 0.12, 3.76, 4.02),
    ]:
        row = []
        for c in range(5):
            u = (c / 4.0) * 2.0 - 1.0
            ang = u * (math.pi * 0.64)
            row.append((math.sin(ang) * rx, y_c + abs(u) * 0.09, z_bot + (z_peak - z_bot) * ((1.0 - abs(u)) ** 1.32)))
        hood_grid.append(row)
    m.add_cloth_grid(hood_grid, thickness=0.05, mat_name="CloakBrown")
    m.add_spike((0.0, -0.35, 4.84), (0.0, -0.22, 1.0), 0.34, 0.055, "ForgedIron")
    for side in (-1, 1):
        m.add_spike((side * 0.25, -0.14, 4.86), (side * 0.26, -0.10, 1.0), 0.48, 0.068, "ForgedIron")

    # --- LOWER TORSO / PELVIS / BELT / TABARD (Bone: Spine) ---
    m.set_bone("Spine")
    m.add_loft([(0, 0.02, 2.04, 0.48, 0.32), (0, 0.01, 2.52, 0.47, 0.33), (0, 0.00, 3.04, 0.56, 0.37)], "DarkUndersuit", segments=6)
    for side in (-1, 1):
        m.add_box((side * 0.30, -0.28, 2.84), (0.48, 0.16, 0.48), "GothicBloodDark", rot_deg=(4, side * -6, side * 12), taper_bot=(0.76, 0.85))
        pts = [(side * 0.04, -0.47, 2.80), (side * 0.29, -0.41, 2.90), (side * 0.52, -0.17, 2.95)]
        m.add_tube_path(pts, 0.058, "ForgedIron", segments=4)
        m.add_tube_path([(side * 0.48, -0.28, 3.04), (side * 0.66, -0.06, 2.90), (side * 0.54, 0.24, 2.94)], 0.036, "CyberCable", segments=4)

    m.add_loft([(0, 0.01, 2.30, 0.54, 0.38), (0, 0.01, 2.50, 0.56, 0.39)], "ForgedIron", segments=6)
    m.add_box((0, -0.43, 2.40), (0.30, 0.14, 0.26), "IronHighlight", taper_bot=(0.65, 0.8))
    m.add_spike((0, -0.47, 2.28), (0, -0.2, -1.0), 0.18, 0.05, "ForgedIron")

    tabard_grid = [
        [(-0.26, -0.39, 2.34), (0.00, -0.42, 2.34), (0.26, -0.39, 2.34)],
        [(-0.28, -0.43, 1.72), (0.00, -0.46, 1.72), (0.28, -0.41, 1.72)],
        [(-0.22, -0.45, 1.18), (-0.04, -0.48, 1.00), (0.20, -0.43, 1.10)],
    ]
    m.add_cloth_grid(tabard_grid, thickness=0.04, mat_name="CloakBrown")

    # --- UPPER CHEST / RIBCAGE / SHOULDER MANTLE (Bone: Chest) ---
    m.set_bone("Chest")
    m.add_loft([(0, 0.00, 2.98, 0.56, 0.37), (0, -0.02, 3.44, 0.75, 0.44), (0, 0.00, 3.82, 0.42, 0.32)], "DarkUndersuit", segments=6)
    for side in (-1, 1):
        m.add_box((side * 0.34, -0.30, 3.36), (0.60, 0.18, 0.62), "GothicCrimson", rot_deg=(-10, side * -8, side * 16), taper_bot=(0.80, 0.85))
    m.add_box((0, 0.40, 3.34), (1.12, 0.22, 0.90), "GothicBloodDark", rot_deg=(6, 0, 0), taper_bot=(0.74, 0.82))

    spine_pts = [(-0.46, 3.72), (-0.57, 3.48), (-0.50, 3.16), (-0.54, 2.82), (-0.45, 2.52), (-0.34, 2.58), (-0.36, 3.68)]
    m.add_polygon_extrude(spine_pts, 0.14, "YZ", (0, 0, 0), "IronHighlight")
    for zc, wx, dz, yf, rad in [(3.44, 0.72, 0.24, -0.51, 0.072), (3.12, 0.64, 0.20, -0.50, 0.066)]:
        for side in (-1, 1):
            pts = [(side * 0.04, yf, zc), (side * (wx * 0.55), yf + 0.06, zc + dz * 0.65), (side * wx, yf + 0.30, zc + dz)]
            m.add_tube_path(pts, rad, "IronHighlight", segments=4)

    mantle_grid = [
        [(-0.52, -0.30, 3.88), (0.00, -0.38, 3.86), (0.64, -0.32, 3.96), (1.38, -0.04, 3.96), (2.20, 0.50, 3.74)],
        [(-0.42, -0.45, 3.70), (0.12, -0.52, 3.66), (0.86, -0.44, 3.76), (1.64, 0.06, 3.72), (2.42, 0.56, 3.56)],
        [(-0.18, -0.45, 3.56), (0.34, -0.51, 3.44), (1.02, -0.32, 3.40), (1.66, 0.24, 3.30), (2.06, 0.70, 3.38)],
    ]
    m.add_cloth_grid(mantle_grid, thickness=0.05, mat_name="CloakBrown")

    # --- REAR BILLOWING CAPE (Bone: Cloak_Tail for secondary cloth animation!) ---
    m.set_bone("Cloak_Tail")
    cape_grid = [
        [(-0.58, 0.42, 3.86), (-0.16, 0.52, 3.90), (0.34, 0.46, 3.92), (0.88, 0.52, 3.94), (1.36, 0.44, 3.82)],
        [(-0.70, 0.68, 2.66), (-0.22, 0.90, 2.64), (0.36, 0.72, 2.68), (0.94, 0.90, 2.62), (1.58, 0.80, 2.72)],
        [(-0.56, 0.94, 1.18), (-0.18, 1.20, 0.88), (0.34, 0.94, 1.44), (0.88, 1.22, 0.86), (1.44, 1.12, 1.18)],
    ]
    m.add_cloth_grid(cape_grid, thickness=0.048, mat_name="CloakDark")

    # --- LEGS SPLIT AT KNEE (Bones: Thigh_L/Shin_L and Thigh_R/Shin_R) ---
    for side, thigh_b, shin_b in [(+1, "Thigh_L", "Shin_L"), (-1, "Thigh_R", "Shin_R")]:
        x_hip, x_knee, x_foot = side * 0.38, side * 0.42, side * 0.44

        # Upper leg (Thigh)
        m.set_bone(thigh_b)
        m.add_loft([(x_knee, 0.00, 1.24, 0.21, 0.22), (x_hip, 0.00, 2.28, 0.29, 0.30)], "DarkUndersuit", segments=6)
        m.add_box((x_knee * 0.96, -0.26, 1.82), (0.44, 0.16, 0.62), "GothicCrimson", rot_deg=(-6, side * -6, side * -12), taper_bot=(0.76, 0.82))
        m.add_box((x_knee * 0.96 + side * 0.22, -0.04, 1.84), (0.14, 0.42, 0.58), "ForgedIron", rot_deg=(0, side * -10, 0), taper_bot=(0.72, 0.78))
        m.add_spike((x_knee * 0.96 + side * 0.28, -0.04, 2.04), (side * 1.0, -0.2, 0.35), 0.28, 0.055, "IronHighlight")
        m.add_spike((x_knee * 0.96 + side * 0.26, -0.04, 1.72), (side * 1.0, -0.2, 0.25), 0.22, 0.048, "ForgedIron")

        # Lower leg + Knee guard + Sabaton boot (Shin)
        m.set_bone(shin_b)
        m.add_loft([(x_foot, 0.02, 0.34, 0.16, 0.18), (x_knee, 0.00, 1.30, 0.21, 0.22)], "DarkUndersuit", segments=6)
        m.add_box((x_knee, -0.28, 1.28), (0.34, 0.20, 0.38), "GothicCrimson", rot_deg=(8, 0, 0), taper_top=(0.50, 0.7), taper_bot=(0.50, 0.7))
        m.add_box((x_knee, -0.35, 1.28), (0.14, 0.12, 0.40), "IronHighlight", rot_deg=(8, 0, 0), taper_top=(0.30, 0.5), taper_bot=(0.30, 0.5))
        m.add_box((x_foot * 0.97, -0.22, 0.76), (0.38, 0.20, 0.76), "GothicCrimson", rot_deg=(5, 0, 0), taper_bot=(0.74, 0.8))
        m.add_box((x_foot * 0.97, -0.32, 0.76), (0.12, 0.12, 0.74), "ForgedIron", rot_deg=(5, 0, 0), taper_bot=(0.65, 0.7))

        toe_yaw = side * -7.0
        m.add_box((x_foot, -0.02, 0.25), (0.40, 0.46, 0.24), "ForgedIron", rot_deg=(0, 0, toe_yaw), taper_top=(0.82, 0.86))
        m.add_box((x_foot + side * 0.03, -0.30, 0.17), (0.40, 0.58, 0.22), "GothicCrimson", rot_deg=(14, 0, toe_yaw), taper_front=(0.35, 0.45))
        m.add_box((x_foot + side * 0.02, -0.10, 0.045), (0.42, 0.84, 0.09), "DarkUndersuit", rot_deg=(0, 0, toe_yaw), taper_front=(0.55, 1.0))

    # --- RIGHT ARM SPLIT AT ELBOW & WRIST (UpperArm_R -> Forearm_R -> Sword) ---
    m.set_bone("UpperArm_R")
    m.add_box((-0.94, 0.0, 3.52), (0.42, 0.42, 0.42), "DarkUndersuit")
    m.add_box((-1.14, 0.0, 3.66), (0.64, 0.78, 0.34), "GothicCrimson", rot_deg=(0, 26, 0), taper_top=(0.82, 0.84))
    m.add_box((-1.14, 0.0, 3.74), (0.58, 0.82, 0.10), "ForgedIron", rot_deg=(0, 26, 0))
    m.add_box((-1.22, 0.0, 3.34), (0.46, 0.68, 0.28), "GothicBloodDark", rot_deg=(0, 16, 0), taper_bot=(0.85, 0.85))
    for pos, d, ln, r in [
        ((-1.12, 0.00, 3.82), (-0.42, 0.00, 0.92), 0.56, 0.085),
        ((-1.28, -0.18, 3.70), (-0.78, -0.30, 0.62), 0.42, 0.070),
        ((-1.28, 0.18, 3.70), (-0.78, 0.30, 0.62), 0.42, 0.070),
        ((-1.36, 0.00, 3.50), (-0.95, 0.00, 0.34), 0.44, 0.068),
    ]:
        m.add_spike(pos, d, ln, r, "IronHighlight")
    m.add_loft([(-0.98, 0.00, 3.50, 0.22, 0.22), (-1.18, -0.14, 2.78, 0.18, 0.18)], "DarkUndersuit", segments=6)
    m.add_box((-1.14, -0.04, 3.04), (0.28, 0.36, 0.34), "GothicCrimson", rot_deg=(12, -8, 0))

    m.set_bone("Forearm_R")
    m.add_spike((-1.30, 0.04, 2.78), (-0.88, 0.30, 0.25), 0.32, 0.060, "IronHighlight")
    m.add_loft([(-1.18, -0.16, 2.78, 0.18, 0.18, 66), (-1.28, -0.82, 2.45, 0.15, 0.15, 66)], "DarkUndersuit", segments=6)
    m.add_box((-1.25, -0.48, 2.62), (0.34, 0.56, 0.32), "GothicCrimson", rot_deg=(-22, 0, 6), taper_front=(0.82, 0.82))
    m.add_spike((-1.38, -0.44, 2.64), (-0.92, 0.0, 0.35), 0.28, 0.052, "ForgedIron")
    m.add_box((-1.28, -0.86, 2.42), (0.26, 0.28, 0.26), "ForgedIron", rot_deg=(-18, 0, 0))

    m.set_bone("Sword")
    sw_orig = Vector((-1.30, -0.90, 2.40))
    sw_rot = (10, 0, -10)
    p, r = local_xform(sw_orig, sw_rot, (0, 0.12, 0), (90, 0, 0))
    m.add_box(p, (0.14, 0.14, 0.62), "DarkUndersuit", rot_deg=r)
    p, r = local_xform(sw_orig, sw_rot, (0, 0.48, 0))
    m.add_box(p, (0.18, 0.22, 0.22), "ForgedIron", rot_deg=r, taper_back=(0.4, 0.4))
    p, r = local_xform(sw_orig, sw_rot, (0, -0.24, 0))
    m.add_box(p, (0.22, 0.26, 0.44), "ForgedIron", rot_deg=r)
    for sz in (-1, 1):
        wing_pts = [(-0.14, sz * 0.14), (-0.34, sz * 0.20), (-0.54, sz * 0.56), (-0.28, sz * 0.42), (-0.12, sz * 0.28)]
        m.add_polygon_extrude(wing_pts, 0.11, "YZ", sw_orig, "GothicCrimson", rot_deg=sw_rot)
    p, r = local_xform(sw_orig, sw_rot, (0, -0.24, 0))
    m.add_box(p, (0.26, 0.16, 0.16), "EmissiveHotCore", rot_deg=r)

    blade_pts = [
        (-0.32, 0.20), (-0.64, 0.28), (-0.82, 0.16), (-1.24, 0.25), (-1.42, 0.15),
        (-2.54, 0.17), (-3.14, 0.00), (-2.54, -0.17),
        (-1.42, -0.15), (-1.24, -0.25), (-0.82, -0.16), (-0.64, -0.28), (-0.32, -0.20),
    ]
    m.add_polygon_extrude(blade_pts, 0.105, "YZ", sw_orig, "ForgedIron", rot_deg=sw_rot)
    vein_pts = [(-0.38, 0.048), (-2.42, 0.032), (-2.84, 0.00), (-2.42, -0.032), (-0.38, -0.048)]
    m.add_polygon_extrude(vein_pts, 0.14, "YZ", sw_orig, "EmissiveRed", rot_deg=sw_rot)
    core_pts = [(-0.44, 0.022), (-2.26, 0.016), (-2.64, 0.00), (-2.26, -0.016), (-0.44, -0.022)]
    m.add_polygon_extrude(core_pts, 0.155, "YZ", sw_orig, "EmissiveHotCore", rot_deg=sw_rot)

    # --- LEFT ARM SPLIT AT ELBOW (UpperArm_L -> Forearm_L + Shield) ---
    m.set_bone("UpperArm_L")
    m.add_loft([(0.96, 0.00, 3.46, 0.20, 0.20), (1.16, -0.18, 2.78, 0.17, 0.17)], "DarkUndersuit", segments=6)
    m.add_box((1.14, -0.05, 3.10), (0.26, 0.36, 0.34), "ForgedIron", rot_deg=(12, 8, 0))

    m.set_bone("Forearm_L")
    m.add_loft([(1.16, -0.20, 2.78, 0.18, 0.18, 72), (1.20, -0.84, 2.54, 0.15, 0.15, 72)], "DarkUndersuit", segments=6)
    m.add_box((1.18, -0.52, 2.66), (0.32, 0.54, 0.30), "ForgedIron", rot_deg=(-18, 0, -4))
    m.add_box((1.20, -0.86, 2.52), (0.24, 0.26, 0.24), "ForgedIron", rot_deg=(-16, 0, 0))

    sh_orig = Vector((1.44, -0.78, 2.48))
    sh_rot = (-10, 8, -28)
    p, r = local_xform(sh_orig, sh_rot, (-0.12, 0.0, 0.04))
    m.add_box(p, (0.14, 0.54, 0.38), "DarkUndersuit", rot_deg=r)
    outer_pts = [(0.00, 1.06), (0.58, 0.84), (0.66, 0.28), (0.50, -0.52), (0.00, -1.24), (-0.50, -0.52), (-0.66, 0.28), (-0.58, 0.84)]
    m.add_polygon_extrude(outer_pts, 0.14, "YZ", sh_orig, "ForgedIron", rot_deg=sh_rot)
    inner_pts = [(0.00, 0.90), (0.46, 0.72), (0.53, 0.24), (0.39, -0.44), (0.00, -1.04), (-0.39, -0.44), (-0.53, 0.24), (-0.46, 0.72)]
    p, _ = local_xform(sh_orig, sh_rot, (0.06, 0.0, 0.0))
    m.add_polygon_extrude(inner_pts, 0.07, "YZ", p, "GothicCrimson", rot_deg=sh_rot)

    p, r = local_xform(sh_orig, sh_rot, (0.10, 0.0, -0.06))
    m.add_box(p, (0.09, 0.14, 1.94), "IronHighlight", rot_deg=r, taper_bot=(0.6, 0.6))
    for ry_sign in (-1, 1):
        for ang_deg, rib_len, z_off in [(38, 0.54, 0.24), (0, 0.52, 0.02), (-38, 0.46, -0.26)]:
            p, r = local_xform(sh_orig, sh_rot, (0.10, ry_sign * 0.26, z_off), (ry_sign * ang_deg, 0, 0))
            m.add_box(p, (0.085, rib_len, 0.075), "ForgedIron", rot_deg=r)

    base_rot_m = Euler([math.radians(a) for a in sh_rot], "XYZ").to_matrix()
    for lp, ld, slen in [
        ((0.02, 0.00, 1.06), (0.1, 0.0, 1.0), 0.26),
        ((0.02, 0.58, 0.84), (0.2, 0.7, 0.7), 0.22),
        ((0.02, -0.58, 0.84), (0.2, -0.7, 0.7), 0.22),
        ((0.02, 0.00, -1.24), (0.1, 0.0, -1.0), 0.24),
    ]:
        wp, _ = local_xform(sh_orig, sh_rot, lp)
        m.add_spike(wp, (base_rot_m @ Vector(ld)).normalized(), slen, 0.05, "IronHighlight")

    p, r = local_xform(sh_orig, sh_rot, (0.13, 0.0, 0.04))
    m.add_box(p, (0.10, 0.36, 0.50), "ForgedIron", rot_deg=r, taper_bot=(0.6, 0.7))
    p, r = local_xform(sh_orig, sh_rot, (0.185, 0.0, 0.15))
    m.add_box(p, (0.055, 0.28, 0.075), "EmissiveRed", rot_deg=r)
    p, r = local_xform(sh_orig, sh_rot, (0.185, 0.0, -0.02))
    m.add_box(p, (0.055, 0.085, 0.32), "EmissiveRed", rot_deg=r, taper_bot=(0.35, 0.35))
    p, r = local_xform(sh_orig, sh_rot, (0.20, 0.0, 0.11))
    m.add_box(p, (0.04, 0.11, 0.11), "EmissiveHotCore", rot_deg=r)

    return m.build_single_object(col)


# ---------------------------------------------------------------------------
# 2. 14-Bone Articulated Armature (clean vertical +Z / -Z axes, zero roll)
# ---------------------------------------------------------------------------
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_detailed_armature(col, mesh_obj):
    arm_data = bpy.data.armatures.new("SentinelDetailedRig")
    arm_obj = bpy.data.objects.new("SentinelDetailedRig", arm_data)
    col.objects.link(arm_obj)
    arm_obj.show_in_front = True

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent is not None:
            b.parent = parent
        return b

    b_root = add_bone("Root", (0.0, 0.0, 2.35), (0.0, 0.0, 2.70))
    b_spine = add_bone("Spine", (0.0, 0.0, 2.38), (0.0, 0.0, 3.04), b_root)
    b_chest = add_bone("Chest", (0.0, 0.0, 3.04), (0.0, 0.0, 3.84), b_spine)
    add_bone("Head", (0.0, -0.02, 3.88), (0.0, -0.02, 4.95), b_chest)
    add_bone("Cloak_Tail", (0.25, 0.48, 3.86), (0.25, 0.48, 1.40), b_chest)

    b_ua_l = add_bone("UpperArm_L", (0.96, 0.0, 3.50), (0.96, 0.0, 2.80), b_chest)
    add_bone("Forearm_L", (1.16, -0.18, 2.78), (1.16, -0.18, 2.15), b_ua_l)

    b_ua_r = add_bone("UpperArm_R", (-0.96, 0.0, 3.50), (-0.96, 0.0, 2.80), b_chest)
    b_fa_r = add_bone("Forearm_R", (-1.18, -0.14, 2.78), (-1.18, -0.14, 2.15), b_ua_r)
    add_bone("Sword", (-1.30, -0.90, 2.40), (-1.30, -0.90, 1.75), b_fa_r)

    b_th_l = add_bone("Thigh_L", (0.38, 0.0, 2.28), (0.38, 0.0, 1.28), b_root)
    add_bone("Shin_L", (0.42, 0.0, 1.28), (0.42, 0.0, 0.05), b_th_l)

    b_th_r = add_bone("Thigh_R", (-0.38, 0.0, 2.28), (-0.38, 0.0, 1.28), b_root)
    add_bone("Shin_R", (-0.42, 0.0, 1.28), (-0.42, 0.0, 0.05), b_th_r)

    bpy.ops.object.mode_set(mode="OBJECT")

    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    return arm_obj


# ---------------------------------------------------------------------------
# 3. 6 Detailed Expressive Animations (30 FPS, Secondary Motion, Knees & Elbows)
# ---------------------------------------------------------------------------
def build_detailed_animations(arm_obj):
    scene = bpy.context.scene
    scene.render.fps = 30
    arm_obj.animation_data_create()
    adt = arm_obj.animation_data

    all_bone_names = [pb.name for pb in arm_obj.pose.bones]

    def reset_pose():
        for pb in arm_obj.pose.bones:
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)

    def set_key(frame: int, bone_poses: dict):
        """
        World-intuitive posing:
          - UP_BONES (+Z): (pitch_fwd+, yaw_left+, roll_right+), loc=(world_dx, world_dy, world_dz)
          - DOWN_BONES (-Z): (pitch_back+/fwd-, yaw_left+, roll_abduct)
            Note: for knees (`Shin_L`/`Shin_R`), POSITIVE pitch bends the shin BACKWARD (natural knee bend!)
                  for elbows (`Forearm_L`/`Forearm_R`), NEGATIVE pitch bends forearm UP/FORWARD!
                  for `Cloak_Tail`, POSITIVE pitch billows the cape BACKWARD (+Y) in the wind!
        """
        for bname in all_bone_names:
            val = bone_poses.get(bname, (0, 0, 0))
            pb = arm_obj.pose.bones[bname]
            if isinstance(val[0], tuple):
                rot_w, loc_w = val
                dx, dy, dz = loc_w
                pb.location = (dx, dz, -dy) if bname in UP_BONES else (dx, -dz, dy)
                pb.keyframe_insert(data_path="location", frame=frame)
            else:
                rot_w = val
                if bname == "Root":
                    pb.location = (0.0, 0.0, 0.0)
                    pb.keyframe_insert(data_path="location", frame=frame)
            pitch, yaw, roll = rot_w
            if bname in UP_BONES:
                pb.rotation_euler = (math.radians(pitch), math.radians(yaw), math.radians(roll))
            else:
                pb.rotation_euler = (math.radians(pitch), math.radians(-yaw), math.radians(roll))
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)

    def create_action(name: str, keyframes: list):
        act = bpy.data.actions.new(name=name)
        act.use_fake_user = True
        adt.action = act
        reset_pose()
        for frame, poses in keyframes:
            set_key(frame, poses)
        track = adt.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.name = name
        track.mute = True
        return act

    # Shared ready combat guard base (slightly bent athletic knees, vigilant gothic knight stance!)
    guard = {
        "Root": ((0, 0, 0), (0, 0, -0.06)),
        "Spine": (4, -6, 0),
        "Chest": (3, -6, 0),
        "Head": (-5, 11, 0),
        "Cloak_Tail": (6, 0, 2),
        "Thigh_L": (-14, 0, 2),
        "Shin_L": (18, 0, 0),
        "Thigh_R": (-8, 0, -2),
        "Shin_R": (12, 0, 0),
        "UpperArm_L": (-10, -8, 6),
        "Forearm_L": (-14, -10, 0),
        "UpperArm_R": (6, 6, -6),
        "Forearm_R": (-16, 4, 0),
        "Sword": (-6, 0, 0),
    }

    # 1. IDLE_DETAILED (60 frames: 2-stage breathing, subtle head scan, cape wind billow)
    act_idle = create_action(
        "Idle_Detailed",
        [
            (1, guard),
            (16, {
                **guard,
                "Root": ((0, 0, 0), (0, 0, -0.02)),
                "Spine": (2, -4, 0),
                "Chest": (-1, -4, 0),
                "Head": (-2, 16, -2),   # Vigilant glance slightly left
                "Cloak_Tail": (13, 0, 4),
                "UpperArm_L": (-14, -10, 8),
                "Forearm_L": (-18, -12, 0),
                "UpperArm_R": (2, 8, -8),
                "Forearm_R": (-20, 6, 0),
                "Sword": (-10, 0, 0),
            }),
            (31, {
                **guard,
                "Root": ((0, 0, 0), (0, 0, -0.07)),
                "Spine": (5, -8, 0),
                "Chest": (4, -8, 0),
                "Head": (-6, 6, 2),     # Scans back right
                "Cloak_Tail": (5, 0, -1),
                "UpperArm_L": (-8, -6, 5),
                "Forearm_L": (-12, -8, 0),
                "UpperArm_R": (8, 5, -5),
                "Forearm_R": (-14, 3, 0),
                "Sword": (-4, 0, 0),
            }),
            (46, {
                **guard,
                "Root": ((0, 0, 0), (0, 0, -0.02)),
                "Spine": (2, -5, 0),
                "Chest": (0, -3, 0),
                "Head": (-3, -4, 0),    # Glances slightly toward sword side
                "Cloak_Tail": (15, 0, 3),
                "UpperArm_L": (-13, -9, 7),
                "Forearm_L": (-17, -11, 0),
                "UpperArm_R": (3, 7, -7),
                "Forearm_R": (-19, 5, 0),
                "Sword": (-9, 0, 0),
            }),
            (61, guard),
        ],
    )

    # 2. WALK_DETAILED (32 frames: Contact -> Down -> Passing -> Up with true knee bends & cape drag!)
    act_walk = create_action(
        "Walk_Detailed",
        [
            # Frame 1: Left heel contact, right toe push-off
            (1, {
                "Root": ((0, 0, 0), (0, 0, -0.08)),
                "Spine": (6, 8, 2),
                "Chest": (6, -14, -2),
                "Head": (-8, 8, 0),
                "Cloak_Tail": (10, 0, 4),
                "Thigh_L": (-30, 0, 0),
                "Shin_L": (8, 0, 0),
                "Thigh_R": (22, 0, 0),
                "Shin_R": (26, 0, 0),
                "UpperArm_L": (6, -6, 6),
                "Forearm_L": (-16, -10, 0),
                "UpperArm_R": (-14, 4, -8),
                "Forearm_R": (-12, 2, 0),
                "Sword": (4, 0, 0),
            }),
            # Frame 5: Down / weight absorption on Left leg!
            (5, {
                "Root": ((0, 0, 0), (0, 0, -0.18)),
                "Spine": (9, 5, 3),
                "Chest": (8, -8, -3),
                "Head": (-11, 4, 0),
                "Cloak_Tail": (12, 0, 6),
                "Thigh_L": (-24, 0, 0),
                "Shin_L": (30, 0, 0),   # Absorbs heavy armor weight!
                "Thigh_R": (10, 0, 0),
                "Shin_R": (46, 0, 0),   # Trailing foot lifts cleanly!
                "UpperArm_L": (2, -8, 6),
                "Forearm_L": (-20, -10, 0),
                "UpperArm_R": (-10, 2, -10),
                "Forearm_R": (-14, 2, 0),
                "Sword": (6, 0, 0),
            }),
            # Frame 9: Passing (Left planted, Right knee driving high forward!)
            (9, {
                "Root": ((0, 0, 0), (0, 0, 0.04)),
                "Spine": (5, 0, 0),
                "Chest": (4, 0, 0),
                "Head": (-6, 0, 0),
                "Cloak_Tail": (8, 0, 0),
                "Thigh_L": (4, 0, 0),
                "Shin_L": (6, 0, 0),
                "Thigh_R": (-28, 0, 0),
                "Shin_R": (44, 0, 0),
                "UpperArm_L": (-8, -10, 6),
                "Forearm_L": (-18, -10, 0),
                "UpperArm_R": (4, 4, -8),
                "Forearm_R": (-12, 2, 0),
                "Sword": (4, 0, 0),
            }),
            # Frame 17: Right heel contact, Left push-off
            (17, {
                "Root": ((0, 0, 0), (0, 0, -0.08)),
                "Spine": (6, -8, -2),
                "Chest": (6, 14, 2),
                "Head": (-8, -8, 0),
                "Cloak_Tail": (10, 0, -4),
                "Thigh_L": (22, 0, 0),
                "Shin_L": (26, 0, 0),
                "Thigh_R": (-30, 0, 0),
                "Shin_R": (8, 0, 0),
                "UpperArm_L": (-18, -12, 8),
                "Forearm_L": (-20, -10, 0),
                "UpperArm_R": (10, 6, -10),
                "Forearm_R": (-10, 2, 0),
                "Sword": (8, 0, 0),
            }),
            # Frame 21: Down / weight absorption on Right leg!
            (21, {
                "Root": ((0, 0, 0), (0, 0, -0.18)),
                "Spine": (9, -5, -3),
                "Chest": (8, 8, 3),
                "Head": (-11, -4, 0),
                "Cloak_Tail": (12, 0, -6),
                "Thigh_L": (10, 0, 0),
                "Shin_L": (46, 0, 0),
                "Thigh_R": (-24, 0, 0),
                "Shin_R": (30, 0, 0),
                "UpperArm_L": (-14, -10, 8),
                "Forearm_L": (-24, -10, 0),
                "UpperArm_R": (6, 4, -10),
                "Forearm_R": (-12, 2, 0),
                "Sword": (6, 0, 0),
            }),
            # Frame 25: Passing (Right planted, Left knee driving forward!)
            (25, {
                "Root": ((0, 0, 0), (0, 0, 0.04)),
                "Spine": (5, 0, 0),
                "Chest": (4, 0, 0),
                "Head": (-6, 0, 0),
                "Cloak_Tail": (8, 0, 0),
                "Thigh_L": (-28, 0, 0),
                "Shin_L": (44, 0, 0),
                "Thigh_R": (4, 0, 0),
                "Shin_R": (6, 0, 0),
                "UpperArm_L": (-4, -8, 6),
                "Forearm_L": (-18, -10, 0),
                "UpperArm_R": (-4, 4, -8),
                "Forearm_R": (-12, 2, 0),
                "Sword": (4, 0, 0),
            }),
            (33, {
                "Root": ((0, 0, 0), (0, 0, -0.08)),
                "Spine": (6, 8, 2),
                "Chest": (6, -14, -2),
                "Head": (-8, 8, 0),
                "Cloak_Tail": (10, 0, 4),
                "Thigh_L": (-30, 0, 0),
                "Shin_L": (8, 0, 0),
                "Thigh_R": (22, 0, 0),
                "Shin_R": (26, 0, 0),
                "UpperArm_L": (6, -6, 6),
                "Forearm_L": (-16, -10, 0),
                "UpperArm_R": (-14, 4, -8),
                "Forearm_R": (-12, 2, 0),
                "Sword": (4, 0, 0),
            }),
        ],
    )

    # 3. ATTACK_COMBO (48 frames: 2-Hit Heavy Diagonal Slash -> Backhand Cleave with wrist whip & cape whip!)
    act_combo = create_action(
        "Attack_Combo",
        [
            (1, guard),
            # Hit 1 Anticipation (frame 10): deep crouch coil right, shield forward, sword high overhead!
            (10, {
                "Root": ((0, 0, 0), (0, 0.16, -0.18)),
                "Spine": (-4, -18, -3),
                "Chest": (-10, -24, -4),
                "Head": (12, 38, 0),
                "Cloak_Tail": (22, 18, 12),
                "Thigh_L": (-26, 0, 4),
                "Shin_L": (30, 0, 0),
                "Thigh_R": (16, 0, -4),
                "Shin_R": (18, 0, 0),
                "UpperArm_L": (-24, -20, 10),
                "Forearm_L": (-28, -22, 0),
                "UpperArm_R": (-66, -24, -24),
                "Forearm_R": (-38, -10, 0),
                "Sword": (-32, 0, -14),  # Cocked wrist back for whip!
            }),
            # Hit 1 Impact (frame 16): explosive lunge + diagonal right-to-left cleave!
            (16, {
                "Root": ((0, 0, 0), (0, -0.34, -0.14)),
                "Spine": (8, 12, 3),
                "Chest": (10, 16, 4),
                "Head": (-14, -24, 0),
                "Cloak_Tail": (14, -14, -10),  # Sleek dynamic trail behind torso!
                "Thigh_L": (18, 0, 2),
                "Shin_L": (14, 0, 0),
                "Thigh_R": (-32, 0, -2),
                "Shin_R": (32, 0, 0),
                "UpperArm_L": (18, 16, 20),
                "Forearm_L": (-10, 8, 0),
                "UpperArm_R": (-44, 30, 10),
                "Forearm_R": (-16, 12, 0),
                "Sword": (-14, 14, 10),   # Sweeping forward diagonal cleave across chest!
            }),
            # Hit 2 Coil Low-Left (frame 24): dips low for reverse backhand cleave!
            (24, {
                "Root": ((0, 0, 0), (0, -0.26, -0.24)),
                "Spine": (12, 20, 4),
                "Chest": (12, 28, 6),
                "Head": (-18, -40, 0),
                "Cloak_Tail": (8, -14, -8),
                "Thigh_L": (10, 0, 4),
                "Shin_L": (28, 0, 0),
                "Thigh_R": (-36, 0, -4),
                "Shin_R": (42, 0, 0),
                "UpperArm_L": (10, 12, 18),
                "Forearm_L": (-24, -10, 0),
                "UpperArm_R": (-26, 48, 22),
                "Forearm_R": (-24, 18, 0),
                "Sword": (-16, 20, 14),
            }),
            # Hit 2 Backhand Finisher Cleave (frame 31): snaps violently left-to-right!
            (31, {
                "Root": ((0, 0, 0), (0, -0.44, -0.06)),
                "Spine": (8, -16, -4),
                "Chest": (6, -26, -6),
                "Head": (-12, 36, 0),
                "Cloak_Tail": (20, 16, 12),
                "Thigh_L": (-26, 0, 4),
                "Shin_L": (22, 0, 0),
                "Thigh_R": (16, 0, -4),
                "Shin_R": (16, 0, 0),
                "UpperArm_L": (-22, -24, 12),
                "Forearm_L": (-24, -20, 0),
                "UpperArm_R": (-48, -42, -28),
                "Forearm_R": (-12, -16, 0),
                "Sword": (-14, -18, -12),
            }),
            # Overshoot settle (frame 37)
            (37, {
                "Root": ((0, 0, 0), (0, -0.28, -0.10)),
                "Spine": (6, -12, -2),
                "Chest": (4, -18, -2),
                "Head": (-8, 26, 0),
                "Cloak_Tail": (12, 8, 6),
                "Thigh_L": (-20, 0, 2),
                "Shin_L": (22, 0, 0),
                "Thigh_R": (6, 0, -2),
                "Shin_R": (14, 0, 0),
                "UpperArm_L": (-16, -16, 8),
                "Forearm_L": (-20, -14, 0),
                "UpperArm_R": (-16, -24, -16),
                "Forearm_R": (-10, -6, 0),
                "Sword": (0, -6, 0),
            }),
            (49, guard),
        ],
    )

    # 4. PHANTOMSTEP (36 frames: signature Paso Fantasma predator dash -> ambush finisher cut!)
    act_phantom = create_action(
        "PhantomStep",
        [
            (1, guard),
            # Low predator crouch (frame 7)
            (7, {
                "Root": ((0, 0, 0), (0, 0.14, -0.44)),
                "Spine": (22, -12, 0),
                "Chest": (18, -14, 0),
                "Head": (-32, 24, 0),
                "Cloak_Tail": (-10, 0, 4),
                "Thigh_L": (-46, 0, 6),
                "Shin_L": (62, 0, 0),
                "Thigh_R": (-16, 0, -6),
                "Shin_R": (54, 0, 0),
                "UpperArm_L": (-20, -26, 10),
                "Forearm_L": (-28, -24, 0),
                "UpperArm_R": (26, -20, -26),
                "Forearm_R": (-14, -12, 0),
                "Sword": (-6, -10, 0),
            }),
            # Hyper-speed forward aerodynamic dash streak (frame 15)
            (15, {
                "Root": ((0, 0, 0), (0, -0.60, -0.26)),
                "Spine": (22, -14, 0),
                "Chest": (18, -18, 0),
                "Head": (-34, 28, 0),
                "Cloak_Tail": (16, 0, 6),  # Total ~56 deg — sleek horizontal trail behind back!
                "Thigh_L": (-36, 0, 4),
                "Shin_L": (42, 0, 0),
                "Thigh_R": (46, 0, -4),
                "Shin_R": (38, 0, 0),
                "UpperArm_L": (-14, -22, 12),
                "Forearm_L": (-24, -20, 0),
                "UpperArm_R": (28, -22, -34),
                "Forearm_R": (-16, -12, 0),
                "Sword": (-10, -12, -10),
            }),
            # Instant ambush cross-slash finisher (frame 22)
            (22, {
                "Root": ((0, 0, 0), (0, -0.78, -0.14)),
                "Spine": (12, 18, 4),
                "Chest": (12, 24, 6),
                "Head": (-20, -36, 0),
                "Cloak_Tail": (18, -18, -10),
                "Thigh_L": (22, 0, 4),
                "Shin_L": (18, 0, 0),
                "Thigh_R": (-38, 0, -4),
                "Shin_R": (38, 0, 0),
                "UpperArm_L": (16, 18, 22),
                "Forearm_L": (-12, 8, 0),
                "UpperArm_R": (-46, 36, 14),
                "Forearm_R": (-16, 16, 0),
                "Sword": (-14, 16, 12),
            }),
            (37, guard),
        ],
    )

    # 5. HITSTUN (20 frames: sharp impact stagger & recovery)
    act_hitstun = create_action(
        "Hitstun",
        [
            (1, guard),
            (5, {
                "Root": ((0, 0, 0), (0, 0.30, -0.14)),
                "Spine": (-16, 12, 6),
                "Chest": (-22, 16, 6),
                "Head": (-24, -18, -6),
                "Cloak_Tail": (-12, -12, -8),
                "Thigh_L": (-22, 0, 8),
                "Shin_L": (24, 0, 0),
                "Thigh_R": (10, 0, -8),
                "Shin_R": (20, 0, 0),
                "UpperArm_L": (-26, 20, 28),
                "Forearm_L": (-18, 12, 0),
                "UpperArm_R": (-32, -22, -28),
                "Forearm_R": (-20, -14, 0),
                "Sword": (-14, 0, 0),
            }),
            (12, {
                "Root": ((0, 0, 0), (0, 0.16, -0.10)),
                "Spine": (-4, 4, 2),
                "Chest": (-6, 6, 2),
                "Head": (-8, -6, 0),
                "Cloak_Tail": (14, 6, 4),
                "Thigh_L": (-16, 0, 4),
                "Shin_L": (20, 0, 0),
                "Thigh_R": (-2, 0, -4),
                "Shin_R": (16, 0, 0),
                "UpperArm_L": (-14, 4, 14),
                "Forearm_L": (-16, -2, 0),
                "UpperArm_R": (-10, -4, -14),
                "Forearm_R": (-16, 0, 0),
                "Sword": (-6, 0, 0),
            }),
            (21, guard),
        ],
    )

    # 6. DEATH_DETAILED (42 frames: hit recoil -> drop to one knee -> collapse flat onto floor + cape settle)
    act_death = create_action(
        "Death_Detailed",
        [
            (1, guard),
            # Sharp lethal recoil (frame 7)
            (7, {
                "Root": ((-14, 0, 0), (0, 0.28, -0.16)),
                "Spine": (-12, -8, 0),
                "Chest": (-18, -10, 0),
                "Head": (-24, 12, 0),
                "Cloak_Tail": (-8, 0, 0),
                "Thigh_L": (-20, 0, 6),
                "Shin_L": (26, 0, 0),
                "Thigh_R": (12, 0, -6),
                "Shin_R": (20, 0, 0),
                "UpperArm_L": (-22, 16, 24),
                "Forearm_L": (-24, 10, 0),
                "UpperArm_R": (-28, -18, -26),
                "Forearm_R": (-26, -12, 0),
                "Sword": (-10, 0, 0),
            }),
            # Drops heavily onto right knee (frame 17)
            (17, {
                "Root": ((8, 0, 0), (0, 0.42, -0.82)),
                "Spine": (18, -6, 0),
                "Chest": (20, -8, 0),
                "Head": (10, 6, 0),
                "Cloak_Tail": (-4, 0, 4),
                "Thigh_L": (-64, 0, 6),
                "Shin_L": (68, 0, 0),    # Left foot planted, knee bent!
                "Thigh_R": (6, 0, -6),
                "Shin_R": (88, 0, 0),    # Right knee hits the floor!
                "UpperArm_L": (-10, -14, 16),
                "Forearm_L": (-14, -8, 0),
                "UpperArm_R": (10, -8, -18),
                "Forearm_R": (12, 0, 0),
                "Sword": (16, 0, 0),
            }),
            # Collapses backward onto the ground (frame 32)
            (32, {
                "Root": ((-86, 6, 0), (0, 1.50, -1.82)),
                "Spine": (-2, 0, 0),
                "Chest": (-2, 0, 0),
                "Head": (-10, -10, 0),
                "Cloak_Tail": (12, 0, 0),  # Still trailing slightly above floor
                "Thigh_L": (-10, 0, 10),
                "Shin_L": (14, 0, 0),
                "Thigh_R": (-4, 0, -12),
                "Shin_R": (10, 0, 0),
                "UpperArm_L": (-12, 14, 38),
                "Forearm_L": (-18, 10, 0),
                "UpperArm_R": (-16, -16, -42),
                "Forearm_R": (-14, -10, 0),
                "Sword": (20, -12, 0),
            }),
            # Final cape & limb settle (frame 42)
            (43, {
                "Root": ((-87, 6, 0), (0, 1.52, -1.84)),
                "Spine": (0, 0, 0),
                "Chest": (0, 0, 0),
                "Head": (-8, -12, 0),
                "Cloak_Tail": (-4, 0, 0),  # Cape settles flat under back!
                "Thigh_L": (-8, 0, 12),
                "Shin_L": (10, 0, 0),
                "Thigh_R": (-2, 0, -14),
                "Shin_R": (6, 0, 0),
                "UpperArm_L": (-8, 16, 42),
                "Forearm_L": (-14, 12, 0),
                "UpperArm_R": (-12, -18, -46),
                "Forearm_R": (-10, -12, 0),
                "Sword": (24, -14, 0),
            }),
        ],
    )

    adt.action = act_combo
    scene.frame_start = 1
    scene.frame_end = 48
    return {
        "Idle_Detailed": act_idle,
        "Walk_Detailed": act_walk,
        "Attack_Combo": act_combo,
        "PhantomStep": act_phantom,
        "Hitstun": act_hitstun,
        "Death_Detailed": act_death,
    }


def render_poses_and_export(enemy_col, arm_obj, mesh_obj, actions):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 36
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 800
    scene.render.resolution_y = 800
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("GothicWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.025, 0.032, 0.055, 1.0)
    bg.inputs["Strength"].default_value = 0.75

    studio_col = bpy.data.collections.new("RenderStudio")
    scene.collection.children.link(studio_col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=10.0, depth=0.1, location=(0, 0, -0.05))
    floor = bpy.context.active_object
    floor.name = "GothicFloor"
    for c in list(floor.users_collection):
        c.objects.unlink(floor)
    studio_col.objects.link(floor)
    fmat = bpy.data.materials.new("WetSlateFloor")
    fmat.use_nodes = True
    bsdf = fmat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.024, 0.026, 0.036, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.28
    bsdf.inputs["Metallic"].default_value = 0.35
    floor.data.materials.append(fmat)

    def add_light(name, loc, target, energy, size, color):
        ld = bpy.data.lights.new(name=name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        studio_col.objects.link(lo)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    add_light("KeyLight", (-4.2, -6.4, 6.8), (0, 0, 2.4), 540, 3.6, (1.0, 0.92, 0.88))
    add_light("GothicRedBounce", (-5.5, -2.5, 2.2), (0, 0, 2.0), 260, 4.0, (1.0, 0.24, 0.20))
    add_light("CyberCyanRim", (5.2, 4.8, 5.8), (0, 0, 2.6), 520, 3.5, (0.45, 0.82, 1.0))

    cam_data = bpy.data.cameras.new("RenderCam")
    cam_obj = bpy.data.objects.new("RenderCam", cam_data)
    studio_col.objects.link(cam_obj)
    scene.camera = cam_obj

    shots = [
        ("01_walk_knee", "Walk_Detailed", 5, (-4.8, -7.8, 3.5), (0.0, -0.1, 2.40), 46),
        ("02_combo_slash1", "Attack_Combo", 16, (-4.8, -7.8, 3.5), (0.0, -0.35, 2.35), 46),
        ("03_phantom_dash", "PhantomStep", 15, (-5.4, -7.6, 3.4), (0.0, -0.45, 2.15), 44),
        ("04_death_kneel", "Death_Detailed", 17, (-4.8, -7.6, 3.2), (0.0, 0.25, 1.80), 46),
    ]
    for sname, act_name, frame, loc, target, lens in shots:
        arm_obj.animation_data.action = actions[act_name]
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        cam_obj.data.lens = lens
        cam_obj.location = Vector(loc)
        cam_obj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        out_png = os.path.join(RENDER_DIR, f"EnemyGothicSentinel_Detailed_{sname}.png")
        scene.render.filepath = out_png
        bpy.ops.render.render(write_still=True)
        print(f"Rendered detailed pose: {out_png}")

    # Default active timeline action = Attack_Combo
    arm_obj.animation_data.action = actions["Attack_Combo"]
    scene.frame_set(1)
    scene.frame_start = 1
    scene.frame_end = 48

    for obj in list(studio_col.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(studio_col)

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.fbx(
        filepath=FBX_OUT,
        use_selection=True,
        global_scale=1.0,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="Z",
        axis_up="Y",
        use_mesh_modifiers=False,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=True,
        bake_anim_use_all_bones=True,
        bake_anim_use_nla_strips=False,
        bake_anim_use_all_actions=True,
        bake_anim_force_startend_keying=True,
        path_mode="AUTO",
    )
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"Exported detailed animated assets: {BLEND_OUT} & {FBX_OUT}")
    print(f"Bones ({len(arm_obj.data.bones)}): {[b.name for b in arm_obj.data.bones]}")
    print(f"Actions ({len(bpy.data.actions)}): {[a.name for a in bpy.data.actions]}")


def main():
    reset_scene()
    scene = bpy.context.scene
    col = bpy.data.collections.new("EnemyGothicSentinel_Detailed")
    scene.collection.children.link(col)

    mesh_obj = build_detailed_mesh(col)
    arm_obj = build_detailed_armature(col, mesh_obj)
    actions = build_detailed_animations(arm_obj)
    render_poses_and_export(col, arm_obj, mesh_obj, actions)


if __name__ == "__main__":
    main()
