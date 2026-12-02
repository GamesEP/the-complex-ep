"""
Gothic Mago de Vitral (`EnemyRangedCarbine` — replaces sci-fi plasma cannon trooper):
A crowned arcane cathedral cleric in dark tattered purple robes with gold trim, spiked iron
pauldrons, glowing spectral-cyan cross-visor helm topped by a tall spiked iron crown, a monumental
pointed Gothic stained-glass arch reliquary on the back flanked by twin glowing cyan alchemy flasks,
and a long clockwork-collared arcane vitral staff-cannon.

Run via (add `--probe` after `--` to only report the grip fit):
    blender --background --python blender/animations/build_gothic_cannon.py
"""

import math
import os
import sys

from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_ranged_kit import Style, build_variant, humanoid_bones  # noqa: E402

BASE = "EnemyGothicCannon"
SCALE = 1.28

ACCENTS = [
    ("ClericViolet", (78, 42, 108), 0.06, 0.82, (0, 0, 0), 0.0),
    ("VitralPurple", (142, 92, 232), 0.0, 0.12, (124, 72, 224), 8.5),
    ("AntiqueBrass", (196, 154, 68), 0.88, 0.30, (0, 0, 0), 0.0),
    ("SpectralCyan", (116, 240, 255), 0.0, 0.08, (96, 232, 255), 14.0),
]
BONES = humanoid_bones()
STYLE = Style(beam=True, recoil=12)


def body(b):
    # Waist: belted tattered purple clerical skirt with brass trim, hanging padlock chain & scrolls.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (0.98, 0.66, 0.52), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.08, 0.76, 0.18), "CloakDark")
    b.add_box((0, -0.40, 2.30), (0.20, 0.06, 0.20), "AntiqueBrass")
    # Split tattered purple clerical robes & trailing ribbons.
    for x, y, rot, w, d in (
        (-0.30, -0.36, (-7, 0, 0), 0.42, 0.06),
        (0.30, -0.36, (-7, 0, 0), 0.42, 0.06),
        (0, 0.38, (9, 0, 0), 1.04, 0.06),
        (-0.50, 0, (0, -7, 0), 0.06, 0.72),
        (0.50, 0, (0, 7, 0), 0.06, 0.72),
    ):
        b.add_box((x, y, 1.48), (w, d, 1.50), "ClericViolet", rot_deg=rot, taper_bot=(1.22, 1.0))
        b.add_box((x, y * 1.05, 0.84), (w * 1.12, d * 1.1, 0.07), "AntiqueBrass", rot_deg=rot)
    for x in (-0.46, -0.16, 0.16, 0.46):
        b.add_spike((x, 0.46, 0.76), (x * 0.28, 0.12, -1), 0.36, 0.11, "ClericViolet", sides=3)
    # Hanging chain + padlock on right hip, twin rolled parchment scrolls on left hip.
    b.add_chain([(-0.38, -0.40, 2.24), (-0.28, -0.46, 1.88), (-0.12, -0.44, 1.72)], link_len=0.09, link_w=0.055)
    b.add_box((-0.26, -0.47, 1.74), (0.14, 0.08, 0.16), "ForgedIron")
    for dz in (-0.08, 0.08):
        b.add_cylinder((0.50, -0.26, 2.02 + dz), 0.065, 0.065, 0.42, "AntiqueBrass", rot_deg=(0, 74, 18), segments=7)

    # Torso: dark-purple & brass-trimmed gothic tabard + monumental stained-glass reliquary backpack!
    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.16, 0.76, 1.10), "ClericViolet", taper_top=(1.10, 1.0), taper_bot=(0.76, 0.84))
    b.add_box((0, -0.38, 3.44), (0.94, 0.10, 0.46), "ClericViolet", taper_bot=(0.65, 1.0))
    b.add_box((0, -0.42, 3.24), (0.86, 0.06, 0.08), "AntiqueBrass")
    b.add_box((0, -0.43, 3.52), (0.16, 0.05, 0.42), "AntiqueBrass")
    b.add_box((0, -0.02, 3.84), (1.02, 0.84, 0.22), "ForgedIron", taper_top=(0.82, 0.84))
    # Back iron harness frame.
    b.add_box((0, 0.44, 3.30), (0.84, 0.22, 0.92), "ForgedIron")

    # Pointed Gothic Stained-Glass Arch Reliquary towering behind shoulders (iconic silhouette!).
    arch_y = 0.68
    b.add_box((0, arch_y, 4.42), (1.12, 0.20, 1.48), "ForgedIron")
    b.add_box((0, arch_y, 4.42), (1.18, 0.14, 1.54), "AntiqueBrass")
    # Glowing stained-glass lancet panes (cyan center + violet side panes) behind iron mullions.
    b.add_box((0, arch_y, 4.44), (0.34, 0.22, 1.24), "SpectralCyan")
    for sx in (-1, 1):
        b.add_box((sx * 0.34, arch_y, 4.38), (0.28, 0.22, 1.12), "VitralPurple")
        b.add_box((sx * 0.56, arch_y, 4.42), (0.10, 0.26, 1.56), "ForgedIron")
        # Angled pointed arch gable roof & spikes crowning the reliquary.
        b.add_box((sx * 0.32, arch_y, 5.40), (0.76, 0.24, 0.16), "AntiqueBrass", rot_deg=(0, sx * 48, 0))
        b.add_spike((sx * 0.44, arch_y, 5.44), (sx * 0.42, 0.06, 1), 0.50, 0.07, "ForgedIron", sides=4)
    b.add_box((0, arch_y, 4.44), (0.08, 0.26, 1.42), "ForgedIron")
    b.add_box((0, arch_y, 4.54), (1.06, 0.26, 0.08), "ForgedIron")
    b.add_spike((0, arch_y, 5.64), (0, 0.06, 1), 0.72, 0.11, "ForgedIron", sides=4)

    # Twin glowing glass arcane flasks flanking the stained-glass arch with brass caps & iron pipes!
    for side in (-1, 1):
        base = Vector((side * 0.86, 0.64, 3.74))
        b.add_cylinder(base, 0.24, 0.22, 0.72, "SpectralCyan", rot_deg=(0, side * -18, 0), segments=8)
        b.add_cylinder(base + Vector((side * -0.06, 0, -0.38)), 0.26, 0.26, 0.12, "ForgedIron", rot_deg=(0, side * -18, 0), segments=8)
        b.add_cylinder(base + Vector((side * 0.08, 0, 0.38)), 0.25, 0.14, 0.16, "AntiqueBrass", rot_deg=(0, side * -18, 0), segments=8)
        b.add_cylinder(base + Vector((side * 0.12, 0, 0.50)), 0.11, 0.11, 0.14, "ForgedIron", rot_deg=(0, side * -18, 0), segments=8)
        b.add_chain([base + Vector((side * -0.18, -0.12, 0.14)), base + Vector((side * 0.18, -0.16, -0.14))], link_len=0.09, link_w=0.055)
        b.add_tube_path(
            [base + Vector((side * -0.06, 0, -0.44)), Vector((side * 0.64, 0.44, 3.04)), Vector((side * 0.46, 0.44, 3.24))],
            0.045,
            "ForgedIron",
        )

    # Head: tall iron crusader/cleric helm with glowing cyan cross-visor + tall spiked gothic crown!
    b.set_bone("Head")
    b.add_box((0, -0.02, 4.28), (0.64, 0.70, 0.74), "ForgedIron", taper_top=(0.86, 0.88))
    b.add_box((0, -0.34, 4.24), (0.50, 0.14, 0.56), "DarkUndersuit")
    # Glowing spectral-cyan cross visor.
    b.add_box((0, -0.42, 4.30), (0.38, 0.05, 0.08), "SpectralCyan")
    b.add_box((0, -0.42, 4.22), (0.09, 0.05, 0.42), "SpectralCyan")
    # Tall spiked gothic iron-and-brass crown sitting atop the helm.
    b.add_ring((0, -0.02, 4.66), 0.36, 0.045, "AntiqueBrass", segments=10)
    b.add_ring((0, -0.02, 4.86), 0.38, 0.032, "ForgedIron", segments=10)
    for k in range(7):
        ang = math.tau * k / 7
        cx, cy = math.cos(ang) * 0.35, -0.02 + math.sin(ang) * 0.35
        ln = 0.54 if k in (0, 2, 5) else 0.38
        b.add_spike((cx, cy, 4.68), (cx * 0.25, (cy + 0.02) * 0.25, 1), ln, 0.048, "AntiqueBrass", sides=4)

    # Arms: spiked dark-iron pauldrons, purple sleeves, iron bracers & gauntlets.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.98, 0, 3.58), (0.70, 0.80, 0.44), "ForgedIron", rot_deg=(0, side * -20, 0), taper_top=(0.74, 0.82))
        b.add_box((side * 1.00, 0, 3.36), (0.74, 0.84, 0.06), "AntiqueBrass", rot_deg=(0, side * -20, 0))
        for y, ln in ((-0.22, 0.28), (0.0, 0.36), (0.22, 0.28)):
            b.add_spike((side * 1.14, y, 3.74), (side * 0.5, y, 1), ln, 0.055, "IronHighlight", sides=4)
        b.add_box((side * 0.96, -0.02, 2.96), (0.36, 0.38, 0.70), "ClericViolet")
        b.set_bone(fa)
        b.add_box((side * 1.00, -0.16, 2.34), (0.36, 0.40, 0.62), "ForgedIron", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.02, -0.30, 1.98), (0.26, 0.28, 0.26), "DarkUndersuit")

    # Legs: dark armored greaves & spiked knee guards peeking beneath the purple cleric robes.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.40, 0.44, 0.94), "DarkUndersuit")
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.36, 0.22, 0.32), "ForgedIron", taper_front=(0.64, 0.70))
        b.add_box((side * 0.46, 0, 0.66), (0.42, 0.46, 0.92), "ForgedIron", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.46, -0.24, 0.70), (0.09, 0.05, 0.70), "AntiqueBrass")
        b.add_box((side * 0.46, -0.12, 0.16), (0.46, 0.80, 0.32), "DarkUndersuit", taper_front=(0.56, 0.66))


def weapon(w, h):
    """Long Arcane Vitral Staff-Cannon: long oak shaft, brass clockwork gear collar, glowing cyan nozzle."""
    # Long wooden staff extending far behind trigger hand + forged iron butt spike.
    w.add_cylinder(h + Vector((0, 0.14, 0.16)), 0.068, 0.068, 2.15, "CloakBrown", rot_deg=(90, 0, 0), segments=8)
    w.add_cylinder(h + Vector((0, 1.18, 0.16)), 0.10, 0.07, 0.20, "AntiqueBrass", rot_deg=(90, 0, 0), segments=8)
    w.add_spike(h + Vector((0, 1.24, 0.16)), (0, 1, 0), 0.30, 0.09, "ForgedIron", sides=4)
    # Ornate brass clockwork gear wheel & jewel collar behind the arcane barrel.
    gear_y = -0.92
    w.add_cylinder(h + Vector((0, gear_y, 0.16)), 0.15, 0.17, 0.34, "AntiqueBrass", rot_deg=(90, 0, 0), segments=8)
    w.add_ring(h + Vector((0, gear_y - 0.14, 0.16)), 0.28, 0.04, "AntiqueBrass", rot_deg=(90, 0, 0), segments=10)
    for k in range(8):
        ang = math.tau * k / 8
        w.add_box(
            h + Vector((math.cos(ang) * 0.32, gear_y - 0.14, 0.16 + math.sin(ang) * 0.32)),
            (0.08, 0.06, 0.08),
            "AntiqueBrass",
            rot_deg=(0, math.degrees(ang), 0),
        )
    # Heavy crystal-chambered arcane cannon barrel with iron rings & underside jagged fins.
    w.add_cylinder(h + Vector((0, -1.52, 0.16)), 0.17, 0.17, 0.94, "SpectralCyan", rot_deg=(90, 0, 0), segments=8)
    for y in (-1.12, -1.52, -1.94):
        w.add_cylinder(h + Vector((0, y, 0.16)), 0.22, 0.22, 0.10, "ForgedIron", rot_deg=(90, 0, 0), segments=8)
        w.add_cylinder(h + Vector((0, y, 0.16)), 0.23, 0.23, 0.04, "AntiqueBrass", rot_deg=(90, 0, 0), segments=8)
    for sx in (-1, 1):
        w.add_box(h + Vector((sx * 0.19, -1.52, 0.16)), (0.04, 0.86, 0.07), "ForgedIron")
    for y in (-1.28, -1.52, -1.76):
        w.add_spike(h + Vector((0, y, -0.02)), (0, -0.4, -1), 0.22, 0.05, "ForgedIron", sides=4)
    # Glowing arcane muzzle core.
    w.add_cylinder(h + Vector((0, -2.02, 0.16)), 0.14, 0.11, 0.14, "SpectralCyan", rot_deg=(90, 0, 0), segments=8)


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.66, -0.02),
    renders=[
        ("Idle_Cannon", 1, "01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.6)),
        ("Beam_Charge", 30, "02_beam_charge.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.5)),
        ("Walk_Cannon", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.4)),
    ],
)
