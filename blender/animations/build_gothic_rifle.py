"""
Gothic Cazador de Brujas (`EnemyRanged` — replaces sci-fi sniper rifle):
A dark-fantasy witch-hunter wearing a tall wide-brimmed buckled hat over a visored iron helm with a
pale spectral-cyan T-visor, layered faceted midnight-slate armor, a sweeping tattered dark cloak on
its own `Cloak` bone, a leather belt with pouch, iron chains & padlocks, and a heavy ornate wooden
and brass witch-hunter crossbow topped with a glowing crystal optic scope and spectral-cyan bolt.

Run via (add `--probe` after `--` to only report the grip fit):
    blender --background --python blender/animations/build_gothic_rifle.py
"""

import math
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
    ("HunterSlate", (38, 52, 74), 0.58, 0.42, (0, 0, 0), 0.0),
    ("HunterDark", (20, 26, 38), 0.44, 0.58, (0, 0, 0), 0.0),
    ("AntiqueBrass", (196, 154, 68), 0.88, 0.30, (0, 0, 0), 0.0),
    ("SpectralCyan", (128, 242, 255), 0.0, 0.08, (108, 234, 255), 14.0),
]
BONES = humanoid_bones(extra=[("Cloak", "Chest", (0.0, 0.46, 3.74), (0.0, 0.72, 1.40))])
STYLE = Style(beam=True, cloak="Cloak", recoil=16)


def body(b):
    # Waist: dark belted cuirass, brass buckle, leather pouch, hanging iron chain & padlocks.
    b.set_bone("Spine")
    b.add_box((0, 0, 2.46), (0.96, 0.66, 0.52), "HunterDark", taper_bot=(0.88, 0.90))
    b.add_box((0, 0, 2.30), (1.06, 0.76, 0.18), "CloakBrown")
    b.add_box((0, -0.40, 2.30), (0.22, 0.06, 0.20), "AntiqueBrass")
    # Leather hip pouch & dangling iron padlock chain on right hip.
    b.add_box((-0.58, -0.14, 2.16), (0.24, 0.30, 0.32), "CloakBrown", rot_deg=(0, 8, -10))
    b.add_box((-0.58, -0.14, 2.32), (0.26, 0.32, 0.07), "CloakDark", rot_deg=(0, 8, -10))
    b.add_chain([(-0.46, -0.34, 2.24), (-0.36, -0.42, 1.94), (-0.20, -0.40, 1.76)], link_len=0.09, link_w=0.055)
    for px, py, pz in ((-0.36, -0.44, 1.76), (-0.18, -0.42, 1.66)):
        b.add_box((px, py, pz), (0.14, 0.08, 0.16), "ForgedIron")
        b.add_ring((px, py, pz + 0.10), 0.055, 0.018, "IronHighlight", rot_deg=(90, 0, 0), segments=8)
    for side in (-1, 1):
        b.add_box((side * 0.44, -0.06, 1.92), (0.12, 0.54, 0.60), "HunterSlate", rot_deg=(0, side * 8, 0), taper_bot=(1.0, 0.78))

    # Torso: layered chevron dark-slate breastplate, jagged mantle collar.
    b.set_bone("Chest")
    b.add_box((0, 0, 3.30), (1.16, 0.76, 1.12), "HunterSlate", taper_top=(1.12, 1.0), taper_bot=(0.76, 0.84))
    b.add_box((0, 0.36, 3.30), (1.06, 0.10, 1.02), "HunterDark")
    for z, w in ((3.58, 1.02), (3.30, 0.90), (3.02, 0.76)):
        b.add_box((0, -0.38, z), (w, 0.10, 0.20), "HunterDark", taper_bot=(0.82, 1.0))
        b.add_box((0, -0.42, z - 0.06), (w * 0.65, 0.04, 0.05), "IronHighlight")
    # Jagged gothic leather/cloth shoulder mantle & high collar.
    b.add_box((0, -0.04, 3.84), (1.14, 0.86, 0.24), "HunterDark", taper_top=(0.84, 0.84))
    for x in (-0.34, 0.0, 0.34):
        b.add_spike((x, -0.42, 3.74), (x * 0.2, -0.18, -1), 0.34, 0.14, "HunterDark", sides=3)

    # Sweeping tattered midnight-blue witch-hunter cloak on its own `Cloak` bone.
    b.set_bone("Cloak")
    b.add_box((0, 0.48, 3.12), (1.28, 0.08, 1.56), "HunterDark", rot_deg=(9, 0, 0), taper_bot=(1.32, 1.0))
    b.add_box((0, 0.60, 2.02), (1.62, 0.07, 0.96), "HunterDark", rot_deg=(11, 0, 0), taper_bot=(1.16, 1.0))
    for x, ln in ((-0.74, 0.68), (-0.44, 0.46), (-0.14, 0.74), (0.16, 0.52), (0.46, 0.68), (0.76, 0.44)):
        b.add_spike((x, 0.69, 1.58), (x * 0.22, 0.16, -1), ln, 0.13, "HunterDark", sides=3)

    # Head: iron visored mask with pale spectral-cyan T-visor + tall buckled witch-hunter hat!
    b.set_bone("Head")
    b.add_box((0, -0.02, 4.20), (0.58, 0.64, 0.66), "HunterSlate", taper_top=(0.84, 0.86), taper_bot=(0.86, 0.88))
    b.add_box((0, -0.32, 4.18), (0.48, 0.16, 0.54), "HunterDark", taper_bot=(0.76, 0.86))
    # Glowing spectral-cyan T-visor slit on the iron faceplate.
    b.add_box((0, -0.41, 4.27), (0.36, 0.04, 0.07), "SpectralCyan")
    b.add_box((0, -0.41, 4.12), (0.06, 0.04, 0.30), "SpectralCyan")
    # Wide tilted brim of the Witch-Hunter hat.
    b.add_cylinder((0, -0.02, 4.54), 0.78, 0.74, 0.07, "HunterDark", rot_deg=(5, 0, 0), segments=8)
    b.add_cylinder((0, -0.02, 4.59), 0.46, 0.42, 0.06, "CloakDark", rot_deg=(5, 0, 0), segments=8)
    # Tall tapered conical-hex witch-hunter crown + brass hatband buckle.
    b.add_cylinder((0, 0.0, 5.00), 0.40, 0.25, 0.82, "HunterSlate", rot_deg=(5, 0, 0), segments=6)
    b.add_cylinder((0, 0.02, 5.42), 0.25, 0.22, 0.05, "HunterDark", rot_deg=(5, 0, 0), segments=6)
    b.add_cylinder((0, -0.01, 4.66), 0.41, 0.39, 0.12, "CloakBrown", rot_deg=(5, 0, 0), segments=6)
    b.add_box((0, -0.41, 4.66), (0.18, 0.06, 0.16), "AntiqueBrass", rot_deg=(5, 0, 0))
    b.add_box((0, -0.43, 4.66), (0.09, 0.04, 0.09), "HunterDark", rot_deg=(5, 0, 0))

    # Arms: layered faceted dark-slate pauldrons, tapered gauntlets & gloves.
    for side, ua, fa in ((-1, "UpperArm_R", "Forearm_R"), (1, "UpperArm_L", "Forearm_L")):
        b.set_bone(ua)
        b.add_box((side * 0.98, 0, 3.56), (0.68, 0.78, 0.42), "HunterSlate", rot_deg=(0, side * -22, 0), taper_top=(0.72, 0.80))
        b.add_box((side * 1.02, 0, 3.36), (0.72, 0.82, 0.07), "IronHighlight", rot_deg=(0, side * -22, 0))
        b.add_box((side * 0.96, -0.02, 2.96), (0.34, 0.36, 0.70), "HunterDark")
        b.set_bone(fa)
        b.add_box((side * 1.00, -0.16, 2.34), (0.36, 0.40, 0.62), "HunterSlate", rot_deg=(18, 0, 0), taper_bot=(0.80, 0.82))
        b.add_box((side * 1.00, -0.16, 2.58), (0.40, 0.44, 0.06), "HunterDark", rot_deg=(18, 0, 0))
        b.add_box((side * 1.02, -0.30, 1.98), (0.26, 0.28, 0.26), "DarkUndersuit")

    # Legs: faceted slate thigh plates, sharp pointed knee cops, greaves & boots.
    for side, th, sh in ((-1, "Thigh_R", "Shin_R"), (1, "Thigh_L", "Shin_L")):
        b.set_bone(th)
        b.add_box((side * 0.44, 0, 1.74), (0.40, 0.44, 0.94), "HunterDark")
        b.add_box((side * 0.46, -0.10, 1.80), (0.42, 0.28, 0.64), "HunterSlate", taper_bot=(0.84, 0.88))
        b.set_bone(sh)
        b.add_box((side * 0.46, -0.24, 1.24), (0.34, 0.22, 0.34), "HunterSlate", taper_front=(0.60, 0.68))
        b.add_box((side * 0.46, 0, 0.66), (0.40, 0.44, 0.92), "HunterSlate", taper_bot=(0.84, 0.86))
        b.add_box((side * 0.46, -0.23, 0.70), (0.08, 0.05, 0.70), "IronHighlight")
        b.add_box((side * 0.46, -0.12, 0.16), (0.44, 0.80, 0.32), "HunterDark", taper_front=(0.55, 0.65))


def weapon(w, h):
    """Heavy Ornate Witch-Hunter Crossbow, prod & glowing crystal bolt pointing along -Y from `h`."""
    # Trigger grip & wooden rifle-style crossbow buttstock.
    w.add_box(h + Vector((0, 0.02, -0.04)), (0.12, 0.16, 0.30), "CloakDark", rot_deg=(-16, 0, 0))
    w.add_box(h + Vector((0, 0.56, 0.10)), (0.15, 0.74, 0.24), "CloakBrown", taper_back=(0.85, 1.35))
    w.add_box(h + Vector((0, 0.92, 0.08)), (0.16, 0.06, 0.32), "AntiqueBrass")
    # Carved oak main tiller body & ornate brass lockplate + trigger guard.
    w.add_box(h + Vector((0, -0.68, 0.16)), (0.20, 1.72, 0.22), "CloakBrown")
    w.add_box(h + Vector((0, -0.26, 0.18)), (0.24, 0.62, 0.24), "AntiqueBrass")
    w.add_box(h + Vector((0, -0.26, -0.02)), (0.08, 0.26, 0.12), "AntiqueBrass")
    # Repeating bolt box magazine underneath (matches concept art).
    w.add_box(h + Vector((0, -0.62, -0.08)), (0.14, 0.26, 0.30), "ForgedIron")
    # Brass-mounted glowing spectral crystal scope on top.
    w.add_box(h + Vector((0, -0.28, 0.33)), (0.08, 0.44, 0.12), "AntiqueBrass")
    w.add_cylinder(h + Vector((0, -0.24, 0.44)), 0.065, 0.065, 0.44, "AntiqueBrass", rot_deg=(90, 0, 0), segments=8)
    w.add_cylinder(h + Vector((0, -0.68, 0.44)), 0.068, 0.11, 0.52, "SpectralCyan", rot_deg=(90, 0, 0), segments=8)
    w.add_cylinder(h + Vector((0, -0.44, 0.44)), 0.085, 0.085, 0.06, "AntiqueBrass", rot_deg=(90, 0, 0), segments=8)
    # Front brass stirrup mount + wide swept forged-steel crossbow prod limbs.
    w.add_box(h + Vector((0, -1.52, 0.18)), (0.34, 0.26, 0.28), "AntiqueBrass")
    for sx in (-1, 1):
        # Swept twin-tier crossbow bow limbs curving slightly backward.
        w.add_box(
            h + Vector((sx * 0.48, -1.36, 0.20)),
            (0.84, 0.12, 0.10),
            "SilverSteel",
            rot_deg=(0, 0, sx * 24),
            taper_top=(0.8, 0.8),
        )
        w.add_box(
            h + Vector((sx * 0.94, -1.14, 0.20)),
            (0.42, 0.09, 0.08),
            "AntiqueBrass",
            rot_deg=(0, 0, sx * 36),
        )
        # Taut bowstring from limb tip back to trigger catch.
        w.add_tube_path(
            [h + Vector((sx * 1.06, -1.02, 0.20)), h + Vector((0, -0.78, 0.22))],
            0.018,
            "SilverSteel",
            segments=4,
        )
    # Loaded glowing spectral-cyan witch-hunter arrow bolt projecting forward!
    w.add_cylinder(h + Vector((0, -1.34, 0.25)), 0.032, 0.032, 1.15, "SpectralCyan", rot_deg=(90, 0, 0), segments=6)
    w.add_spike(h + Vector((0, -1.86, 0.25)), (0, -1, 0), 0.46, 0.11, "SpectralCyan", sides=4)


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.68, -0.06),
    renders=[
        ("Idle_Rifle", 1, "01_hero.png", (-5.0, -10.4, 4.0), (0.0, 0.0, 2.5)),
        ("Beam_Charge", 30, "02_beam_charge.png", (-8.6, -6.8, 3.8), (0.0, -0.6, 2.6)),
        ("Walk_Rifle", 1, "03_walk.png", (-7.0, -8.4, 3.6), (0.0, 0.0, 2.3)),
    ],
)
