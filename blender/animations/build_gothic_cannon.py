"""
Gothic Cazador, plasma cannon (`EnemyRangedCarbine`): a gas-masked cobalt trooper with three
glowing lenses, twin glowing plasma tanks on its back feeding cables, a long tattered coat and a
long spiked plasma cannon with glowing cell windows. Charges the beam (`Beam_Charge`).

Run via (add `--probe` after `--` to only report the grip fit):
    blender --background --python blender/animations/build_gothic_cannon.py
"""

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
    ("CobaltBlue", (44, 74, 176), 0.62, 0.38, (0, 0, 0), 0.0),
    ("CobaltDark", (20, 26, 62), 0.50, 0.55, (0, 0, 0), 0.0),
    ("CoatSlate", (40, 56, 112), 0.05, 0.82, (0, 0, 0), 0.0),
    ("CyanGlow", (90, 240, 255), 0.0, 0.08, (70, 230, 255), 14.0),
]
BONES = humanoid_bones()
STYLE = Style(beam=True, recoil=12)


def body(b):
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.00, 0.68, 0.52), "CobaltDark", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.08, 0.76, 0.16), "ForgedIron")
    for x in (-0.36, 0.0, 0.36):
        b.add_box((x, -0.40, 2.20), (0.20, 0.10, 0.24), "CobaltDark")
    # Long coat skirt, split at the front.
    for x, y, rot, w, d in ((-0.30, -0.36, (-6, 0, 0), 0.40, 0.06), (0.30, -0.36, (-6, 0, 0), 0.40, 0.06),
                            (0, 0.38, (8, 0, 0), 1.00, 0.06), (-0.50, 0, (0, -6, 0), 0.06, 0.70), (0.50, 0, (0, 6, 0), 0.06, 0.70)):
        b.add_box((x, y, 1.50), (w, d, 1.46), "CoatSlate", rot_deg=rot, taper_bot=(1.2, 1.0))
    for x in (-0.44, -0.16, 0.16, 0.44):
        b.add_spike((x, 0.44, 0.80), (x * 0.3, 0.1, -1), 0.34, 0.10, "CoatSlate", sides=3)
    b.add_chain([(0.36, -0.42, 2.22), (0.30, -0.46, 1.80), (0.10, -0.44, 1.64)], link_len=0.10, link_w=0.06)

    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.18, 0.78, 1.10), "CobaltBlue", taper_top=(1.10, 1.0), taper_bot=(0.76, 0.84))
    b.add_box((0, -0.38, 3.30), (0.50, 0.06, 0.70), "CobaltDark")
    b.add_box((0, 0.10, 3.84), (1.10, 0.90, 0.24), "CoatSlate", taper_top=(0.8, 0.8))
    b.add_box((0, 0.44, 3.30), (0.80, 0.24, 0.90), "ForgedIron")
    for side in (-1, 1):
        base = Vector((side * 0.32, 0.66, 4.06))
        b.add_cylinder(base, 0.22, 0.22, 1.10, "CyanGlow", segments=8)
        for z in (-0.56, 0.56):
            b.add_cylinder(base + Vector((0, 0, z)), 0.23, 0.23, 0.08, "CobaltDark", segments=8)
        for z in (-0.22, 0.0, 0.22):
            b.add_cylinder(base + Vector((0, 0, z)), 0.24, 0.24, 0.04, "ForgedIron", segments=8)
        b.add_cylinder(base + Vector((0, 0, 0.64)), 0.08, 0.06, 0.12, "IronHighlight", segments=6)
        b.add_tube_path([base + Vector((0, 0, -0.58)), Vector((side * 0.56, 0.40, 3.00)), Vector((side * 0.50, -0.30, 2.70)),
                         Vector((side * 0.30, -0.42, 2.40))], 0.045, "CyanGlow")

    b.set_bone("Head")
    b.add_box((0, 0.0, 4.30), (0.66, 0.72, 0.70), "CobaltBlue", taper_top=(0.80, 0.84))
    b.add_box((0, -0.30, 4.20), (0.54, 0.20, 0.50), "CobaltDark")
    for x, z, r in ((-0.15, 4.26, 0.10), (0.15, 4.26, 0.10), (0, 4.44, 0.07)):
        b.add_cylinder((x, -0.41, z), r + 0.03, r + 0.03, 0.06, "ForgedIron", rot_deg=(90, 0, 0), segments=10)
        b.add_cylinder((x, -0.44, z), r, r, 0.04, "CyanGlow", rot_deg=(90, 0, 0), segments=10)
    b.add_cylinder((0, -0.46, 4.02), 0.11, 0.13, 0.20, "ForgedIron", rot_deg=(70, 0, 0), segments=8)
    for side in (-1, 1):
        b.add_tube_path([(side * 0.08, -0.48, 4.00), (side * 0.30, -0.42, 3.86), (side * 0.40, -0.20, 3.80)], 0.035, "CyanGlow")

    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.98, 0, 3.56), (0.66, 0.76, 0.44), "CobaltBlue", rot_deg=(0, side * -20, 0), taper_top=(0.72, 0.82))
        b.add_box((side * 0.96, -0.02, 2.96), (0.36, 0.38, 0.70), "CoatSlate")
        b.set_bone(fa)
        b.add_box((side * 1.00, -0.16, 2.34), (0.36, 0.40, 0.62), "CobaltBlue", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.02, -0.30, 1.98), (0.26, 0.28, 0.26), "CobaltDark")

    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.40, 0.44, 0.94), "CobaltDark")
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.36, 0.22, 0.32), "CobaltBlue", taper_front=(0.66, 0.72))
        b.add_box((side * 0.46, 0, 0.66), (0.42, 0.46, 0.92), "CobaltBlue", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.46, -0.24, 0.70), (0.10, 0.06, 0.70), "CobaltDark")
        b.add_box((side * 0.46, -0.12, 0.16), (0.46, 0.80, 0.32), "CobaltDark", taper_front=(0.58, 0.68))


def weapon(w, h):
    """Long plasma cannon: cell-windowed body, spike crest, vented muzzle."""
    w.add_box(h + Vector((0, 0.02, -0.06)), (0.14, 0.16, 0.30), "CobaltDark", rot_deg=(-14, 0, 0))
    w.add_box(h + Vector((0, -0.70, 0.20)), (0.40, 1.60, 0.40), "CobaltBlue", taper_front=(0.9, 0.9))
    w.add_box(h + Vector((0, 0.40, 0.14)), (0.24, 0.60, 0.30), "CobaltDark")
    for y in (-0.30, -0.70, -1.10):
        for sx in (-1, 1):
            w.add_box(h + Vector((sx * 0.21, y, 0.20)), (0.03, 0.26, 0.24), "CyanGlow")
    for y in (-0.20, -0.50, -0.80, -1.10, -1.40):
        w.add_spike(h + Vector((0, y, 0.40)), (0, -0.4, 1), 0.22, 0.05, "IronHighlight", sides=4)
    w.add_cylinder(h + Vector((0, -1.70, 0.20)), 0.16, 0.16, 0.40, "ForgedIron", rot_deg=(90, 0, 0), segments=8)
    for y in (-1.58, -1.72, -1.86):
        w.add_cylinder(h + Vector((0, y, 0.20)), 0.20, 0.20, 0.04, "IronHighlight", rot_deg=(90, 0, 0), segments=8)
    w.add_cylinder(h + Vector((0, -1.92, 0.20)), 0.11, 0.11, 0.04, "CyanGlow", rot_deg=(90, 0, 0), segments=8)
    w.add_box(h + Vector((0, -0.66, -0.06)), (0.12, 0.16, 0.24), "CobaltDark")


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.66, -0.10),
    renders=[
        ("Idle_Cannon", 1, "01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
        ("Beam_Charge", 30, "02_beam_charge.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.4)),
        ("Walk_Cannon", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.2)),
    ],
)
