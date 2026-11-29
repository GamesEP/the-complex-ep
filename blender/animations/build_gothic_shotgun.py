"""
Gothic Cazador, energy shotgun (`EnemyRangedShotgun`): a spiked cobalt knight with a horned spike
crown, cyan visor slit, tattered dark scarf, chains across the chest, layered spiked pauldrons
and a short chunky shotgun with a wide glowing muzzle block, chain-wrapped.

Run via (add `--probe` after `--` to only report the grip fit):
    blender --background --python blender/animations/build_gothic_shotgun.py
"""

import os
import sys

from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_ranged_kit import Style, build_variant, humanoid_bones  # noqa: E402

BASE = "EnemyGothicShotgun"
SCALE = 1.28

ACCENTS = [
    ("CobaltBlue", (44, 74, 176), 0.62, 0.38, (0, 0, 0), 0.0),
    ("CobaltDark", (20, 26, 62), 0.50, 0.55, (0, 0, 0), 0.0),
    ("RustBrown", (112, 54, 36), 0.40, 0.60, (0, 0, 0), 0.0),
    ("CyanGlow", (90, 240, 255), 0.0, 0.08, (70, 230, 255), 14.0),
]
BONES = humanoid_bones()
STYLE = Style(recoil=22, recoil_push=0.18, lean=10)


def body(b):
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.00, 0.68, 0.52), "CobaltDark", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.08, 0.76, 0.16), "RustBrown")
    for x, y, rot, ln in ((0, -0.36, (-8, 0, 0), 1.0), (-0.44, -0.08, (0, -8, 6), 0.8), (0.44, -0.08, (0, 8, -6), 0.8)):
        w, d = (0.50, 0.06) if x == 0 else (0.10, 0.48)
        b.add_box((x, y, 2.22 - ln * 0.5), (w, d, ln), "CloakDark", rot_deg=rot, taper_bot=(0.70, 0.9))
    for x in (-0.16, 0.12):
        b.add_spike((x, -0.40, 1.72), (x * 0.4, -0.05, -1), 0.28, 0.07, "CloakDark", sides=3)

    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.20, 0.80, 1.12), "CobaltBlue", taper_top=(1.10, 1.0), taper_bot=(0.76, 0.84))
    b.add_box((0, 0.38, 3.30), (1.10, 0.10, 1.02), "CobaltDark")
    for z in (2.86, 3.20):
        b.add_box((0, -0.40, z), (0.90 - (3.2 - z) * 0.4, 0.06, 0.10), "RustBrown")
    b.add_chain([(-0.60, -0.40, 3.76), (0.0, -0.50, 3.10), (0.56, -0.40, 2.70)], link_len=0.14, link_w=0.09)
    b.add_chain([(0.60, -0.40, 3.76), (0.0, -0.52, 3.10), (-0.56, -0.40, 2.70)], link_len=0.14, link_w=0.09)
    b.add_box((0, -0.04, 3.86), (0.96, 0.84, 0.30), "CloakDark", taper_top=(0.74, 0.8))
    b.add_box((0, -0.38, 3.60), (0.70, 0.12, 0.44), "CloakDark", rot_deg=(-8, 0, 0), taper_bot=(0.5, 1.0))
    b.add_tube_path([(0.30, 0.40, 3.80), (0.70, 0.80, 3.40), (1.10, 1.10, 3.10)], 0.10, "CloakDark")
    for z in (3.10, 3.46):
        b.add_spike((0, 0.42, z), (0, 1, 0.5), 0.30, 0.06, "IronHighlight", sides=4)

    b.set_bone("Head")
    b.add_box((0, -0.04, 4.24), (0.64, 0.72, 0.74), "CobaltBlue", taper_top=(0.86, 0.88))
    b.add_box((0, -0.38, 4.26), (0.48, 0.06, 0.10), "CyanGlow")
    b.add_box((0, -0.38, 4.10), (0.30, 0.05, 0.16), "CobaltDark")
    for k, (x, y, ln) in enumerate(((-0.26, -0.20, 0.36), (0.26, -0.20, 0.36), (-0.12, 0.10, 0.44), (0.12, 0.10, 0.44),
                                    (0, -0.28, 0.30), (-0.28, 0.18, 0.30), (0.28, 0.18, 0.30))):
        b.add_spike((x, y, 4.58), (x * 0.6, 0, 1), ln, 0.06, "IronHighlight", sides=4)
    for side in (-1, 1):
        b.add_spike((side * 0.32, 0.0, 4.36), (side * 1, 0.3, 0.8), 0.50, 0.09, "CobaltDark", sides=4)

    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        for k, z in enumerate((3.62, 3.40)):
            b.add_box((side * (0.98 + k * 0.06), 0, z), (0.70 - k * 0.08, 0.80 - k * 0.08, 0.30), "CobaltBlue" if k == 0 else "RustBrown",
                      rot_deg=(0, side * -20, 0), taper_top=(0.74, 0.82))
        for y, d, ln in ((-0.26, (side * 0.6, -0.3, 0.8), 0.34), (0.0, (side * 0.5, 0, 1), 0.44), (0.26, (side * 0.6, 0.3, 0.8), 0.34),
                         (0.0, (side * 1, 0, 0.3), 0.36)):
            b.add_spike((side * 1.14, y, 3.74), d, ln, 0.06, "IronHighlight", sides=4)
        b.add_box((side * 0.96, -0.02, 2.96), (0.34, 0.36, 0.70), "CobaltDark")
        b.set_bone(fa)
        b.add_box((side * 1.00, -0.16, 2.34), (0.38, 0.42, 0.62), "CobaltBlue", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.00, -0.16, 2.58), (0.42, 0.46, 0.06), "RustBrown", rot_deg=(18, 0, 0))
        for z in (2.24, 2.44):
            b.add_spike((side * 1.18, -0.14, z), (side, 0.2, 0.3), 0.20, 0.04, "IronHighlight", sides=4)
        b.add_box((side * 1.02, -0.30, 1.98), (0.26, 0.28, 0.26), "CobaltDark")

    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.42, 0.46, 0.94), "CobaltDark")
        b.add_box((side * 0.46, -0.10, 1.80), (0.44, 0.30, 0.62), "CobaltBlue", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.36, 0.22, 0.32), "RustBrown", taper_front=(0.66, 0.72))
        b.add_spike((side * 0.46, -0.30, 1.30), (side * 0.1, -0.8, 0.5), 0.26, 0.05, "IronHighlight", sides=4)
        b.add_box((side * 0.46, 0, 0.66), (0.44, 0.48, 0.92), "CobaltBlue", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.46, -0.12, 0.16), (0.48, 0.82, 0.32), "RustBrown", taper_front=(0.58, 0.68))


def weapon(w, h):
    """Short heavy shotgun: thick receiver, wide glowing muzzle block, chain wrap."""
    w.add_box(h + Vector((0, 0.02, -0.06)), (0.14, 0.16, 0.30), "CobaltDark", rot_deg=(-14, 0, 0))
    w.add_box(h + Vector((0, -0.34, 0.16)), (0.36, 0.96, 0.36), "ForgedIron")
    w.add_box(h + Vector((0, 0.40, 0.12)), (0.20, 0.50, 0.26), "CobaltDark", taper_back=(0.8, 1.2))
    w.add_box(h + Vector((0, -1.00, 0.18)), (0.46, 0.50, 0.30), "CobaltBlue")
    w.add_box(h + Vector((0, -1.30, 0.18)), (0.62, 0.14, 0.34), "CyanGlow")
    w.add_box(h + Vector((0, -1.22, 0.18)), (0.66, 0.06, 0.38), "CobaltDark")
    for sx in (-1, 1):
        w.add_box(h + Vector((sx * 0.19, -0.40, 0.18)), (0.03, 0.70, 0.08), "CyanGlow")
    w.add_chain([h + Vector((-0.22, -0.20, 0.36)), h + Vector((0.0, -0.40, 0.40)), h + Vector((0.22, -0.62, 0.36)),
                 h + Vector((0.0, -0.80, 0.0)), h + Vector((-0.24, -0.70, -0.02))], link_len=0.11, link_w=0.07)
    for y in (-0.30, -0.70):
        w.add_spike(h + Vector((0, y, 0.34)), (0, -0.3, 1), 0.16, 0.04, "IronHighlight", sides=4)
    w.add_box(h + Vector((0, -0.62, -0.06)), (0.12, 0.16, 0.24), "CobaltDark")


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.62, -0.10),
    renders=[
        ("Idle_Shotgun", 1, "01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
        ("Fire_Shotgun", 10, "02_fire.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.4)),
        ("Walk_Shotgun", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.2)),
    ],
)
