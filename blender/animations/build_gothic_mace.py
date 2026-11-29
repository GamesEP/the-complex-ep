"""
Builds, rigs (14 bones), animates (6 detailed 30 FPS actions), renders, and exports
the Gothic-Cyberpunk Mace Juggernaut (`EnemyGothicMace`) from Reference Image 1.

Outputs in `blender/animations/`:
  - `EnemyGothicMace_Detailed.blend`
  - `EnemyGothicMace_Detailed.fbx`
  - `EnemyGothicMace_Roblox.glb` (1 single MeshPart with embedded PBR palette textures!)
  - `renders/EnemyGothicMace_{01_hero,02_slam_peak,03_smash_impact}.png`
"""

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

SCALE = 1.32  # Game-ready ~1.3x scale matching EnemyMelee Gothic Sentinel (heavy juggernaut bulk!)


def build_mace_juggernaut():
    reset_scene()
    col = bpy.data.collections.new("EnemyGothicMace")
    bpy.context.scene.collection.children.link(col)

    b = GothicMeshBuilder("EnemyGothicMace")

    # =========================================================================
    # 1. SPINE (Pelvis, heavy belt, crimson tassets, tattered tabard & chains)
    # =========================================================================
    b.set_bone("Spine")
    b.add_box((0, 0.0, 2.38), (1.36, 0.92, 0.50), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0.0, 2.40), (1.44, 0.98, 0.24), "ForgedIron")
    b.add_box((0, -0.50, 2.40), (0.36, 0.14, 0.30), "IronHighlight", taper_bot=(0.70, 0.80))

    # Tattered weathered front & rear tabard loincloth
    b.add_box((0, -0.45, 1.54), (0.56, 0.08, 1.48), "CloakBrown", rot_deg=(-4, 0, 0), taper_bot=(0.84, 0.90))
    for sx, h_off in ((-0.18, 0.72), (0.0, 0.64), (0.18, 0.76)):
        b.add_spike((sx, -0.49, 0.90), (0, -0.05, -1), 0.38, 0.11, "CloakDark", sides=3)
    b.add_box((0, 0.44, 1.62), (0.64, 0.08, 1.34), "CloakDark", rot_deg=(6, 0, 0), taper_bot=(0.82, 0.90))

    # Layered heavy crimson tasset hip plates + hanging side chains
    for side in (-1, 1):
        b.add_box((side * 0.66, -0.22, 2.02), (0.44, 0.56, 0.56), "GothicCrimson", rot_deg=(0, side * 14, side * -12), taper_bot=(1.12, 0.95))
        b.add_box((side * 0.69, -0.24, 2.02), (0.46, 0.58, 0.08), "ForgedIron", rot_deg=(0, side * 14, side * -12))
        b.add_box((side * 0.72, -0.18, 1.58), (0.42, 0.50, 0.42), "GothicBloodDark", rot_deg=(0, side * 18, side * -10), taper_bot=(1.08, 0.92))
        # Hanging chain loop down front/side of tabard
        b.add_chain(
            [
                (side * 0.24, -0.52, 2.34),
                (side * 0.26, -0.54, 1.85),
                (side * 0.24, -0.52, 1.32),
            ],
            link_len=0.13,
            link_w=0.075,
            mat_name="ForgedIron",
        )
        b.add_chain(
            [
                (side * 0.68, -0.44, 2.26),
                (side * 0.92, -0.20, 1.82),
                (side * 0.76, 0.26, 1.98),
            ],
            link_len=0.14,
            link_w=0.08,
            mat_name="ForgedIron",
        )

    # =========================================================================
    # 2. CHEST (Massive barrel cuirass, high armored collar, chest X-chains)
    # =========================================================================
    b.set_bone("Chest")
    b.add_box((0, 0.02, 3.22), (1.72, 1.14, 1.24), "DarkUndersuit", taper_top=(1.08, 1.04), taper_bot=(0.82, 0.84))
    # Thick angled crimson breastplate + iron center ridge + layered lower plackart
    b.add_box((0, -0.46, 3.34), (1.56, 0.34, 0.96), "GothicCrimson", taper_top=(1.04, 0.88), taper_bot=(0.76, 0.85))
    b.add_box((0, -0.60, 3.36), (0.24, 0.14, 0.88), "ForgedIron", taper_bot=(0.72, 0.80))
    b.add_box((0, -0.46, 2.74), (1.28, 0.28, 0.36), "GothicBloodDark", taper_bot=(0.88, 0.88))
    # Heavy rear armored carapace + iron dorsal spine plates
    b.add_box((0, 0.50, 3.28), (1.52, 0.32, 1.10), "GothicCrimson", taper_top=(1.06, 0.90), taper_bot=(0.78, 0.86))
    for z_r in (2.94, 3.24, 3.54):
        b.add_box((0, 0.66, z_r), (0.34, 0.16, 0.18), "ForgedIron")

    # Massive armored Crusader gorget / neck collar
    b.add_cylinder((0, -0.02, 3.92), 0.72, 0.66, 0.36, "GothicCrimson", segments=8)
    b.add_cylinder((0, -0.02, 4.08), 0.70, 0.68, 0.09, "ForgedIron", segments=8)

    # Iconic X-crossed heavy iron chains draped tightly over the chestplate!
    b.add_chain([(-0.76, -0.58, 3.84), (0.0, -0.68, 3.30), (0.72, -0.54, 2.72)], link_len=0.15, link_w=0.09, mat_name="IronHighlight")
    b.add_chain([(0.76, -0.58, 3.84), (0.0, -0.71, 3.30), (-0.72, -0.54, 2.72)], link_len=0.15, link_w=0.09, mat_name="ForgedIron")
    b.add_chain([(-0.78, -0.54, 2.78), (0.0, -0.64, 2.66), (0.78, -0.54, 2.78)], link_len=0.14, link_w=0.08, mat_name="ForgedIron")

    # Rear short heavy iron-chained back drape (`Cloak_Tail` bone for secondary motion!)
    b.set_bone("Cloak_Tail")
    b.add_box((0, 0.68, 2.94), (1.06, 0.10, 1.48), "CloakDark", rot_deg=(10, 0, 0), taper_top=(0.86, 1.0), taper_bot=(1.12, 1.0))
    b.add_chain([(-0.46, 0.74, 3.60), (0.0, 0.80, 3.12), (0.46, 0.74, 3.60)], link_len=0.14, link_w=0.08, mat_name="ForgedIron")

    # =========================================================================
    # 3. HEAD (Flat-topped Crusader Bucket Greathelm + glowing cross visor!)
    # =========================================================================
    b.set_bone("Head")
    # Cylindrical flat-topped bucket helm
    b.add_cylinder((0, -0.02, 4.46), 0.49, 0.43, 0.96, "GothicCrimson", segments=8)
    # Dark iron reinforcing crown band, brow band & bottom rim
    b.add_cylinder((0, -0.02, 4.92), 0.45, 0.44, 0.08, "ForgedIron", segments=8)
    b.add_cylinder((0, -0.02, 4.56), 0.48, 0.47, 0.10, "ForgedIron", segments=8)
    b.add_cylinder((0, -0.02, 4.02), 0.51, 0.50, 0.09, "ForgedIron", segments=8)
    # Recessed dark visor interior behind the iron cross
    b.add_box((0, -0.42, 4.50), (0.64, 0.14, 0.24), "DarkUndersuit")
    # Blazing glowing orange-gold eye slits inside the cross visor!
    for sx in (-1, 1):
        b.add_box((sx * 0.16, -0.46, 4.52), (0.20, 0.09, 0.075), "FurnaceGold")
        b.add_box((sx * 0.16, -0.47, 4.44), (0.07, 0.08, 0.07), "EmissiveRed")
        # Lower glowing cheek breathing slits
        b.add_box((sx * 0.18, -0.46, 4.24), (0.12, 0.07, 0.05), "EmissiveHotCore")
        b.add_box((sx * 0.18, -0.46, 4.24), (0.045, 0.07, 0.14), "EmissiveHotCore")
    # Heavy vertical & horizontal iron cross plate over faceplate
    b.add_box((0, -0.47, 4.46), (0.11, 0.08, 0.90), "IronHighlight")
    b.add_box((0, -0.47, 4.56), (0.76, 0.08, 0.08), "IronHighlight")
    # Rivet studs along the helm rim
    for sx in (-1, 1):
        for z_rv in (4.16, 4.78):
            b.add_box((sx * 0.36, -0.34, z_rv), (0.06, 0.06, 0.06), "IronHighlight")

    # =========================================================================
    # 4. ARMS (Enormous layered blocky pauldrons + hanging lantern + gauntlets)
    # =========================================================================
    for side, u_bone, f_bone in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(u_bone)
        # Massive 2-tier blocky Crusader pauldron with thick iron framing!
        b.add_box((side * 1.26, -0.02, 3.66), (0.86, 1.04, 0.72), "GothicCrimson", rot_deg=(0, side * -18, 0), taper_top=(0.86, 0.88))
        b.add_box((side * 1.28, -0.02, 3.68), (0.90, 1.08, 0.12), "ForgedIron", rot_deg=(0, side * -18, 0))
        b.add_box((side * 1.38, -0.02, 3.24), (0.72, 0.90, 0.42), "GothicBloodDark", rot_deg=(0, side * -12, 0))
        b.add_box((side * 1.40, -0.02, 3.04), (0.74, 0.92, 0.08), "ForgedIron", rot_deg=(0, side * -12, 0))
        # Upper arm armored sleeve
        b.add_box((side * 1.22, -0.02, 2.86), (0.48, 0.50, 0.62), "DarkUndersuit")
        # Hanging cage lantern on RIGHT pauldron (matches Reference Image 1!)
        if side == -1:
            b.add_chain([(-1.58, -0.10, 3.44), (-1.62, -0.14, 3.06)], link_len=0.11, link_w=0.065, mat_name="ForgedIron")
            b.add_lantern((-1.62, -0.14, 3.04), scale=0.82)
        else:
            # Left pauldron dangling iron chain
            b.add_chain([(1.58, 0.06, 3.46), (1.66, 0.04, 2.94)], link_len=0.12, link_w=0.07, mat_name="ForgedIron")

        b.set_bone(f_bone)
        # Heavy forearm vambrace + cuffed iron bands + armored gauntlet fist
        b.add_box((side * 1.18, -0.18, 2.34), (0.48, 0.54, 0.68), "GothicCrimson", rot_deg=(18, 0, side * 10), taper_bot=(0.84, 0.86))
        b.add_box((side * 1.19, -0.16, 2.52), (0.52, 0.58, 0.10), "ForgedIron", rot_deg=(18, 0, side * 10))
        b.add_box((side * 1.17, -0.20, 2.16), (0.50, 0.56, 0.10), "ForgedIron", rot_deg=(18, 0, side * 10))
        b.add_box((side * 1.08, -0.38, 1.94), (0.36, 0.42, 0.34), "DarkUndersuit", rot_deg=(14, 0, side * 12))
        b.add_box((side * 1.08, -0.44, 1.96), (0.38, 0.18, 0.24), "ForgedIron", rot_deg=(14, 0, side * 12))

    # =========================================================================
    # 5. GIANT FURNACE HAMMER / CRUSHER MACE (`Mace` bone, child of `Forearm_R`)
    # =========================================================================
    # Rest pose: held aggressively forward-down-right ready for smashing/slamming!
    b.set_bone("Mace")
    m_o = Vector((-1.08, -0.50, 1.94))
    m_rot = (26.0, 12.0, -18.0)  # Local -Y points forward-down into smash zone!

    # Long heavy iron-bound haft (extends back behind fist to pommel and far forward to furnace head)
    p, r = local_xform(m_o, m_rot, (0, 0.62, 0))
    b.add_box(p, (0.18, 1.30, 0.18), "DarkUndersuit", rot_deg=r)
    p, r = local_xform(m_o, m_rot, (0, -0.95, 0))
    b.add_box(p, (0.20, 1.90, 0.20), "ForgedIron", rot_deg=r)
    # Heavy iron grip collars along haft
    for y_c in (0.95, 0.20, -0.45, -1.35):
        p, r = local_xform(m_o, m_rot, (0, y_c, 0))
        b.add_box(p, (0.26, 0.14, 0.26), "IronHighlight", rot_deg=r)

    # Spiked rear pommel + hanging glowing lantern + chain (signature detail from Reference 1!)
    p, r = local_xform(m_o, m_rot, (0, 1.38, 0))
    b.add_box(p, (0.26, 0.34, 0.26), "GothicCrimson", rot_deg=r, taper_back=(0.20, 0.20))
    p_l, _ = local_xform(m_o, m_rot, (0.0, 0.88, -0.14))
    b.add_lantern(p_l, scale=0.88)
    p_c0, _ = local_xform(m_o, m_rot, (0, 1.18, -0.12))
    p_c1, _ = local_xform(m_o, m_rot, (0, 1.18, -0.78))
    b.add_chain([p_c0, p_c1], link_len=0.12, link_w=0.07, mat_name="ForgedIron")

    # Glowing furnace vent collar right under the hammer head!
    p, r = local_xform(m_o, m_rot, (0, -1.70, 0))
    b.add_box(p, (0.44, 0.36, 0.44), "FurnaceGold", rot_deg=r)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p, r = local_xform(m_o, m_rot, (sx * 0.22, -1.70, sz * 0.22))
            b.add_box(p, (0.09, 0.42, 0.09), "ForgedIron", rot_deg=r)

    # MASSIVE FURNACE HAMMER HEAD (perpendicular across -Y at y = -2.26!)
    # Blazing molten furnace core inside!
    p, r = local_xform(m_o, m_rot, (0, -2.26, 0))
    b.add_box(p, (0.86, 0.86, 1.38), "FurnaceGold", rot_deg=r)
    # 4 thick black-iron cage ribs framing the molten core on all sides
    for sx in (-1, 1):
        for sy in (-1, 1):
            p, r = local_xform(m_o, m_rot, (sx * 0.42, -2.26 + sy * 0.42, 0))
            b.add_box(p, (0.20, 0.20, 1.54), "ForgedIron", rot_deg=r)
    # Center iron equator band & diagonal X-straps around the molten core
    p, r = local_xform(m_o, m_rot, (0, -2.26, 0))
    b.add_box(p, (1.04, 1.04, 0.22), "GothicCrimson", rot_deg=r)
    p, r = local_xform(m_o, m_rot, (0, -2.26, 0))
    b.add_box(p, (1.08, 1.08, 0.09), "IronHighlight", rot_deg=r)

    # Massive top & bottom spiked hammer striking faces (flanged gothic plates + 9 pyramid spikes each!)
    for sz in (-1, 1):
        p, r = local_xform(m_o, m_rot, (0, -2.26, sz * 0.78))
        b.add_box(p, (1.18, 1.18, 0.22), "ForgedIron", rot_deg=r, taper_top=(0.94, 0.94))
        p, r = local_xform(m_o, m_rot, (0, -2.26, sz * 0.67))
        b.add_box(p, (1.10, 1.10, 0.12), "GothicCrimson", rot_deg=r)
        # Spikes erupting out of both striking faces
        for ix in (-0.36, 0.0, 0.36):
            for iy in (-0.36, 0.0, 0.36):
                sp_base, _ = local_xform(m_o, m_rot, (ix, -2.26 + iy, sz * 0.89))
                sp_tip, _ = local_xform(m_o, m_rot, (ix, -2.26 + iy, sz * 1.20))
                b.add_spike(sp_base, sp_tip - sp_base, 0.30 if (ix == 0 and iy == 0) else 0.23, 0.09, "IronHighlight", sides=4)

    # Heavy chains wrapped diagonally around the hammer head & linked to the shaft!
    p_ha, _ = local_xform(m_o, m_rot, (-0.54, -1.90, 0.60))
    p_hb, _ = local_xform(m_o, m_rot, (0.54, -2.62, -0.60))
    p_hc, _ = local_xform(m_o, m_rot, (0.54, -1.90, 0.60))
    p_hd, _ = local_xform(m_o, m_rot, (-0.54, -2.62, -0.60))
    p_hs, _ = local_xform(m_o, m_rot, (-0.16, -1.20, 0.18))
    b.add_chain([p_hs, p_ha, p_hb], link_len=0.14, link_w=0.08, mat_name="IronHighlight")
    b.add_chain([p_hc, p_hd], link_len=0.14, link_w=0.08, mat_name="ForgedIron")

    # =========================================================================
    # 6. LEGS (Wide stomping heavy crimson thigh plates, spiked knees, boots)
    # =========================================================================
    for side, t_bone, s_bone in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(t_bone)
        b.add_box((side * 0.56, 0.0, 1.72), (0.54, 0.58, 0.94), "DarkUndersuit")
        b.add_box((side * 0.58, -0.10, 1.74), (0.58, 0.44, 0.82), "GothicCrimson", taper_bot=(0.90, 0.92))
        b.add_box((side * 0.80, -0.02, 1.74), (0.14, 0.46, 0.74), "ForgedIron")

        b.set_bone(s_bone)
        # Armored angular knee cop + iron spike
        b.add_box((side * 0.58, -0.26, 1.24), (0.46, 0.30, 0.38), "ForgedIron", taper_front=(0.76, 0.78))
        b.add_box((side * 0.58, -0.32, 1.24), (0.30, 0.14, 0.26), "GothicCrimson")
        # Thick flared crimson greave + heavy steel boot flush at Z = 0.000
        b.add_box((side * 0.58, 0.02, 0.68), (0.54, 0.56, 0.92), "GothicCrimson", taper_top=(0.88, 0.90), taper_bot=(1.08, 1.06))
        b.add_box((side * 0.58, -0.26, 0.68), (0.24, 0.14, 0.84), "ForgedIron")
        b.add_box((side * 0.58, -0.12, 0.18), (0.60, 0.88, 0.36), "ForgedIron", taper_top=(0.86, 0.84))
        b.add_box((side * 0.58, -0.30, 0.20), (0.50, 0.44, 0.24), "GothicCrimson", taper_front=(0.74, 0.68))

    mesh_obj, v_cnt, t_cnt, min_z = b.finish(col, scale_factor=SCALE)

    # =========================================================================
    # 7. 14-BONE RIG
    # =========================================================================
    bone_specs = [
        ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.70)),
        ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.05)),
        ("Chest", "Spine", (0.0, 0.0, 3.05), (0.0, 0.0, 3.95)),
        ("Head", "Chest", (0.0, -0.02, 3.98), (0.0, -0.02, 4.94)),
        ("Cloak_Tail", "Chest", (0.0, 0.58, 3.64), (0.0, 0.78, 2.25)),
        ("UpperArm_L", "Chest", (1.22, -0.02, 3.56), (1.22, -0.08, 2.66)),
        ("Forearm_L", "UpperArm_L", (1.20, -0.10, 2.66), (1.08, -0.38, 1.94)),
        ("UpperArm_R", "Chest", (-1.22, -0.02, 3.56), (-1.22, -0.08, 2.66)),
        ("Forearm_R", "UpperArm_R", (-1.20, -0.10, 2.66), (-1.08, -0.38, 1.94)),
        ("Mace", "Forearm_R", (-1.08, -0.50, 1.94), (-1.40, -2.50, 1.20)),
        ("Thigh_L", "Root", (0.56, 0.0, 2.26), (0.58, 0.0, 1.24)),
        ("Shin_L", "Thigh_L", (0.58, 0.0, 1.24), (0.58, 0.0, 0.0)),
        ("Thigh_R", "Root", (-0.56, 0.0, 2.26), (-0.58, 0.0, 1.24)),
        ("Shin_R", "Thigh_R", (-0.58, 0.0, 1.24), (-0.58, 0.0, 0.0)),
    ]
    arm_obj = build_armature("MaceRig", bone_specs, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)

    # =========================================================================
    # 8. 6 DETAILED JUGGERNAUT ANIMATIONS (30 FPS)
    # =========================================================================
    up_bones = {"Root", "Spine", "Chest", "Head"}
    guard = {
        "Root": ((0, 0, 0), (0, 0, -0.05)),
        "Spine": (5, -8, 0),
        "Chest": (4, -6, 0),
        "Head": (-6, 12, 0),
        "Cloak_Tail": (6, 0, 0),
        "Thigh_L": (-12, 0, 4),
        "Shin_L": (16, 0, 0),
        "Thigh_R": (-8, 0, -4),
        "Shin_R": (12, 0, 0),
        "UpperArm_L": (-14, -18, 6),
        "Forearm_L": (-24, -16, 0),
        "UpperArm_R": (6, 10, -8),
        "Forearm_R": (-16, 8, 0),
        "Mace": (8, 0, 0),
    }

    action_defs = [
        ("Idle_Mace", [
            (1, guard),
            (31, {**guard, "Root": ((0, 0, 0), (0, 0, -0.10)), "Spine": (8, -10, 0), "Chest": (6, -8, 0), "Head": (-10, 16, 0), "UpperArm_R": (10, 12, -10), "Mace": (14, 0, 0)}),
            (61, guard),
        ]),
        ("Walk_Mace", [
            (1, {"Root": ((0, 0, 0), (0, 0, -0.10)), "Spine": (7, 10, 4), "Chest": (6, -12, -4), "Head": (-9, 6, 0), "Cloak_Tail": (12, 0, 4), "Thigh_L": (-26, 0, 3), "Shin_L": (10, 0, 0), "Thigh_R": (18, 0, -3), "Shin_R": (28, 0, 0), "UpperArm_L": (8, -12, 8), "Forearm_L": (-18, -10, 0), "UpperArm_R": (-10, 8, -10), "Forearm_R": (-14, 6, 0), "Mace": (12, 0, 0)}),
            (9, {"Root": ((0, 0, 0), (0, 0, 0.04)), "Spine": (4, 0, 0), "Chest": (4, 0, 0), "Head": (-6, 0, 0), "Cloak_Tail": (8, 0, 0), "Thigh_L": (4, 0, 3), "Shin_L": (8, 0, 0), "Thigh_R": (-24, 0, -3), "Shin_R": (42, 0, 0), "UpperArm_L": (-8, -14, 8), "Forearm_L": (-22, -10, 0), "UpperArm_R": (4, 10, -10), "Forearm_R": (-16, 6, 0), "Mace": (8, 0, 0)}),
            (19, {"Root": ((0, 0, 0), (0, 0, -0.10)), "Spine": (7, -10, -4), "Chest": (6, 12, 4), "Head": (-9, -6, 0), "Cloak_Tail": (12, 0, -4), "Thigh_L": (18, 0, 3), "Shin_L": (28, 0, 0), "Thigh_R": (-26, 0, -3), "Shin_R": (10, 0, 0), "UpperArm_L": (-16, -16, 10), "Forearm_L": (-24, -12, 0), "UpperArm_R": (14, 12, -10), "Forearm_R": (-12, 6, 0), "Mace": (14, 0, 0)}),
            (27, {"Root": ((0, 0, 0), (0, 0, 0.04)), "Spine": (4, 0, 0), "Chest": (4, 0, 0), "Head": (-6, 0, 0), "Cloak_Tail": (8, 0, 0), "Thigh_L": (-24, 0, 3), "Shin_L": (42, 0, 0), "Thigh_R": (4, 0, -3), "Shin_R": (8, 0, 0), "UpperArm_L": (-6, -12, 8), "Forearm_L": (-20, -10, 0), "UpperArm_R": (-4, 8, -10), "Forearm_R": (-14, 6, 0), "Mace": (10, 0, 0)}),
            (37, {"Root": ((0, 0, 0), (0, 0, -0.10)), "Spine": (7, 10, 4), "Chest": (6, -12, -4), "Head": (-9, 6, 0), "Cloak_Tail": (12, 0, 4), "Thigh_L": (-26, 0, 3), "Shin_L": (10, 0, 0), "Thigh_R": (18, 0, -3), "Shin_R": (28, 0, 0), "UpperArm_L": (8, -12, 8), "Forearm_L": (-18, -10, 0), "UpperArm_R": (-10, 8, -10), "Forearm_R": (-14, 6, 0), "Mace": (12, 0, 0)}),
        ]),
        ("Attack_Smash", [
            (1, guard),
            (14, {"Root": ((0, 0, 0), (0, 0.22, -0.20)), "Spine": (-8, -22, -4), "Chest": (-12, -26, -4), "Head": (14, 42, 0), "Cloak_Tail": (14, 16, 8), "Thigh_L": (-24, 0, 5), "Shin_L": (30, 0, 0), "Thigh_R": (14, 0, -5), "Shin_R": (22, 0, 0), "UpperArm_L": (-46, -24, 12), "Forearm_L": (-34, -20, 0), "UpperArm_R": (-88, -28, -22), "Forearm_R": (-38, -8, 0), "Mace": (-22, 0, -12)}),
            (22, {"Root": ((0, 0, 0), (0, -0.40, -0.28)), "Spine": (18, 16, 4), "Chest": (18, 22, 6), "Head": (-26, -32, 0), "Cloak_Tail": (12, -16, -8), "Thigh_L": (14, 0, 4), "Shin_L": (24, 0, 0), "Thigh_R": (-36, 0, -4), "Shin_R": (44, 0, 0), "UpperArm_L": (14, 18, 22), "Forearm_L": (-16, 8, 0), "UpperArm_R": (-28, 32, 8), "Forearm_R": (-8, 12, 0), "Mace": (26, 12, 8)}),
            (32, {"Root": ((0, 0, 0), (0, -0.34, -0.24)), "Spine": (14, 12, 2), "Chest": (14, 16, 4), "Head": (-20, -24, 0), "Cloak_Tail": (8, -10, -4), "Thigh_L": (10, 0, 4), "Shin_L": (22, 0, 0), "Thigh_R": (-30, 0, -4), "Shin_R": (38, 0, 0), "UpperArm_L": (8, 10, 16), "Forearm_L": (-18, 4, 0), "UpperArm_R": (-22, 24, 4), "Forearm_R": (-10, 8, 0), "Mace": (22, 8, 4)}),
            (47, guard),
        ]),
        ("Slam_Windup", [
            (1, guard),
            # Peak overhead seismic hoist!
            (18, {"Root": ((0, 0, 0), (0, 0.16, 0.08)), "Spine": (-14, -8, 0), "Chest": (-16, -8, 0), "Head": (18, 14, 0), "Cloak_Tail": (8, 0, 0), "Thigh_L": (-18, 0, 6), "Shin_L": (22, 0, 0), "Thigh_R": (10, 0, -6), "Shin_R": (18, 0, 0), "UpperArm_L": (-116, -18, 14), "Forearm_L": (-28, -22, 0), "UpperArm_R": (-138, -8, -14), "Forearm_R": (-26, 10, 0), "Mace": (-28, 0, 0)}),
            # Earth-shattering floor slam impact!
            (26, {"Root": ((0, 0, 0), (0, -0.36, -0.52)), "Spine": (26, 6, 0), "Chest": (24, 8, 0), "Head": (-36, -10, 0), "Cloak_Tail": (6, 0, 0), "Thigh_L": (-48, 0, 8), "Shin_L": (64, 0, 0), "Thigh_R": (-24, 0, -8), "Shin_R": (56, 0, 0), "UpperArm_L": (-28, 22, 18), "Forearm_L": (-14, 16, 0), "UpperArm_R": (-24, 14, -6), "Forearm_R": (-6, 8, 0), "Mace": (38, 0, 0)}),
            (35, {"Root": ((0, 0, 0), (0, -0.28, -0.44)), "Spine": (22, 4, 0), "Chest": (20, 6, 0), "Head": (-30, -8, 0), "Cloak_Tail": (4, 0, 0), "Thigh_L": (-42, 0, 8), "Shin_L": (56, 0, 0), "Thigh_R": (-20, 0, -8), "Shin_R": (48, 0, 0), "UpperArm_L": (-24, 16, 14), "Forearm_L": (-16, 12, 0), "UpperArm_R": (-20, 10, -6), "Forearm_R": (-10, 6, 0), "Mace": (30, 0, 0)}),
            (45, guard),
        ]),
        ("Hitstun", [
            (1, guard),
            (6, {"Root": ((0, 0, 0), (0, 0.28, -0.14)), "Spine": (-16, 10, 5), "Chest": (-20, 14, 5), "Head": (-20, -14, -5), "Cloak_Tail": (-8, -8, 0), "Thigh_L": (-18, 0, 8), "Shin_L": (22, 0, 0), "Thigh_R": (8, 0, -8), "Shin_R": (18, 0, 0), "UpperArm_L": (-22, 18, 26), "Forearm_L": (-16, 10, 0), "UpperArm_R": (-26, -18, -26), "Forearm_R": (-18, -10, 0), "Mace": (-12, 0, 0)}),
            (23, guard),
        ]),
        ("Death_Mace", [
            (1, guard),
            (18, {"Root": ((8, 0, 0), (0, 0.36, -0.84)), "Spine": (18, -6, 0), "Chest": (20, -6, 0), "Head": (12, 4, 0), "Cloak_Tail": (-6, 0, 0), "Thigh_L": (-62, 0, 8), "Shin_L": (68, 0, 0), "Thigh_R": (6, 0, -8), "Shin_R": (86, 0, 0), "UpperArm_L": (-12, -12, 16), "Forearm_L": (-16, -8, 0), "UpperArm_R": (14, -6, -16), "Forearm_R": (10, 0, 0), "Mace": (18, 0, 0)}),
            (36, {"Root": ((-86, 6, 0), (0, 1.56, -1.86)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -10, 0), "Cloak_Tail": (-4, 0, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (8, 0, 0), "UpperArm_L": (-10, 16, 42), "Forearm_L": (-14, 12, 0), "UpperArm_R": (-14, -18, -46), "Forearm_R": (-12, -10, 0), "Mace": (20, -10, 0)}),
            (45, {"Root": ((-87, 6, 0), (0, 1.58, -1.88)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -12, 0), "Cloak_Tail": (-4, 0, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (6, 0, 0), "UpperArm_L": (-8, 16, 44), "Forearm_L": (-12, 12, 0), "UpperArm_R": (-12, -18, -48), "Forearm_R": (-10, -10, 0), "Mace": (22, -12, 0)}),
        ]),
    ]

    # Arm open and head tipped back so the carried mace swings beside the leg, not through it
    # (avg 36 -> 2 body-cutting tris/frame across idle, walk and hitstun; probe_weapon_clearance.py).
    action_defs = carry_clearance(
        action_defs, guard, {"UpperArm_R": (0, 0, 20), "Mace": (-10, 0, 0)}, {"Idle_Mace", "Walk_Mace", "Hitstun"}
    )
    actions = bake_actions(arm_obj, action_defs, up_bones, scale_factor=SCALE)

    render_showcase_poses(
        arm_obj,
        actions,
        [
            (None, 1, "EnemyGothicMace_01_hero.png", (-5.4, -11.0, 4.2), (0.0, 0.0, 2.5)),
            ("Slam_Windup", 18, "EnemyGothicMace_02_slam_peak.png", (-5.8, -11.4, 4.8), (0.0, 0.0, 3.0)),
            ("Attack_Smash", 22, "EnemyGothicMace_03_smash_impact.png", (-5.6, -10.8, 4.2), (0.0, 0.0, 2.3)),
        ],
        cam_scale=SCALE,
    )

    export_all_formats("EnemyGothicMace", arm_obj, mesh_obj, actions, default_action="Attack_Smash")
    xs = [v.co.x for v in mesh_obj.data.vertices]
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"EnemyGothicMace DONE: verts={v_cnt}, tris={t_cnt}, W={max(xs)-min(xs):.3f}, H={max(zs)-min(zs):.3f}, Z_min={min(zs):.4f}")


if __name__ == "__main__":
    build_mace_juggernaut()
