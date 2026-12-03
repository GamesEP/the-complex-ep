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

from gothic_ranged_kit import P, UP_BONES, Style, build_variant, humanoid_bones, legs  # noqa: E402
from gothic_rig_lib import apply_pose  # noqa: E402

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


def solve_staff_orientation(arm_obj, defs, scale, rest_from_held):
    """Solves `(Forearm_R pitch, roll)` on each pose key carrying `_staff_dir` so the vitral staff
    stands upright like a mage's báculo (never aimed horizontally from the hip like a rifle)."""
    fwd_rest = (rest_from_held.to_3x3() @ Vector((0, -1, 0))).normalized()
    worst_deg = 0.0
    for _, keys in defs:
        for _, pose in keys:
            target_dir = pose.pop("_staff_dir", None)
            if target_dir is None:
                continue
            want = Vector(target_dir).normalized()
            best = (1e9, 0.0, 0.0)
            for p in range(-150, 110, 12):
                for r in range(-90, 95, 15):
                    pose["Forearm_R"] = (p, 0.0, r)
                    apply_pose(arm_obj, pose, UP_BONES, scale)
                    pb = arm_obj.pose.bones["Forearm_R"]
                    d = (pb.matrix.to_3x3() @ pb.bone.matrix_local.to_3x3().inverted() @ fwd_rest).normalized()
                    err = math.degrees(math.acos(max(-1.0, min(1.0, d.dot(want)))))
                    if err < best[0]:
                        best = (err, float(p), float(r))
            # Fine refinement around best coarse angle.
            bp, br = best[1], best[2]
            for dp in range(-12, 13, 3):
                for dr in range(-15, 16, 3):
                    p, r = bp + dp, br + dr
                    pose["Forearm_R"] = (p, 0.0, r)
                    apply_pose(arm_obj, pose, UP_BONES, scale)
                    pb = arm_obj.pose.bones["Forearm_R"]
                    d = (pb.matrix.to_3x3() @ pb.bone.matrix_local.to_3x3().inverted() @ fwd_rest).normalized()
                    err = math.degrees(math.acos(max(-1.0, min(1.0, d.dot(want)))))
                    if err < best[0]:
                        best = (err, float(p), float(r))
            pose["Forearm_R"] = (best[1], 0.0, best[2])
            worst_deg = max(worst_deg, best[0])
    apply_pose(arm_obj, {}, UP_BONES, scale)
    return worst_deg


def mage_clips(base, bones, arm_obj, scale, rest_from_held):
    """Floating Cathedral Mage clips: levitates above the floor with dangling robes/legs, holds
    the ornate vitral báculo upright in the right hand, and casts spells with a free left hand."""
    name = base[11:]  # EnemyGothicCannon -> Cannon

    def float_pose(
        hover_z,
        lean=4.0,
        yaw=0.0,
        roll=0.0,
        head=0.0,
        ua_r=(-26.0, -10.0, 10.0),
        ua_l=(-24.0, 10.0, -16.0),
        fa_l=(-32.0, 0.0, 0.0),
        staff_dir=(-0.06, -0.22, 0.97),
        leg_pose=(14.0, 22.0, 18.0, 26.0),
        root_y=0.0,
    ):
        tl, sl, tr, sr = leg_pose
        return P(
            bones,
            Root=((0.0, yaw, roll), (0.0, root_y, hover_z)),
            Spine=(lean * 0.55, 0.0, 0.0),
            Chest=(lean * 0.45, -yaw * 0.4, 0.0),
            Head=(-lean * 0.75 + head, yaw * 0.3, 0.0),
            UpperArm_R=ua_r,
            Forearm_R=(0.0, 0.0, 0.0),
            UpperArm_L=ua_l,
            Forearm_L=fa_l,
            **legs(tl, sl, tr, sr),
            _staff_dir=staff_dir,
        )

    # Idle: serene floating hover ~1.35 studs off the floor, upright báculo at right side.
    idle_lo = float_pose(1.02, lean=3.0, ua_r=(-24, -8, 12), ua_l=(-26, 12, -18), fa_l=(-36, 0, 0),
                         staff_dir=(-0.06, -0.20, 0.98), leg_pose=(14, 22, 19, 28))
    idle_hi = float_pose(1.22, lean=1.0, ua_r=(-28, -8, 14), ua_l=(-32, 14, -22), fa_l=(-40, 0, 0),
                         staff_dir=(-0.05, -0.16, 0.99), leg_pose=(18, 28, 14, 22))

    # Walk: smooth levitating glide forward (NO walking steps!), gently trailing robes/legs.
    glide_a = float_pose(1.16, lean=14.0, yaw=4.0, roll=3.0, ua_r=(-20, -10, 12), ua_l=(-34, 16, -20), fa_l=(-34, 0, 0),
                         staff_dir=(-0.08, -0.26, 0.96), leg_pose=(24, 24, 18, 30))
    glide_b = float_pose(1.26, lean=16.0, yaw=-4.0, roll=-3.0, ua_r=(-24, -10, 14), ua_l=(-38, 18, -24), fa_l=(-38, 0, 0),
                         staff_dir=(-0.06, -0.22, 0.97), leg_pose=(18, 30, 24, 24))

    # Fire: free left hand thrusts forward to conjure arcane shards while upright báculo pulses forward.
    cast_prep = float_pose(1.10, lean=4.0, yaw=10.0, ua_r=(-34, -6, 10), ua_l=(-14, 24, -24), fa_l=(-52, 0, 0),
                           staff_dir=(-0.06, -0.18, 0.98), leg_pose=(14, 24, 20, 28))
    cast_aim = float_pose(1.24, lean=8.0, yaw=-8.0, ua_r=(-50, 4, 16), ua_l=(-78, -12, -12), fa_l=(-18, 0, 0),
                          staff_dir=(-0.04, -0.62, 0.78), leg_pose=(12, 20, 22, 32))
    cast_kick = float_pose(1.32, lean=-6.0, yaw=-12.0, head=-6.0, ua_r=(-38, 0, 20), ua_l=(-88, -18, -22), fa_l=(-10, 0, 0),
                           staff_dir=(-0.06, -0.18, 0.98), leg_pose=(18, 26, 26, 36), root_y=0.12)

    # Beam_Charge: levitates high, thrusts glowing crystal staff head forward-high while left hand channels!
    beam_a = float_pose(1.42, lean=2.0, yaw=-6.0, ua_r=(-58, 6, 20), ua_l=(-64, -22, -20), fa_l=(-30, 0, 0),
                        staff_dir=(-0.04, -0.68, 0.73), leg_pose=(-18, 36, -12, 30))
    beam_b = float_pose(1.50, lean=0.0, yaw=-6.0, roll=2.0, ua_r=(-60, 6, 20), ua_l=(-68, -24, -24), fa_l=(-34, 0, 0),
                        staff_dir=(-0.04, -0.70, 0.71), leg_pose=(-20, 40, -14, 34))
    beam_c = float_pose(1.46, lean=0.0, yaw=-6.0, roll=-2.0, ua_r=(-56, 6, 20), ua_l=(-62, -20, -18), fa_l=(-28, 0, 0),
                        staff_dir=(-0.04, -0.66, 0.75), leg_pose=(-16, 34, -10, 28))
    beam_keys = [(1, idle_lo), (10, beam_a)]
    for i, f in enumerate(range(14, 41, 3)):
        beam_keys.append((f, beam_b if i % 2 == 0 else beam_c))

    # Evade: ethereal floating surge backwards, knees tucked cleanly.
    ev_crouch = float_pose(1.00, lean=10.0, ua_r=(-28, -8, 14), ua_l=(-34, 10, -24), fa_l=(-40, 0, 0),
                           staff_dir=(-0.08, -0.18, 0.98), leg_pose=(-34, 62, -28, 56))
    ev_tuck = float_pose(1.48, lean=-16.0, ua_r=(-44, -10, 22), ua_l=(-56, 18, -36), fa_l=(-26, 0, 0),
                         staff_dir=(-0.10, -0.10, 0.99), leg_pose=(-66, 96, -54, 88))

    # Hitstun: floating recoil back.
    flinch = float_pose(1.18, lean=-16.0, head=-8.0, ua_r=(-18, -14, 28), ua_l=(-26, 20, -34), fa_l=(-18, 0, 0),
                        staff_dir=(-0.14, 0.16, 0.98), leg_pose=(8, 14, 12, 18), root_y=0.22)

    # Death: drops from levitation to the cathedral floor.
    kneel = float_pose(-0.70, lean=22.0, head=24.0, ua_r=(-10, -6, 18), ua_l=(-12, 8, -22), fa_l=(-24, 0, 0),
                       staff_dir=(-0.20, -0.40, 0.89), leg_pose=(-62, 98, -56, 92), root_y=0.10)
    fallen = P(
        bones,
        Root=((-84.0, -6.0, 0.0), (0.0, 1.40, -1.80)),
        Spine=(-4.0, 0.0, 0.0),
        Chest=(-2.0, 0.0, 0.0),
        Head=(-12.0, -10.0, 0.0),
        UpperArm_R=(-30.0, 0.0, 40.0),
        Forearm_R=(-20.0, 0.0, 0.0),
        UpperArm_L=(-40.0, 0.0, -50.0),
        Forearm_L=(-16.0, 0.0, 0.0),
        **legs(-24.0, 26.0, -12.0, 16.0),
    )

    defs = [
        (f"Idle_{name}", [(1, idle_lo), (25, idle_hi), (49, idle_lo)]),
        (f"Walk_{name}", [(1, glide_a), (15, glide_b), (29, glide_a)]),
        (f"Fire_{name}", [(1, cast_prep), (8, cast_aim), (10, cast_kick), (20, cast_aim)]),
        ("Beam_Charge", beam_keys),
        ("Evade", [(1, ev_crouch), (5, ev_tuck), (10, ev_crouch), (13, idle_lo)]),
        ("Hitstun", [(1, idle_lo), (4, flinch), (19, idle_lo)]),
        (f"Death_{name}", [(1, idle_lo), (12, kneel), (26, fallen), (41, fallen)]),
    ]
    worst = solve_staff_orientation(arm_obj, defs, scale, rest_from_held)
    print(f"{base} floating-mage staff orientation worst error={worst:.1f} deg")
    return defs


build_variant(
    BASE, SCALE, ACCENTS, BONES, STYLE, body, weapon, grip_offset=(0, -0.66, -0.02),
    renders=[
        ("Idle_Cannon", 1, "01_hero.png", (-5.4, -10.8, 4.6), (0.0, 0.0, 3.4)),
        ("Beam_Charge", 30, "02_beam_charge.png", (-8.8, -7.4, 4.6), (0.0, -0.4, 3.6)),
        ("Walk_Cannon", 1, "03_walk.png", (-7.4, -8.8, 4.4), (0.0, 0.0, 3.4)),
    ],
    custom_clips=mage_clips,
)
