"""
Animation-only overhaul for the 3 heavy Gothic tank enemies (`Coloso`, `Jailer`, `FrostKnight`)
in Blender 5.3.

Opens each shipped `*_Detailed.blend` file WITHOUT modifying a single mesh vertex or rest bone,
replaces its NLA actions with fluid, weighted, overlapping-action 30 FPS animations (true 8-phase
heavy stomp cycles, multi-beat living idles, anticipation -> breakdown -> impact -> recoil combat
arcs, staggered pendulum follow-through on chains/shackles/mortar, and cyclic Bezier tangents),
saves the `.blend`, and exports dense clips to `src/shared/features/enemies/gothic/`.

Also adds the dedicated `Stomp_Coloso` action so `colossusStompWindup` plays a true rearing stomp
and earth-shattering slam instead of falling back to locomotion.

Run via:
    blender --background --python blender/animations/reanimate_pesados.py
    blender --background --python blender/animations/reanimate_pesados.py -- --only Coloso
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

UP_BONES = {"Root", "Spine", "Chest", "Head"}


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


def bake_fluid_actions(arm_obj, specs: list, scale_factor: float):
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
        if _set_bone(pb, bname, val, UP_BONES, scale_factor):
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
# 1. COLOSO (`EnemyGothicColoso_Detailed.blend`, SCALE = 1.54, 12 bones)
# =============================================================================

def coloso_specs():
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

    def arms(pl, ol, fl, pr=None, or_=None, fr=None, yl=0, yr=0):
        return {
            "UpperArm_L": (pl, yl, -ol),
            "Forearm_L": (fl, 0, 0),
            "UpperArm_R": (pl if pr is None else pr, yr, ol if or_ is None else or_),
            "Forearm_R": (fl if fr is None else fr, 0, 0),
        }

    def legs(tl, sl, tr, sr, out=4):
        return {
            "Thigh_L": (tl, 0, -out),
            "Shin_L": (sl, 0, 0),
            "Thigh_R": (tr, 0, out),
            "Shin_R": (sr, 0, 0),
        }

    # Base furnace-hunched juggernaut guard
    guard = P(
        Root=((0, 0, 0), (0, 0, -0.04)),
        Spine=(9, 0, 0), Chest=(7, 0, 0), Head=(-11, 0, 0),
        **arms(-6, 15, -24, pr=-6, or_=15, fr=-24),
        **legs(-8, 14, -8, 14, out=5),
    )

    # --- Idle_Coloso (60f cyclic, 4 distinct heavy-furnace breathing beats) ---
    idle_1 = guard
    idle_16 = P(
        Root=((0, 2, -1), (0.04, 0, 0.02)),
        Spine=(7, 4, -2), Chest=(5, 4, -2), Head=(-9, -8, 2),
        **arms(-10, 18, -28, pr=-4, or_=16, fr=-22),
        **legs(-6, 10, -9, 15, out=5),
    )
    idle_31 = P(
        Root=((0, 0, 0), (0, 0.02, -0.10)),
        Spine=(12, 0, 0), Chest=(10, 0, 0), Head=(-15, 2, 0),
        **arms(-4, 19, -32, pr=-4, or_=19, fr=-32),
        **legs(-12, 20, -12, 20, out=6),
    )
    idle_46 = P(
        Root=((0, -2, 1), (-0.04, 0, -0.01)),
        Spine=(8, -4, 2), Chest=(6, -4, 2), Head=(-10, 8, -2),
        **arms(-4, 16, -22, pr=-10, or_=18, fr=-28),
        **legs(-9, 15, -6, 10, out=5),
    )

    # --- Walk_Coloso (32f cyclic, true 8-phase heavy titan stomp) ---
    def walk_contact(s):
        return P(
            Root=((2, s * 6, s * 4), (s * 0.08, 0, -0.10)),
            Spine=(11, -s * 7, -s * 3), Chest=(8, -s * 6, -s * 2), Head=(-12, s * 5, s * 2),
            **arms(s * 18, 16, -24 if s > 0 else -32, pr=-s * 18, or_=16, fr=-32 if s > 0 else -24),
            **legs(-28 if s > 0 else 24, 10 if s > 0 else 28,
                   24 if s > 0 else -28, 28 if s > 0 else 10, out=5),
        )

    def walk_down(s):
        # Heavy boot impact compresses hips & massive pauldrons drop
        return P(
            Root=((4, s * 5, s * 6), (s * 0.13, 0, -0.22)),
            Spine=(14, -s * 5, -s * 5), Chest=(11, -s * 5, -s * 3), Head=(-15, s * 4, s * 3),
            **arms(s * 24, 20, -28 if s > 0 else -38, pr=-s * 24, or_=20, fr=-38 if s > 0 else -28),
            **legs(-26 if s > 0 else 20, 34 if s > 0 else 44,
                   20 if s > 0 else -26, 44 if s > 0 else 34, out=6),
        )

    def walk_passing(s):
        return P(
            Root=((1, 0, s * 3), (s * 0.09, 0, -0.02)),
            Spine=(9, 0, -s * 2), Chest=(7, 0, -s * 1), Head=(-10, 0, s * 1),
            **arms(s * 4, 16, -26, pr=-s * 4, or_=16, fr=-26),
            **legs(-6 if s > 0 else -32, 12 if s > 0 else 66,
                   -32 if s > 0 else -6, 66 if s > 0 else 12, out=5),
        )

    def walk_up(s):
        return P(
            Root=((0, -s * 4, -s * 2), (-s * 0.03, 0, 0.05)),
            Spine=(8, s * 4, s * 2), Chest=(6, s * 4, s * 1), Head=(-9, -s * 3, -s * 1),
            **arms(-s * 12, 15, -24, pr=s * 12, or_=15, fr=-24),
            **legs(14 if s > 0 else -34, 16 if s > 0 else 38,
                   -34 if s > 0 else 14, 38 if s > 0 else 16, out=5),
        )

    # --- Grab (30f, impact=12 -> Blender f13, lunge=12..22 -> Blender 13..23) ---
    grab_antic = P(
        Root=((2, 0, 0), (0, 0.04, -0.14)),
        Spine=(14, 0, 0), Chest=(10, 0, 0), Head=(-14, 0, 0),
        **arms(-14, 8, -42), **legs(-16, 26, -12, 22, out=6),
    )
    grab_midcoil = P(
        Root=((-2, 0, 0), (0, 0.08, -0.24)),
        Spine=(14, 0, 0), Chest=(6, 0, 0), Head=(-14, 0, 0),
        **arms(18, 44, -44), **legs(-26, 38, 10, 28, out=7),
    )
    grab_coil = P(
        Root=((0, 0, 0), (0, 0.14, -0.34)),
        Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-18, 0, 0),
        **arms(36, 66, -42), **legs(-36, 48, 20, 36, out=8),
    )
    grab_drive = P(
        Root=((6, 0, 0), (0, -0.28, -0.28)),
        Spine=(26, 0, 0), Chest=(16, 0, 0), Head=(-24, 0, 0),
        **arms(-48, 38, -28), **legs(-48, 38, 28, 26, out=7),
    )
    grab_reach = P(
        Root=((4, 0, 0), (0, -0.54, -0.18)),
        Spine=(30, 0, 0), Chest=(16, 0, 0), Head=(-26, 0, 0),
        **arms(-86, 24, -18), **legs(-54, 28, 34, 20, out=6),
    )
    grab_clamp = P(
        Root=((2, 0, 0), (0, -0.46, -0.26)),
        Spine=(26, 0, 0), Chest=(14, 0, 0), Head=(-22, 0, 0),
        **arms(-74, -14, -84, yl=16, yr=-16), **legs(-48, 38, 28, 30, out=7),
    )
    grab_settle = P(
        Root=((0, 0, 0), (0, -0.36, -0.20)),
        Spine=(22, 0, 0), Chest=(12, 0, 0), Head=(-18, 0, 0),
        **arms(-66, -10, -76, yl=12, yr=-12), **legs(-40, 34, 20, 26, out=6),
    )

    # --- Hold (32f cyclic, grinding crushing bear-hug) ---
    def squeeze(k, twist):
        return P(
            Root=((2 * k, twist * 4, twist * 3), (0, -0.22, -0.06 - 0.08 * k)),
            Spine=(16 + 4 * k, twist * 10, twist * 4),
            Chest=(8 + 10 * k, twist * 8, twist * 3),
            Head=(-12 - 10 * k, -twist * 10, -twist * 4),
            **arms(-64 - 8 * k, -12 - 8 * k, -94 - 16 * k, yl=14, yr=-14),
            **legs(-22 - 4 * k, 28 + 6 * k, -22 - 4 * k, 28 + 6 * k, out=7),
        )

    # --- Rush_Windup (22f exact: from=0..21 -> Blender 1..22) ---
    rush_rise = P(
        Root=((-4, -6, 0), (0, 0.02, 0.04)),
        Spine=(4, -8, 0), Chest=(2, -10, 0), Head=(-6, 8, 0),
        **arms(10, 22, -34, pr=-18, or_=26, fr=-44),
        **legs(-12, 18, -4, 14, out=6),
    )
    rush_drop = P(
        Root=((6, -8, 4), (0, 0.08, -0.44)),
        Spine=(32, -16, 4), Chest=(18, -22, 4), Head=(-30, 18, -4),
        **arms(34, 24, -54, pr=-38, or_=34, fr=-70),
        **legs(-46, 56, 28, 32, out=8),
    )

    def rush_scrape(s, depth=0.0):
        return P(
            Root=((6 + depth, -8 + s * 2, 4 + s * 3), (0, 0.08 + depth * 0.02, -0.44 - depth * 0.04)),
            Spine=(32 + depth * 2, -16 - s * 3, 4), Chest=(18 + depth, -22 - s * 2, 4),
            Head=(-30, 18 + s * 4, -4),
            **arms(34 + s * 6, 24, -54, pr=-38 - depth * 2, or_=34, fr=-72),
            **legs(-46, 56, 28 + s * 14, 30 + (22 if s > 0 else 4), out=8),
        )

    rush_launch = P(
        Root=((8, -10, 4), (0, -0.02, -0.48)),
        Spine=(36, -18, 4), Chest=(20, -24, 4), Head=(-32, 20, -4),
        **arms(38, 26, -58, pr=-42, or_=36, fr=-76),
        **legs(-50, 60, 34, 34, out=8),
    )

    # --- Rush (16f cyclic: powerful 2-stride bull-ram charge; clock=0.1 -> Blender f4) ---
    def rush_stride(s, airborne=False):
        z = -0.10 if airborne else -0.28
        return P(
            Root=((8 if not airborne else 5, -10 + s * 4, s * 5), (s * 0.08, -0.06, z)),
            Spine=(36, -14 - s * 4, s * 3), Chest=(16, -18 - s * 4, s * 2),
            Head=(-32, 16, -s * 2),
            **arms(34 if s > 0 else -18, 22, -48 if s > 0 else -34,
                   pr=-40, or_=32, fr=-70),
            **legs(-52 * s if not airborne else -36 * s,
                   18 if s > 0 else 76,
                   52 * s if not airborne else 36 * s,
                   76 if s > 0 else 18, out=7),
        )

    # --- Stomp_Coloso (36f: windup 0..16 -> Blender 1..17, strike 16..36 -> Blender 17..37) ---
    stomp_dip = P(
        Root=((4, 0, 0), (0, 0.02, -0.22)),
        Spine=(18, 0, 0), Chest=(12, 0, 0), Head=(-16, 0, 0),
        **arms(-10, 20, -34), **legs(-24, 38, -24, 38, out=7),
    )
    stomp_lift = P(
        Root=((-8, 4, -6), (0.14, 0.04, 0.08)),
        Spine=(-8, 6, -6), Chest=(-10, 8, -4), Head=(4, -6, 4),
        **arms(-62, 52, -32, pr=-74, or_=58, fr=-36),
        **legs(-10, 18, -74, 84, out=7),
    )
    stomp_peak = P(
        Root=((-12, 8, -10), (0.18, 0.06, 0.14)),
        Spine=(-14, 10, -8), Chest=(-16, 10, -6), Head=(8, -10, 6),
        **arms(-88, 64, -26, pr=-102, or_=68, fr=-30),
        **legs(-8, 16, -92, 96, out=8),
    )
    stomp_drop = P(
        Root=((8, -4, 4), (0.04, -0.04, -0.18)),
        Spine=(16, -4, 2), Chest=(12, -4, 2), Head=(-14, 4, -2),
        **arms(-24, 46, -24, pr=-26, or_=48, fr=-26),
        **legs(-24, 34, -36, 36, out=7),
    )
    stomp_impact = P(
        Root=((10, -6, 6), (-0.06, -0.10, -0.42)),
        Spine=(30, -8, 4), Chest=(22, -6, 4), Head=(-26, 8, -4),
        **arms(24, 58, -32, pr=28, or_=62, fr=-36),
        **legs(-38, 56, -44, 54, out=9),
    )
    stomp_rebound = P(
        Root=((6, -4, 3), (-0.04, -0.06, -0.30)),
        Spine=(24, -4, 2), Chest=(16, -4, 2), Head=(-20, 4, -2),
        **arms(14, 44, -38, pr=16, or_=46, fr=-40),
        **legs(-30, 46, -34, 46, out=8),
    )

    # --- Hitstun (18f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-4, 4, -2), (0, 0.18, -0.06)),
        Spine=(-10, 6, -3), Chest=(-12, 8, -4), Head=(-14, -6, 4),
        **arms(14, 24, -28, pr=18, or_=28, fr=-32), **legs(4, 12, 2, 10, out=6),
    )
    hit_peak = P(
        Root=((-6, 6, -4), (0.04, 0.30, -0.12)),
        Spine=(-16, 10, -5), Chest=(-18, 12, -6), Head=(-22, -10, 6),
        **arms(22, 34, -36, pr=26, or_=38, fr=-40), **legs(8, 18, -6, 16, out=7),
    )
    hit_catch = P(
        Root=((4, 2, 2), (0, 0.14, -0.16)),
        Spine=(14, 2, 2), Chest=(10, 2, 2), Head=(-12, -2, -2),
        **arms(-6, 22, -32), **legs(-16, 28, -12, 24, out=6),
    )

    # --- Death_Coloso (44f: 5-stage titan collapse, Root z = -1.72) ---
    d_shock = P(
        Root=((-4, -6, 2), (0, 0.16, -0.10)),
        Spine=(-12, -6, 4), Chest=(-14, -8, 4), Head=(-18, 8, -4),
        **arms(18, 32, -22, pr=22, or_=36, fr=-26), **legs(4, 14, -4, 14, out=6),
    )
    d_kneel = P(
        Root=((8, -4, 2), (0, 0.08, -0.96)),
        Spine=(32, -4, 2), Chest=(18, -4, 2), Head=(14, 6, -4),
        **arms(-22, 24, -34, pr=-18, or_=28, fr=-28),
        **legs(-82, 114, -76, 108, out=8),
    )
    d_teeter = P(
        Root=((28, -4, 4), (0, -0.34, -1.16)),
        Spine=(24, -2, 2), Chest=(14, -2, 2), Head=(10, 8, -4),
        **arms(-78, 34, -22, pr=-70, or_=38, fr=-20),
        **legs(-62, 84, -56, 78, out=8),
    )
    d_prone = P(
        Root=((76, -4, 2), (0, -1.42, -1.74)),
        Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-28, 12, 0),
        **arms(-152, 42, -12, pr=-146, or_=46, fr=-10),
        **legs(-10, 18, -6, 12, out=6),
    )
    d_settle = P(
        Root=((74, -4, 0), (0, -1.40, -1.72)),
        Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-30, 10, 0),
        **arms(-148, 38, -14, pr=-144, or_=42, fr=-12),
        **legs(-8, 16, -6, 10, out=6),
    )

    return [
        {
            "name": "Idle_Coloso",
            "cyclic": True,
            "keys": [(1, idle_1), (16, idle_16), (31, idle_31), (46, idle_46), (61, idle_1)],
            "overrides": {
                "Head": [(1, (-11, 0, 0)), (19, (-9, -10, 2)), (34, (-16, 2, 0)), (49, (-10, 10, -2)), (61, (-11, 0, 0))],
            },
        },
        {
            "name": "Walk_Coloso",
            "cyclic": True,
            "keys": [
                (1, walk_contact(1)), (5, walk_down(1)), (9, walk_passing(1)), (13, walk_up(1)),
                (17, walk_contact(-1)), (21, walk_down(-1)), (25, walk_passing(-1)), (29, walk_up(-1)),
                (33, walk_contact(1)),
            ],
            "overrides": {
                "Head": [
                    (1, (-11, 4, 1)), (7, (-16, 5, 3)), (15, (-9, -3, -1)),
                    (23, (-16, -5, -3)), (31, (-9, 3, 1)), (33, (-11, 4, 1)),
                ],
            },
        },
        {
            "name": "Grab",
            "keys": [
                (1, guard), (5, grab_antic), (9, grab_midcoil), (13, grab_coil),
                (16, grab_drive), (19, grab_reach), (23, grab_clamp), (27, grab_settle), (31, guard),
            ],
        },
        {
            "name": "Hold",
            "cyclic": True,
            "keys": [
                (1, squeeze(0.1, -0.6)), (9, squeeze(1.0, 0.8)),
                (17, squeeze(0.25, 0.5)), (25, squeeze(0.95, -0.8)), (33, squeeze(0.1, -0.6)),
            ],
        },
        {
            "name": "Rush_Windup",
            "keys": [
                (1, guard), (5, rush_rise), (10, rush_drop),
                (13, rush_scrape(1, 0.0)), (16, rush_scrape(-1, 0.5)),
                (19, rush_scrape(1, 1.0)), (22, rush_launch),
            ],
        },
        {
            "name": "Rush",
            "cyclic": True,
            "keys": [
                (1, rush_stride(1, False)), (5, rush_stride(1, True)),
                (9, rush_stride(-1, False)), (13, rush_stride(-1, True)),
                (17, rush_stride(1, False)),
            ],
        },
        {
            "name": "Stomp_Coloso",
            "keys": [
                (1, guard), (5, stomp_dip), (11, stomp_lift), (17, stomp_peak),
                (20, stomp_drop), (22, stomp_impact), (27, stomp_rebound), (32, stomp_dip), (37, guard),
            ],
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (15, guard), (19, guard)],
            "overrides": {
                "Head": [(1, (-11, 0, 0)), (4, (-16, -8, 4)), (7, (-24, -12, 8)), (12, (-12, 2, -2)), (19, (-11, 0, 0))],
            },
        },
        {
            "name": "Death_Coloso",
            "keys": [
                (1, guard), (7, d_shock), (15, d_kneel), (21, d_teeter),
                (29, d_prone), (34, d_settle), (45, d_settle),
            ],
        },
    ]


# =============================================================================
# 2. CARCELERO DE CADENAS (`EnemyGothicJailer_Detailed.blend`, SCALE = 1.32, 14 bones)
# =============================================================================

def jailer_specs():
    bones = [
        "Root", "Spine", "Chest", "Head",
        "UpperArm_L", "Forearm_L", "Shackle_L",
        "UpperArm_R", "Forearm_R", "HookChain",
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
            "Thigh_L": (tl, 0, -6), "Shin_L": (sl, 0, 0),
            "Thigh_R": (tr, 0, 6), "Shin_R": (sr, 0, 0),
        }

    guard = P(
        Root=((0, 0, 0), (0, 0, -0.14)),
        Spine=(14, 0, 0), Chest=(8, 0, 0), Head=(-12, 0, 0),
        UpperArm_R=(-14, 0, 20), Forearm_R=(-34, 0, 0), HookChain=(12, 0, -4),
        UpperArm_L=(-8, 0, -18), Forearm_L=(-26, 0, 0), Shackle_L=(8, 0, 4),
        **legs(-14, 24, -10, 20),
    )

    # --- Idle_Jailer (56f cyclic: hunched iron breathing + delayed chain/shackle sway) ---
    idle_15 = P(
        Root=((0, 4, -2), (0.04, 0, -0.11)),
        Spine=(12, 4, -2), Chest=(7, 4, -2), Head=(-10, -10, 2),
        UpperArm_R=(-18, 0, 22), Forearm_R=(-38, 0, 0), HookChain=(14, 0, -6),
        UpperArm_L=(-6, 0, -16), Forearm_L=(-24, 0, 0), Shackle_L=(6, 0, 2),
        **legs(-12, 20, -13, 23),
    )
    idle_29 = P(
        Root=((2, 0, 0), (0, 0.02, -0.22)),
        Spine=(19, 0, 0), Chest=(11, 0, 0), Head=(-15, 4, 0),
        UpperArm_R=(-20, 0, 24), Forearm_R=(-42, 0, 0), HookChain=(20, 0, -10),
        UpperArm_L=(-14, 0, -22), Forearm_L=(-34, 0, 0), Shackle_L=(16, 0, 10),
        **legs(-19, 32, -16, 28),
    )
    idle_43 = P(
        Root=((0, -4, 2), (-0.04, 0, -0.12)),
        Spine=(13, -4, 2), Chest=(8, -4, 2), Head=(-11, 10, -2),
        UpperArm_R=(-12, 0, 18), Forearm_R=(-32, 0, 0), HookChain=(10, 0, -2),
        UpperArm_L=(-12, 0, -20), Forearm_L=(-30, 0, 0), Shackle_L=(12, 0, 8),
        **legs(-15, 25, -10, 18),
    )

    # --- Walk_Jailer (32f cyclic, true 8-phase heavy iron-boot stalk) ---
    def walk_contact(s):
        return P(
            Root=((2, s * 7, s * 4), (s * 0.07, 0, -0.18)),
            Spine=(17, -s * 7, -s * 3), Chest=(10, -s * 6, -s * 2), Head=(-15, s * 6, s * 2),
            UpperArm_R=(-14 + s * 22, 0, 22), Forearm_R=(-32 - (6 if s < 0 else 0), 0, 0),
            UpperArm_L=(-10 - s * 22, 0, -20), Forearm_L=(-26 - (6 if s > 0 else 0), 0, 0),
            **legs(-28 if s > 0 else 24, 14 if s > 0 else 32,
                   24 if s > 0 else -28, 32 if s > 0 else 14),
        )

    def walk_down(s):
        return P(
            Root=((4, s * 6, s * 6), (s * 0.11, 0, -0.28)),
            Spine=(21, -s * 6, -s * 4), Chest=(12, -s * 5, -s * 3), Head=(-18, s * 4, s * 3),
            UpperArm_R=(-14 + s * 28, 0, 24), Forearm_R=(-36, 0, 0),
            UpperArm_L=(-10 - s * 28, 0, -22), Forearm_L=(-30, 0, 0),
            **legs(-26 if s > 0 else 20, 36 if s > 0 else 48,
                   20 if s > 0 else -26, 48 if s > 0 else 36),
        )

    def walk_passing(s):
        return P(
            Root=((1, 0, s * 3), (s * 0.07, 0, -0.08)),
            Spine=(15, 0, -s * 2), Chest=(9, 0, -s * 1), Head=(-13, 0, s * 1),
            UpperArm_R=(-14 + s * 4, 0, 20), Forearm_R=(-34, 0, 0),
            UpperArm_L=(-10 - s * 4, 0, -18), Forearm_L=(-28, 0, 0),
            **legs(-8 if s > 0 else -32, 16 if s > 0 else 64,
                   -32 if s > 0 else -8, 64 if s > 0 else 16),
        )

    def walk_up(s):
        return P(
            Root=((0, -s * 4, -s * 2), (-s * 0.03, 0, -0.02)),
            Spine=(14, s * 4, s * 2), Chest=(8, s * 4, s * 1), Head=(-12, -s * 3, -s * 1),
            UpperArm_R=(-14 - s * 12, 0, 20), Forearm_R=(-32, 0, 0),
            UpperArm_L=(-10 + s * 12, 0, -18), Forearm_L=(-26, 0, 0),
            **legs(14 if s > 0 else -34, 20 if s > 0 else 40,
                   -34 if s > 0 else 14, 40 if s > 0 else 20),
        )

    # --- ChainCast_Jailer (36f exact: windup 0..9 -> Blender 1..10, strike 9..35 -> Blender 10..36) ---
    cast_antic = P(
        Root=((2, -10, -2), (0, 0.04, -0.20)),
        Spine=(18, -8, -2), Chest=(10, -8, -2), Head=(-14, 12, 2),
        UpperArm_R=(10, 0, 30), Forearm_R=(-42, 0, 0),
        UpperArm_L=(-20, 0, -22), Forearm_L=(-28, 0, 0),
        **legs(-18, 30, -12, 22),
    )
    cast_coil_mid = P(
        Root=((-2, -20, -4), (0, 0.12, -0.24)),
        Spine=(14, -16, -4), Chest=(8, -14, -3), Head=(-10, 22, 3),
        UpperArm_R=(36, 0, 42), Forearm_R=(-48, 0, 0),
        UpperArm_L=(-30, 0, -26), Forearm_L=(-26, 0, 0),
        **legs(-22, 36, -14, 26),
    )
    cast_peak_wind = P(
        Root=((-4, -26, -6), (0, 0.18, -0.28)),
        Spine=(14, -22, -6), Chest=(8, -18, -4), Head=(-10, 32, 4),
        UpperArm_R=(54, 0, 50), Forearm_R=(-52, 0, 0),
        UpperArm_L=(-36, 0, -28), Forearm_L=(-24, 0, 0),
        **legs(-26, 40, -10, 22),
    )
    cast_whip = P(
        Root=((4, 12, 4), (0, -0.10, -0.22)),
        Spine=(20, 14, 4), Chest=(12, 12, 3), Head=(-16, -14, -3),
        UpperArm_R=(-34, 0, 26), Forearm_R=(-26, 0, 0),
        UpperArm_L=(6, 0, -32), Forearm_L=(-24, 0, 0),
        **legs(-30, 42, 6, 20),
    )
    cast_throw = P(
        Root=((6, 28, 6), (0, -0.28, -0.18)),
        Spine=(24, 24, 6), Chest=(14, 22, 4), Head=(-20, -26, -4),
        UpperArm_R=(-98, 0, 12), Forearm_R=(-4, 0, 0),
        UpperArm_L=(32, 0, -36), Forearm_L=(-18, 0, 0),
        **legs(-34, 46, 18, 16),
    )
    cast_taut = P(
        Root=((4, 22, 4), (0, -0.20, -0.24)),
        Spine=(20, 18, 4), Chest=(12, 16, 2), Head=(-16, -20, -2),
        UpperArm_R=(-86, 0, 16), Forearm_R=(-18, 0, 0),
        UpperArm_L=(-12, 0, -26), Forearm_L=(-32, 0, 0),
        **legs(-32, 46, 10, 22),
    )
    cast_yank = P(
        Root=((-6, -20, -4), (0, 0.32, -0.30)),
        Spine=(-12, -16, -4), Chest=(-12, -14, -3), Head=(6, 18, 3),
        UpperArm_R=(-14, 0, 36), Forearm_R=(-94, 0, 0),
        UpperArm_L=(-50, 0, -26), Forearm_L=(-64, 0, 0),
        **legs(-20, 38, -28, 46),
    )
    cast_follow = P(
        Root=((2, -6, 0), (0, 0.12, -0.20)),
        Spine=(10, -6, 0), Chest=(6, -4, 0), Head=(-8, 6, 0),
        UpperArm_R=(-22, 0, 24), Forearm_R=(-46, 0, 0),
        UpperArm_L=(-20, 0, -20), Forearm_L=(-36, 0, 0),
        **legs(-18, 30, -18, 30),
    )

    # --- Hitstun (16f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-4, 4, -2), (0, 0.16, -0.10)),
        Spine=(-10, 6, -3), Chest=(-12, 8, -3), Head=(-14, -6, 4),
        UpperArm_R=(14, 0, 30), Forearm_R=(-24, 0, 0),
        UpperArm_L=(14, 0, -30), Forearm_L=(-24, 0, 0),
        **legs(-4, 14, -6, 16),
    )
    hit_peak = P(
        Root=((-6, 6, -4), (0.04, 0.28, -0.14)),
        Spine=(-16, 10, -5), Chest=(-18, 12, -5), Head=(-22, -10, 6),
        UpperArm_R=(24, 0, 40), Forearm_R=(-18, 0, 0),
        UpperArm_L=(22, 0, -40), Forearm_L=(-18, 0, 0),
        **legs(4, 12, 4, 12),
    )
    hit_catch = P(
        Root=((4, 2, 2), (0, 0.10, -0.22)),
        Spine=(18, 2, 2), Chest=(10, 2, 2), Head=(-14, -2, -2),
        UpperArm_R=(-18, 0, 24), Forearm_R=(-38, 0, 0),
        UpperArm_L=(-14, 0, -22), Forearm_L=(-32, 0, 0),
        **legs(-20, 34, -14, 26),
    )

    # --- Death_Jailer (38f: heavy iron collapse, Root z = -1.78) ---
    d_shock = P(
        Root=((-6, -6, 2), (0, 0.18, -0.14)),
        Spine=(-14, -6, 4), Chest=(-16, -8, 4), Head=(-20, 10, -4),
        UpperArm_R=(22, 0, 38), Forearm_R=(-20, 0, 0), HookChain=(30, 0, -14),
        UpperArm_L=(20, 0, -38), Forearm_L=(-18, 0, 0), Shackle_L=(26, 0, 14),
        **legs(-4, 16, -8, 18),
    )
    d_kneel = P(
        Root=((12, -4, 4), (0, 0.04, -0.88)),
        Spine=(30, -4, 3), Chest=(18, -4, 2), Head=(12, 8, -4),
        UpperArm_R=(-36, 0, 28), Forearm_R=(-26, 0, 0), HookChain=(24, 0, -8),
        UpperArm_L=(-30, 0, -26), Forearm_L=(-24, 0, 0), Shackle_L=(20, 0, 8),
        **legs(-76, 108, -68, 100),
    )
    d_crash = P(
        Root=((84, 0, 6), (0, -1.30, -1.80)),
        Spine=(10, 0, 0), Chest=(6, 0, 0), Head=(-20, 14, 0),
        UpperArm_R=(-156, 0, 34), Forearm_R=(-12, 0, 0), HookChain=(24, 0, -10),
        UpperArm_L=(-150, 0, -34), Forearm_L=(-10, 0, 0), Shackle_L=(18, 0, 10),
        **legs(-10, 18, -6, 12),
    )
    d_rest = P(
        Root=((82, 0, 6), (0, -1.28, -1.78)),
        Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-20, 14, 0),
        UpperArm_R=(-154, 0, 32), Forearm_R=(-14, 0, 0), HookChain=(18, 0, 0),
        UpperArm_L=(-148, 0, -32), Forearm_L=(-12, 0, 0), Shackle_L=(12, 0, 0),
        **legs(-10, 18, -6, 12),
    )

    return [
        {
            "name": "Idle_Jailer",
            "cyclic": True,
            "keys": [(1, guard), (15, idle_15), (29, idle_29), (43, idle_43), (57, guard)],
            "overrides": {
                # Staggered metallic pendulum lag on HookChain & Shackle_L
                "HookChain": [(1, (12, 0, -4)), (18, (16, 0, -10)), (32, (22, 0, -14)), (46, (8, 0, 2)), (57, (12, 0, -4))],
                "Shackle_L": [(1, (8, 0, 4)), (18, (4, 0, -2)), (32, (18, 0, 12)), (46, (14, 0, 8)), (57, (8, 0, 4))],
                "Head": [(1, (-12, 0, 0)), (18, (-10, -12, 2)), (32, (-16, 4, 0)), (46, (-11, 12, -2)), (57, (-12, 0, 0))],
            },
        },
        {
            "name": "Walk_Jailer",
            "cyclic": True,
            "keys": [
                (1, walk_contact(1)), (5, walk_down(1)), (9, walk_passing(1)), (13, walk_up(1)),
                (17, walk_contact(-1)), (21, walk_down(-1)), (25, walk_passing(-1)), (29, walk_up(-1)),
                (33, walk_contact(1)),
            ],
            "overrides": {
                # Chains whip with a 2-frame inertia delay behind forearm swing
                "HookChain": [
                    (1, (10, 0, -6)), (7, (24, 0, -18)), (15, (14, 0, 4)),
                    (23, (4, 0, 16)), (31, (16, 0, -10)), (33, (10, 0, -6)),
                ],
                "Shackle_L": [
                    (1, (8, 0, 6)), (7, (4, 0, -14)), (15, (14, 0, -4)),
                    (23, (22, 0, 18)), (31, (12, 0, 10)), (33, (8, 0, 6)),
                ],
                "Head": [
                    (1, (-14, 5, 1)), (7, (-19, 6, 3)), (15, (-12, -3, -1)),
                    (23, (-19, -6, -3)), (31, (-12, 3, 1)), (33, (-14, 5, 1)),
                ],
            },
        },
        {
            "name": "ChainCast_Jailer",
            "keys": [
                (1, guard), (4, cast_antic), (7, cast_coil_mid), (10, cast_peak_wind),
                (13, cast_whip), (16, cast_throw), (19, cast_taut),
                (24, cast_yank), (29, cast_follow), (36, guard),
            ],
            "overrides": {
                # Hook trails back on coil, whips dead straight on throw, jerks hard on yank, swings ahead on recovery
                "HookChain": [
                    (1, (12, 0, -4)), (5, (24, 0, -16)), (10, (48, 0, -36)),
                    (13, (28, 0, -24)), (16, (-54, 0, 14)), (20, (-40, 0, 8)),
                    (25, (-12, 0, -26)), (30, (24, 0, 12)), (36, (12, 0, -4)),
                ],
                "Shackle_L": [
                    (1, (8, 0, 4)), (5, (14, 0, 10)), (11, (18, 0, -8)),
                    (17, (32, 0, 22)), (25, (24, 0, -12)), (31, (14, 0, 8)), (36, (8, 0, 4)),
                ],
            },
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (14, guard), (17, guard)],
            "overrides": {
                "HookChain": [(1, (12, 0, -4)), (4, (28, 0, -18)), (7, (36, 0, -24)), (12, (6, 0, 10)), (17, (12, 0, -4))],
                "Shackle_L": [(1, (8, 0, 4)), (4, (24, 0, 16)), (7, (32, 0, 22)), (12, (4, 0, -8)), (17, (8, 0, 4))],
            },
        },
        {
            "name": "Death_Jailer",
            "keys": [(1, guard), (7, d_shock), (14, d_kneel), (23, d_crash), (28, d_rest), (39, d_rest)],
        },
    ]


# =============================================================================
# 3. CABALLERO DE LA VENTISCA (`EnemyGothicFrostKnight_Detailed.blend`, SCALE = 1.46, 13 bones)
# =============================================================================

def frost_knight_specs():
    bones = [
        "Root", "Spine", "Chest", "Head",
        "UpperArm_L", "Forearm_L", "UpperArm_R", "Forearm_R", "Mortar",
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
            "Thigh_L": (tl, 0, -6), "Shin_L": (sl, 0, 0),
            "Thigh_R": (tr, 0, 6), "Shin_R": (sr, 0, 0),
        }

    carry = dict(
        UpperArm_R=(-24, 0, 14), Forearm_R=(-34, 0, 0), Mortar=(0, 0, 14),
        UpperArm_L=(-36, 0, -18), Forearm_L=(-48, 0, 0),
    )
    guard = P(
        Root=((0, 0, 0), (0, 0, -0.04)),
        Spine=(8, 0, 0), Chest=(6, 0, 0), Head=(-6, 0, 0),
        **carry, **legs(-10, 16, -10, 16),
    )

    # --- Idle_FrostKnight (56f cyclic: cold fortress breathing + subtle mortar heft) ---
    idle_15 = P(
        Root=((0, 3, -1), (0.03, 0, -0.02)),
        Spine=(7, 4, -2), Chest=(5, 4, -1), Head=(-5, -8, 1),
        UpperArm_R=(-26, 0, 15), Forearm_R=(-36, 0, 0),
        UpperArm_L=(-38, 0, -19), Forearm_L=(-50, 0, 0),
        **legs(-9, 14, -11, 18),
    )
    idle_29 = P(
        Root=((1, 0, 0), (0, 0.02, -0.10)),
        Spine=(11, 0, 0), Chest=(9, 0, 0), Head=(-9, 2, 0),
        UpperArm_R=(-29, 0, 17), Forearm_R=(-40, 0, 0),
        UpperArm_L=(-41, 0, -21), Forearm_L=(-54, 0, 0),
        **legs(-14, 22, -14, 22),
    )
    idle_43 = P(
        Root=((0, -3, 1), (-0.03, 0, -0.02)),
        Spine=(7, -4, 2), Chest=(5, -4, 1), Head=(-5, 8, -1),
        UpperArm_R=(-22, 0, 13), Forearm_R=(-32, 0, 0),
        UpperArm_L=(-34, 0, -17), Forearm_L=(-46, 0, 0),
        **legs(-11, 18, -9, 14),
    )

    # --- Walk_FrostKnight (32f cyclic, true 8-phase heavy armored glacier march) ---
    def walk_contact(s):
        return P(
            Root=((2, s * 6, s * 3), (s * 0.07, 0, -0.10)),
            Spine=(10, -s * 6, -s * 3), Chest=(8, -s * 5, -s * 2), Head=(-8, s * 4, s * 2),
            UpperArm_R=(-24 + s * 6, 0, 15), Forearm_R=(-34, 0, 0),
            UpperArm_L=(-36 - s * 5, 0, -18), Forearm_L=(-48, 0, 0),
            **legs(-26 if s > 0 else 24, 12 if s > 0 else 30,
                   24 if s > 0 else -26, 30 if s > 0 else 12),
        )

    def walk_down(s):
        return P(
            Root=((4, s * 5, s * 5), (s * 0.10, 0, -0.20)),
            Spine=(13, -s * 5, -s * 4), Chest=(10, -s * 4, -s * 3), Head=(-11, s * 3, s * 3),
            UpperArm_R=(-26 + s * 8, 0, 16), Forearm_R=(-37, 0, 0),
            UpperArm_L=(-38 - s * 7, 0, -20), Forearm_L=(-51, 0, 0),
            **legs(-24 if s > 0 else 20, 34 if s > 0 else 44,
                   20 if s > 0 else -24, 44 if s > 0 else 34),
        )

    def walk_passing(s):
        return P(
            Root=((1, 0, s * 2), (s * 0.06, 0, -0.02)),
            Spine=(9, 0, -s * 2), Chest=(7, 0, -s * 1), Head=(-7, 0, s * 1),
            UpperArm_R=(-23, 0, 14), Forearm_R=(-33, 0, 0),
            UpperArm_L=(-35, 0, -18), Forearm_L=(-47, 0, 0),
            **legs(-6 if s > 0 else -30, 14 if s > 0 else 58,
                   -30 if s > 0 else -6, 58 if s > 0 else 14),
        )

    def walk_up(s):
        return P(
            Root=((0, -s * 4, -s * 2), (-s * 0.02, 0, 0.04)),
            Spine=(8, s * 4, s * 2), Chest=(6, s * 3, s * 1), Head=(-6, -s * 3, -s * 1),
            UpperArm_R=(-22 - s * 4, 0, 14), Forearm_R=(-32, 0, 0),
            UpperArm_L=(-34 + s * 4, 0, -17), Forearm_L=(-46, 0, 0),
            **legs(14 if s > 0 else -32, 18 if s > 0 else 36,
                   -32 if s > 0 else 14, 36 if s > 0 else 18),
        )

    # --- Breath_FrostKnight (44f exact: windup 0..14 -> Blender 1..15, active 14..32 -> Blender 15..33) ---
    br_brace = P(
        Root=((2, -6, 0), (0, 0.04, -0.16)),
        Spine=(12, -6, 0), Chest=(8, -6, 0), Head=(-10, 6, 0),
        UpperArm_R=(-40, 0, 12), Forearm_R=(-38, 0, 0), Mortar=(2, 0, 22),
        UpperArm_L=(-50, 0, -14), Forearm_L=(-46, 0, 0),
        **legs(-18, 30, 6, 20),
    )
    br_coil_l = P(
        Root=((2, -14, -2), (0, 0.06, -0.22)),
        Spine=(14, -10, -2), Chest=(8, -10, -2), Head=(-12, 12, 2),
        UpperArm_R=(-54, 0, 10), Forearm_R=(-36, 0, 0), Mortar=(0, 0, 30),
        UpperArm_L=(-62, 0, -10), Forearm_L=(-42, 0, 0),
        **legs(-24, 38, 12, 26),
    )
    br_left = P(
        Root=((0, -18, -3), (0, 0.08, -0.24)),
        Spine=(14, -14, -3), Chest=(6, -12, -2), Head=(-12, 16, 2),
        UpperArm_R=(-62, 0, 10), Forearm_R=(-36, 0, 0), Mortar=(-2, 0, 34),
        UpperArm_L=(-70, 0, -8), Forearm_L=(-40, 0, 0),
        **legs(-26, 40, 14, 28),
    )
    br_center = P(
        Root=((-2, 0, 0), (0, 0.12, -0.26)),
        Spine=(12, 0, 0), Chest=(4, 0, 0), Head=(-10, 0, 0),
        UpperArm_R=(-60, 0, 10), Forearm_R=(-40, 0, 0), Mortar=(-4, 0, 26),
        UpperArm_L=(-68, 0, -8), Forearm_L=(-44, 0, 0),
        **legs(-26, 42, 14, 28),
    )
    br_right = P(
        Root=((0, 18, 3), (0, 0.08, -0.24)),
        Spine=(14, 14, 3), Chest=(6, 12, 2), Head=(-12, -16, -2),
        UpperArm_R=(-62, 0, 10), Forearm_R=(-36, 0, 0), Mortar=(-2, 0, 18),
        UpperArm_L=(-70, 0, -8), Forearm_L=(-40, 0, 0),
        **legs(-22, 36, 16, 30),
    )
    br_return_l = P(
        Root=((-2, -12, -2), (0, 0.10, -0.22)),
        Spine=(13, -10, -2), Chest=(5, -8, -2), Head=(-11, 12, 2),
        UpperArm_R=(-58, 0, 10), Forearm_R=(-38, 0, 0), Mortar=(-2, 0, 30),
        UpperArm_L=(-66, 0, -8), Forearm_L=(-42, 0, 0),
        **legs(-24, 38, 12, 26),
    )
    br_ease = P(
        Root=((0, -4, 0), (0, 0.04, -0.10)),
        Spine=(10, -4, 0), Chest=(7, -3, 0), Head=(-8, 4, 0),
        UpperArm_R=(-34, 0, 12), Forearm_R=(-36, 0, 0), Mortar=(0, 0, 18),
        UpperArm_L=(-44, 0, -15), Forearm_L=(-46, 0, 0),
        **legs(-14, 22, -6, 18),
    )

    # --- WallSlam_FrostKnight (38f exact: windup 0..16 -> Blender 1..17, strike 16..38 -> Blender 17..38) ---
    ws_dip = P(
        Root=((4, 0, 0), (0, 0.02, -0.22)),
        Spine=(18, 0, 0), Chest=(12, 0, 0), Head=(-12, 0, 0),
        UpperArm_R=(-16, 0, 16), Forearm_R=(-44, 0, 0), Mortar=(8, 0, 10),
        UpperArm_L=(-24, 0, -18), Forearm_L=(-52, 0, 0),
        **legs(-24, 38, -24, 38),
    )
    ws_hoist_mid = P(
        Root=((-4, 0, 0), (0, 0.04, 0.0)),
        Spine=(-4, 0, 0), Chest=(-6, 0, 0), Head=(-6, 0, 0),
        UpperArm_R=(-78, 0, 18), Forearm_R=(-30, 0, 0), Mortar=(-18, 0, 4),
        UpperArm_L=(-76, 0, -18), Forearm_L=(-30, 0, 0),
        **legs(-14, 22, -14, 22),
    )
    ws_peak = P(
        Root=((-8, 0, 0), (0, 0.08, 0.08)),
        Spine=(-14, 0, 0), Chest=(-16, 0, 0), Head=(-10, 0, 0),
        UpperArm_R=(-118, 0, 18), Forearm_R=(-22, 0, 0), Mortar=(-38, 0, 0),
        UpperArm_L=(-114, 0, -18), Forearm_L=(-22, 0, 0),
        **legs(-8, 16, -8, 16),
    )
    ws_drop = P(
        Root=((6, 0, 0), (0, -0.06, -0.18)),
        Spine=(14, 0, 0), Chest=(10, 0, 0), Head=(-12, 0, 0),
        UpperArm_R=(-58, 0, 14), Forearm_R=(-16, 0, 0), Mortar=(18, 0, 0),
        UpperArm_L=(-58, 0, -14), Forearm_L=(-16, 0, 0),
        **legs(-24, 36, -16, 28),
    )
    ws_slam = P(
        Root=((10, 0, 0), (0, -0.16, -0.40)),
        Spine=(28, 0, 0), Chest=(20, 0, 0), Head=(-20, 0, 0),
        UpperArm_R=(-24, 0, 12), Forearm_R=(-12, 0, 0), Mortar=(52, 0, 0),
        UpperArm_L=(-28, 0, -12), Forearm_L=(-14, 0, 0),
        **legs(-38, 58, -24, 44),
    )
    ws_rebound = P(
        Root=((6, 0, 0), (0, -0.12, -0.32)),
        Spine=(22, 0, 0), Chest=(14, 0, 0), Head=(-16, 0, 0),
        UpperArm_R=(-30, 0, 14), Forearm_R=(-22, 0, 0), Mortar=(38, 0, 4),
        UpperArm_L=(-34, 0, -14), Forearm_L=(-26, 0, 0),
        **legs(-30, 48, -20, 36),
    )
    ws_heave = P(
        Root=((2, 0, 0), (0, -0.04, -0.14)),
        Spine=(12, 0, 0), Chest=(8, 0, 0), Head=(-10, 0, 0),
        UpperArm_R=(-28, 0, 14), Forearm_R=(-34, 0, 0), Mortar=(14, 0, 10),
        UpperArm_L=(-36, 0, -16), Forearm_L=(-46, 0, 0),
        **legs(-18, 28, -14, 24),
    )

    # --- Nova_FrostKnight (28f exact: windup 0..12 -> Blender 1..13, strike 12..28 -> Blender 13..28) ---
    nv_tuck = P(
        Root=((4, 0, 0), (0, 0, -0.18)),
        Spine=(18, 0, 0), Chest=(14, 0, 0), Head=(4, 0, 0),
        UpperArm_R=(-14, 0, 26), Forearm_R=(-44, 0, 0), Mortar=(6, 0, 6),
        UpperArm_L=(-18, 0, -26), Forearm_L=(-48, 0, 0),
        **legs(-20, 34, -20, 34),
    )
    nv_hunch = P(
        Root=((8, 0, 0), (0, 0, -0.30)),
        Spine=(28, 0, 0), Chest=(20, 0, 0), Head=(10, 0, 0),
        UpperArm_R=(-10, 0, 36), Forearm_R=(-50, 0, 0), Mortar=(10, 0, 2),
        UpperArm_L=(-10, 0, -36), Forearm_L=(-50, 0, 0),
        **legs(-26, 44, -26, 44),
    )
    nv_peak_charge = P(
        Root=((10, 0, 0), (0, 0, -0.38)),
        Spine=(34, 0, 0), Chest=(24, 0, 0), Head=(14, 0, 0),
        UpperArm_R=(-8, 0, 42), Forearm_R=(-54, 0, 0), Mortar=(12, 0, 0),
        UpperArm_L=(-8, 0, -42), Forearm_L=(-54, 0, 0),
        **legs(-32, 52, -32, 52),
    )
    nv_burst = P(
        Root=((-10, 0, 0), (0, 0, 0.10)),
        Spine=(-18, 0, 0), Chest=(-20, 0, 0), Head=(-22, 0, 0),
        UpperArm_R=(-24, 0, 68), Forearm_R=(-14, 0, 0), Mortar=(-4, 0, 22),
        UpperArm_L=(-24, 0, -68), Forearm_L=(-14, 0, 0),
        **legs(-10, 14, -10, 14),
    )
    nv_linger = P(
        Root=((-6, 0, 0), (0, 0, 0.04)),
        Spine=(-10, 0, 0), Chest=(-12, 0, 0), Head=(-14, 0, 0),
        UpperArm_R=(-22, 0, 52), Forearm_R=(-22, 0, 0), Mortar=(0, 0, 18),
        UpperArm_L=(-26, 0, -52), Forearm_L=(-26, 0, 0),
        **legs(-14, 22, -14, 22),
    )
    nv_land = P(
        Root=((2, 0, 0), (0, 0, -0.14)),
        Spine=(12, 0, 0), Chest=(8, 0, 0), Head=(-8, 0, 0),
        UpperArm_R=(-26, 0, 20), Forearm_R=(-36, 0, 0), Mortar=(2, 0, 14),
        UpperArm_L=(-36, 0, -22), Forearm_L=(-48, 0, 0),
        **legs(-18, 28, -18, 28),
    )

    # --- Hitstun (18f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-4, 4, -2), (0, 0.16, -0.06)),
        Spine=(-10, 6, -3), Chest=(-12, 8, -3), Head=(-14, -6, 4),
        UpperArm_R=(8, 0, 24), Forearm_R=(-26, 0, 0),
        UpperArm_L=(6, 0, -24), Forearm_L=(-28, 0, 0),
        **legs(2, 12, 2, 12),
    )
    hit_peak = P(
        Root=((-6, 6, -4), (0.04, 0.26, -0.10)),
        Spine=(-16, 10, -5), Chest=(-18, 12, -5), Head=(-20, -10, 6),
        UpperArm_R=(16, 0, 32), Forearm_R=(-20, 0, 0),
        UpperArm_L=(14, 0, -32), Forearm_L=(-22, 0, 0),
        **legs(6, 14, 4, 12),
    )
    hit_catch = P(
        Root=((3, 2, 1), (0, 0.10, -0.16)),
        Spine=(14, 2, 2), Chest=(10, 2, 2), Head=(-10, -2, -2),
        UpperArm_R=(-26, 0, 18), Forearm_R=(-38, 0, 0),
        UpperArm_L=(-36, 0, -20), Forearm_L=(-50, 0, 0),
        **legs(-16, 26, -14, 24),
    )

    # --- Death_FrostKnight (40f: heavy reliquary-back collapse, Root z = -1.92) ---
    d_shock = P(
        Root=((-4, -4, 2), (0, 0.16, -0.08)),
        Spine=(-10, -4, 3), Chest=(-12, -6, 3), Head=(-16, 6, -3),
        UpperArm_R=(10, 0, 26), Forearm_R=(-22, 0, 0), Mortar=(8, 0, 8),
        UpperArm_L=(8, 0, -26), Forearm_L=(-22, 0, 0),
        **legs(2, 14, -4, 16),
    )
    d_sag = P(
        Root=((6, -4, 2), (0, 0.12, -0.80)),
        Spine=(26, -4, 2), Chest=(16, -4, 2), Head=(20, 6, -4),
        UpperArm_R=(8, 0, 26), Forearm_R=(-16, 0, 0), Mortar=(20, 0, 2),
        UpperArm_L=(8, 0, -26), Forearm_L=(-16, 0, 0),
        **legs(-64, 102, -58, 96),
    )
    d_tip = P(
        Root=((-32, -6, 0), (0, 0.68, -1.24)),
        Spine=(10, -2, 0), Chest=(6, -2, 0), Head=(8, -6, 0),
        UpperArm_R=(-14, 0, 38), Forearm_R=(-14, 0, 0), Mortar=(22, 0, 0),
        UpperArm_L=(-12, 0, -38), Forearm_L=(-14, 0, 0),
        **legs(-48, 66, -38, 56),
    )
    d_crash = P(
        Root=((-88, -6, 0), (0, 1.54, -1.94)),
        Spine=(-6, 0, 0), Chest=(-4, 0, 0), Head=(-12, -10, 0),
        UpperArm_R=(-38, 0, 50), Forearm_R=(-10, 0, 0), Mortar=(28, 0, 0),
        UpperArm_L=(-34, 0, -50), Forearm_L=(-10, 0, 0),
        **legs(-24, 26, -14, 16),
    )
    d_rest = P(
        Root=((-86, -6, 0), (0, 1.50, -1.92)),
        Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-10, -10, 0),
        UpperArm_R=(-36, 0, 48), Forearm_R=(-12, 0, 0), Mortar=(24, 0, 0),
        UpperArm_L=(-32, 0, -48), Forearm_L=(-12, 0, 0),
        **legs(-22, 24, -12, 14),
    )

    return [
        {
            "name": "Idle_FrostKnight",
            "cyclic": True,
            "keys": [(1, guard), (15, idle_15), (29, idle_29), (43, idle_43), (57, guard)],
            "overrides": {
                # Mortar settles with 2-frame heavy inertia lag behind arms
                "Mortar": [(1, (0, 0, 14)), (18, (2, 0, 12)), (32, (4, 0, 10)), (46, (-1, 0, 15)), (57, (0, 0, 14))],
                "Head": [(1, (-6, 0, 0)), (18, (-5, -10, 1)), (32, (-10, 2, 0)), (46, (-5, 10, -1)), (57, (-6, 0, 0))],
            },
        },
        {
            "name": "Walk_FrostKnight",
            "cyclic": True,
            "keys": [
                (1, walk_contact(1)), (5, walk_down(1)), (9, walk_passing(1)), (13, walk_up(1)),
                (17, walk_contact(-1)), (21, walk_down(-1)), (25, walk_passing(-1)), (29, walk_up(-1)),
                (33, walk_contact(1)),
            ],
            "overrides": {
                "Mortar": [
                    (1, (0, 0, 14)), (7, (5, 0, 10)), (15, (-2, 0, 16)),
                    (23, (5, 0, 18)), (31, (-2, 0, 12)), (33, (0, 0, 14)),
                ],
                "Head": [
                    (1, (-7, 3, 1)), (7, (-12, 4, 3)), (15, (-6, -2, -1)),
                    (23, (-12, -4, -3)), (31, (-6, 2, 1)), (33, (-7, 3, 1)),
                ],
            },
        },
        {
            "name": "Breath_FrostKnight",
            "keys": [
                (1, guard), (5, br_brace), (10, br_coil_l), (15, br_left),
                (21, br_center), (27, br_right), (33, br_return_l), (39, br_ease), (44, guard),
            ],
        },
        {
            "name": "WallSlam_FrostKnight",
            "keys": [
                (1, guard), (6, ws_dip), (12, ws_hoist_mid), (17, ws_peak),
                (20, ws_drop), (23, ws_slam), (27, ws_rebound), (32, ws_heave), (38, guard),
            ],
        },
        {
            "name": "Nova_FrostKnight",
            "keys": [
                (1, guard), (5, nv_tuck), (9, nv_hunch), (13, nv_peak_charge),
                (16, nv_burst), (20, nv_linger), (24, nv_land), (28, guard),
            ],
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (15, guard), (19, guard)],
            "overrides": {
                "Mortar": [(1, (0, 0, 14)), (4, (-8, 0, 18)), (7, (-14, 0, 22)), (12, (6, 0, 10)), (19, (0, 0, 14))],
            },
        },
        {
            "name": "Death_FrostKnight",
            "keys": [
                (1, guard), (7, d_shock), (14, d_sag), (21, d_tip),
                (28, d_crash), (33, d_rest), (41, d_rest),
            ],
        },
    ]


RIGS = [
    (
        "Coloso",
        "EnemyGothicColoso_Detailed.blend",
        1.54,
        "src/shared/features/enemies/gothic/ColosoClips.luau",
        coloso_specs,
    ),
    (
        "Jailer",
        "EnemyGothicJailer_Detailed.blend",
        1.32,
        "src/shared/features/enemies/gothic/JailerClips.luau",
        jailer_specs,
    ),
    (
        "FrostKnight",
        "EnemyGothicFrostKnight_Detailed.blend",
        1.46,
        "src/shared/features/enemies/gothic/FrostKnightClips.luau",
        frost_knight_specs,
    ),
]


def process_rig(rig_id: str, blend_name: str, scale: float, out_rel: str, spec_fn):
    blend_path = os.path.join(SCRIPT_DIR, blend_name)
    print(f"\n=== REANIMATING {rig_id} ({blend_name}) ===")
    bpy.ops.wm.open_mainfile(filepath=blend_path)
    arm_obj = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    clear_all_actions(arm_obj)
    specs = spec_fn()
    acts = bake_fluid_actions(arm_obj, specs, scale_factor=scale)
    print(f"  Baked {len(acts)} fluid actions on {arm_obj.name} (scale={scale})")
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

    for rig_id, blend_name, scale, out_rel, spec_fn in RIGS:
        if only and rig_id.lower() != only.lower():
            continue
        process_rig(rig_id, blend_name, scale, out_rel, spec_fn)


if __name__ == "__main__":
    main()
