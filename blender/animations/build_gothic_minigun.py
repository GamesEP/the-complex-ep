"""
Gothic Cazador, rotary minigun (`EnemyRangedMinigun`): a heavy riveted cobalt gunner with gold
trim, an amber-slit grille helm, a spiked ammo backpack, brass ammo belts crossing the chest and
a six-barrel gatling with a yellow drum. Fires as a buzz of small kicks (`rapid`).

Run via (add `--probe` after `--` to only report the grip fit):
    blender --background --python blender/animations/build_gothic_minigun.py
"""

import math
import os
import sys

from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_ranged_kit import Style, build_variant, humanoid_bones  # noqa: E402

BASE = "EnemyGothicMinigun"
SCALE = 1.36  # the heavy of the four

ACCENTS = [
    ("CobaltBlue", (44, 74, 176), 0.62, 0.38, (0, 0, 0), 0.0),
    ("CobaltDark", (20, 26, 62), 0.50, 0.55, (0, 0, 0), 0.0),
    ("AmmoBrass", (214, 170, 64), 0.90, 0.30, (0, 0, 0), 0.0),
    ("VisorAmber", (255, 170, 60), 0.0, 0.1, (255, 150, 40), 12.0),
]
BONES = humanoid_bones()
STYLE = Style(rapid=True, recoil=4, recoil_push=0.06, lean=10)


def ammo_belt(b, pts):
    a, c = Vector(pts[0]), Vector(pts[1])
    n = int((c - a).length / 0.12)
    for i in range(n + 1):
        p = a.lerp(c, i / max(n, 1))
        b.add_box(p, (0.07, 0.09, 0.16), "AmmoBrass", rot_deg=(0, 0, 0), taper_top=(0.5, 0.5))
    b.add_tube_path([a, c], 0.035, "CloakDark")


def body(b):
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.10, 0.74, 0.54), "CobaltDark", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.18, 0.82, 0.18), "AmmoBrass")
    for x, y, rot, w, d in ((0, -0.40, (-8, 0, 0), 0.52, 0.06), (-0.48, -0.06, (0, -8, 6), 0.08, 0.50), (0.48, -0.06, (0, 8, -6), 0.08, 0.50)):
        b.add_box((x, y, 1.80), (w, d, 0.84), "CloakDark", rot_deg=rot, taper_bot=(0.7, 0.9))
    for side in (-1, 1):
        b.add_box((side * 0.56, -0.04, 2.10), (0.14, 0.56, 0.44), "CobaltBlue")
        b.add_box((side * 0.60, -0.04, 1.90), (0.15, 0.58, 0.05), "AmmoBrass")

    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.36, 0.88, 1.16), "CobaltBlue", taper_top=(1.10, 1.0), taper_bot=(0.80, 0.86))
    for z in (2.78, 3.84):
        b.add_box((0, 0, z), (1.40 if z > 3 else 1.10, 0.92, 0.06), "AmmoBrass")
    for x in (-0.44, 0.44):
        for z in (3.0, 3.6):
            b.add_box((x, -0.46, z), (0.06, 0.04, 0.06), "AmmoBrass")
    ammo_belt(b, [(-0.62, -0.46, 3.76), (0.56, -0.50, 2.80)])
    ammo_belt(b, [(0.62, -0.46, 3.76), (-0.56, -0.50, 2.80)])
    # Backpack: ammo box, vents, crown spikes.
    b.add_box((0, 0.66, 3.36), (1.10, 0.50, 1.20), "CobaltDark")
    b.add_box((0, 0.93, 3.36), (1.00, 0.06, 1.00), "CobaltBlue")
    for x in (-0.30, 0.0, 0.30):
        b.add_box((x, 0.96, 3.50), (0.16, 0.04, 0.50), "ForgedIron")
    for x, ln in ((-0.40, 0.44), (-0.16, 0.56), (0.16, 0.56), (0.40, 0.44)):
        b.add_spike((x, 0.66, 3.96), (x * 0.3, 0.1, 1), ln, 0.08, "IronHighlight", sides=4)
    b.add_tube_path([(0.56, 0.60, 3.00), (0.80, 0.20, 2.60), (0.60, -0.40, 2.40)], 0.07, "ForgedIron")

    b.set_bone("Head")
    b.add_box((0, -0.02, 4.24), (0.64, 0.70, 0.70), "CobaltBlue", taper_top=(0.86, 0.88))
    b.add_box((0, -0.36, 4.30), (0.46, 0.05, 0.10), "VisorAmber")
    for x in (-0.12, -0.04, 0.04, 0.12):
        b.add_box((x, -0.37, 4.08), (0.04, 0.05, 0.20), "ForgedIron")
    b.add_box((0, -0.36, 4.08), (0.36, 0.04, 0.24), "CobaltDark")
    b.add_box((0, -0.02, 4.58), (0.70, 0.76, 0.06), "AmmoBrass")
    for side in (-1, 1):
        b.add_cylinder((side * 0.36, -0.02, 4.22), 0.10, 0.10, 0.08, "AmmoBrass", rot_deg=(0, 90, 0), segments=8)

    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.02, 0, 3.58), (0.80, 0.90, 0.54), "CobaltBlue", rot_deg=(0, side * -18, 0), taper_top=(0.76, 0.84))
        b.add_box((side * 1.04, 0, 3.32), (0.84, 0.94, 0.06), "AmmoBrass", rot_deg=(0, side * -18, 0))
        for y in (-0.24, 0.0, 0.24):
            b.add_box((side * 1.38, y, 3.50), (0.04, 0.06, 0.06), "AmmoBrass")
        b.add_box((side * 0.98, -0.02, 2.96), (0.40, 0.42, 0.70), "CobaltDark")
        b.set_bone(fa)
        b.add_box((side * 1.02, -0.16, 2.34), (0.44, 0.48, 0.64), "CobaltBlue", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.02, -0.16, 2.60), (0.48, 0.52, 0.06), "AmmoBrass", rot_deg=(18, 0, 0))
        b.add_box((side * 1.04, -0.30, 1.98), (0.30, 0.32, 0.30), "CobaltDark")

    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.46, 0, 1.74), (0.48, 0.52, 0.94), "CobaltDark")
        b.add_box((side * 0.48, -0.12, 1.80), (0.50, 0.32, 0.66), "CobaltBlue", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.26, 1.24), (0.42, 0.24, 0.36), "AmmoBrass", taper_front=(0.66, 0.72))
        b.add_box((side * 0.46, 0, 0.66), (0.50, 0.54, 0.92), "CobaltBlue", taper_bot=(0.88, 0.90))
        b.add_box((side * 0.46, -0.28, 0.66), (0.12, 0.06, 0.80), "AmmoBrass")
        b.add_box((side * 0.46, -0.14, 0.16), (0.54, 0.90, 0.32), "CobaltDark", taper_front=(0.60, 0.70))


def weapon(w, h):
    """Six-barrel gatling: housing, yellow drum, barrel cluster with two clamp rings."""
    w.add_box(h + Vector((0, 0.02, -0.06)), (0.16, 0.18, 0.30), "CobaltDark", rot_deg=(-14, 0, 0))
    w.add_box(h + Vector((0, -0.30, 0.20)), (0.44, 0.80, 0.46), "CobaltBlue")
    w.add_box(h + Vector((0, -0.30, 0.45)), (0.30, 0.60, 0.06), "AmmoBrass")
    w.add_cylinder(h + Vector((0, -0.22, -0.20)), 0.30, 0.30, 0.30, "CyberCable", rot_deg=(0, 90, 0), segments=10)
    w.add_cylinder(h + Vector((0, -0.22, -0.20)), 0.16, 0.16, 0.32, "ForgedIron", rot_deg=(0, 90, 0), segments=8)
    c = h + Vector((0, -1.20, 0.20))
    w.add_cylinder(h + Vector((0, -0.76, 0.20)), 0.22, 0.24, 0.16, "ForgedIron", rot_deg=(90, 0, 0), segments=10)
    for k in range(6):
        a = math.tau * k / 6
        off = Vector((math.cos(a) * 0.12, 0, math.sin(a) * 0.12))
        w.add_cylinder(c + off, 0.05, 0.05, 0.92, "ForgedIron", rot_deg=(90, 0, 0), segments=6)
    for y in (-0.96, -1.56):
        w.add_cylinder(h + Vector((0, y, 0.20)), 0.20, 0.20, 0.06, "CobaltBlue", rot_deg=(90, 0, 0), segments=10)
    w.add_cylinder(h + Vector((0, -1.68, 0.20)), 0.05, 0.05, 0.04, "VisorAmber", rot_deg=(90, 0, 0), segments=6)
    w.add_box(h + Vector((0, -0.62, -0.08)), (0.14, 0.16, 0.26), "CobaltDark")


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.62, -0.12),
    renders=[
        ("Idle_Minigun", 1, "01_hero.png", (-5.2, -10.6, 4.2), (0.0, 0.0, 2.5)),
        ("Fire_Minigun", 14, "02_fire.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.4)),
        ("Walk_Minigun", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.2)),
    ],
)
