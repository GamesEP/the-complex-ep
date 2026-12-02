"""
Gothic Inquisidor de Trabuco (`EnemyRangedShotgun` — replaces sci-fi breacher shotgun):
A heavy charcoal-iron & dark-navy inquisitor wearing a grated iron cage-helm burning with spectral
cyan witchfire, thick dark cowl scarf, jagged spiked iron-and-brass pauldrons, crossed chains over
a tattered dark-blue tabard, twin iron furnace chimneys on a curved back rack glowing warm orange,
and a massive flared-bell oak-and-iron medieval blunderbuss (trabuco) wrapped in chains.

Run via (add `--probe` after `--` to only report the grip fit):
    blender --background --python blender/animations/build_gothic_shotgun.py
"""

import math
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
    ("InqNavy", (34, 48, 76), 0.25, 0.72, (0, 0, 0), 0.0),
    ("AntiqueBrass", (196, 154, 68), 0.88, 0.30, (0, 0, 0), 0.0),
    ("WitchCyan", (112, 238, 255), 0.0, 0.08, (92, 232, 255), 14.0),
    ("ChimneyFire", (255, 146, 46), 0.0, 0.10, (255, 128, 34), 13.0),
]
BONES = humanoid_bones()
STYLE = Style(recoil=22, recoil_push=0.18, lean=10)


def body(b):
    # Waist: dark-iron belt, brass buckle, tattered dark-navy inquisitor tabard.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.02, 0.68, 0.52), "DarkUndersuit", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.10, 0.78, 0.18), "CloakDark")
    b.add_box((0, -0.40, 2.30), (0.22, 0.06, 0.20), "AntiqueBrass")
    for x, y, rot, ln in ((0, -0.37, (-8, 0, 0), 1.12), (-0.45, -0.06, (0, -8, 6), 0.76), (0.45, -0.06, (0, 8, -6), 0.76)):
        w, d = (0.54, 0.06) if x == 0 else (0.10, 0.48)
        b.add_box((x, y, 2.22 - ln * 0.5), (w, d, ln), "InqNavy", rot_deg=rot, taper_bot=(0.74, 0.9))
    for x in (-0.18, 0.0, 0.18):
        b.add_spike((x, -0.43, 1.12), (x * 0.35, -0.08, -1), 0.32, 0.09, "InqNavy", sides=3)

    # Torso: charcoal-iron cuirass, dark-navy surcoat, heavy crossed chains, thick scarf, twin back chimneys!
    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.22, 0.82, 1.12), "ForgedIron", taper_top=(1.10, 1.0), taper_bot=(0.78, 0.84))
    b.add_box((0, -0.39, 3.24), (0.78, 0.08, 0.96), "InqNavy", taper_bot=(0.75, 1.0))
    b.add_chain([(-0.62, -0.42, 3.76), (0.0, -0.52, 3.16), (0.58, -0.42, 2.70)], link_len=0.14, link_w=0.09)
    b.add_chain([(0.62, -0.42, 3.76), (0.0, -0.54, 3.16), (-0.58, -0.42, 2.70)], link_len=0.14, link_w=0.09)
    # Thick layered inquisitor cowl scarf around neck & shoulders.
    b.add_box((0, -0.04, 3.86), (1.02, 0.88, 0.32), "CloakDark", taper_top=(0.76, 0.82))
    b.add_box((0, -0.40, 3.62), (0.76, 0.14, 0.44), "CloakDark", rot_deg=(-8, 0, 0), taper_bot=(0.55, 1.0))
    # Curved iron back-rack carrying twin tilted furnace chimneys with warm ember glow!
    b.add_box((0, 0.48, 3.44), (1.16, 0.18, 0.82), "ForgedIron")
    b.add_ring((0, 0.56, 3.82), 0.72, 0.06, "ForgedIron", rot_deg=(90, 0, 0), segments=10)
    for side in (-1, 1):
        cx, cy = side * 0.64, 0.62
        # Tilt outward (+side * 18 deg around Y tilts +Z toward +X * side) so cap aligns flush!
        b.add_cylinder((cx, cy, 4.10), 0.18, 0.16, 1.24, "ForgedIron", rot_deg=(8, side * 18, 0), segments=8)
        b.add_cylinder((cx + side * 0.19, cy - 0.08, 4.68), 0.22, 0.20, 0.14, "AntiqueBrass", rot_deg=(8, side * 18, 0), segments=8)
        b.add_cylinder((cx + side * 0.21, cy - 0.09, 4.76), 0.13, 0.11, 0.07, "ChimneyFire", rot_deg=(8, side * 18, 0), segments=8)

    # Head: tall cylindrical iron grated inquisitor helm with spectral cyan witchfire burning inside!
    b.set_bone("Head")
    b.add_cylinder((0, -0.02, 4.30), 0.36, 0.34, 0.78, "ForgedIron", segments=8)
    b.add_cylinder((0, -0.02, 4.68), 0.38, 0.36, 0.06, "AntiqueBrass", segments=8)
    # Recessed spectral-cyan witchfire core behind barred iron faceplate grille.
    b.add_box((0, -0.34, 4.26), (0.44, 0.08, 0.50), "WitchCyan")
    for x in (-0.18, -0.09, 0.0, 0.09, 0.18):
        b.add_box((x, -0.40, 4.26), (0.04, 0.05, 0.54), "ForgedIron")
    for z in (4.10, 4.26, 4.42):
        b.add_box((0, -0.40, z), (0.48, 0.05, 0.045), "ForgedIron")
    # Sculpted flickering pale-cyan witchfire tongues licking out the top-front brow!
    for x, ln in ((-0.16, 0.34), (0.0, 0.46), (0.16, 0.34)):
        b.add_spike((x, -0.26, 4.52), (x * 0.4, -0.2, 1), ln, 0.07, "WitchCyan", sides=3)

    # Arms: massive jagged charcoal-iron pauldrons with brass trim, chainmail sleeves, heavy gauntlets.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.02, 0, 3.64), (0.78, 0.86, 0.48), "ForgedIron", rot_deg=(0, side * -20, 0), taper_top=(0.74, 0.82))
        b.add_box((side * 1.05, 0, 3.40), (0.82, 0.90, 0.07), "AntiqueBrass", rot_deg=(0, side * -20, 0))
        for y, d, ln in (
            (-0.22, (side * 0.65, -0.25, 0.85), 0.36),
            (0.0, (side * 0.55, 0, 1), 0.46),
            (0.22, (side * 0.65, 0.25, 0.85), 0.36),
        ):
            b.add_spike((side * 1.18, y, 3.78), d, ln, 0.065, "IronHighlight", sides=4)
        b.add_box((side * 0.96, -0.02, 2.96), (0.36, 0.38, 0.70), "IronHighlight")
        b.set_bone(fa)
        b.add_box((side * 1.00, -0.16, 2.34), (0.40, 0.44, 0.64), "ForgedIron", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.00, -0.16, 2.58), (0.44, 0.48, 0.06), "AntiqueBrass", rot_deg=(18, 0, 0))
        b.add_box((side * 1.02, -0.30, 1.98), (0.28, 0.30, 0.28), "DarkUndersuit")

    # Legs: chainmail hip guards, dark-iron armored greaves & spiked knee cops.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.42, 0.46, 0.94), "DarkUndersuit")
        b.add_box((side * 0.46, -0.10, 1.80), (0.44, 0.30, 0.64), "ForgedIron", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.36, 0.22, 0.34), "ForgedIron", taper_front=(0.64, 0.72))
        b.add_spike((side * 0.46, -0.32, 1.30), (side * 0.1, -0.8, 0.5), 0.26, 0.055, "IronHighlight", sides=4)
        b.add_box((side * 0.46, 0, 0.66), (0.44, 0.48, 0.92), "ForgedIron", taper_bot=(0.86, 0.88))
        b.add_box((side * 0.46, -0.12, 0.16), (0.48, 0.82, 0.32), "DarkUndersuit", taper_front=(0.58, 0.68))


def weapon(w, h):
    """Massive Flared-Bell Medieval Blunderbuss (Trabuco): oak stock, spiked iron barrel, chain sling & wide bell muzzle."""
    # Wooden pistol grip & heavy flared oak musket stock with brass buttplate.
    w.add_box(h + Vector((0, 0.02, -0.06)), (0.14, 0.18, 0.30), "CloakDark", rot_deg=(-16, 0, 0))
    w.add_box(h + Vector((0, 0.50, 0.06)), (0.18, 0.74, 0.26), "CloakBrown", rot_deg=(-8, 0, 0), taper_back=(0.88, 1.38))
    w.add_box(h + Vector((0, 0.86, 0.02)), (0.20, 0.06, 0.36), "AntiqueBrass", rot_deg=(-8, 0, 0))
    # Carved wooden fore-stock cradling the heavy iron barrel + brass lockplate & witchfire pan glow!
    w.add_box(h + Vector((0, -0.50, 0.12)), (0.24, 1.08, 0.24), "CloakBrown")
    w.add_box(h + Vector((0, -0.18, 0.20)), (0.28, 0.32, 0.20), "AntiqueBrass")
    w.add_sphere(h + Vector((0.12, -0.22, 0.34)), 0.10, "WitchCyan", rings=5, segments=6)
    # Thick octagonal forged-iron barrel stepping into a huge flared bell blunderbuss muzzle!
    w.add_cylinder(h + Vector((0, -0.68, 0.24)), 0.15, 0.16, 0.96, "ForgedIron", rot_deg=(90, 0, 0), segments=8)
    # Spiked iron collar ring behind the flared bell.
    w.add_cylinder(h + Vector((0, -1.06, 0.24)), 0.22, 0.22, 0.10, "ForgedIron", rot_deg=(90, 0, 0), segments=8)
    for k in range(6):
        ang = math.tau * k / 6
        w.add_spike(
            h + Vector((math.cos(ang) * 0.20, -1.06, 0.24 + math.sin(ang) * 0.20)),
            (math.cos(ang), -0.2, math.sin(ang)),
            0.16,
            0.042,
            "IronHighlight",
            sides=4,
        )
    # Wide flared conical iron blunderbuss bell + brass lip + glowing spectral-cyan bore core!
    w.add_cylinder(h + Vector((0, -1.36, 0.24)), 0.18, 0.36, 0.56, "ForgedIron", rot_deg=(90, 0, 0), segments=8)
    w.add_cylinder(h + Vector((0, -1.62, 0.24)), 0.38, 0.38, 0.07, "AntiqueBrass", rot_deg=(90, 0, 0), segments=8)
    w.add_cylinder(h + Vector((0, -1.65, 0.24)), 0.26, 0.26, 0.06, "WitchCyan", rot_deg=(90, 0, 0), segments=8)
    # Forged-iron chain draped underneath the blunderbuss barrel (matches concept art).
    w.add_chain(
        [
            h + Vector((-0.18, -0.78, 0.24)),
            h + Vector((-0.10, -1.00, -0.06)),
            h + Vector((0.12, -1.24, -0.02)),
            h + Vector((0.20, -1.42, 0.20)),
        ],
        link_len=0.11,
        link_w=0.07,
    )
    w.add_box(h + Vector((0, -0.62, -0.04)), (0.14, 0.16, 0.20), "CloakDark")


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.62, -0.08),
    renders=[
        ("Idle_Shotgun", 1, "01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.4)),
        ("Fire_Shotgun", 10, "02_fire.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.4)),
        ("Walk_Shotgun", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.2)),
    ],
)
