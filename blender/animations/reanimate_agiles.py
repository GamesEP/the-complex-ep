"""
Animation-only overhaul for the 5 agile & swarm Gothic enemies (`Detonante`, `Voltaico`,
`Inquisitor`, `Hound`, `Skeleton`) in Blender 5.3.

Opens each shipped `*_Detailed.blend` file WITHOUT modifying a single mesh vertex or rest bone,
replaces its NLA actions with fluid, weighted, overlapping-action 30 FPS animations (true 8-phase
sprints, true 4-stage rotary canine gallop for the quadruped Hound with verified floor clearance,
staggered secondary inertia on Bomb brazier / Cloak / Jaw / Tail / Head, and exact windup->strike
impact frame alignment), saves each `.blend`, and exports dense clips to
`src/shared/features/enemies/gothic/`.

Run via:
    blender --background --python blender/animations/reanimate_agiles.py
    blender --background --python blender/animations/reanimate_agiles.py -- --only Hound
"""

import os
import subprocess
import sys
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_rig_lib import _set_bone


def _iter_fcurves(act):
    try:
        for layer in act.layers:
            for strip in layer.strips:
                for cb in strip.channelbags:
                    for fc in cb.fcurves:
                        yield fc
    except AttributeError:
        for fc in act.fcurves:
            yield fc


def clear_all_actions(arm_obj):
    if arm_obj.animation_data:
        for t in list(arm_obj.animation_data.nla_tracks):
            arm_obj.animation_data.nla_tracks.remove(t)
        arm_obj.animation_data.action = None
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)


def bake_fluid_actions(arm_obj, specs: list, up_bones: set, scale_factor: float):
    scene = bpy.context.scene
    scene.render.fps = 30
    if not arm_obj.animation_data:
        arm_obj.animation_data_create()
    adt = arm_obj.animation_data
    all_bones = [pb.name for pb in arm_obj.pose.bones]

    def reset_pose():
        for pb in arm_obj.pose.bones:
            pb.rotation_mode = "XYZ"
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)

    def key_bone(bname: str, val, frame: int):
        pb = arm_obj.pose.bones.get(bname)
        if not pb:
            return
        if _set_bone(pb, bname, val, up_bones, scale_factor):
            pb.keyframe_insert(data_path="location", frame=frame)
        pb.keyframe_insert(data_path="rotation_euler", frame=frame)

    actions = {}
    for spec in specs:
        name = spec["name"]
        keys = spec["keys"]
        overrides = spec.get("overrides") or {}
        cyclic = bool(spec.get("cyclic", False))

        act = bpy.data.actions.new(name=name)
        act.use_fake_user = True
        adt.action = act
        try:
            if adt.action_slot is None and len(act.slots):
                adt.action_slot = act.slots[0]
        except AttributeError:
            pass

        reset_pose()
        for frame, pose in keys:
            for bname in all_bones:
                if bname in overrides:
                    continue
                key_bone(bname, pose.get(bname, (0, 0, 0)), frame)

        for bname, entries in overrides.items():
            if bname not in all_bones:
                continue
            for frame, val in entries:
                key_bone(bname, val, frame)

        for fc in _iter_fcurves(act):
            for kp in fc.keyframe_points:
                kp.interpolation = "BEZIER"
                kp.handle_left_type = "AUTO_CLAMPED"
                kp.handle_right_type = "AUTO_CLAMPED"
            if cyclic and len(fc.keyframe_points) >= 3:
                k0 = fc.keyframe_points[0]
                k1 = fc.keyframe_points[1]
                kn = fc.keyframe_points[-1]
                kp_prev = fc.keyframe_points[-2]
                dt_next = max(k1.co[0] - k0.co[0], 1.0)
                dt_prev = max(kn.co[0] - kp_prev.co[0], 1.0)
                slope = (k1.co[1] - kp_prev.co[1]) / (dt_next + dt_prev)
                for kp in (k0, kn):
                    kp.handle_left_type = "FREE"
                    kp.handle_right_type = "FREE"
                hr = dt_next * 0.33
                hl = dt_prev * 0.33
                k0.handle_right = (k0.co[0] + hr, k0.co[1] + slope * hr)
                k0.handle_left = (k0.co[0] - hl, k0.co[1] - slope * hl)
                kn.handle_left = (kn.co[0] - hl, kn.co[1] - slope * hl)
                kn.handle_right = (kn.co[0] + hr, kn.co[1] + slope * hr)
            fc.update()

        track = adt.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.name = name
        actions[name] = act

    adt.action = None
    return actions


# =============================================================================
# 1. PORTADOR DE PÓLVORA (`EnemyGothicDetonante_Detailed.blend`, SCALE = 1.06)
# =============================================================================

def detonante_specs():
    bones = [
        "Root", "Spine", "Chest", "Head", "Bomb",
        "UpperArm_L", "Forearm_L", "UpperArm_R", "Forearm_R",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    def arms(pl, ol, fl, pr=None, or_=None, fr=None):
        return {
            "UpperArm_L": (pl, 0, -ol),
            "Forearm_L": (fl, 0, 0),
            "UpperArm_R": (pl if pr is None else pr, 0, ol if or_ is None else or_),
            "Forearm_R": (fl if fr is None else fr, 0, 0),
        }

    def legs(tl, sl, tr, sr):
        return {"Thigh_L": (tl, 0, -3), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 3), "Shin_R": (sr, 0, 0)}

    # Left hand carries blazing torch forward, right hand hefts lit iron hand-bomb
    guard = P(
        Root=((0, 0, 0), (0, 0, -0.04)),
        Spine=(8, 0, 0), Chest=(5, 0, 0), Head=(-7, 0, 0), Bomb=(2, 0, 0),
        **arms(-18, 16, -32, pr=-6, or_=16, fr=-20),
        **legs(-8, 14, -8, 14),
    )

    # --- Idle_Detonante (48f cyclic: jittery manic fanatic shifting weight, torch aloft) ---
    idle_13 = P(
        Root=((0, 5, -2), (0.04, 0, -0.01)),
        Spine=(6, 5, -2), Chest=(4, 5, -2), Head=(-5, -10, 3),
        **arms(-24, 18, -36, pr=-2, or_=14, fr=-16),
        **legs(-6, 10, -10, 16),
    )
    idle_25 = P(
        Root=((2, -2, 0), (0, 0.02, -0.09)),
        Spine=(11, -3, 0), Chest=(8, -2, 0), Head=(-10, 4, -2),
        **arms(-20, 19, -38, pr=-10, or_=19, fr=-26),
        **legs(-12, 20, -12, 20),
    )
    idle_37 = P(
        Root=((0, -5, 2), (-0.04, 0, -0.02)),
        Spine=(7, -5, 2), Chest=(5, -5, 2), Head=(-6, 10, -3),
        **arms(-14, 15, -28, pr=-12, or_=18, fr=-24),
        **legs(-10, 16, -6, 10),
    )

    # --- Run_Detonante (24f cyclic, true 8-phase frantic kamikaze dash) ---
    def run_contact(s):
        return P(
            Root=((3, -s * 7, s * 4), (s * 0.06, 0, -0.14)),
            Spine=(20, s * 8, -s * 3), Chest=(10, s * 7, -s * 2), Head=(-18, -s * 6, s * 2),
            **arms(-42 if s > 0 else -18, 16, -48 if s > 0 else -34,
                   pr=28 if s > 0 else -34, or_=18, fr=-26 if s > 0 else -44),
            **legs(-42 if s > 0 else 32, 14 if s > 0 else 48,
                   32 if s > 0 else -42, 48 if s > 0 else 14),
        )

    def run_down(s):
        return P(
            Root=((5, -s * 6, s * 5), (s * 0.09, 0, -0.24)),
            Spine=(23, s * 6, -s * 4), Chest=(12, s * 6, -s * 3), Head=(-21, -s * 5, s * 3),
            **arms(-46 if s > 0 else -14, 18, -52 if s > 0 else -38,
                   pr=34 if s > 0 else -38, or_=20, fr=-30 if s > 0 else -48),
            **legs(-38 if s > 0 else 28, 36 if s > 0 else 60,
                   28 if s > 0 else -38, 60 if s > 0 else 36),
        )

    def run_passing(s):
        return P(
            Root=((2, 0, s * 2), (s * 0.05, 0, -0.03)),
            Spine=(18, 0, -s * 2), Chest=(9, 0, -s * 1), Head=(-16, 0, s * 1),
            **arms(-30, 14, -44, pr=4, or_=16, fr=-34),
            **legs(-4 if s > 0 else -26, 14 if s > 0 else 78,
                   -26 if s > 0 else -4, 78 if s > 0 else 14),
        )

    def run_up(s):
        return P(
            Root=((1, s * 5, -s * 2), (-s * 0.03, 0, 0.04)),
            Spine=(17, -s * 6, s * 2), Chest=(9, -s * 5, s * 1), Head=(-15, s * 4, -s * 1),
            **arms(-22 if s > 0 else -38, 15, -40,
                   pr=-18 if s > 0 else 18, or_=16, fr=-36),
            **legs(20 if s > 0 else -36, 22 if s > 0 else 44,
                   -36 if s > 0 else 20, 44 if s > 0 else 22),
        )

    # --- Fuse (25f exact: impact=20 -> Blender f21, specials.fuse=0..24 -> Blender 1..25) ---
    fuse_dip = P(
        Root=((4, 0, 0), (0, 0, -0.22)),
        Spine=(24, 0, 0), Chest=(16, 0, 0), Head=(8, 0, 0), Bomb=(8, 0, 0),
        **arms(-26, 26, -68), **legs(-26, 44, -26, 44),
    )
    fuse_keys = [
        (1, guard),
        (4, fuse_dip),
        (7, P(
            Root=((2, 0, 0), (0, 0, -0.24)),
            Spine=(24, 0, 0), Chest=(14, 0, 0), Head=(10, 0, 0), Bomb=(6, 0, 6),
            **arms(-30, 74, -54), **legs(-26, 42, -26, 42),
        )),
    ]
    for i, f in enumerate((9, 11, 13, 15, 17, 19)):
        s = 1 if i % 2 == 0 else -1
        amp = 0.65 + 0.14 * i
        fuse_keys.append((f, P(
            Root=((2, s * 4 * amp, s * 3 * amp), (s * 0.05 * amp, 0, -0.24 - 0.02 * (i % 2))),
            Spine=(22 - i, s * 7 * amp, s * 4 * amp),
            Chest=(14 - i, s * 6 * amp, s * 3 * amp),
            Head=(10 - 2 * i, -s * 6 * amp, s * 10 * amp),
            Bomb=(s * 12 * amp, 0, s * 15 * amp),
            **arms(-30 - 2 * i, 78 + 4 * i + s * 8, -50 + 3 * i - s * 8),
            **legs(-26 + i, 42 - i, -26 + i, 42 - i),
        )))
    brink = P(
        Root=((-6, 0, 0), (0, 0, -0.04)),
        Spine=(-12, 0, 0), Chest=(-14, 0, 0), Head=(-24, 0, 0), Bomb=(-16, 0, 0),
        **arms(-48, 114, -18), **legs(-10, 16, -10, 16),
    )
    brink_peak = P(
        Root=((-8, 2, 0), (0, 0, 0.0)),
        Spine=(-14, 2, 0), Chest=(-16, 2, 0), Head=(-26, -2, 0), Bomb=(-18, 0, 8),
        **arms(-50, 118, -14), **legs(-8, 14, -8, 14),
    )
    fuse_keys += [(21, brink), (23, brink_peak), (25, brink)]

    # --- Hitstun (16f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-5, 4, -2), (0, 0.18, -0.05)),
        Spine=(-12, 6, -3), Chest=(-14, 8, -4), Head=(-16, -6, 4),
        **arms(14, 26, -26, pr=20, or_=30, fr=-28), **legs(2, 10, 0, 10),
    )
    hit_peak = P(
        Root=((-7, 6, -4), (0.04, 0.28, -0.08)),
        Spine=(-18, 10, -5), Chest=(-20, 12, -5), Head=(-22, -10, 6),
        **arms(22, 36, -30, pr=26, or_=38, fr=-32), **legs(6, 14, -4, 14),
    )
    hit_catch = P(
        Root=((3, 2, 1), (0, 0.08, -0.14)),
        Spine=(14, 2, 2), Chest=(10, 2, 2), Head=(-12, -2, -2),
        **arms(-20, 20, -36, pr=-8, or_=20, fr=-26), **legs(-16, 28, -12, 24),
    )

    # --- Death_Detonante (36f: heavy back-keg topple, Root z = -1.52) ---
    d_shock = P(
        Root=((-6, -5, 2), (0, 0.16, -0.08)),
        Spine=(-14, -6, 3), Chest=(-16, -8, 3), Head=(-20, 8, -4), Bomb=(-16, 0, 10),
        **arms(16, 34, -22), **legs(4, 14, -4, 16),
    )
    d_slump = P(
        Root=((6, -4, 2), (0, 0.10, -0.64)),
        Spine=(22, -4, 2), Chest=(12, -4, 2), Head=(20, 6, -4), Bomb=(18, 0, -8),
        **arms(-10, 28, -20), **legs(-58, 98, -52, 92),
    )
    d_crash = P(
        Root=((-86, 4, 0), (0, 1.32, -1.54)),
        Spine=(-8, 0, 0), Chest=(-6, 0, 0), Head=(-16, 8, 0), Bomb=(-40, 0, 26),
        **arms(-32, 74, -12), **legs(-28, 32, -16, 20),
    )
    d_rest = P(
        Root=((-84, 4, 0), (0, 1.30, -1.52)),
        Spine=(-6, 0, 0), Chest=(-4, 0, 0), Head=(-14, 8, 0), Bomb=(-36, 0, 24),
        **arms(-30, 70, -14), **legs(-26, 30, -14, 18),
    )

    return [
        {
            "name": "Idle_Detonante",
            "cyclic": True,
            "keys": [(1, guard), (13, idle_13), (25, idle_25), (37, idle_37), (49, guard)],
            "overrides": {
                "Bomb": [(1, (2, 0, 0)), (15, (0, 0, 7)), (27, (6, 0, -4)), (39, (0, 0, -7)), (49, (2, 0, 0))],
            },
        },
        {
            "name": "Run_Detonante",
            "cyclic": True,
            "keys": [
                (1, run_contact(1)), (4, run_down(1)), (7, run_passing(1)), (10, run_up(1)),
                (13, run_contact(-1)), (16, run_down(-1)), (19, run_passing(-1)), (22, run_up(-1)),
                (25, run_contact(1)),
            ],
            "overrides": {
                "Bomb": [
                    (1, (6, 0, -6)), (6, (10, 0, -10)), (12, (-4, 0, 4)),
                    (18, (10, 0, 10)), (23, (-4, 0, -4)), (25, (6, 0, -6)),
                ],
            },
        },
        {"name": "Fuse", "keys": fuse_keys},
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (14, guard), (17, guard)],
            "overrides": {
                "Bomb": [(1, (2, 0, 0)), (4, (-14, 0, 8)), (7, (-22, 0, 14)), (12, (8, 0, -6)), (17, (2, 0, 0))],
            },
        },
        {
            "name": "Death_Detonante",
            "keys": [(1, guard), (6, d_shock), (12, d_slump), (24, d_crash), (29, d_rest), (37, d_rest)],
        },
    ]


# =============================================================================
# 2. FLAGELANTE DE TORMENTA (`EnemyGothicVoltaico_Detailed.blend`, SCALE = 1.20)
# =============================================================================

def voltaico_specs():
    bones = [
        "Root", "Spine", "Chest", "Head",
        "UpperArm_L", "Forearm_L", "UpperArm_R", "Forearm_R",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    def arms(pl, ol, fl, pr=None, or_=None, fr=None):
        return {
            "UpperArm_L": (pl, 0, -ol),
            "Forearm_L": (fl, 0, 0),
            "UpperArm_R": (pl if pr is None else pr, 0, ol if or_ is None else or_),
            "Forearm_R": (fl if fr is None else fr, 0, 0),
        }

    def legs(tl, sl, tr, sr):
        return {"Thigh_L": (tl, 0, -4), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 4), "Shin_R": (sr, 0, 0)}

    guard = P(
        Root=((0, 0, 0), (0, 0, -0.10)),
        Spine=(13, 0, 0), Chest=(7, 0, 0), Head=(-9, 0, 0),
        **arms(-22, 28, -42), **legs(-14, 24, -10, 18),
    )

    # --- Idle_Voltaico (48f cyclic: crackling predatory crouch with sharp electric neck jolt) ---
    idle_jolt = P(
        Root=((0, 4, -2), (0.03, 0, -0.13)),
        Spine=(14, 5, -3), Chest=(8, 4, -2), Head=(-6, 12, 14),
        **arms(-28, 34, -56, pr=-18, or_=24, fr=-36),
        **legs(-15, 25, -10, 19),
    )
    idle_mid = P(
        Root=((0, 0, 0), (0, 0.02, -0.16)),
        Spine=(16, -2, 0), Chest=(10, -2, 0), Head=(-12, -6, -4),
        **arms(-26, 32, -48), **legs(-18, 28, -14, 24),
    )
    idle_sway = P(
        Root=((0, -4, 2), (-0.03, 0, -0.09)),
        Spine=(12, -5, 2), Chest=(6, -4, 2), Head=(-8, -8, -6),
        **arms(-18, 26, -38, pr=-26, or_=32, fr=-48),
        **legs(-12, 20, -14, 24),
    )

    # --- Walk_Voltaico (24f cyclic, true 8-phase low predatory storm-glide) ---
    def glide_contact(s):
        return P(
            Root=((2, s * 7, s * 4), (s * 0.06, 0, -0.26)),
            Spine=(22, -s * 6, -s * 3), Chest=(9, -s * 5, -s * 2), Head=(-20, s * 5, s * 3),
            **arms(36 + s * 6, 34, -16, pr=36 - s * 6, or_=34, fr=-16),
            **legs(-38 if s > 0 else 32, 14 if s > 0 else 54,
                   32 if s > 0 else -38, 54 if s > 0 else 14),
        )

    def glide_down(s):
        return P(
            Root=((4, s * 6, s * 5), (s * 0.09, 0, -0.34)),
            Spine=(25, -s * 5, -s * 4), Chest=(11, -s * 4, -s * 3), Head=(-22, s * 4, s * 4),
            **arms(42 + s * 6, 36, -14, pr=42 - s * 6, or_=36, fr=-14),
            **legs(-34 if s > 0 else 28, 36 if s > 0 else 66,
                   28 if s > 0 else -34, 66 if s > 0 else 36),
        )

    def glide_passing(s):
        return P(
            Root=((1, 0, s * 2), (s * 0.05, 0, -0.14)),
            Spine=(20, 0, -s * 2), Chest=(8, 0, -s * 1), Head=(-18, 0, s * 1),
            **arms(32, 32, -20),
            **legs(-6 if s > 0 else -28, 18 if s > 0 else 80,
                   -28 if s > 0 else -6, 80 if s > 0 else 18),
        )

    def glide_up(s):
        return P(
            Root=((0, -s * 5, -s * 2), (-s * 0.03, 0, -0.08)),
            Spine=(19, s * 5, s * 2), Chest=(8, s * 4, s * 1), Head=(-17, -s * 4, -s * 1),
            **arms(30 - s * 5, 30, -22, pr=30 + s * 5, or_=30, fr=-22),
            **legs(18 if s > 0 else -36, 22 if s > 0 else 44,
                   -36 if s > 0 else 18, 44 if s > 0 else 22),
        )

    # --- Surge (20f: contactWindup 0..15 -> Blender 1..16, impact=15 -> Blender f16) ---
    surge_draw = P(
        Root=((4, 0, 0), (0, 0.04, -0.22)),
        Spine=(22, 0, 0), Chest=(12, 0, 0), Head=(4, 0, 0),
        **arms(-30, 8, -78), **legs(-24, 38, -20, 34),
    )
    surge_coil = P(
        Root=((8, 0, 0), (0, 0.08, -0.34)),
        Spine=(30, 0, 0), Chest=(16, 0, 0), Head=(14, 0, 0),
        **arms(-36, -6, -106), **legs(-32, 52, -26, 46),
    )
    surge_expand = P(
        Root=((-2, 0, 0), (0, 0.02, -0.18)),
        Spine=(4, 0, 0), Chest=(-4, 0, 0), Head=(-10, 0, 0),
        **arms(-26, 56, -42), **legs(-20, 32, -18, 30),
    )
    surge_flare = P(
        Root=((-8, 0, 0), (0, 0, -0.06)),
        Spine=(-12, 0, 0), Chest=(-16, 0, 0), Head=(-26, 0, 0),
        **arms(-20, 100, -10), **legs(-12, 18, -12, 18),
    )
    surge_ready = P(
        Root=((0, 0, 0), (0, 0, -0.14)),
        Spine=(14, 0, 0), Chest=(4, 0, 0), Head=(-14, 0, 0),
        **arms(-14, 84, -18), **legs(-18, 28, -18, 28),
    )

    # --- Surge_Active (24f cyclic, true 8-phase charged aura sprint with wide glowing claws) ---
    def active_contact(s):
        return P(
            Root=((2, s * 6, s * 4), (s * 0.06, 0, -0.16)),
            Spine=(16, -s * 5, -s * 3), Chest=(4, -s * 4, -s * 2), Head=(-14, s * 5, s * 7),
            **arms(-14, 84 + s * 8, -14 - s * 8, pr=-14, or_=84 - s * 8, fr=-14 + s * 8),
            **legs(-42 if s > 0 else 36, 16 if s > 0 else 58,
                   36 if s > 0 else -42, 58 if s > 0 else 16),
        )

    def active_down(s):
        return P(
            Root=((4, s * 5, s * 5), (s * 0.09, 0, -0.24)),
            Spine=(19, -s * 4, -s * 4), Chest=(6, -s * 3, -s * 3), Head=(-16, s * 4, s * 9),
            **arms(-12, 88 + s * 6, -12 - s * 6, pr=-12, or_=88 - s * 6, fr=-12 + s * 6),
            **legs(-38 if s > 0 else 30, 36 if s > 0 else 68,
                   30 if s > 0 else -38, 68 if s > 0 else 36),
        )

    def active_passing(s):
        return P(
            Root=((1, 0, s * 2), (s * 0.04, 0, -0.08)),
            Spine=(15, 0, -s * 2), Chest=(3, 0, -s * 1), Head=(-13, 0, s * 3),
            **arms(-16, 80, -20),
            **legs(-6 if s > 0 else -28, 18 if s > 0 else 78,
                   -28 if s > 0 else -6, 78 if s > 0 else 18),
        )

    def active_up(s):
        return P(
            Root=((0, -s * 4, -s * 2), (-s * 0.03, 0, -0.02)),
            Spine=(14, s * 4, s * 2), Chest=(3, s * 3, s * 1), Head=(-12, -s * 3, -s * 2),
            **arms(-16, 82 - s * 5, -18, pr=-16, or_=82 + s * 5, fr=-18),
            **legs(20 if s > 0 else -38, 22 if s > 0 else 44,
                   -38 if s > 0 else 20, 44 if s > 0 else 22),
        )

    # --- Hitstun (16f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-4, 4, -2), (0, 0.18, -0.06)),
        Spine=(-10, 6, -3), Chest=(-12, 8, -3), Head=(-16, -6, 4),
        **arms(14, 34, -26), **legs(2, 12, 0, 10),
    )
    hit_peak = P(
        Root=((-6, 6, -4), (0.04, 0.28, -0.10)),
        Spine=(-16, 10, -5), Chest=(-18, 12, -5), Head=(-22, -10, 6),
        **arms(22, 42, -20), **legs(4, 14, -4, 14),
    )
    hit_catch = P(
        Root=((3, 2, 1), (0, 0.08, -0.18)),
        Spine=(18, 2, 2), Chest=(10, 2, 2), Head=(-12, -2, -2),
        **arms(-26, 32, -48), **legs(-18, 30, -14, 24),
    )

    # --- Death_Voltaico (38f: Root z = -1.78) ---
    d_shock = P(
        Root=((-6, -5, 2), (0, 0.18, -0.10)),
        Spine=(-14, -6, 4), Chest=(-16, -8, 4), Head=(-20, 10, -4),
        **arms(16, 44, -20), **legs(2, 14, -4, 16),
    )
    d_kneel = P(
        Root=((8, -4, 3), (0, 0.08, -0.82)),
        Spine=(28, -4, 2), Chest=(14, -4, 2), Head=(18, 6, -4),
        **arms(-12, 26, -32), **legs(-74, 106, -68, 100),
    )
    d_crash = P(
        Root=((80, 0, 6), (0, -1.32, -1.80)),
        Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-26, 12, 0),
        **arms(-162, 32, -8), **legs(-10, 16, -4, 10),
    )
    d_rest = P(
        Root=((78, 0, 6), (0, -1.30, -1.78)),
        Spine=(6, 0, 0), Chest=(2, 0, 0), Head=(-26, 12, 0),
        **arms(-160, 30, -8), **legs(-10, 16, -4, 10),
    )

    return [
        {
            "name": "Idle_Voltaico",
            "cyclic": True,
            "keys": [(1, guard), (8, idle_jolt), (13, guard), (25, idle_mid), (37, idle_sway), (49, guard)],
        },
        {
            "name": "Walk_Voltaico",
            "cyclic": True,
            "keys": [
                (1, glide_contact(1)), (4, glide_down(1)), (7, glide_passing(1)), (10, glide_up(1)),
                (13, glide_contact(-1)), (16, glide_down(-1)), (19, glide_passing(-1)), (22, glide_up(-1)),
                (25, glide_contact(1)),
            ],
        },
        {
            "name": "Surge",
            "keys": [(1, guard), (4, surge_draw), (8, surge_coil), (12, surge_expand), (16, surge_flare), (21, surge_ready)],
        },
        {
            "name": "Surge_Active",
            "cyclic": True,
            "keys": [
                (1, active_contact(1)), (4, active_down(1)), (7, active_passing(1)), (10, active_up(1)),
                (13, active_contact(-1)), (16, active_down(-1)), (19, active_passing(-1)), (22, active_up(-1)),
                (25, active_contact(1)),
            ],
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (14, guard), (17, guard)],
        },
        {
            "name": "Death_Voltaico",
            "keys": [(1, guard), (6, d_shock), (13, d_kneel), (26, d_crash), (31, d_rest), (39, d_rest)],
        },
    ]


# =============================================================================
# 3. INQUISIDOR SOMBRÍO (`EnemyGothicInquisitor_Detailed.blend`, SCALE = 1.24)
# =============================================================================

def inquisitor_specs():
    bones = [
        "Root", "Spine", "Chest", "Head", "Cloak",
        "UpperArm_L", "Forearm_L", "UpperArm_R", "Forearm_R",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    def legs(tl, sl, tr, sr):
        return {
            "Thigh_L": (tl, 0, -8), "Shin_L": (sl, 0, 0),
            "Thigh_R": (tr, 0, 8), "Shin_R": (sr, 0, 0),
        }

    guard = P(
        Root=((0, 0, 0), (0, 0, -0.22)),
        Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-20, 0, 0), Cloak=(18, 0, 0),
        UpperArm_R=(14, 0, 34), Forearm_R=(-36, 0, 0),
        UpperArm_L=(10, 0, -34), Forearm_L=(-36, 0, 0),
        **legs(-24, 40, -18, 34),
    )

    # --- Idle_Inquisitor (48f cyclic: sleek crouched assassin with bird-like head scan & cloak drift) ---
    idle_13 = P(
        Root=((0, 6, -2), (0.04, 0, -0.20)),
        Spine=(17, 5, -2), Chest=(9, 5, -2), Head=(-19, -14, 3),
        UpperArm_R=(18, 0, 36), Forearm_R=(-40, 0, 0),
        UpperArm_L=(6, 0, -32), Forearm_L=(-32, 0, 0),
        **legs(-22, 36, -22, 38),
    )
    idle_25 = P(
        Root=((2, 0, 0), (0, 0.02, -0.29)),
        Spine=(23, 0, 0), Chest=(13, 0, 0), Head=(-23, 4, 0),
        UpperArm_R=(20, 0, 40), Forearm_R=(-44, 0, 0),
        UpperArm_L=(16, 0, -40), Forearm_L=(-44, 0, 0),
        **legs(-29, 48, -24, 42),
    )
    idle_37 = P(
        Root=((0, -6, 2), (-0.04, 0, -0.21)),
        Spine=(17, -5, 2), Chest=(9, -5, 2), Head=(-19, 14, -3),
        UpperArm_R=(10, 0, 32), Forearm_R=(-32, 0, 0),
        UpperArm_L=(16, 0, -38), Forearm_L=(-40, 0, 0),
        **legs(-26, 42, -18, 32),
    )

    # --- Walk_Inquisitor (24f cyclic, true 8-phase low silent ninja sprint with swept-back blades) ---
    def sprint_contact(s):
        return P(
            Root=((3, s * 9, s * 4), (s * 0.06, 0, -0.32)),
            Spine=(29, -s * 6, -s * 3), Chest=(12, -s * 5, -s * 2), Head=(-30, s * 6, s * 2),
            UpperArm_R=(46 + s * 10, 0, 32), Forearm_R=(-14, 0, 0),
            UpperArm_L=(46 - s * 10, 0, -32), Forearm_L=(-14, 0, 0),
            **legs(-44 if s > 0 else 38, 16 if s > 0 else 68,
                   38 if s > 0 else -44, 68 if s > 0 else 16),
        )

    def sprint_down(s):
        return P(
            Root=((5, s * 8, s * 6), (s * 0.09, 0, -0.40)),
            Spine=(32, -s * 5, -s * 4), Chest=(14, -s * 4, -s * 3), Head=(-33, s * 5, s * 3),
            UpperArm_R=(50 + s * 12, 0, 34), Forearm_R=(-12, 0, 0),
            UpperArm_L=(50 - s * 12, 0, -34), Forearm_L=(-12, 0, 0),
            **legs(-40 if s > 0 else 32, 38 if s > 0 else 78,
                   32 if s > 0 else -40, 78 if s > 0 else 38),
        )

    def sprint_passing(s):
        return P(
            Root=((2, 0, s * 2), (s * 0.05, 0, -0.22)),
            Spine=(27, 0, -s * 2), Chest=(11, 0, -s * 1), Head=(-28, 0, s * 1),
            UpperArm_R=(42, 0, 30), Forearm_R=(-18, 0, 0),
            UpperArm_L=(42, 0, -30), Forearm_L=(-18, 0, 0),
            **legs(-6 if s > 0 else -32, 18 if s > 0 else 86,
                   -32 if s > 0 else -6, 86 if s > 0 else 18),
        )

    def sprint_up(s):
        return P(
            Root=((1, -s * 6, -s * 2), (-s * 0.03, 0, -0.14)),
            Spine=(26, s * 5, s * 2), Chest=(11, s * 4, s * 1), Head=(-27, -s * 4, -s * 1),
            UpperArm_R=(40 - s * 6, 0, 28), Forearm_R=(-18, 0, 0),
            UpperArm_L=(40 + s * 6, 0, -28), Forearm_L=(-18, 0, 0),
            **legs(22 if s > 0 else -42, 22 if s > 0 else 46,
                   -42 if s > 0 else 22, 46 if s > 0 else 22),
        )

    # --- ShadowSlash_Inquisitor (28f exact: impact=5 -> Blender f6 coil apex, then R->L->X-rip flurry!) ---
    slash_coil = P(
        Root=((2, -26, -4), (0, 0.14, -0.32)),
        Spine=(22, -20, -4), Chest=(12, -18, -3), Head=(-20, 24, 3),
        UpperArm_R=(-70, 0, 56), Forearm_R=(-48, 0, 0),
        UpperArm_L=(-24, 0, -28), Forearm_L=(-52, 0, 0),
        **legs(-30, 48, -14, 30),
    )
    slash_r = P(
        Root=((4, 34, 6), (0, -0.28, -0.26)),
        Spine=(24, 26, 5), Chest=(12, 24, 4), Head=(-22, -28, -4),
        UpperArm_R=(-88, 0, -28), Forearm_R=(-16, 0, 0),
        UpperArm_L=(38, 0, -44), Forearm_L=(-20, 0, 0),
        **legs(-34, 48, 18, 22),
    )
    slash_switch = P(
        Root=((2, 4, 0), (0, -0.22, -0.30)),
        Spine=(24, 2, 0), Chest=(12, 2, 0), Head=(-22, -2, 0),
        UpperArm_R=(-14, 0, 36), Forearm_R=(-32, 0, 0),
        UpperArm_L=(-54, 0, -46), Forearm_L=(-42, 0, 0),
        **legs(-24, 42, -24, 42),
    )
    slash_l = P(
        Root=((4, -34, -6), (0, -0.32, -0.26)),
        Spine=(24, -26, -5), Chest=(12, -24, -4), Head=(-22, 28, 4),
        UpperArm_L=(-88, 0, 28), Forearm_L=(-16, 0, 0),
        UpperArm_R=(38, 0, 44), Forearm_R=(-20, 0, 0),
        **legs(18, 22, -34, 48),
    )
    slash_cross = P(
        Root=((4, 0, 0), (0, -0.24, -0.34)),
        Spine=(26, 0, 0), Chest=(14, 0, 0), Head=(-22, 0, 0),
        UpperArm_R=(-58, 0, -24), Forearm_R=(-64, 0, 0),
        UpperArm_L=(-58, 0, 24), Forearm_L=(-64, 0, 0),
        **legs(-30, 48, -30, 48),
    )
    x_rip = P(
        Root=((-2, 0, 0), (0, -0.20, -0.18)),
        Spine=(12, 0, 0), Chest=(4, 0, 0), Head=(-12, 0, 0),
        UpperArm_R=(-58, 0, 72), Forearm_R=(-10, 0, 0),
        UpperArm_L=(-58, 0, -72), Forearm_L=(-10, 0, 0),
        **legs(-22, 34, -22, 34),
    )

    # --- Vanish_Inquisitor (16f exact: vanish=0..15 -> 1..16, blink=7..15 -> 8..16) ---
    van_gather = P(
        Root=((4, 0, 0), (0, 0.04, -0.38)),
        Spine=(26, 0, 0), Chest=(14, 0, 0), Head=(-4, 0, 0), Cloak=(6, 0, 0),
        UpperArm_R=(-24, 0, 4), Forearm_R=(-58, 0, 0),
        UpperArm_L=(-24, 0, -4), Forearm_L=(-58, 0, 0),
        **legs(-38, 62, -38, 62),
    )
    van_curl = P(
        Root=((6, 0, 0), (0, 0.12, -0.60)),
        Spine=(36, 0, 0), Chest=(18, 0, 0), Head=(14, 0, 0), Cloak=(-14, 0, 0),
        UpperArm_R=(-50, 0, -30), Forearm_R=(-82, 0, 0),
        UpperArm_L=(-50, 0, 30), Forearm_L=(-82, 0, 0),
        **legs(-58, 92, -58, 92),
    )
    van_sink = P(
        Root=((8, 0, 0), (0, 0.14, -0.66)),
        Spine=(38, 0, 0), Chest=(20, 0, 0), Head=(16, 0, 0), Cloak=(-18, 0, 0),
        UpperArm_R=(-54, 0, -32), Forearm_R=(-86, 0, 0),
        UpperArm_L=(-54, 0, 32), Forearm_L=(-86, 0, 0),
        **legs(-62, 96, -62, 96),
    )
    van_spring = P(
        Root=((2, 0, 0), (0, -0.06, -0.44)),
        Spine=(28, 0, 0), Chest=(14, 0, 0), Head=(-12, 0, 0), Cloak=(32, 0, 0),
        UpperArm_R=(-38, 0, 12), Forearm_R=(-54, 0, 0),
        UpperArm_L=(-38, 0, -12), Forearm_L=(-54, 0, 0),
        **legs(-44, 68, -44, 68),
    )

    # --- Hitstun (16f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-5, 4, -2), (0, 0.18, -0.10)),
        Spine=(-12, 6, -3), Chest=(-14, 8, -3), Head=(-18, -6, 4),
        UpperArm_R=(18, 0, 36), Forearm_R=(-26, 0, 0),
        UpperArm_L=(18, 0, -36), Forearm_L=(-26, 0, 0),
        **legs(-8, 18, -10, 20),
    )
    hit_peak = P(
        Root=((-7, 6, -4), (0.04, 0.28, -0.14)),
        Spine=(-18, 10, -5), Chest=(-20, 12, -5), Head=(-24, -10, 6),
        UpperArm_R=(26, 0, 44), Forearm_R=(-20, 0, 0),
        UpperArm_L=(26, 0, -44), Forearm_L=(-20, 0, 0),
        **legs(-4, 14, -12, 22),
    )
    hit_catch = P(
        Root=((3, 2, 1), (0, 0.08, -0.28)),
        Spine=(22, 2, 2), Chest=(12, 2, 2), Head=(-22, -2, -2),
        UpperArm_R=(18, 0, 38), Forearm_R=(-42, 0, 0),
        UpperArm_L=(14, 0, -38), Forearm_L=(-42, 0, 0),
        **legs(-28, 46, -20, 38),
    )

    # --- Death_Inquisitor (34f: Root z = -1.78) ---
    d_shock = P(
        Root=((-6, -6, 2), (0, 0.18, -0.16)),
        Spine=(-14, -6, 4), Chest=(-16, -8, 4), Head=(-22, 10, -4), Cloak=(34, 0, 0),
        UpperArm_R=(24, 0, 44), Forearm_R=(-18, 0, 0),
        UpperArm_L=(24, 0, -44), Forearm_L=(-18, 0, 0),
        **legs(-8, 18, -12, 22),
    )
    d_kneel = P(
        Root=((16, -4, 4), (0, 0.02, -0.84)),
        Spine=(30, -4, 3), Chest=(18, -4, 2), Head=(12, 8, -4), Cloak=(22, 0, 0),
        UpperArm_R=(-38, 0, 26), Forearm_R=(-24, 0, 0),
        UpperArm_L=(-32, 0, -26), Forearm_L=(-24, 0, 0),
        **legs(-72, 106, -64, 98),
    )
    d_crash = P(
        Root=((84, 0, 8), (0, -1.30, -1.80)),
        Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-22, 16, 0), Cloak=(12, 0, 0),
        UpperArm_R=(-154, 0, 36), Forearm_R=(-10, 0, 0),
        UpperArm_L=(-148, 0, -36), Forearm_L=(-12, 0, 0),
        **legs(-10, 16, -4, 12),
    )
    d_rest = P(
        Root=((82, 0, 8), (0, -1.28, -1.78)),
        Spine=(6, 0, 0), Chest=(2, 0, 0), Head=(-22, 16, 0), Cloak=(6, 0, 0),
        UpperArm_R=(-152, 0, 34), Forearm_R=(-10, 0, 0),
        UpperArm_L=(-146, 0, -34), Forearm_L=(-12, 0, 0),
        **legs(-10, 16, -4, 12),
    )

    return [
        {
            "name": "Idle_Inquisitor",
            "cyclic": True,
            "keys": [(1, guard), (13, idle_13), (25, idle_25), (37, idle_37), (49, guard)],
            "overrides": {
                "Cloak": [(1, (18, 0, 0)), (16, (22, 0, -6)), (28, (26, 0, 0)), (40, (20, 0, 6)), (49, (18, 0, 0))],
            },
        },
        {
            "name": "Walk_Inquisitor",
            "cyclic": True,
            "keys": [
                (1, sprint_contact(1)), (4, sprint_down(1)), (7, sprint_passing(1)), (10, sprint_up(1)),
                (13, sprint_contact(-1)), (16, sprint_down(-1)), (19, sprint_passing(-1)), (22, sprint_up(-1)),
                (25, sprint_contact(1)),
            ],
            "overrides": {
                "Cloak": [
                    (1, (34, 0, 8)), (6, (40, 0, 14)), (12, (32, 0, -4)),
                    (18, (40, 0, -14)), (23, (32, 0, 4)), (25, (34, 0, 8)),
                ],
            },
        },
        {
            "name": "ShadowSlash_Inquisitor",
            "keys": [
                (1, guard), (3, van_gather), (6, slash_coil), (9, slash_r),
                (12, slash_switch), (15, slash_l), (18, slash_cross), (21, x_rip), (28, guard),
            ],
            "overrides": {
                "Cloak": [
                    (1, (18, 0, 0)), (6, (26, 0, 16)), (10, (38, 0, -22)),
                    (16, (38, 0, 22)), (19, (22, 0, 0)), (22, (48, 0, 0)), (28, (18, 0, 0)),
                ],
            },
        },
        {
            "name": "Vanish_Inquisitor",
            "keys": [(1, guard), (4, van_gather), (8, van_curl), (12, van_sink), (16, van_spring)],
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (14, guard), (17, guard)],
            "overrides": {
                "Cloak": [(1, (18, 0, 0)), (4, (32, 0, 0)), (7, (42, 0, 0)), (12, (16, 0, 0)), (17, (18, 0, 0))],
            },
        },
        {
            "name": "Death_Inquisitor",
            "keys": [(1, guard), (6, d_shock), (13, d_kneel), (22, d_crash), (27, d_rest), (35, d_rest)],
        },
    ]


# =============================================================================
# 4. SABUESO AUTÓMATA (`EnemyGothicHound_Detailed.blend`, SCALE = 1.08, 15-bone QUADRUPED)
# =============================================================================

def hound_specs():
    bones = [
        "Root", "Spine", "Chest", "Neck", "Head", "Jaw", "Tail",
        "FrontLeg_L", "FrontPaw_L", "FrontLeg_R", "FrontPaw_R",
        "BackLeg_L", "BackPaw_L", "BackLeg_R", "BackPaw_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    # Predatory prowling quadruped stance — all 4 paws firmly above Z = 0
    guard = P(
        Root=((0, 0, 0), (0, 0, 0.10)),
        Spine=(3, 0, 0), Chest=(-4, 0, 0), Neck=(-6, 0, 0), Head=(8, 0, 0), Jaw=(-14, 0, 0), Tail=(10, 0, 0),
        FrontLeg_L=(6, 0, 0), FrontPaw_L=(-10, 0, 0), FrontLeg_R=(10, 0, 0), FrontPaw_R=(-14, 0, 0),
        BackLeg_L=(-8, 0, 0), BackPaw_L=(12, 0, 0), BackLeg_R=(-5, 0, 0), BackPaw_R=(8, 0, 0),
    )

    # --- Idle_Hound (48f cyclic: snarling furnace panting, prey-tracking head, wagging tail) ---
    idle_13 = P(
        Root=((0, 3, -2), (0.03, 0, 0.12)),
        Spine=(4, 4, 0), Chest=(-5, 4, 0), Neck=(-9, -10, 2), Head=(10, -8, -2),
        FrontLeg_L=(8, 0, 0), FrontPaw_L=(-13, 0, 0), FrontLeg_R=(12, 0, 0), FrontPaw_R=(-17, 0, 0),
        BackLeg_L=(-10, 0, 0), BackPaw_L=(14, 0, 0), BackLeg_R=(-7, 0, 0), BackPaw_R=(10, 0, 0),
    )
    idle_25 = P(
        Root=((1, 0, 0), (0, 0.02, 0.11)),
        Spine=(5, 0, 0), Chest=(-6, 0, 0), Neck=(-10, 2, 0), Head=(12, -2, 0),
        FrontLeg_L=(10, 0, 0), FrontPaw_L=(-16, 0, 0), FrontLeg_R=(14, 0, 0), FrontPaw_R=(-20, 0, 0),
        BackLeg_L=(-12, 0, 0), BackPaw_L=(16, 0, 0), BackLeg_R=(-9, 0, 0), BackPaw_R=(13, 0, 0),
    )
    idle_37 = P(
        Root=((0, -3, 2), (-0.03, 0, 0.12)),
        Spine=(4, -4, 0), Chest=(-5, -4, 0), Neck=(-9, 10, -2), Head=(10, 8, 2),
        FrontLeg_L=(11, 0, 0), FrontPaw_L=(-16, 0, 0), FrontLeg_R=(7, 0, 0), FrontPaw_R=(-12, 0, 0),
        BackLeg_L=(-7, 0, 0), BackPaw_L=(10, 0, 0), BackLeg_R=(-10, 0, 0), BackPaw_R=(14, 0, 0),
    )

    # --- Walk_Hound (16f cyclic: true 4-stage rotary canine gallop, zero floor clipping!) ---
    # 1: Extended Airborne Reach (L leads front, R trails hind)
    gal_ext = P(
        Root=((-5, 2, -2), (0, 0, 0.36)),
        Spine=(-8, 3, 0), Chest=(4, 2, 0), Neck=(-6, -3, 0), Head=(12, -2, 0),
        FrontLeg_L=(-48, 0, 0), FrontPaw_L=(28, 0, 0), FrontLeg_R=(-34, 0, 0), FrontPaw_R=(20, 0, 0),
        BackLeg_L=(36, 0, 0), BackPaw_L=(-22, 0, 0), BackLeg_R=(44, 0, 0), BackPaw_R=(-28, 0, 0),
    )
    # 5: Front-Paw Strike & Compress (front absorbs impact, hind gathers underneath)
    gal_strike = P(
        Root=((0, 0, 2), (0, 0, 0.22)),
        Spine=(2, 0, 0), Chest=(-4, 0, 0), Neck=(-8, 0, 0), Head=(10, 0, 0),
        FrontLeg_L=(-12, 0, 0), FrontPaw_L=(-8, 0, 0), FrontLeg_R=(16, 0, 0), FrontPaw_R=(-36, 0, 0),
        BackLeg_L=(-16, 0, 0), BackPaw_L=(28, 0, 0), BackLeg_R=(-4, 0, 0), BackPaw_R=(14, 0, 0),
    )
    # 9: Gathered Suspension Tuck (spine arches taut, paws cross beneath belly)
    gal_tuck = P(
        Root=((3, -2, 2), (0, 0, 0.26)),
        Spine=(7, -3, 0), Chest=(-7, -2, 0), Neck=(-10, 3, 0), Head=(8, 2, 0),
        FrontLeg_L=(34, 0, 0), FrontPaw_L=(-50, 0, 0), FrontLeg_R=(44, 0, 0), FrontPaw_R=(-58, 0, 0),
        BackLeg_L=(-40, 0, 0), BackPaw_L=(50, 0, 0), BackLeg_R=(-30, 0, 0), BackPaw_R=(40, 0, 0),
    )
    # 13: Explosive Hind-Leg Push-Off (rears push off, front reaches out again)
    gal_drive = P(
        Root=((-2, 0, -2), (0, 0, 0.30)),
        Spine=(-4, 0, 0), Chest=(2, 0, 0), Neck=(-8, 0, 0), Head=(12, 0, 0),
        FrontLeg_L=(-24, 0, 0), FrontPaw_L=(-4, 0, 0), FrontLeg_R=(-8, 0, 0), FrontPaw_R=(-24, 0, 0),
        BackLeg_L=(12, 0, 0), BackPaw_L=(-8, 0, 0), BackLeg_R=(24, 0, 0), BackPaw_R=(-18, 0, 0),
    )

    # --- Bite_Hound (26f exact: windup 0..12 -> Blender 1..13, strike 12..26 -> Blender 13..26) ---
    bite_coil = P(
        Root=((4, 0, 0), (0, 0.20, 0.14)),
        Spine=(8, 0, 0), Chest=(-8, 0, 0), Neck=(-15, 0, 0), Head=(10, 0, 0), Jaw=(-36, 0, 0), Tail=(28, 0, 0),
        FrontLeg_L=(30, 0, 0), FrontPaw_L=(-50, 0, 0), FrontLeg_R=(30, 0, 0), FrontPaw_R=(-50, 0, 0),
        BackLeg_L=(-36, 0, 0), BackPaw_L=(50, 0, 0), BackLeg_R=(-36, 0, 0), BackPaw_R=(50, 0, 0),
    )
    bite_launch = P(
        Root=((-6, 0, 0), (0, -0.14, 0.40)),
        Spine=(-8, 0, 0), Chest=(2, 0, 0), Neck=(-8, 0, 0), Head=(12, 0, 0), Jaw=(-42, 0, 0), Tail=(-6, 0, 0),
        FrontLeg_L=(-36, 0, 0), FrontPaw_L=(14, 0, 0), FrontLeg_R=(-36, 0, 0), FrontPaw_R=(14, 0, 0),
        BackLeg_L=(28, 0, 0), BackPaw_L=(-14, 0, 0), BackLeg_R=(28, 0, 0), BackPaw_R=(-14, 0, 0),
    )
    bite_apex = P(
        Root=((-10, 0, 0), (0, -0.38, 0.50)),
        Spine=(-12, 0, 0), Chest=(4, 0, 0), Neck=(-4, 0, 0), Head=(14, 0, 0), Jaw=(-46, 0, 0), Tail=(-18, 0, 0),
        FrontLeg_L=(-60, 0, 0), FrontPaw_L=(32, 0, 0), FrontLeg_R=(-60, 0, 0), FrontPaw_R=(32, 0, 0),
        BackLeg_L=(48, 0, 0), BackPaw_L=(-26, 0, 0), BackLeg_R=(48, 0, 0), BackPaw_R=(-26, 0, 0),
    )
    bite_chomp = P(
        Root=((-4, 4, 0), (0, -0.44, 0.24)),
        Spine=(-4, 4, 0), Chest=(0, 4, 0), Neck=(8, -6, 0), Head=(20, -6, 0), Jaw=(8, 0, 0), Tail=(10, -8, 0),
        FrontLeg_L=(-26, 0, 0), FrontPaw_L=(18, 0, 0), FrontLeg_R=(-22, 0, 0), FrontPaw_R=(14, 0, 0),
        BackLeg_L=(14, 0, 0), BackPaw_L=(-10, 0, 0), BackLeg_R=(14, 0, 0), BackPaw_R=(-10, 0, 0),
    )
    bite_land = P(
        Root=((2, 0, 0), (0, -0.22, 0.08)),
        Spine=(4, 0, 0), Chest=(-5, 0, 0), Neck=(-4, 0, 0), Head=(12, 0, 0), Jaw=(-8, 0, 0), Tail=(16, 0, 0),
        FrontLeg_L=(14, 0, 0), FrontPaw_L=(-22, 0, 0), FrontLeg_R=(16, 0, 0), FrontPaw_R=(-24, 0, 0),
        BackLeg_L=(-14, 0, 0), BackPaw_L=(20, 0, 0), BackLeg_R=(-12, 0, 0), BackPaw_R=(18, 0, 0),
    )

    # --- Hitstun (14f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-6, 4, -2), (0, 0.16, 0.14)),
        Spine=(-6, 6, 0), Chest=(-4, 6, 0), Neck=(-14, 8, 0), Head=(-10, 10, 0), Jaw=(-28, 0, 0), Tail=(-10, 0, 0),
        FrontLeg_L=(-16, 0, 0), FrontPaw_L=(14, 0, 0), FrontLeg_R=(-12, 0, 0), FrontPaw_R=(10, 0, 0),
        BackLeg_L=(6, 0, 0), BackPaw_L=(-8, 0, 0), BackLeg_R=(6, 0, 0), BackPaw_R=(-8, 0, 0),
    )
    hit_peak = P(
        Root=((-9, 6, -4), (0, 0.26, 0.20)),
        Spine=(-9, 8, 0), Chest=(-7, 8, 0), Neck=(-20, 12, 0), Head=(-14, 14, 0), Jaw=(-36, 0, 0), Tail=(-18, -10, 0),
        FrontLeg_L=(-24, 0, 0), FrontPaw_L=(20, 0, 0), FrontLeg_R=(-18, 0, 0), FrontPaw_R=(16, 0, 0),
        BackLeg_L=(12, 0, 0), BackPaw_L=(-14, 0, 0), BackLeg_R=(12, 0, 0), BackPaw_R=(-14, 0, 0),
    )
    hit_catch = P(
        Root=((2, 0, 0), (0, 0.08, 0.06)),
        Spine=(5, 0, 0), Chest=(-6, 0, 0), Neck=(-10, 0, 0), Head=(10, 0, 0), Jaw=(-16, 0, 0), Tail=(14, 0, 0),
        FrontLeg_L=(14, 0, 0), FrontPaw_L=(-22, 0, 0), FrontLeg_R=(14, 0, 0), FrontPaw_R=(-22, 0, 0),
        BackLeg_L=(-14, 0, 0), BackPaw_L=(20, 0, 0), BackLeg_R=(-14, 0, 0), BackPaw_R=(20, 0, 0),
    )

    # --- Death_Hound (30f: side flop, Root z = -1.26) ---
    d_shock = P(
        Root=((-8, 0, 18), (0, 0.16, 0.12)),
        Spine=(-6, 0, 6), Chest=(-4, 0, 4), Neck=(-16, 8, 0), Head=(-10, 10, 0), Jaw=(-32, 0, 0), Tail=(-16, 0, 0),
        FrontLeg_L=(-22, 0, 0), FrontPaw_L=(18, 0, 0), FrontLeg_R=(10, 0, 0), FrontPaw_R=(-12, 0, 0),
        BackLeg_L=(16, 0, 0), BackPaw_L=(-14, 0, 0), BackLeg_R=(-10, 0, 0), BackPaw_R=(12, 0, 0),
    )
    d_roll = P(
        Root=((0, 0, 56), (0, 0.06, -0.58)),
        Spine=(10, 0, 0), Chest=(6, 0, 0), Neck=(10, 0, 0), Head=(8, 0, 0), Jaw=(-24, 0, 0), Tail=(-10, 0, 0),
        FrontLeg_L=(-28, 0, 0), FrontPaw_L=(22, 0, 0), FrontLeg_R=(16, 0, 0), FrontPaw_R=(-14, 0, 0),
        BackLeg_L=(24, 0, 0), BackPaw_L=(-20, 0, 0), BackLeg_R=(-14, 0, 0), BackPaw_R=(14, 0, 0),
    )
    d_crash = P(
        Root=((0, 0, 90), (0, 0.0, -1.28)),
        Spine=(16, 0, 0), Chest=(10, 0, 0), Neck=(18, 0, 0), Head=(14, 0, 0), Jaw=(-24, 0, 0), Tail=(-14, 0, 0),
        FrontLeg_L=(-26, 0, 0), FrontPaw_L=(20, 0, 0), FrontLeg_R=(20, 0, 0), FrontPaw_R=(-16, 0, 0),
        BackLeg_L=(30, 0, 0), BackPaw_L=(-24, 0, 0), BackLeg_R=(-16, 0, 0), BackPaw_R=(14, 0, 0),
    )
    d_rest = P(
        Root=((0, 0, 88), (0, 0.0, -1.26)),
        Spine=(14, 0, 0), Chest=(8, 0, 0), Neck=(16, 0, 0), Head=(12, 0, 0), Jaw=(-20, 0, 0), Tail=(-12, 0, 0),
        FrontLeg_L=(-24, 0, 0), FrontPaw_L=(18, 0, 0), FrontLeg_R=(18, 0, 0), FrontPaw_R=(-14, 0, 0),
        BackLeg_L=(28, 0, 0), BackPaw_L=(-22, 0, 0), BackLeg_R=(-14, 0, 0), BackPaw_R=(12, 0, 0),
    )

    return [
        {
            "name": "Idle_Hound",
            "cyclic": True,
            "keys": [(1, guard), (13, idle_13), (25, idle_25), (37, idle_37), (49, guard)],
            "overrides": {
                "Jaw": [(1, (-14, 0, 0)), (13, (-26, 0, 0)), (25, (-12, 0, 0)), (37, (-28, 0, 0)), (49, (-14, 0, 0))],
                "Tail": [(1, (10, 0, 0)), (15, (20, 18, 0)), (27, (14, 0, 0)), (39, (20, -18, 0)), (49, (10, 0, 0))],
            },
        },
        {
            "name": "Walk_Hound",
            "cyclic": True,
            "keys": [(1, gal_ext), (5, gal_strike), (9, gal_tuck), (13, gal_drive), (17, gal_ext)],
            "overrides": {
                "Jaw": [(1, (-26, 0, 0)), (6, (-18, 0, 0)), (10, (-14, 0, 0)), (14, (-24, 0, 0)), (17, (-26, 0, 0))],
                "Tail": [(1, (-14, 4, 0)), (6, (4, -6, 0)), (10, (24, -4, 0)), (14, (6, 6, 0)), (17, (-14, 4, 0))],
            },
        },
        {
            "name": "Bite_Hound",
            "keys": [(1, guard), (6, bite_coil), (10, bite_launch), (13, bite_apex), (16, bite_chomp), (21, bite_land), (26, guard)],
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (15, guard)],
        },
        {
            "name": "Death_Hound",
            "keys": [(1, guard), (5, d_shock), (11, d_roll), (18, d_crash), (23, d_rest), (31, d_rest)],
        },
    ]


# =============================================================================
# 5. ESQUELETO DESPOJO (`EnemyGothicSkeleton_Detailed.blend`, SCALE = 0.96)
# =============================================================================

def skeleton_specs():
    bones = [
        "Root", "Spine", "Chest", "Head",
        "UpperArm_L", "Forearm_L", "UpperArm_R", "Forearm_R",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    def legs(tl, sl, tr, sr):
        return {
            "Thigh_L": (tl, 0, -4), "Shin_L": (sl, 0, 0),
            "Thigh_R": (tr, 0, 4), "Shin_R": (sr, 0, 0),
        }

    guard = P(
        Root=((0, 0, 0), (0, 0, -0.16)),
        Spine=(18, 0, 0), Chest=(12, 0, 0), Head=(-22, 0, 0),
        UpperArm_R=(-22, 0, 22), Forearm_R=(-36, 0, 0),
        UpperArm_L=(-18, 0, -24), Forearm_L=(-42, 0, 0),
        **legs(-20, 36, -14, 28),
    )

    # --- Idle_Skeleton (48f cyclic: eerie twitchy undead rattle with skull tilt) ---
    idle_13 = P(
        Root=((0, 6, -2), (0.03, 0, -0.14)),
        Spine=(16, 6, -2), Chest=(10, 5, -2), Head=(-20, -14, 8),
        UpperArm_R=(-26, 0, 26), Forearm_R=(-42, 0, 0),
        UpperArm_L=(-14, 0, -22), Forearm_L=(-36, 0, 0),
        **legs(-18, 32, -18, 34),
    )
    idle_25 = P(
        Root=((2, -2, 0), (0, 0.02, -0.23)),
        Spine=(23, -4, 0), Chest=(15, -3, 0), Head=(-25, 6, -4),
        UpperArm_R=(-30, 0, 28), Forearm_R=(-48, 0, 0),
        UpperArm_L=(-24, 0, -30), Forearm_L=(-50, 0, 0),
        **legs(-25, 44, -20, 38),
    )
    idle_37 = P(
        Root=((0, -6, 2), (-0.03, 0, -0.15)),
        Spine=(17, -6, 2), Chest=(11, -5, 2), Head=(-21, 14, -8),
        UpperArm_R=(-18, 0, 20), Forearm_R=(-32, 0, 0),
        UpperArm_L=(-22, 0, -28), Forearm_L=(-46, 0, 0),
        **legs(-22, 38, -14, 26),
    )

    # --- Walk_Skeleton (24f cyclic, true 8-phase frantic clattering bone sprint) ---
    def run_contact(s):
        return P(
            Root=((3, s * 10, s * 4), (s * 0.05, 0, -0.24)),
            Spine=(29, -s * 9, -s * 3), Chest=(14, -s * 7, -s * 2), Head=(-28, s * 8, s * 3),
            UpperArm_R=(-54 if s > 0 else 28, 0, 24), Forearm_R=(-38, 0, 0),
            UpperArm_L=(28 if s > 0 else -54, 0, -24), Forearm_L=(-44, 0, 0),
            **legs(-46 if s > 0 else 40, 16 if s > 0 else 68,
                   40 if s > 0 else -46, 68 if s > 0 else 16),
        )

    def run_down(s):
        return P(
            Root=((5, s * 9, s * 6), (s * 0.08, 0, -0.32)),
            Spine=(32, -s * 7, -s * 4), Chest=(16, -s * 6, -s * 3), Head=(-31, s * 6, s * 4),
            UpperArm_R=(-58 if s > 0 else 34, 0, 26), Forearm_R=(-42, 0, 0),
            UpperArm_L=(34 if s > 0 else -58, 0, -26), Forearm_L=(-48, 0, 0),
            **legs(-42 if s > 0 else 34, 38 if s > 0 else 78,
                   34 if s > 0 else -42, 78 if s > 0 else 38),
        )

    def run_passing(s):
        return P(
            Root=((2, 0, s * 2), (s * 0.04, 0, -0.14)),
            Spine=(26, 0, -s * 2), Chest=(12, 0, -s * 1), Head=(-26, 0, s * 2),
            UpperArm_R=(-14, 0, 22), Forearm_R=(-40, 0, 0),
            UpperArm_L=(-14, 0, -22), Forearm_L=(-46, 0, 0),
            **legs(-6 if s > 0 else -30, 18 if s > 0 else 84,
                   -30 if s > 0 else -6, 84 if s > 0 else 18),
        )

    def run_up(s):
        return P(
            Root=((1, -s * 6, -s * 2), (-s * 0.02, 0, -0.08)),
            Spine=(25, s * 6, s * 2), Chest=(12, s * 5, s * 1), Head=(-25, -s * 5, -s * 2),
            UpperArm_R=(14 if s > 0 else -36, 0, 22), Forearm_R=(-36, 0, 0),
            UpperArm_L=(-36 if s > 0 else 14, 0, -22), Forearm_L=(-42, 0, 0),
            **legs(22 if s > 0 else -44, 22 if s > 0 else 44,
                   -44 if s > 0 else 22, 44 if s > 0 else 22),
        )

    # --- Attack_Skeleton (28f: exact impact=14 -> Blender f15 peak overhead windup, then brutal chop!) ---
    atk_dip = P(
        Root=((4, -10, -2), (0, 0.04, -0.24)),
        Spine=(24, -8, -2), Chest=(14, -8, -2), Head=(-22, 10, 2),
        UpperArm_R=(-36, 0, 28), Forearm_R=(-50, 0, 0),
        UpperArm_L=(-14, 0, -28), Forearm_L=(-44, 0, 0),
        **legs(-26, 44, -14, 30),
    )
    atk_rise = P(
        Root=((-2, -20, -4), (0, 0.08, -0.20)),
        Spine=(14, -16, -4), Chest=(8, -14, -3), Head=(-18, 16, 3),
        UpperArm_R=(-84, 0, 34), Forearm_R=(-36, 0, 0),
        UpperArm_L=(-20, 0, -34), Forearm_L=(-38, 0, 0),
        **legs(-24, 40, 4, 22),
    )
    atk_peak = P(
        Root=((-6, -26, -6), (0, 0.14, -0.18)),
        Spine=(10, -22, -6), Chest=(4, -20, -4), Head=(-16, 22, 4),
        UpperArm_R=(-120, 0, 38), Forearm_R=(-26, 0, 0),
        UpperArm_L=(-26, 0, -38), Forearm_L=(-34, 0, 0),
        **legs(-24, 38, 14, 18),
    )
    atk_whip = P(
        Root=((4, 12, 4), (0, -0.14, -0.24)),
        Spine=(22, 14, 4), Chest=(14, 12, 3), Head=(-22, -14, -3),
        UpperArm_R=(-64, 0, 8), Forearm_R=(-14, 0, 0),
        UpperArm_L=(16, 0, -36), Forearm_L=(-26, 0, 0),
        **legs(-30, 44, 16, 22),
    )
    atk_slash = P(
        Root=((6, 28, 6), (0, -0.28, -0.32)),
        Spine=(30, 24, 6), Chest=(18, 22, 4), Head=(-26, -24, -4),
        UpperArm_R=(-12, 0, -18), Forearm_R=(-10, 0, 0),
        UpperArm_L=(40, 0, -36), Forearm_L=(-18, 0, 0),
        **legs(-36, 54, 22, 24),
    )
    atk_rebound = P(
        Root=((2, 12, 2), (0, -0.14, -0.24)),
        Spine=(24, 10, 2), Chest=(14, 8, 2), Head=(-22, -10, -2),
        UpperArm_R=(-20, 0, 12), Forearm_R=(-28, 0, 0),
        UpperArm_L=(10, 0, -28), Forearm_L=(-34, 0, 0),
        **legs(-26, 44, 4, 26),
    )

    # --- Hitstun (14f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-5, 5, -2), (0, 0.18, -0.06)),
        Spine=(-12, 6, -3), Chest=(-14, 8, -4), Head=(-18, -8, 6),
        UpperArm_R=(14, 0, 34), Forearm_R=(-20, 0, 0),
        UpperArm_L=(14, 0, -34), Forearm_L=(-20, 0, 0),
        **legs(-4, 12, -4, 12),
    )
    hit_peak = P(
        Root=((-8, 8, -4), (0.04, 0.28, -0.10)),
        Spine=(-18, 10, -5), Chest=(-20, 12, -6), Head=(-26, -12, 10),
        UpperArm_R=(24, 0, 44), Forearm_R=(-16, 0, 0),
        UpperArm_L=(24, 0, -44), Forearm_L=(-16, 0, 0),
        **legs(2, 10, -8, 16),
    )
    hit_catch = P(
        Root=((3, 2, 1), (0, 0.08, -0.22)),
        Spine=(22, 2, 2), Chest=(14, 2, 2), Head=(-22, -2, -2),
        UpperArm_R=(-24, 0, 26), Forearm_R=(-40, 0, 0),
        UpperArm_L=(-20, 0, -28), Forearm_L=(-46, 0, 0),
        **legs(-24, 42, -16, 32),
    )

    # --- Death_Skeleton (28f: clattering bone heap collapse, Root z = -1.72) ---
    d_shock = P(
        Root=((-8, -6, 4), (0, 0.18, -0.12)),
        Spine=(-16, -6, 4), Chest=(-18, -8, 4), Head=(-24, 12, -6),
        UpperArm_R=(22, 0, 46), Forearm_R=(-16, 0, 0),
        UpperArm_L=(20, 0, -46), Forearm_L=(-16, 0, 0),
        **legs(-4, 14, -8, 18),
    )
    d_buckle = P(
        Root=((-24, -4, 4), (0, 0.56, -0.82)),
        Spine=(14, -4, 2), Chest=(8, -4, 2), Head=(12, 10, -4),
        UpperArm_R=(-12, 0, 48), Forearm_R=(-22, 0, 0),
        UpperArm_L=(-10, 0, -48), Forearm_L=(-22, 0, 0),
        **legs(-64, 98, -56, 90),
    )
    d_crash = P(
        Root=((-88, 0, 0), (0, 1.34, -1.74)),
        Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-12, 14, 0),
        UpperArm_R=(-42, 0, 60), Forearm_R=(-12, 0, 0),
        UpperArm_L=(-36, 0, -60), Forearm_L=(-12, 0, 0),
        **legs(-18, 22, -10, 14),
    )
    d_rest = P(
        Root=((-86, 0, 0), (0, 1.32, -1.72)),
        Spine=(0, 0, 0), Chest=(0, 0, 0), Head=(-10, 12, 0),
        UpperArm_R=(-40, 0, 56), Forearm_R=(-14, 0, 0),
        UpperArm_L=(-34, 0, -56), Forearm_L=(-14, 0, 0),
        **legs(-16, 20, -8, 12),
    )

    return [
        {
            "name": "Idle_Skeleton",
            "cyclic": True,
            "keys": [(1, guard), (13, idle_13), (25, idle_25), (37, idle_37), (49, guard)],
            "overrides": {
                "Head": [(1, (-22, 0, 0)), (15, (-20, -16, 10)), (27, (-26, 6, -4)), (39, (-20, 16, -10)), (49, (-22, 0, 0))],
            },
        },
        {
            "name": "Walk_Skeleton",
            "cyclic": True,
            "keys": [
                (1, run_contact(1)), (4, run_down(1)), (7, run_passing(1)), (10, run_up(1)),
                (13, run_contact(-1)), (16, run_down(-1)), (19, run_passing(-1)), (22, run_up(-1)),
                (25, run_contact(1)),
            ],
        },
        {
            "name": "Attack_Skeleton",
            "keys": [
                (1, guard), (5, atk_dip), (10, atk_rise), (15, atk_peak),
                (18, atk_whip), (20, atk_slash), (24, atk_rebound), (29, guard),
            ],
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (15, guard)],
            "overrides": {
                "Head": [(1, (-22, 0, 0)), (4, (-20, -10, 8)), (7, (-28, -14, 12)), (11, (-22, 2, -2)), (15, (-22, 0, 0))],
            },
        },
        {
            "name": "Death_Skeleton",
            "keys": [(1, guard), (5, d_shock), (11, d_buckle), (18, d_crash), (22, d_rest), (29, d_rest)],
        },
    ]


def verify_hound_floor_clearance(arm_obj, mesh_obj, acts):
    scene = bpy.context.scene
    ad = arm_obj.animation_data
    for t in ad.nla_tracks:
        t.mute = True
    depsgraph = bpy.context.evaluated_depsgraph_get()
    for name in ("Idle_Hound", "Walk_Hound", "Bite_Hound", "Hitstun"):
        act = acts[name]
        ad.action = act
        try:
            if ad.action_slot is None and len(act.slots):
                ad.action_slot = act.slots[0]
        except AttributeError:
            pass
        f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
        worst_z = 999.0
        worst_f = f0
        for f in range(f0, f1 + 1):
            scene.frame_set(f)
            depsgraph.update()
            eval_obj = mesh_obj.evaluated_get(depsgraph)
            me = eval_obj.to_mesh()
            mat = eval_obj.matrix_world
            min_z = min((mat @ v.co).z for v in me.vertices)
            eval_obj.to_mesh_clear()
            if min_z < worst_z:
                worst_z = min_z
                worst_f = f
        print(f"  [HOUND FLOOR] {name}: min_z = {worst_z:.4f} (at frame {worst_f})")
    ad.action = None
    for t in ad.nla_tracks:
        t.mute = False


UP_BIPED = {"Root", "Spine", "Chest", "Head"}
UP_DETONANTE = {"Root", "Spine", "Chest", "Head", "Bomb"}
UP_HOUND = {"Root", "Spine", "Chest", "Neck", "Head", "Jaw", "Tail"}

RIGS = [
    ("Detonante", "EnemyGothicDetonante_Detailed.blend", 1.06, UP_DETONANTE, "src/shared/features/enemies/gothic/DetonanteClips.luau", detonante_specs),
    ("Voltaico", "EnemyGothicVoltaico_Detailed.blend", 1.20, UP_BIPED, "src/shared/features/enemies/gothic/VoltaicoClips.luau", voltaico_specs),
    ("Inquisitor", "EnemyGothicInquisitor_Detailed.blend", 1.24, UP_BIPED, "src/shared/features/enemies/gothic/InquisitorClips.luau", inquisitor_specs),
    ("Hound", "EnemyGothicHound_Detailed.blend", 1.08, UP_HOUND, "src/shared/features/enemies/gothic/HoundClips.luau", hound_specs),
    ("Skeleton", "EnemyGothicSkeleton_Detailed.blend", 0.96, UP_BIPED, "src/shared/features/enemies/gothic/SkeletonClips.luau", skeleton_specs),
]


def process_rig(rig_id: str, blend_name: str, scale: float, up_bones: set, out_rel: str, spec_fn):
    blend_path = os.path.join(SCRIPT_DIR, blend_name)
    print(f"\n=== REANIMATING {rig_id} ({blend_name}) ===")
    bpy.ops.wm.open_mainfile(filepath=blend_path)
    arm_obj = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    mesh_obj = next(o for o in bpy.data.objects if o.type == "MESH" and o.parent == arm_obj)
    clear_all_actions(arm_obj)
    specs = spec_fn()
    acts = bake_fluid_actions(arm_obj, specs, up_bones=up_bones, scale_factor=scale)
    print(f"  Baked {len(acts)} fluid actions on {arm_obj.name} (scale={scale})")
    if rig_id == "Hound":
        verify_hound_floor_clearance(arm_obj, mesh_obj, acts)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"  Saved {blend_path}")

    out_path = os.path.join(REPO_ROOT, out_rel)
    cmd = [
        bpy.app.binary_path,
        "--background",
        blend_path,
        "--python",
        os.path.join(SCRIPT_DIR, "export_gothic_clips.py"),
        "--",
        rig_id,
        out_path,
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    for line in res.stdout.splitlines():
        if line.startswith(("CLIP ", "WROTE ")):
            print("  " + line)


def main():
    only = None
    if "--" in sys.argv:
        args = sys.argv[sys.argv.index("--") + 1 :]
        if "--only" in args:
            only = args[args.index("--only") + 1]

    for rig_id, blend_name, scale, up_bones, out_rel, spec_fn in RIGS:
        if only and rig_id.lower() != only.lower():
            continue
        process_rig(rig_id, blend_name, scale, up_bones, out_rel, spec_fn)


if __name__ == "__main__":
    main()
