"""
Gothic Cazador, plasma rifle (`EnemyRanged`): a hooded cobalt hunter with horned hood, cyan V
visor, a tattered violet cape on its own `Cloak` bone, a bandolier of cyan cells and a long
rail rifle with glowing rails, scope and bayonet. Charges the rail-beam (`Beam_Charge`).

Run via (add `--probe` after `--` to only report the grip fit):
    blender --background --python blender/animations/build_gothic_rifle.py
"""

import os
import sys

from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_ranged_kit import Style, build_variant, humanoid_bones  # noqa: E402

BASE = "EnemyGothicRifle"
SCALE = 1.28  # Config.ENEMY_KINDS.ranged is 5 studs tall; ~1.25x like the other gothic rigs.

ACCENTS = [
    ("CobaltBlue", (44, 74, 176), 0.62, 0.38, (0, 0, 0), 0.0),
    ("CobaltDark", (20, 26, 62), 0.50, 0.55, (0, 0, 0), 0.0),
    ("RoyalPurple", (72, 42, 124), 0.02, 0.86, (0, 0, 0), 0.0),
    ("CyanGlow", (90, 240, 255), 0.0, 0.08, (70, 230, 255), 14.0),
]
BONES = humanoid_bones(extra=[("Cloak", "Chest", (0.0, 0.46, 3.74), (0.0, 0.72, 1.40))])
STYLE = Style(beam=True, cloak="Cloak", recoil=16)


def body(b):
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (0.96, 0.66, 0.52), "CobaltDark", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.04, 0.74, 0.16), "CloakBrown")
    b.add_box((0, -0.38, 2.30), (0.20, 0.06, 0.18), "IronHighlight")
    for side in (-1, 1):
        b.add_box((side * 0.42, -0.06, 1.96), (0.12, 0.52, 0.56), "CobaltBlue", rot_deg=(0, side * 8, 0), taper_bot=(1.0, 0.8))

    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.16, 0.76, 1.10), "CobaltBlue", taper_top=(1.10, 1.0), taper_bot=(0.76, 0.84))
    b.add_box((0, 0.36, 3.30), (1.06, 0.10, 1.00), "CobaltDark")
    b.add_box((0, -0.38, 3.36), (0.12, 0.06, 0.86), "CobaltDark")
    for side in (-1, 1):
        b.add_box((side * 0.30, -0.38, 3.10), (0.40, 0.06, 0.10), "CobaltDark", rot_deg=(0, side * -20, 0))
    b.add_tube_path([(0.56, -0.34, 3.74), (0.10, -0.44, 3.30), (-0.44, -0.42, 2.86), (-0.56, -0.30, 2.76)], 0.05, "CloakBrown")
    for t in (0.18, 0.34, 0.50, 0.66, 0.82):
        p = Vector((0.56, -0.40, 3.74)).lerp(Vector((-0.44, -0.48, 2.86)), t)
        b.add_box(p, (0.12, 0.06, 0.07), "CyanGlow", rot_deg=(0, 40, 0))
    b.add_box((0, -0.06, 3.84), (0.84, 0.70, 0.22), "RoyalPurple", taper_top=(0.8, 0.8))

    b.set_bone("Cloak")
    b.add_box((0, 0.48, 3.10), (1.20, 0.08, 1.50), "RoyalPurple", rot_deg=(8, 0, 0), taper_bot=(1.28, 1.0))
    b.add_box((0, 0.58, 2.02), (1.50, 0.07, 0.90), "RoyalPurple", rot_deg=(10, 0, 0), taper_bot=(1.16, 1.0))
    for x, ln in ((-0.70, 0.62), (-0.42, 0.44), (-0.14, 0.70), (0.16, 0.50), (0.44, 0.66), (0.72, 0.40)):
        b.add_spike((x, 0.66, 1.60), (x * 0.2, 0.15, -1), ln, 0.12, "RoyalPurple", sides=3)

    b.set_bone("Head")
    b.add_box((0, 0.02, 4.26), (0.76, 0.80, 0.82), "RoyalPurple", taper_top=(0.66, 0.74))
    for side in (-1, 1):
        b.add_spike((side * 0.24, 0.06, 4.58), (side * 0.30, 0.20, 1), 0.46, 0.09, "RoyalPurple", sides=4)
    b.add_box((0, -0.26, 4.20), (0.52, 0.24, 0.54), "CobaltDark")
    for side in (-1, 1):
        b.add_box((side * 0.12, -0.39, 4.26), (0.22, 0.05, 0.07), "CyanGlow", rot_deg=(0, side * -22, 0))
    b.add_box((0, -0.40, 4.10), (0.05, 0.05, 0.20), "CyanGlow")

    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.98, 0, 3.56), (0.66, 0.76, 0.44), "CobaltBlue", rot_deg=(0, side * -20, 0), taper_top=(0.72, 0.82))
        b.add_box((side * 1.00, 0, 3.36), (0.70, 0.80, 0.06), "CobaltDark", rot_deg=(0, side * -20, 0))
        b.add_box((side * 0.96, -0.02, 2.96), (0.34, 0.36, 0.70), "CobaltDark")
        b.set_bone(fa)
        b.add_box((side * 1.00, -0.16, 2.34), (0.36, 0.40, 0.62), "CobaltBlue", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.14, -0.16, 2.34), (0.04, 0.08, 0.36), "CyanGlow", rot_deg=(18, 0, 0))
        b.add_box((side * 1.02, -0.30, 1.98), (0.26, 0.28, 0.26), "CobaltDark")

    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.40, 0.44, 0.94), "CobaltDark")
        b.add_box((side * 0.46, -0.10, 1.80), (0.42, 0.28, 0.62), "CobaltBlue", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.34, 0.22, 0.30), "CobaltBlue", taper_front=(0.66, 0.72))
        b.add_box((side * 0.46, 0, 0.66), (0.42, 0.46, 0.92), "CobaltBlue", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.46, -0.24, 0.70), (0.10, 0.06, 0.70), "CobaltDark")
        b.add_box((side * 0.46, -0.12, 0.16), (0.46, 0.80, 0.32), "CobaltDark", taper_front=(0.58, 0.68))


def weapon(w, h):
    """Long rail rifle, barrel along -Y from the trigger hand `h`."""
    w.add_box(h + Vector((0, 0.02, -0.04)), (0.12, 0.16, 0.30), "CobaltDark", rot_deg=(-14, 0, 0))
    w.add_box(h + Vector((0, -0.30, 0.18)), (0.22, 0.90, 0.26), "CobaltDark")
    w.add_box(h + Vector((0, 0.52, 0.14)), (0.16, 0.66, 0.24), "CobaltBlue", taper_back=(0.8, 1.3))
    w.add_box(h + Vector((0, -1.34, 0.20)), (0.18, 1.30, 0.20), "CobaltBlue", taper_front=(0.85, 0.85))
    for sx in (-1, 1):
        w.add_box(h + Vector((sx * 0.10, -1.20, 0.22)), (0.03, 1.70, 0.05), "CyanGlow")
    w.add_box(h + Vector((0, -2.06, 0.20)), (0.26, 0.24, 0.28), "CyanGlow")
    w.add_box(h + Vector((0, -1.92, 0.20)), (0.30, 0.06, 0.32), "CobaltDark")
    w.add_cylinder(h + Vector((0, -0.30, 0.44)), 0.07, 0.07, 0.60, "ForgedIron", rot_deg=(90, 0, 0), segments=8)
    w.add_cylinder(h + Vector((0, -0.62, 0.44)), 0.08, 0.08, 0.04, "CyanGlow", rot_deg=(90, 0, 0), segments=8)
    w.add_box(h + Vector((0, -0.30, 0.34)), (0.06, 0.12, 0.10), "ForgedIron")
    w.add_spike(h + Vector((0, -1.70, 0.06)), (0, -1, -0.18), 0.62, 0.07, "IronHighlight", sides=4)
    for y in (-0.80, -1.30):
        w.add_spike(h + Vector((0, y, 0.30)), (0, -0.5, 1), 0.20, 0.04, "IronHighlight", sides=4)
    w.add_box(h + Vector((0, -0.70, 0.02)), (0.10, 0.14, 0.24), "CobaltDark")


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.70, -0.06),
    renders=[
        ("Idle_Rifle", 1, "01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
        ("Beam_Charge", 30, "02_beam_charge.png", (-8.6, -6.8, 3.8), (0.0, -0.6, 2.6)),
        ("Walk_Rifle", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.2)),
    ],
)
