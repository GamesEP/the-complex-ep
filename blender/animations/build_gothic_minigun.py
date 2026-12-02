"""
Gothic Artillero de Órgano (`EnemyRangedMinigun` — replaces sci-fi minigun gunner):
A hulking cobalt-blue & brass heavy crusader knight with a flat-top barrel great-helm and warm
amber T-visor, spiked cobalt pauldrons, crossed forged-iron chains over the chest, twin smoking
iron furnace chimneys flanking a large brass clockwork cogwheel on the back, and a massive
six-barrel medieval rotary Organ-Gun with riveted brass clamp rings and an iron-banded wooden drum.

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
    ("OrganBlue", (42, 72, 134), 0.66, 0.38, (0, 0, 0), 0.0),
    ("OrganDark", (22, 32, 58), 0.52, 0.54, (0, 0, 0), 0.0),
    ("AmmoBrass", (204, 160, 66), 0.88, 0.30, (0, 0, 0), 0.0),
    ("VisorAmber", (255, 152, 48), 0.0, 0.10, (255, 138, 36), 13.0),
]
BONES = humanoid_bones()
STYLE = Style(rapid=True, recoil=4, recoil_push=0.06, lean=10)


def body(b):
    # Waist: heavy brass-rimmed belt, tattered dark cloth coat-tails & heavy cobalt hip tassets.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (1.12, 0.76, 0.54), "OrganDark", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.20, 0.84, 0.18), "AmmoBrass")
    for x, y, rot, w, d in (
        (0, -0.40, (-8, 0, 0), 0.56, 0.06),
        (-0.50, -0.06, (0, -8, 6), 0.08, 0.52),
        (0.50, -0.06, (0, 8, -6), 0.08, 0.52),
        (0, 0.40, (9, 0, 0), 1.00, 0.06),
    ):
        b.add_box((x, y, 1.76), (w, d, 0.90), "CloakDark", rot_deg=rot, taper_bot=(0.74, 0.92))
    for x in (-0.18, 0.0, 0.18):
        b.add_spike((x, -0.44, 1.32), (x * 0.3, -0.1, -1), 0.28, 0.09, "CloakDark", sides=3)
    for side in (-1, 1):
        b.add_box((side * 0.58, -0.04, 2.08), (0.16, 0.58, 0.46), "OrganBlue")
        b.add_box((side * 0.62, -0.04, 1.88), (0.17, 0.60, 0.05), "AmmoBrass")

    # Torso: massive cobalt-steel plate cuirass, crossed forged-iron chains, twin furnace chimneys + cogwheel!
    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.38, 0.90, 1.18), "OrganBlue", taper_top=(1.12, 1.0), taper_bot=(0.80, 0.86))
    for z in (2.78, 3.84):
        b.add_box((0, 0, z), (1.42 if z > 3 else 1.12, 0.94, 0.07), "AmmoBrass")
    # Heavy crossed forged-iron chains across the breastplate (matches concept art).
    b.add_chain([(-0.62, -0.46, 3.78), (0.0, -0.54, 3.24), (0.58, -0.48, 2.76)], link_len=0.14, link_w=0.095)
    b.add_chain([(0.62, -0.46, 3.78), (0.0, -0.56, 3.24), (-0.58, -0.48, 2.76)], link_len=0.14, link_w=0.095)
    # Back boiler & large central brass clockwork cogwheel + twin iron smokestack chimneys!
    b.add_box((0, 0.62, 3.38), (1.10, 0.46, 1.12), "ForgedIron")
    b.add_ring((0, 0.88, 3.96), 0.56, 0.07, "AmmoBrass", rot_deg=(90, 0, 0), segments=12)
    for k in range(10):
        ang = math.tau * k / 10
        b.add_box(
            (math.cos(ang) * 0.64, 0.88, 3.96 + math.sin(ang) * 0.64),
            (0.11, 0.09, 0.11),
            "AmmoBrass",
            rot_deg=(0, math.degrees(ang), 0),
        )
    for side in (-1, 1):
        cx, cy = side * 0.56, 0.72
        b.add_cylinder((cx, cy, 4.24), 0.18, 0.16, 1.56, "ForgedIron", segments=8)
        b.add_cylinder((cx, cy, 4.98), 0.22, 0.20, 0.14, "AmmoBrass", segments=8)
        b.add_cylinder((cx, cy, 3.96), 0.20, 0.20, 0.08, "AmmoBrass", segments=8)
        # Ember glow peeking from top of each furnace smokestack!
        b.add_cylinder((cx, cy, 5.06), 0.13, 0.11, 0.06, "VisorAmber", segments=8)
        for sx in (-0.12, 0.12):
            b.add_spike((cx + sx, cy, 5.04), (sx * 0.4, 0.1, 1), 0.24, 0.045, "ForgedIron", sides=4)

    # Head: flat-top barrel crusader great-helm with brass cross-trim & glowing amber eye-slit.
    b.set_bone("Head")
    b.add_cylinder((0, -0.02, 4.28), 0.38, 0.34, 0.78, "OrganBlue", segments=8)
    b.add_cylinder((0, -0.02, 4.66), 0.36, 0.36, 0.06, "AmmoBrass", segments=8)
    b.add_cylinder((0, -0.02, 3.92), 0.40, 0.40, 0.07, "AmmoBrass", segments=8)
    b.add_box((0, -0.36, 4.34), (0.48, 0.06, 0.10), "VisorAmber")
    b.add_box((0, -0.39, 4.24), (0.09, 0.06, 0.66), "AmmoBrass")
    b.add_box((0, -0.38, 4.34), (0.50, 0.04, 0.04), "AmmoBrass")
    for x in (-0.16, -0.08, 0.08, 0.16):
        b.add_box((x, -0.37, 4.10), (0.04, 0.05, 0.18), "OrganDark")

    # Arms: massive spiked cobalt-and-brass crusader pauldrons, heavy plated gauntlets.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 1.04, 0, 3.60), (0.84, 0.92, 0.56), "OrganBlue", rot_deg=(0, side * -18, 0), taper_top=(0.76, 0.84))
        b.add_box((side * 1.06, 0, 3.34), (0.88, 0.96, 0.07), "AmmoBrass", rot_deg=(0, side * -18, 0))
        for y, ln in ((-0.24, 0.34), (0.0, 0.44), (0.24, 0.34)):
            b.add_spike((side * 1.24, y, 3.78), (side * 0.55, y * 0.6, 1), ln, 0.065, "IronHighlight", sides=4)
        b.add_box((side * 0.98, -0.02, 2.96), (0.42, 0.44, 0.70), "OrganDark")
        b.set_bone(fa)
        b.add_box((side * 1.02, -0.16, 2.34), (0.46, 0.50, 0.64), "OrganBlue", rot_deg=(18, 0, 0), taper_bot=(0.82, 0.84))
        b.add_box((side * 1.02, -0.16, 2.60), (0.50, 0.54, 0.06), "AmmoBrass", rot_deg=(18, 0, 0))
        b.add_box((side * 1.04, -0.30, 1.98), (0.32, 0.34, 0.30), "OrganDark")

    # Legs: massive cobalt & brass armored greaves and sabatons.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.46, 0, 1.74), (0.48, 0.52, 0.94), "OrganDark")
        b.add_box((side * 0.48, -0.12, 1.80), (0.50, 0.32, 0.66), "OrganBlue", taper_bot=(0.86, 0.90))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.26, 1.24), (0.42, 0.24, 0.36), "AmmoBrass", taper_front=(0.66, 0.72))
        b.add_box((side * 0.46, 0, 0.66), (0.50, 0.54, 0.92), "OrganBlue", taper_bot=(0.88, 0.90))
        b.add_box((side * 0.46, -0.28, 0.66), (0.12, 0.06, 0.80), "AmmoBrass")
        b.add_box((side * 0.46, -0.14, 0.16), (0.54, 0.90, 0.32), "OrganDark", taper_front=(0.60, 0.70))


def weapon(w, h):
    """Massive Six-Barrel Medieval Organ-Gun: forged receiver, wooden-and-brass drum, riveted barrel cluster."""
    w.add_box(h + Vector((0, 0.02, -0.06)), (0.16, 0.18, 0.30), "CloakDark", rot_deg=(-14, 0, 0))
    # Heavy forged-iron & brass breech housing.
    w.add_box(h + Vector((0, -0.34, 0.20)), (0.48, 0.86, 0.48), "ForgedIron")
    w.add_box(h + Vector((0, -0.34, 0.46)), (0.34, 0.68, 0.07), "AmmoBrass")
    # Huge iron-banded wooden rotary ammo drum slung underneath (matches concept art).
    w.add_cylinder(h + Vector((0, -0.26, -0.24)), 0.36, 0.36, 0.38, "CloakBrown", rot_deg=(0, 90, 0), segments=10)
    for sx in (-0.18, 0.18):
        w.add_cylinder(h + Vector((sx, -0.26, -0.24)), 0.38, 0.38, 0.06, "AmmoBrass", rot_deg=(0, 90, 0), segments=10)
    w.add_cylinder(h + Vector((0, -0.26, -0.24)), 0.14, 0.14, 0.44, "ForgedIron", rot_deg=(0, 90, 0), segments=8)
    # Thick brass breach ring + six clustered long dark-iron organ barrels.
    w.add_cylinder(h + Vector((0, -0.82, 0.20)), 0.28, 0.26, 0.18, "AmmoBrass", rot_deg=(90, 0, 0), segments=10)
    c = h + Vector((0, -1.32, 0.20))
    for k in range(6):
        a = math.tau * k / 6
        off = Vector((math.cos(a) * 0.14, 0, math.sin(a) * 0.14))
        w.add_cylinder(c + off, 0.056, 0.056, 1.06, "ForgedIron", rot_deg=(90, 0, 0), segments=6)
    # Two heavy riveted brass clamp collars around the organ barrels.
    for y in (-1.08, -1.68):
        w.add_cylinder(h + Vector((0, y, 0.20)), 0.24, 0.24, 0.09, "AmmoBrass", rot_deg=(90, 0, 0), segments=10)
    # Warm muzzle-bore glow at barrel tips (keeps probe_gothic_muzzle exact!).
    w.add_cylinder(h + Vector((0, -1.86, 0.20)), 0.08, 0.08, 0.05, "VisorAmber", rot_deg=(90, 0, 0), segments=6)
    w.add_box(h + Vector((0, -0.62, -0.08)), (0.14, 0.16, 0.26), "ForgedIron")


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.62, -0.12),
    renders=[
        ("Idle_Minigun", 1, "01_hero.png", (-5.2, -10.6, 4.2), (0.0, 0.0, 2.5)),
        ("Fire_Minigun", 14, "02_fire.png", (-8.4, -7.0, 3.8), (0.0, -0.4, 2.4)),
        ("Walk_Minigun", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.2)),
    ],
)
