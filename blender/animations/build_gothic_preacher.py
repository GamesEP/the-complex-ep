"""
Builds, rigs (14 bones), animates, renders and exports El Predicador de Reliquias (`preacher`,
Support / Buffer): a tall, slender floating dark-fantasy cleric in faceted bone-ivory, obsidian,
and aged-gold robes, wearing a towering bishop's mitre with a glowing stained-glass crest and
cross-visor, twin pairs of iron lance-spires rising behind the shoulders, dangling hip censers,
shredded floating cloth ribbons (`Cloak`), and a tall ornate reliquary censer-staff (`Staff`)
radiating golden energy.

Run via:
    blender --background --python blender/animations/build_gothic_preacher.py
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

BASE = "EnemyGothicPreacher"
SCALE = 1.32

ACCENTS = [
    ("BoneIvory", (222, 212, 188), 0.08, 0.72, (0, 0, 0), 0.0),
    ("PreacherDark", (26, 24, 30), 0.24, 0.68, (0, 0, 0), 0.0),
    ("RelicGold", (206, 166, 74), 0.88, 0.28, (0, 0, 0), 0.0),
    ("SanctumGlow", (255, 224, 120), 0.00, 0.08, (255, 204, 88), 15.0),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.52), (0.0, 0.0, 2.86)),
    ("Spine", "Root", (0.0, 0.0, 2.54), (0.0, 0.0, 3.16)),
    ("Chest", "Spine", (0.0, 0.0, 3.16), (0.0, 0.0, 4.02)),
    ("Head", "Chest", (0.0, -0.02, 4.04), (0.0, -0.02, 4.96)),
    ("Cloak", "Chest", (0.0, 0.42, 3.86), (0.0, 0.72, 1.35)),
    ("UpperArm_L", "Chest", (0.86, 0.0, 3.74), (0.94, -0.04, 2.86)),
    ("Forearm_L", "UpperArm_L", (0.94, -0.04, 2.86), (1.02, -0.24, 2.12)),
    ("Staff", "Forearm_L", (1.02, -0.24, 2.12), (1.02, -0.24, 4.80)),
    ("UpperArm_R", "Chest", (-0.86, 0.0, 3.74), (-0.94, -0.04, 2.86)),
    ("Forearm_R", "UpperArm_R", (-0.94, -0.04, 2.86), (-0.98, -0.22, 2.12)),
    ("Thigh_L", "Root", (0.34, 0.0, 2.40), (0.34, 0.0, 1.32)),
    ("Shin_L", "Thigh_L", (0.34, 0.0, 1.32), (0.34, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.34, 0.0, 2.40), (-0.34, 0.0, 1.32)),
    ("Shin_R", "Thigh_R", (-0.34, 0.0, 1.32), (-0.34, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head", "Staff"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Lower faceted ceremonial cassock & hanging gold-trimmed liturgical stole (Spine).
    b.set_bone("Spine")
    b.add_box((0, 0, 2.66), (0.82, 0.56, 0.58), "BoneIvory", taper_bot=(0.90, 0.92))
    b.add_box((0, 0, 2.42), (0.90, 0.64, 0.16), "PreacherDark")
    b.add_box((0, -0.34, 2.42), (0.22, 0.05, 0.18), "RelicGold")
    # Faceted flared bone-ivory robe skirt panels (front-open over dark inner cassock).
    b.add_box((0, 0.04, 1.44), (0.96, 0.62, 1.88), "PreacherDark", taper_bot=(1.32, 1.18))
    for side in (-1, 1):
        b.add_box(
            (side * 0.36, -0.24, 1.48),
            (0.42, 0.12, 1.86),
            "BoneIvory",
            rot_deg=(-4, side * -12, side * 5),
            taper_bot=(1.28, 1.0),
        )
        b.add_box(
            (side * 0.38, -0.28, 1.48),
            (0.08, 0.06, 1.84),
            "RelicGold",
            rot_deg=(-4, side * -12, side * 5),
        )
        b.add_spike((side * 0.52, -0.26, 0.54), (side * 0.15, -0.05, -1), 0.34, 0.11, "PreacherDark", sides=3)
    # Central ornate black-and-gold liturgical stole tabard hanging in front.
    b.add_box((0, -0.36, 1.46), (0.34, 0.06, 1.66), "PreacherDark", rot_deg=(-5, 0, 0), taper_bot=(1.22, 1.0))
    b.add_box((0, -0.39, 1.46), (0.22, 0.04, 1.48), "RelicGold", rot_deg=(-5, 0, 0), taper_bot=(1.15, 1.0))
    b.add_box((0, -0.40, 1.42), (0.14, 0.05, 1.24), "PreacherDark", rot_deg=(-5, 0, 0))
    b.add_spike((0, -0.44, 0.62), (0, -0.08, -1), 0.34, 0.14, "RelicGold", sides=4)
    # Twin small swinging hip censer lanterns & iron rosary chains on both sides.
    for side in (-1, 1):
        b.add_chain(
            [(side * 0.44, -0.26, 2.36), (side * 0.54, -0.24, 1.98), (side * 0.52, -0.18, 1.72)],
            link_len=0.09,
            link_w=0.055,
            mat_name="ForgedIron",
        )
        b.add_lantern((side * 0.54, -0.20, 1.74), scale=0.72)

    # Slender upper robe chest, golden liturgical mantle collar & 4 tall dorsal iron lance-spires!
    b.set_bone("Chest")
    b.add_box((0, 0, 3.46), (0.98, 0.62, 1.08), "BoneIvory", taper_top=(1.16, 1.02), taper_bot=(0.78, 0.86))
    b.add_box((0, -0.33, 3.48), (0.28, 0.06, 0.96), "PreacherDark")
    b.add_box((0, -0.36, 3.52), (0.16, 0.04, 0.86), "RelicGold")
    # Layered gothic shoulder capelet / mantle in obsidian & aged gold.
    b.add_box((0, -0.02, 3.88), (1.36, 0.84, 0.32), "PreacherDark", taper_top=(0.76, 0.82), taper_bot=(1.18, 1.06))
    b.add_box((0, -0.02, 3.74), (1.42, 0.88, 0.07), "RelicGold")
    for side in (-1, 1):
        b.add_box((side * 0.56, -0.34, 3.68), (0.36, 0.08, 0.32), "BoneIvory", rot_deg=(-8, side * 12, 0), taper_bot=(0.65, 1.0))
        b.add_box((side * 0.56, -0.38, 3.66), (0.38, 0.04, 0.06), "RelicGold", rot_deg=(-8, side * 12, 0))
    # Iconic 4 slender cathedral iron lance-spires fanning behind the shoulders!
    for side in (-1, 1):
        b.add_cylinder((side * 0.44, 0.42, 4.38), 0.045, 0.032, 1.35, "ForgedIron", rot_deg=(12, side * 14, 0), segments=6)
        b.add_spike((side * 0.58, 0.52, 4.98), (side * 0.22, 0.16, 1), 0.48, 0.075, "IronHighlight", sides=4)
        b.add_cylinder((side * 0.72, 0.38, 4.18), 0.04, 0.028, 1.05, "ForgedIron", rot_deg=(14, side * 26, 0), segments=6)
        b.add_spike((side * 0.94, 0.48, 4.64), (side * 0.40, 0.18, 1), 0.38, 0.065, "IronHighlight", sides=4)
        # Decorative curved relic arch bar linking spires on the back.
        b.add_tube_path(
            [(side * 0.36, 0.42, 4.02), (side * 0.68, 0.48, 4.22), (side * 0.82, 0.44, 3.92)],
            0.035,
            "ForgedIron",
            segments=4,
        )

    # Flowing tattered bone-ivory & gold back cloak ribbons (`Cloak` bone).
    b.set_bone("Cloak")
    b.add_box((0, 0.46, 3.10), (1.10, 0.07, 1.62), "BoneIvory", rot_deg=(11, 0, 0), taper_bot=(1.36, 1.0))
    b.add_box((0, 0.58, 2.02), (1.38, 0.06, 0.98), "PreacherDark", rot_deg=(13, 0, 0), taper_bot=(1.18, 1.0))
    for x, ln, mat in (
        (-0.74, 0.92, "BoneIvory"),
        (-0.42, 0.68, "PreacherDark"),
        (-0.10, 0.84, "BoneIvory"),
        (0.22, 0.72, "RelicGold"),
        (0.54, 0.88, "BoneIvory"),
        (0.80, 0.62, "PreacherDark"),
    ):
        b.add_spike((x, 0.66, 1.56), (x * 0.32, 0.22, -1), ln, 0.12, mat, sides=3)

    # Head: luminous golden stained-glass cross-visor faceplate + towering faceted Bishop's Mitre!
    b.set_bone("Head")
    b.add_box((0, -0.02, 4.30), (0.52, 0.56, 0.62), "PreacherDark", taper_top=(0.88, 0.88), taper_bot=(0.80, 0.82))
    # Glowing golden stained-glass mask & cross lattice on face.
    b.add_box((0, -0.30, 4.28), (0.38, 0.08, 0.48), "SanctumGlow", taper_bot=(0.68, 0.90))
    b.add_box((0, -0.35, 4.28), (0.06, 0.04, 0.50), "RelicGold")
    b.add_box((0, -0.35, 4.34), (0.38, 0.04, 0.06), "RelicGold")
    # Towering double-peaked Gothic Bishop's Mitre with glowing stained-glass center window!
    b.add_box((0, -0.02, 4.62), (0.58, 0.62, 0.14), "RelicGold")
    b.add_box((0, -0.02, 5.10), (0.58, 0.54, 0.92), "BoneIvory", taper_top=(0.30, 0.42), taper_bot=(1.04, 1.04))
    b.add_box((0, -0.29, 5.10), (0.24, 0.06, 0.78), "SanctumGlow", taper_top=(0.36, 1.0))
    b.add_box((0, -0.32, 5.10), (0.045, 0.04, 0.80), "RelicGold")
    for z in (4.86, 5.12, 5.34):
        b.add_box((0, -0.32, z), (0.24 - (z - 4.86) * 0.25, 0.04, 0.04), "RelicGold")
    # Twin sharp miter side horns / gold crest edges crowning the bishop's mitre.
    for side in (-1, 1):
        b.add_spike((side * 0.14, -0.04, 5.44), (side * 0.16, 0, 1), 0.42, 0.09, "RelicGold", sides=4)

    # Arms: slender draped bone-ivory sleeves, dark gold-trimmed cuffs & bony gauntleted hands.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.86, 0, 3.68), (0.54, 0.58, 0.36), "BoneIvory", rot_deg=(0, side * -18, 0), taper_top=(0.74, 0.80))
        b.add_box((side * 0.90, 0, 3.50), (0.58, 0.62, 0.06), "RelicGold", rot_deg=(0, side * -18, 0))
        b.add_box((side * 0.90, -0.02, 3.12), (0.28, 0.30, 0.78), "BoneIvory")
        b.set_bone(fa)
        b.add_box((side * 0.96, -0.14, 2.48), (0.28, 0.32, 0.66), "PreacherDark", rot_deg=(16, 0, 0), taper_bot=(0.78, 0.80))
        b.add_box((side * 0.96, -0.14, 2.74), (0.34, 0.36, 0.08), "RelicGold", rot_deg=(16, 0, 0))
        b.add_box((side * 1.00, -0.24, 2.12), (0.20, 0.22, 0.24), "BoneIvory")

    # Radiant Gothic Reliquary Censer-Staff held upright in Left Hand (`Staff` bone)!
    b.set_bone("Staff")
    sx, sy = 1.02, -0.24
    # Tall iron-and-gold cathedral staff pole + bottom spiked finial.
    b.add_cylinder((sx, sy, 2.55), 0.055, 0.062, 4.10, "PreacherDark", segments=6)
    b.add_spike((sx, sy, 0.50), (0, 0, -1), 0.34, 0.08, "RelicGold", sides=4)
    for z in (0.72, 1.80, 2.48, 3.70, 4.16):
        b.add_cylinder((sx, sy, z), 0.095, 0.095, 0.09, "RelicGold", segments=8)
    # Ornate flared gothic chalice base beneath the glowing reliquary cage.
    b.add_cylinder((sx, sy, 4.38), 0.12, 0.34, 0.36, "RelicGold", segments=6)
    # Luminous glowing golden geometric star-lantern reliquary head!
    head_c = Vector((sx, sy, 4.92))
    b.add_sphere(head_c, 0.34, "SanctumGlow", rings=6, segments=8)
    b.add_ring(head_c, 0.48, 0.042, "RelicGold", rot_deg=(90, 0, 0), segments=8)
    b.add_ring(head_c, 0.48, 0.042, "RelicGold", rot_deg=(90, 0, 60), segments=8)
    b.add_ring(head_c, 0.48, 0.042, "RelicGold", rot_deg=(90, 0, -60), segments=8)
    b.add_ring(head_c, 0.44, 0.036, "RelicGold", rot_deg=(0, 0, 0), segments=8)
    # Crown gothic spikes around the censer cage + soaring finial spire.
    for k in range(6):
        ang = math.tau * k / 6
        dx, dy = math.cos(ang), math.sin(ang)
        b.add_spike(head_c + Vector((dx * 0.46, dy * 0.46, 0.14)), (dx * 0.45, dy * 0.45, 1), 0.36, 0.06, "RelicGold", sides=4)
    b.add_spike(head_c + Vector((0, 0, 0.46)), (0, 0, 1), 0.56, 0.085, "RelicGold", sides=4)

    # Slender legs tucked beneath the robes, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.34, 0, 1.84), (0.30, 0.34, 0.96), "PreacherDark")
        b.set_bone(sh)
        b.add_box((side * 0.34, 0, 0.76), (0.28, 0.32, 0.98), "PreacherDark", taper_bot=(0.80, 0.82))
        b.add_box((side * 0.34, -0.08, 0.16), (0.32, 0.62, 0.32), "PreacherDark", taper_front=(0.45, 0.58))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def actions():
    # Serene levitating cleric idle: gently hovers above the cobblestones with staff held aloft.
    hover_lo = P(
        Root=((0, 0, 0), (0, 0, 0.24)),
        Spine=(4, 0, 0), Chest=(2, 0, 0), Head=(-4, 0, 0), Cloak=(10, 0, 0),
        UpperArm_L=(-24, 0, -18), Forearm_L=(-22, 0, 0), Staff=(8, 0, -6),
        UpperArm_R=(10, 0, 22), Forearm_R=(-18, 0, 0),
        Thigh_L=(-12, 0, -4), Shin_L=(22, 0, 0), Thigh_R=(-4, 0, 4), Shin_R=(12, 0, 0),
    )
    hover_hi = P(
        Root=((0, 0, 0), (0, 0, 0.44)),
        Spine=(2, 0, 0), Chest=(-2, 0, 0), Head=(-2, 6, 0), Cloak=(18, 0, 0),
        UpperArm_L=(-30, 0, -22), Forearm_L=(-26, 0, 0), Staff=(4, 0, -8),
        UpperArm_R=(14, 0, 28), Forearm_R=(-22, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(28, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )

    # Gliding procession hover-walk.
    def glide(s):
        return P(
            Root=((0, s * 4, 0), (0, 0, 0.32 + 0.08 * s)),
            Spine=(12, 0, 0), Chest=(4, 0, 0), Head=(-12, 0, 0), Cloak=(24 + s * 6, 0, s * 6),
            UpperArm_L=(-20, 0, -20), Forearm_L=(-26, 0, 0), Staff=(14, 0, -4),
            UpperArm_R=(20, 0, 26), Forearm_R=(-14, 0, 0),
            Thigh_L=(-18 - s * 8, 0, -4), Shin_L=(32, 0, 0),
            Thigh_R=(-10 + s * 8, 0, 4), Shin_R=(24, 0, 0),
        )

    # Channel / Bless Beam: hoists reliquary staff high overhead and opens right hand in benediction!
    chan_wind = P(
        Root=((0, 0, 0), (0, 0, 0.38)),
        Spine=(-6, 10, 0), Chest=(-8, 10, 0), Head=(-12, -8, 0), Cloak=(20, 0, 0),
        UpperArm_L=(-68, 0, -28), Forearm_L=(-24, 0, 0), Staff=(18, 0, -10),
        UpperArm_R=(-36, 0, 42), Forearm_R=(-26, 0, 0),
        Thigh_L=(-14, 0, -5), Shin_L=(24, 0, 0), Thigh_R=(-8, 0, 5), Shin_R=(18, 0, 0),
    )
    chan_peak = P(
        Root=((0, 0, 0), (0, 0, 0.56)),
        Spine=(-12, 0, 0), Chest=(-14, 0, 0), Head=(-18, 0, 0), Cloak=(32, 0, 0),
        UpperArm_L=(-118, 0, -18), Forearm_L=(-12, 0, 0), Staff=(10, 0, -6),
        UpperArm_R=(-56, 0, 58), Forearm_R=(-16, 0, 0),
        Thigh_L=(-10, 0, -6), Shin_L=(18, 0, 0), Thigh_R=(-10, 0, 6), Shin_R=(18, 0, 0),
    )
    chan_hold = P(
        Root=((0, 0, 0), (0, 0, 0.50)),
        Spine=(-10, 0, 0), Chest=(-12, 0, 0), Head=(-14, 0, 0), Cloak=(28, 0, 0),
        UpperArm_L=(-110, 0, -22), Forearm_L=(-16, 0, 0), Staff=(12, 0, -6),
        UpperArm_R=(-48, 0, 50), Forearm_R=(-20, 0, 0),
        Thigh_L=(-12, 0, -6), Shin_L=(22, 0, 0), Thigh_R=(-12, 0, 6), Shin_R=(22, 0, 0),
    )

    flinch = P(
        Root=((0, 0, 0), (0, 0.24, 0.14)),
        Spine=(-16, 0, 0), Chest=(-18, 0, 0), Head=(-22, 0, 0), Cloak=(28, 0, 0),
        UpperArm_L=(14, 0, -34), Forearm_L=(-20, 0, 0), Staff=(20, 0, 0),
        UpperArm_R=(18, 0, 38), Forearm_R=(-22, 0, 0),
        Thigh_L=(-6, 0, 0), Shin_L=(14, 0, 0), Thigh_R=(-6, 0, 0), Shin_R=(14, 0, 0),
    )
    kneel = P(
        Root=((0, 0, 0), (0, 0.10, -0.78)),
        Spine=(24, 0, 0), Chest=(14, 0, 0), Head=(18, 0, 0), Cloak=(18, 0, 0),
        UpperArm_L=(-10, 0, -26), Forearm_L=(-32, 0, 0), Staff=(32, 0, 0),
        UpperArm_R=(12, 0, 28), Forearm_R=(-26, 0, 0),
        Thigh_L=(-68, 0, 0), Shin_L=(100, 0, 0), Thigh_R=(-62, 0, 0), Shin_R=(96, 0, 0),
    )
    fallen = P(
        Root=((82, 0, 6), (0, -1.30, -1.86)),
        Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-18, 12, 0), Cloak=(6, 0, 0),
        UpperArm_L=(-145, 0, -28), Forearm_L=(-12, 0, 0), Staff=(40, 0, 0),
        UpperArm_R=(-155, 0, 32), Forearm_R=(-10, 0, 0),
        Thigh_L=(-8, 0, 0), Shin_L=(14, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(10, 0, 0),
    )

    return [
        ("Idle_Preacher", [(1, hover_lo), (21, hover_hi), (41, hover_lo)]),
        ("Walk_Preacher", [(1, glide(1)), (11, glide(-1)), (21, glide(1))]),
        ("Channel_Preacher", [(1, hover_lo), (10, chan_wind), (20, chan_peak), (30, chan_hold), (42, hover_lo)]),
        ("Hitstun", [(1, hover_lo), (4, flinch), (17, hover_lo)]),
        ("Death_Preacher", [(1, hover_lo), (12, kneel), (26, fallen), (40, fallen)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("PreacherRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Preacher", 1, f"{BASE}_01_hero.png", (-5.4, -11.4, 4.4), (0.0, 0.0, 2.9)),
            ("Channel_Preacher", 20, f"{BASE}_02_channel.png", (-5.4, -11.4, 4.4), (0.0, 0.0, 3.2)),
            ("Walk_Preacher", 1, f"{BASE}_03_glide.png", (-7.6, -8.8, 4.0), (0.0, 0.0, 2.7)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_Preacher")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
