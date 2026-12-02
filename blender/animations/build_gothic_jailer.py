"""
Builds, rigs (14 bones), animates, renders and exports El Carcelero de Cadenas (`jailer`, Crowd
Control / Pull): a broad, hunched rusted-iron and ember-orange furnace brute wearing a barred
iron cage-helmet blazing with internal flames, heavy neck cowl, spiked asymmetric pauldron, twin
smoking furnace chimneys on the back, thick chains coiled around both arms, prison keys & padlocks
at the belt, an incandescent 3-prong grapple anchor hook (`HookChain`) in the right hand, and heavy
dangling iron shackles (`Shackle_L`) in the left hand.

Run via:
    blender --background --python blender/animations/build_gothic_jailer.py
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

BASE = "EnemyGothicJailer"
SCALE = 1.32

ACCENTS = [
    ("RustIron", (104, 54, 34), 0.72, 0.56, (0, 0, 0), 0.0),
    ("CharredSteel", (36, 34, 38), 0.80, 0.44, (0, 0, 0), 0.0),
    ("EmberHook", (255, 108, 30), 0.00, 0.10, (255, 92, 22), 14.5),
    ("CageFire", (255, 186, 58), 0.00, 0.08, (255, 168, 46), 15.5),
]

BONES = [
    ("Root", None, (0.0, 0.0, 2.34), (0.0, 0.0, 2.66)),
    ("Spine", "Root", (0.0, 0.0, 2.36), (0.0, -0.04, 2.98)),
    ("Chest", "Spine", (0.0, -0.04, 2.98), (0.0, -0.14, 3.86)),
    ("Head", "Chest", (0.0, -0.22, 3.88), (0.0, -0.22, 4.68)),
    ("UpperArm_L", "Chest", (1.16, -0.08, 3.52), (1.24, -0.14, 2.60)),
    ("Forearm_L", "UpperArm_L", (1.24, -0.14, 2.60), (1.28, -0.34, 1.84)),
    ("Shackle_L", "Forearm_L", (1.28, -0.34, 1.84), (1.36, -0.40, 1.04)),
    ("UpperArm_R", "Chest", (-1.16, -0.08, 3.52), (-1.24, -0.14, 2.60)),
    ("Forearm_R", "UpperArm_R", (-1.24, -0.14, 2.60), (-1.28, -0.34, 1.84)),
    ("HookChain", "Forearm_R", (-1.28, -0.34, 1.84), (-2.16, -0.96, 1.18)),
    ("Thigh_L", "Root", (0.50, 0.0, 2.22), (0.54, 0.0, 1.22)),
    ("Shin_L", "Thigh_L", (0.54, 0.0, 1.22), (0.54, 0.0, 0.0)),
    ("Thigh_R", "Root", (-0.50, 0.0, 2.22), (-0.54, 0.0, 1.22)),
    ("Shin_R", "Thigh_R", (-0.54, 0.0, 1.22), (-0.54, 0.0, 0.0)),
]
UP_BONES = {"Root", "Spine", "Chest", "Head"}


def build_mesh(col):
    b = GothicMeshBuilder(BASE)

    # Waist: heavy leather/iron belt, giant prison padlock, key ring, hip tassets & scorched tabard.
    b.set_bone("Spine")
    b.add_box((0, -0.02, 2.44), (1.24, 0.86, 0.56), "CharredSteel", taper_bot=(0.90, 0.92))
    b.add_box((0, -0.02, 2.26), (1.34, 0.94, 0.22), "RustIron")
    b.add_box((0, -0.50, 2.26), (0.28, 0.08, 0.24), "IronHighlight")
    # Scorched tattered front apron with glowing ember edge tears.
    b.add_box((0, -0.47, 1.56), (0.66, 0.07, 1.18), "CharredSteel", rot_deg=(-7, 0, 0), taper_bot=(0.86, 1.0))
    for x, mat in ((-0.20, "RustIron"), (0.0, "EmberHook"), (0.20, "RustIron")):
        b.add_spike((x, -0.53, 0.98), (x * 0.2, -0.08, -1), 0.30, 0.09, mat, sides=3)
    # Heavy prison padlock & iron key ring dangling from waist chain!
    b.add_chain([(0.26, -0.48, 2.22), (0.30, -0.52, 1.84)], link_len=0.10, link_w=0.065)
    b.add_box((0.30, -0.54, 1.66), (0.24, 0.12, 0.28), "RustIron")
    b.add_ring((0.30, -0.54, 1.82), 0.08, 0.025, "IronHighlight", rot_deg=(90, 0, 0), segments=8)
    b.add_ring((-0.24, -0.52, 2.04), 0.12, 0.025, "IronHighlight", rot_deg=(90, 0, 0), segments=8)
    for kx, kz in ((-0.30, 1.72), (-0.18, 1.66)):
        b.add_cylinder((kx, -0.54, kz), 0.03, 0.03, 0.42, "IronHighlight", segments=4)
        b.add_box((kx + 0.05, -0.54, kz - 0.16), (0.10, 0.04, 0.08), "IronHighlight")
    for side in (-1, 1):
        b.add_box((side * 0.62, -0.08, 1.92), (0.18, 0.64, 0.64), "RustIron", rot_deg=(0, side * 14, 0), taper_bot=(1.0, 0.80))

    # Hunched broad brute torso: thick scarf/cowl, rusted boiler plates, chest padlock chain & twin back chimneys!
    b.set_bone("Chest")
    b.add_box((0, -0.08, 3.28), (1.56, 1.04, 1.18), "RustIron", taper_top=(1.12, 1.02), taper_bot=(0.82, 0.88))
    b.add_box((0, -0.58, 3.22), (1.16, 0.14, 0.84), "CharredSteel")
    b.add_box((0, 0.44, 3.30), (1.32, 0.16, 1.06), "CharredSteel")
    # Heavy draped tattered cowl/scarf around broad hunched shoulders.
    b.add_box((0, -0.14, 3.76), (1.52, 1.08, 0.40), "CloakDark", taper_top=(0.86, 0.88), taper_bot=(1.08, 1.08))
    b.add_box((0, -0.60, 3.54), (1.10, 0.14, 0.34), "CloakDark", rot_deg=(-14, 0, 0), taper_bot=(0.72, 1.0))
    # Chest padlock & rusted chains across torso.
    b.add_chain([(-0.68, -0.52, 3.46), (0.0, -0.66, 3.04), (0.68, -0.52, 3.46)], link_len=0.13, link_w=0.085, mat_name="RustIron")
    b.add_box((0, -0.68, 2.98), (0.20, 0.10, 0.24), "CharredSteel")
    # Twin smoking rusted iron furnace stacks rising behind left shoulder!
    for sx, h_top, rot_y in ((0.44, 4.46, 16), (0.76, 4.24, 24)):
        b.add_cylinder((sx, 0.46, h_top - 0.34), 0.18, 0.22, 0.82, "RustIron", rot_deg=(12, rot_y, 0), segments=8)
        b.add_cylinder((sx + 0.08, 0.54, h_top + 0.04), 0.14, 0.14, 0.12, "EmberHook", rot_deg=(12, rot_y, 0), segments=8)
        for k in range(4):
            ang = math.tau * k / 4
            b.add_spike(
                (sx + 0.08 + math.cos(ang) * 0.18, 0.54 + math.sin(ang) * 0.18, h_top + 0.06),
                (math.cos(ang) * 0.3, math.sin(ang) * 0.3, 1),
                0.24,
                0.045,
                "CharredSteel",
                sides=3,
            )

    # Head: Barred Iron Prison Cage Helmet blazing with fierce orange furnace flames inside!
    b.set_bone("Head")
    b.add_cylinder((0, -0.22, 4.24), 0.40, 0.38, 0.72, "CharredSteel", segments=10)
    # Roaring fiery inner core visible through the iron prison cage bars!
    b.add_cylinder((0, -0.26, 4.22), 0.31, 0.29, 0.54, "CageFire", segments=10)
    b.add_box((0, -0.54, 4.18), (0.44, 0.08, 0.46), "EmberHook")
    b.add_box((0, -0.56, 4.10), (0.32, 0.06, 0.30), "CageFire")
    # Iron cage vertical bars & spiked dome cap!
    for k in range(10):
        ang = math.tau * k / 10
        bx, by = math.cos(ang) * 0.40, -0.22 + math.sin(ang) * 0.40
        b.add_box((bx, by, 4.22), (0.055, 0.055, 0.62), "RustIron")
    b.add_cylinder((0, -0.22, 4.56), 0.44, 0.30, 0.18, "RustIron", segments=10)
    b.add_ring((0, -0.22, 3.92), 0.42, 0.05, "RustIron", segments=10)
    for k in range(6):
        ang = math.tau * k / 6
        b.add_spike(
            (math.cos(ang) * 0.34, -0.22 + math.sin(ang) * 0.34, 4.62),
            (math.cos(ang) * 0.3, math.sin(ang) * 0.3, 1),
            0.34,
            0.055,
            "CharredSteel",
            sides=4,
        )
    b.add_spike((0, -0.22, 4.64), (0, 0, 1), 0.46, 0.075, "RustIron", sides=4)

    # Arms: massive asymmetric spiked pauldrons + heavy iron chains coiled densely around both forearms!
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        p_scale = 1.24 if side == 1 else 0.96
        b.add_box(
            (side * 1.18, -0.08, 3.58),
            (0.86 * p_scale, 0.94 * p_scale, 0.56 * p_scale),
            "RustIron",
            rot_deg=(0, side * -18, 0),
            taper_top=(0.74, 0.80),
        )
        b.add_box(
            (side * 1.22, -0.08, 3.30),
            (0.90 * p_scale, 0.98 * p_scale, 0.10),
            "CharredSteel",
            rot_deg=(0, side * -18, 0),
        )
        for y, d, ln in (
            (-0.24, (side * 0.65, -0.30, 0.85), 0.40),
            (0.0, (side * 0.60, 0.0, 1.0), 0.48),
            (0.24, (side * 0.65, 0.30, 0.85), 0.40),
        ):
            b.add_spike((side * 1.38, y - 0.08, 3.74), d, ln, 0.075, "CharredSteel", sides=4)
        b.add_box((side * 1.16, -0.10, 2.94), (0.46, 0.48, 0.72), "CharredSteel")

        b.set_bone(fa)
        b.add_box((side * 1.24, -0.22, 2.26), (0.50, 0.54, 0.72), "RustIron", rot_deg=(16, 0, 0), taper_bot=(0.88, 0.88))
        # Dense glowing-tinted rusted iron chains coiled 4x around each giant forearm!
        for cz in (2.00, 2.18, 2.36, 2.54):
            b.add_ring((side * 1.24, -0.22, cz), 0.34, 0.058, "RustIron", rot_deg=(16, side * 8, 0), segments=10)
        b.add_box((side * 1.28, -0.34, 1.84), (0.38, 0.40, 0.34), "CharredSteel")
        for kx in (-0.10, 0.0, 0.10):
            b.add_spike((side * 1.28 + kx, -0.52, 1.84), (kx, -1, 0), 0.16, 0.04, "IronHighlight", sides=4)

    # Right Hand Weapon (`HookChain` bone): heavy chain + massive incandescent 3-prong Grapple Anchor Hook!
    b.set_bone("HookChain")
    h_start = Vector((-1.28, -0.34, 1.84))
    h_tip = Vector((-2.16, -0.96, 1.18))
    b.add_chain([h_start, h_start.lerp(h_tip, 0.50) + Vector((0, 0, -0.12)), h_tip], link_len=0.14, link_w=0.095, mat_name="RustIron")
    # Heavy forged anchor shank + blazing molten 3-prong barbed grapple hooks!
    hook_dir = (h_tip - h_start).normalized()
    b.add_cylinder(h_tip + hook_dir * 0.22, 0.10, 0.14, 0.52, "CharredSteel", rot_deg=(48, 0, -48), segments=6)
    b.add_sphere(h_tip + hook_dir * 0.46, 0.18, "EmberHook", rings=5, segments=6)
    for p_dir in (
        Vector((-0.95, -0.45, -0.35)),
        Vector((-0.30, -0.85, 0.72)),
        Vector((-0.55, 0.30, -0.90)),
    ):
        d_norm = p_dir.normalized()
        prong_mid = h_tip + hook_dir * 0.44 + d_norm * 0.34
        b.add_spike(h_tip + hook_dir * 0.42, d_norm, 0.62, 0.095, "RustIron", sides=4)
        # Glowing red-hot barbed tip curving back inward!
        barb_dir = (d_norm * 0.45 - hook_dir * 0.85).normalized()
        b.add_spike(prong_mid + d_norm * 0.20, barb_dir, 0.44, 0.085, "EmberHook", sides=4)

    # Left Hand (`Shackle_L` bone): dangling heavy iron prison manacles / shackles!
    b.set_bone("Shackle_L")
    s_start = Vector((1.28, -0.34, 1.84))
    s_mid = Vector((1.36, -0.40, 1.24))
    b.add_chain([s_start, s_mid], link_len=0.12, link_w=0.08, mat_name="RustIron")
    b.add_ring(s_mid + Vector((0.0, 0.0, -0.20)), 0.18, 0.055, "RustIron", rot_deg=(90, 0, 18), segments=10)
    b.add_ring(s_mid + Vector((0.28, -0.06, -0.14)), 0.18, 0.055, "CharredSteel", rot_deg=(90, 0, -24), segments=10)

    # Legs: chunky armored rusted-iron greaves & heavy iron prison stompers, flush at Z = 0.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.50, 0, 1.72), (0.50, 0.54, 0.94), "CharredSteel")
        b.add_box((side * 0.54, -0.10, 1.78), (0.52, 0.36, 0.66), "RustIron", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.54, -0.28, 1.22), (0.44, 0.26, 0.36), "RustIron", taper_front=(0.66, 0.72))
        b.add_box((side * 0.54, 0, 0.66), (0.50, 0.54, 0.92), "CharredSteel", taper_bot=(0.88, 0.90))
        b.add_box((side * 0.54, -0.28, 0.66), (0.16, 0.08, 0.76), "RustIron")
        b.add_box((side * 0.54, -0.14, 0.18), (0.56, 0.92, 0.36), "RustIron", taper_front=(0.60, 0.68))

    return b.finish(col, scale_factor=SCALE)


NEUTRAL = {name: (0, 0, 0) for name, *_ in BONES}
NEUTRAL["Root"] = ((0, 0, 0), (0, 0, 0))


def P(**over):
    pose = dict(NEUTRAL)
    pose.update(over)
    return pose


def actions():
    idle_a = P(
        Root=((0, 0, 0), (0, 0, -0.14)),
        Spine=(14, 0, 0), Chest=(8, 0, 0), Head=(-12, 0, 0),
        UpperArm_R=(-14, 0, 18), Forearm_R=(-34, 0, 0), HookChain=(12, 0, 0),
        UpperArm_L=(-8, 0, -16), Forearm_L=(-26, 0, 0), Shackle_L=(8, 0, 0),
        Thigh_L=(-14, 0, -6), Shin_L=(24, 0, 0), Thigh_R=(-10, 0, 6), Shin_R=(20, 0, 0),
    )
    idle_b = P(
        Root=((0, 0, 0), (0, 0, -0.20)),
        Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-14, 6, 0),
        UpperArm_R=(-18, 0, 22), Forearm_R=(-40, 0, 0), HookChain=(18, 0, -8),
        UpperArm_L=(-12, 0, -20), Forearm_L=(-32, 0, 0), Shackle_L=(14, 0, 8),
        Thigh_L=(-18, 0, -6), Shin_L=(30, 0, 0), Thigh_R=(-14, 0, 6), Shin_R=(26, 0, 0),
    )

    def stomp(s):
        return P(
            Root=((0, s * 6, s * 4), (0, 0, -0.22)),
            Spine=(18, s * -6, 0), Chest=(10, s * -4, 0), Head=(-16, 0, 0),
            UpperArm_R=(-16 + s * 22, 0, 20), Forearm_R=(-34, 0, 0), HookChain=(16, 0, s * -12),
            UpperArm_L=(-10 - s * 22, 0, -18), Forearm_L=(-28, 0, 0), Shackle_L=(10, 0, s * 14),
            Thigh_L=(-28 * s, 0, -6), Shin_L=(16 if s > 0 else 52, 0, 0),
            Thigh_R=(28 * s, 0, 6), Shin_R=(52 if s > 0 else 16, 0, 0),
        )

    # Chain Hook Windup -> Violent Forward Throw -> Heavy Yank Back!
    wind = P(
        Root=((0, -24, 0), (0, 0.14, -0.24)),
        Spine=(14, -18, 0), Chest=(8, -16, 0), Head=(-10, 28, 0),
        UpperArm_R=(48, 0, 46), Forearm_R=(-48, 0, 0), HookChain=(42, 0, -32),
        UpperArm_L=(-32, 0, -26), Forearm_L=(-28, 0, 0), Shackle_L=(12, 0, 0),
        Thigh_L=(-22, 0, -8), Shin_L=(36, 0, 0), Thigh_R=(-12, 0, 8), Shin_R=(24, 0, 0),
    )
    throw = P(
        Root=((0, 26, 0), (0, -0.24, -0.18)),
        Spine=(22, 22, 0), Chest=(12, 20, 0), Head=(-18, -24, 0),
        UpperArm_R=(-94, 0, 12), Forearm_R=(-6, 0, 0), HookChain=(-48, 0, 12),
        UpperArm_L=(28, 0, -34), Forearm_L=(-20, 0, 0), Shackle_L=(26, 0, 16),
        Thigh_L=(-30, 0, -6), Shin_L=(44, 0, 0), Thigh_R=(14, 0, 6), Shin_R=(18, 0, 0),
    )
    yank = P(
        Root=((0, -18, 0), (0, 0.28, -0.26)),
        Spine=(-8, -14, 0), Chest=(-10, -12, 0), Head=(4, 14, 0),
        UpperArm_R=(-18, 0, 32), Forearm_R=(-88, 0, 0), HookChain=(-14, 0, -20),
        UpperArm_L=(-46, 0, -24), Forearm_L=(-58, 0, 0), Shackle_L=(18, 0, 0),
        Thigh_L=(-18, 0, -10), Shin_L=(36, 0, 0), Thigh_R=(-26, 0, 10), Shin_R=(42, 0, 0),
    )

    flinch = P(
        Root=((0, 0, 0), (0, 0.20, -0.10)),
        Spine=(-12, 0, 0), Chest=(-14, 0, 0), Head=(-18, 0, 0),
        UpperArm_R=(18, 0, 34), Forearm_R=(-22, 0, 0), HookChain=(24, 0, 0),
        UpperArm_L=(18, 0, -34), Forearm_L=(-22, 0, 0), Shackle_L=(24, 0, 0),
        Thigh_L=(-4, 0, 0), Shin_L=(12, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(12, 0, 0),
    )
    fallen = P(
        Root=((82, 0, 6), (0, -1.28, -1.78)),
        Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-20, 14, 0),
        UpperArm_R=(-154, 0, 32), Forearm_R=(-14, 0, 0), HookChain=(18, 0, 0),
        UpperArm_L=(-148, 0, -32), Forearm_L=(-12, 0, 0), Shackle_L=(12, 0, 0),
        Thigh_L=(-10, 0, 0), Shin_L=(18, 0, 0), Thigh_R=(-6, 0, 0), Shin_R=(12, 0, 0),
    )

    return [
        ("Idle_Jailer", [(1, idle_a), (21, idle_b), (41, idle_a)]),
        ("Walk_Jailer", [(1, stomp(1)), (11, stomp(-1)), (21, stomp(1))]),
        ("ChainCast_Jailer", [(1, idle_a), (10, wind), (16, throw), (24, yank), (36, idle_a)]),
        ("Hitstun", [(1, idle_a), (4, flinch), (17, idle_a)]),
        ("Death_Jailer", [(1, idle_a), (15, fallen), (35, fallen)]),
    ]


def main():
    reset_scene(ACCENTS)
    col = bpy.data.collections.new(BASE)
    bpy.context.scene.collection.children.link(col)
    mesh_obj, v_cnt, t_cnt, min_z = build_mesh(col)
    arm_obj = build_armature("JailerRig", BONES, mesh_obj, col, scale_factor=SCALE, z_shift=min_z)
    acts = bake_actions(arm_obj, actions(), UP_BONES, scale_factor=SCALE)
    render_showcase_poses(
        arm_obj,
        acts,
        [
            ("Idle_Jailer", 1, f"{BASE}_01_hero.png", (-5.8, -11.8, 4.4), (0.0, 0.0, 2.4)),
            ("ChainCast_Jailer", 16, f"{BASE}_02_chain_cast.png", (-5.8, -11.8, 4.4), (0.0, 0.0, 2.4)),
            ("Walk_Jailer", 1, f"{BASE}_03_stomp.png", (-8.0, -8.8, 4.0), (0.0, 0.0, 2.3)),
        ],
        cam_scale=SCALE,
    )
    export_all_formats(BASE, arm_obj, mesh_obj, acts, default_action="Idle_Jailer")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{BASE} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


if __name__ == "__main__":
    main()
