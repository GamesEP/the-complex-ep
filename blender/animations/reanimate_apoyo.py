"""
Animation-only overhaul for the final 4 aerial & support/caster Gothic enemies
(`Gargoyle`, `Artillero`/Plague Alchemist, `Preacher`, `Necromancer`) in Blender 5.3.

Opens each shipped `*_Detailed.blend` file WITHOUT modifying a single mesh vertex or rest bone,
replaces its NLA actions with fluid, weighted, overlapping-action 30 FPS animations (true 4-stage
aerodynamic 2-bone wingbeats for Gargoyle, 8-phase stride for Plague Alchemist, figure-8 levitation
and gliding processions for Preacher & Necromancer, staggered lag on WingTips / Sprayer / Staff /
Cloak, and exact windup->strike impact frame alignment), saves each `.blend`, and exports dense
clips to `src/shared/features/enemies/gothic/`.

Run via:
    blender --background --python blender/animations/reanimate_apoyo.py
    blender --background --python blender/animations/reanimate_apoyo.py -- --only Gargoyle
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
# 1. CENTINELA GÁRGOLA (`EnemyGothicGargoyle_Detailed.blend`, SCALE = 1.24, 16 bones)
# =============================================================================

def gargoyle_specs():
    bones = [
        "Root", "Spine", "Chest", "Head",
        "Wing_L", "WingTip_L", "Wing_R", "WingTip_R",
        "UpperArm_L", "Forearm_L", "UpperArm_R", "Forearm_R",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    def wings(inner_z, inner_y, tip_z, pitch=6, tip_y=8):
        return {
            "Wing_L": (pitch, inner_y, inner_z),
            "WingTip_L": (0, tip_y, tip_z),
            "Wing_R": (pitch, -inner_y, -inner_z),
            "WingTip_R": (0, -tip_y, -tip_z),
        }

    # --- Idle_Gargoyle (32f cyclic: true 4-stage aerodynamic stone-wing hover beat) ---
    # 1: Upstroke Apex (wings raised high, body settling slightly at low point of bob)
    hov_up = P(
        Root=((2, 0, 0), (0, 0, 0.72)),
        Spine=(14, 0, 0), Chest=(8, 0, 0), Head=(-16, 0, 0),
        **wings(30, 14, -24),
        UpperArm_L=(-18, 0, -28), Forearm_L=(-42, 0, 0),
        UpperArm_R=(-18, 0, 28), Forearm_R=(-42, 0, 0),
        Thigh_L=(-32, 0, -8), Shin_L=(68, 0, 0), Thigh_R=(-20, 0, 8), Shin_R=(50, 0, 0),
    )
    # 9: Power Downstroke Drive (inner wings snap down-forward pushing air, body begins rising)
    hov_drive = P(
        Root=((-2, 2, -1), (0, -0.02, 0.88)),
        Spine=(12, 2, -1), Chest=(6, 2, -1), Head=(-14, -4, 1),
        **wings(-10, -14, 18),
        UpperArm_L=(-14, 0, -32), Forearm_L=(-38, 0, 0),
        UpperArm_R=(-14, 0, 32), Forearm_R=(-38, 0, 0),
        Thigh_L=(-28, 0, -8), Shin_L=(60, 0, 0), Thigh_R=(-22, 0, 8), Shin_R=(54, 0, 0),
    )
    # 17: Downstroke Follow-Through (body peaks aloft, wings fully swept down-low)
    hov_dn = P(
        Root=((-3, 0, 0), (0, 0, 1.04)),
        Spine=(9, 0, 0), Chest=(3, 0, 0), Head=(-11, 2, 0),
        **wings(-26, -24, 24),
        UpperArm_L=(-10, 0, -36), Forearm_L=(-34, 0, 0),
        UpperArm_R=(-10, 0, 36), Forearm_R=(-34, 0, 0),
        Thigh_L=(-24, 0, -8), Shin_L=(52, 0, 0), Thigh_R=(-24, 0, 8), Shin_R=(52, 0, 0),
    )
    # 25: Recovery Upstroke Fold (elbows lift & fold inward slicing up cleanly)
    hov_fold = P(
        Root=((0, -2, 1), (0, 0.02, 0.86)),
        Spine=(12, -2, 1), Chest=(6, -2, 1), Head=(-14, 4, -1),
        **wings(14, 20, -34),
        UpperArm_L=(-16, 0, -30), Forearm_L=(-40, 0, 0),
        UpperArm_R=(-16, 0, 30), Forearm_R=(-40, 0, 0),
        Thigh_L=(-30, 0, -8), Shin_L=(64, 0, 0), Thigh_R=(-20, 0, 8), Shin_R=(48, 0, 0),
    )

    # --- Walk_Gargoyle (24f cyclic: true 4-stage swooping predatory flight) ---
    gl_up = P(
        Root=((2, 0, -2), (0, 0, 0.84)),
        Spine=(29, 0, 0), Chest=(14, 0, 0), Head=(-33, 0, 0),
        **wings(26, 26, -20),
        UpperArm_L=(18, 0, -30), Forearm_L=(-26, 0, 0),
        UpperArm_R=(18, 0, 30), Forearm_R=(-26, 0, 0),
        Thigh_L=(-8, 0, -6), Shin_L=(64, 0, 0), Thigh_R=(8, 0, 6), Shin_R=(48, 0, 0),
    )
    gl_drive = P(
        Root=((-2, 2, 0), (0, -0.04, 0.98)),
        Spine=(26, 2, 0), Chest=(12, 2, 0), Head=(-30, -3, 0),
        **wings(-8, -6, 16),
        UpperArm_L=(14, 0, -34), Forearm_L=(-24, 0, 0),
        UpperArm_R=(14, 0, 34), Forearm_R=(-24, 0, 0),
        Thigh_L=(-14, 0, -6), Shin_L=(58, 0, 0), Thigh_R=(2, 0, 6), Shin_R=(46, 0, 0),
    )
    gl_dn = P(
        Root=((-3, 0, 2), (0, -0.02, 1.12)),
        Spine=(23, 0, 0), Chest=(10, 0, 0), Head=(-27, 0, 0),
        **wings(-24, -18, 20),
        UpperArm_L=(10, 0, -38), Forearm_L=(-22, 0, 0),
        UpperArm_R=(10, 0, 38), Forearm_R=(-22, 0, 0),
        Thigh_L=(-18, 0, -6), Shin_L=(54, 0, 0), Thigh_R=(-2, 0, 6), Shin_R=(44, 0, 0),
    )
    gl_fold = P(
        Root=((0, -2, 0), (0, 0.02, 0.96)),
        Spine=(27, -2, 0), Chest=(13, -2, 0), Head=(-31, 3, 0),
        **wings(12, 28, -32),
        UpperArm_L=(16, 0, -32), Forearm_L=(-26, 0, 0),
        UpperArm_R=(16, 0, 32), Forearm_R=(-26, 0, 0),
        Thigh_L=(-10, 0, -6), Shin_L=(62, 0, 0), Thigh_R=(6, 0, 6), Shin_R=(48, 0, 0),
    )

    # --- Dive_Gargoyle (34f exact: windup 0..8 -> Blender 1..9, dive 8..25 -> Blender 9..26) ---
    dive_flare = P(
        Root=((-6, 0, 0), (0, 0.08, 1.16)),
        Spine=(14, 0, 0), Chest=(6, 0, 0), Head=(-20, 0, 0),
        **wings(24, -12, 10),
        UpperArm_L=(-34, 0, -36), Forearm_L=(-32, 0, 0),
        UpperArm_R=(-34, 0, 36), Forearm_R=(-32, 0, 0),
        Thigh_L=(-18, 0, -6), Shin_L=(54, 0, 0), Thigh_R=(-18, 0, 6), Shin_R=(54, 0, 0),
    )
    dive_tuck = P(
        Root=((8, 0, 0), (0, 0, 1.26)),
        Spine=(40, 0, 0), Chest=(18, 0, 0), Head=(-40, 0, 0),
        **wings(44, 48, -50),
        UpperArm_L=(-58, 0, -16), Forearm_L=(-16, 0, 0),
        UpperArm_R=(-58, 0, 16), Forearm_R=(-16, 0, 0),
        Thigh_L=(18, 0, -4), Shin_L=(44, 0, 0), Thigh_R=(18, 0, 4), Shin_R=(44, 0, 0),
    )
    dive_plummet = P(
        Root=((10, 0, 0), (0, -0.22, 0.72)),
        Spine=(34, 0, 0), Chest=(14, 0, 0), Head=(-32, 0, 0),
        **wings(28, 36, -34),
        UpperArm_L=(-72, 0, -28), Forearm_L=(-12, 0, 0),
        UpperArm_R=(-72, 0, 28), Forearm_R=(-12, 0, 0),
        Thigh_L=(-12, 0, -6), Shin_L=(54, 0, 0), Thigh_R=(-12, 0, 6), Shin_R=(54, 0, 0),
    )
    dive_slash = P(
        Root=((-4, 0, 0), (0, -0.38, 0.34)),
        Spine=(18, 0, 0), Chest=(8, 0, 0), Head=(-16, 0, 0),
        **wings(-20, -34, 28),
        UpperArm_L=(-84, 0, -52), Forearm_L=(-6, 0, 0),
        UpperArm_R=(-84, 0, 52), Forearm_R=(-6, 0, 0),
        Thigh_L=(-48, 0, -10), Shin_L=(64, 0, 0), Thigh_R=(-48, 0, 10), Shin_R=(64, 0, 0),
    )
    dive_pullup = P(
        Root=((-6, 0, 0), (0, -0.10, 0.76)),
        Spine=(6, 0, 0), Chest=(2, 0, 0), Head=(-10, 0, 0),
        **wings(-28, -26, 22),
        UpperArm_L=(-24, 0, -40), Forearm_L=(-32, 0, 0),
        UpperArm_R=(-24, 0, 40), Forearm_R=(-32, 0, 0),
        Thigh_L=(-32, 0, -8), Shin_L=(62, 0, 0), Thigh_R=(-32, 0, 8), Shin_R=(62, 0, 0),
    )

    # --- Fire_Gargoyle (25f exact: fire = 0..24 -> Blender 1..25) ---
    fire_inhale = P(
        Root=((2, 0, 0), (0, 0.08, 0.84)),
        Spine=(18, 0, 0), Chest=(10, 0, 0), Head=(-12, 0, 0),
        **wings(30, 26, -32),
        UpperArm_L=(-32, 0, -14), Forearm_L=(-54, 0, 0),
        UpperArm_R=(-32, 0, 14), Forearm_R=(-54, 0, 0),
        Thigh_L=(-28, 0, -6), Shin_L=(58, 0, 0), Thigh_R=(-20, 0, 6), Shin_R=(48, 0, 0),
    )
    fire_flare = P(
        Root=((-6, 0, 0), (0, 0.16, 0.96)),
        Spine=(-10, 0, 0), Chest=(-12, 0, 0), Head=(-6, 0, 0),
        **wings(-16, -30, 26),
        UpperArm_L=(-72, 0, -26), Forearm_L=(-12, 0, 0),
        UpperArm_R=(-72, 0, 26), Forearm_R=(-12, 0, 0),
        Thigh_L=(-22, 0, -6), Shin_L=(50, 0, 0), Thigh_R=(-16, 0, 6), Shin_R=(44, 0, 0),
    )
    fire_recoil = P(
        Root=((-2, 0, 0), (0, 0.08, 0.88)),
        Spine=(4, 0, 0), Chest=(2, 0, 0), Head=(-10, 0, 0),
        **wings(8, -10, 10),
        UpperArm_L=(-42, 0, -32), Forearm_L=(-28, 0, 0),
        UpperArm_R=(-42, 0, 32), Forearm_R=(-28, 0, 0),
        Thigh_L=(-26, 0, -6), Shin_L=(56, 0, 0), Thigh_R=(-18, 0, 6), Shin_R=(46, 0, 0),
    )

    # --- Hitstun (16f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-6, 4, -4), (0, 0.18, 0.62)),
        Spine=(-14, 6, -4), Chest=(-14, 8, -4), Head=(-18, -6, 4),
        **wings(22, 22, -22),
        UpperArm_L=(16, 0, -38), Forearm_L=(-24, 0, 0),
        UpperArm_R=(16, 0, 38), Forearm_R=(-24, 0, 0),
        Thigh_L=(-14, 0, 0), Shin_L=(32, 0, 0), Thigh_R=(-14, 0, 0), Shin_R=(32, 0, 0),
    )
    hit_peak = P(
        Root=((-10, 6, -6), (0.04, 0.28, 0.52)),
        Spine=(-20, 10, -6), Chest=(-20, 12, -6), Head=(-24, -10, 6),
        **wings(30, 32, -34),
        UpperArm_L=(26, 0, -46), Forearm_L=(-18, 0, 0),
        UpperArm_R=(26, 0, 46), Forearm_R=(-18, 0, 0),
        Thigh_L=(-10, 0, 0), Shin_L=(24, 0, 0), Thigh_R=(-10, 0, 0), Shin_R=(24, 0, 0),
    )
    hit_catch = P(
        Root=((2, 2, 2), (0, 0.08, 0.66)),
        Spine=(14, 2, 2), Chest=(8, 2, 2), Head=(-14, -2, -2),
        **wings(-20, -18, 18),
        UpperArm_L=(-14, 0, -34), Forearm_L=(-38, 0, 0),
        UpperArm_R=(-14, 0, 34), Forearm_R=(-38, 0, 0),
        Thigh_L=(-28, 0, -6), Shin_L=(62, 0, 0), Thigh_R=(-22, 0, 6), Shin_R=(52, 0, 0),
    )

    # --- Death_Gargoyle (34f: stone plummet from sky, Root z = -1.78) ---
    d_shock = P(
        Root=((-10, -6, 6), (0, 0.22, 0.54)),
        Spine=(-16, -6, 4), Chest=(-18, -8, 4), Head=(-24, 10, -4),
        **wings(28, 34, -36),
        UpperArm_L=(24, 0, -46), Forearm_L=(-18, 0, 0),
        UpperArm_R=(24, 0, 46), Forearm_R=(-18, 0, 0),
        Thigh_L=(-12, 0, 0), Shin_L=(32, 0, 0), Thigh_R=(-12, 0, 0), Shin_R=(32, 0, 0),
    )
    d_drop = P(
        Root=((38, -4, 8), (0, -0.46, -0.68)),
        Spine=(18, -2, 2), Chest=(10, -2, 2), Head=(-10, 12, -2),
        **wings(10, 44, -44),
        UpperArm_L=(-86, 0, -34), Forearm_L=(-16, 0, 0),
        UpperArm_R=(-92, 0, 34), Forearm_R=(-14, 0, 0),
        Thigh_L=(-22, 0, 0), Shin_L=(38, 0, 0), Thigh_R=(-16, 0, 0), Shin_R=(32, 0, 0),
    )
    d_crash = P(
        Root=((86, 0, 8), (0, -1.28, -1.80)),
        Spine=(10, 0, 0), Chest=(6, 0, 0), Head=(-22, 16, 0),
        **wings(-32, 38, -36),
        UpperArm_L=(-152, 0, -36), Forearm_L=(-10, 0, 0),
        UpperArm_R=(-158, 0, 36), Forearm_R=(-8, 0, 0),
        Thigh_L=(-10, 0, 0), Shin_L=(18, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(14, 0, 0),
    )
    d_rest = P(
        Root=((84, 0, 8), (0, -1.25, -1.78)),
        Spine=(8, 0, 0), Chest=(4, 0, 0), Head=(-22, 16, 0),
        **wings(-28, 36, -34),
        UpperArm_L=(-150, 0, -34), Forearm_L=(-12, 0, 0),
        UpperArm_R=(-155, 0, 34), Forearm_R=(-10, 0, 0),
        Thigh_L=(-10, 0, 0), Shin_L=(18, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(14, 0, 0),
    )

    return [
        {
            "name": "Idle_Gargoyle",
            "cyclic": True,
            "keys": [(1, hov_up), (9, hov_drive), (17, hov_dn), (25, hov_fold), (33, hov_up)],
            "overrides": {
                # 3-frame aerodynamic wave lag on outer WingTips
                "WingTip_L": [(1, (0, 8, -26)), (12, (0, 8, 22)), (20, (0, 8, 28)), (28, (0, 8, -36)), (33, (0, 8, -26))],
                "WingTip_R": [(1, (0, -8, 26)), (12, (0, -8, -22)), (20, (0, -8, -28)), (28, (0, -8, 36)), (33, (0, -8, 26))],
            },
        },
        {
            "name": "Walk_Gargoyle",
            "cyclic": True,
            "keys": [(1, gl_up), (7, gl_drive), (13, gl_dn), (19, gl_fold), (25, gl_up)],
            "overrides": {
                "WingTip_L": [(1, (0, 8, -22)), (9, (0, 8, 18)), (15, (0, 8, 24)), (21, (0, 8, -34)), (25, (0, 8, -22))],
                "WingTip_R": [(1, (0, -8, 22)), (9, (0, -8, -18)), (15, (0, -8, -24)), (21, (0, -8, 34)), (25, (0, -8, 22))],
            },
        },
        {
            "name": "Dive_Gargoyle",
            "keys": [
                (1, hov_up), (5, dive_flare), (9, dive_tuck), (13, dive_plummet),
                (17, dive_slash), (21, dive_pullup), (26, hov_dn), (34, hov_up),
            ],
        },
        {
            "name": "Fire_Gargoyle",
            "keys": [(1, hov_up), (4, fire_inhale), (7, fire_flare), (13, fire_recoil), (19, hov_dn), (25, hov_up)],
        },
        {
            "name": "Hitstun",
            "keys": [(1, hov_up), (3, hit_shock), (5, hit_peak), (10, hit_catch), (14, hov_up), (17, hov_up)],
        },
        {
            "name": "Death_Gargoyle",
            "keys": [(1, hov_up), (6, d_shock), (13, d_drop), (20, d_crash), (25, d_rest), (35, d_rest)],
        },
    ]


# =============================================================================
# 2. ALQUIMISTA DE LA PESTE (`EnemyGothicArtillero_Detailed.blend`, SCALE = 1.32)
# =============================================================================

def artillero_specs():
    bones = [
        "Root", "Spine", "Chest", "Head",
        "UpperArm_L", "Forearm_L", "UpperArm_R", "Forearm_R", "Sprayer",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    def sprayer_hold(rp=-26, rf=-38, lp=-34, lf=-46, sp=10):
        return {
            "UpperArm_R": (rp, 0, 14),
            "Forearm_R": (rf, 0, 0),
            "Sprayer": (0, 0, sp),
            "UpperArm_L": (lp, 0, -14),
            "Forearm_L": (lf, 0, 0),
        }

    def legs(tl, sl, tr, sr):
        return {"Thigh_L": (tl, 0, -3), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 3), "Shin_R": (sr, 0, 0)}

    guard = P(
        Root=((0, 0, 0), (0, 0, -0.04)),
        Spine=(10, 0, 0), Chest=(8, 0, 0), Head=(-6, 0, 0),
        **sprayer_hold(), **legs(-8, 12, -8, 12),
    )

    # --- Idle_Artillero (56f cyclic: hunched plague-doctor peering & brass sprayer heft) ---
    idle_15 = P(
        Root=((0, 4, -2), (0.04, 0, -0.02)),
        Spine=(9, 4, -2), Chest=(7, 4, -2), Head=(-5, -12, 4),
        **sprayer_hold(-28, -40, -36, -48, 9), **legs(-6, 10, -10, 16),
    )
    idle_29 = P(
        Root=((2, 0, 0), (0, 0.02, -0.10)),
        Spine=(14, 0, 0), Chest=(11, 0, 0), Head=(-9, 3, -2),
        **sprayer_hold(-32, -44, -40, -52, 7), **legs(-12, 20, -12, 20),
    )
    idle_43 = P(
        Root=((0, -4, 2), (-0.04, 0, -0.03)),
        Spine=(9, -4, 2), Chest=(7, -4, 2), Head=(-5, 12, -4),
        **sprayer_hold(-24, -36, -32, -44, 11), **legs(-10, 16, -6, 10),
    )

    # --- Walk_Artillero (32f cyclic, true 8-phase hunched plague-doctor stride) ---
    def walk_contact(s):
        return P(
            Root=((2, s * 6, s * 3), (s * 0.06, 0, -0.09)),
            Spine=(13, -s * 6, -s * 3), Chest=(9, -s * 5, -s * 2), Head=(-9, s * 6, s * 2),
            **sprayer_hold(-26 + s * 6, -38, -34 - s * 6, -46, 10 - s * 4),
            **legs(-30 if s > 0 else 26, 14 if s > 0 else 34,
                   26 if s > 0 else -30, 34 if s > 0 else 14),
        )

    def walk_down(s):
        return P(
            Root=((4, s * 5, s * 5), (s * 0.09, 0, -0.18)),
            Spine=(16, -s * 5, -s * 4), Chest=(11, -s * 4, -s * 3), Head=(-12, s * 4, s * 3),
            **sprayer_hold(-28 + s * 8, -41, -36 - s * 8, -49, 8 - s * 4),
            **legs(-26 if s > 0 else 22, 34 if s > 0 else 48,
                   22 if s > 0 else -26, 48 if s > 0 else 34),
        )

    def walk_passing(s):
        return P(
            Root=((1, 0, s * 2), (s * 0.05, 0, -0.02)),
            Spine=(11, 0, -s * 2), Chest=(8, 0, -s * 1), Head=(-7, 0, s * 1),
            **sprayer_hold(-25, -37, -33, -45, 10),
            **legs(-6 if s > 0 else -30, 14 if s > 0 else 62,
                   -30 if s > 0 else -6, 62 if s > 0 else 14),
        )

    def walk_up(s):
        return P(
            Root=((0, -s * 4, -s * 2), (-s * 0.02, 0, 0.04)),
            Spine=(10, s * 4, s * 2), Chest=(7, s * 3, s * 1), Head=(-6, -s * 4, -s * 1),
            **sprayer_hold(-24 - s * 4, -36, -32 + s * 4, -44, 11 + s * 3),
            **legs(16 if s > 0 else -34, 18 if s > 0 else 38,
                   -34 if s > 0 else 16, 38 if s > 0 else 18),
        )

    # --- Mortar (34f exact: areaWindup/sporeCloudWindup 0..16 -> Blender 1..17, recover/strike 16..34 -> 17..34) ---
    stance = legs(-28, 38, 20, 44)
    m_dip = P(
        Root=((2, 6, 0), (0, 0.04, -0.18)),
        Spine=(14, 8, 0), Chest=(8, 8, 0), Head=(-8, -8, 0),
        UpperArm_R=(-36, 0, 18), Forearm_R=(-38, 0, 0), Sprayer=(0, 0, 14),
        UpperArm_L=(-48, 0, -20), Forearm_L=(-56, 0, 0), **legs(-20, 30, 8, 26),
    )
    m_raise = P(
        Root=((-2, 10, 0), (0, 0.06, -0.24)),
        Spine=(6, 12, 0), Chest=(-4, 10, 0), Head=(-12, -10, 0),
        UpperArm_R=(-56, 0, 22), Forearm_R=(-26, 0, 0), Sprayer=(0, 0, 20),
        UpperArm_L=(-94, 0, -24), Forearm_L=(-36, 0, 0), **stance,
    )
    m_aim = P(
        Root=((-4, 14, -2), (0, 0.08, -0.28)),
        Spine=(2, 14, -2), Chest=(-8, 12, -2), Head=(-14, -12, 2),
        UpperArm_R=(-66, 0, 24), Forearm_R=(-20, 0, 0), Sprayer=(0, 0, 24),
        UpperArm_L=(-112, 0, -26), Forearm_L=(-30, 0, 0), **stance,
    )
    m_kick = P(
        Root=((6, -18, 4), (0, -0.14, -0.24)),
        Spine=(18, -14, 3), Chest=(10, -14, 2), Head=(-14, 14, -2),
        UpperArm_R=(-24, 0, 14), Forearm_R=(-34, 0, 0), Sprayer=(0, 0, 8),
        UpperArm_L=(-32, 0, 14), Forearm_L=(-10, 0, 0), **stance,
    )
    m_follow = P(
        Root=((2, -10, 2), (0, -0.08, -0.16)),
        Spine=(14, -8, 1), Chest=(9, -8, 1), Head=(-10, 8, -1),
        UpperArm_R=(-26, 0, 14), Forearm_R=(-38, 0, 0), Sprayer=(0, 0, 10),
        UpperArm_L=(-36, 0, -6), Forearm_L=(-34, 0, 0), **legs(-18, 26, 6, 22),
    )

    # --- Spray_Artillero (44f exact: windup 0..14 -> Blender 1..15, active 14..32 -> Blender 15..33) ---
    sp_pump = P(
        Root=((2, -8, 0), (0, 0.04, -0.16)),
        Spine=(14, -6, 0), Chest=(8, -6, 0), Head=(-10, 8, 0),
        **sprayer_hold(-42, -40, -50, -46, 18), **legs(-18, 28, 8, 24),
    )
    sp_left = P(
        Root=((0, -20, -2), (0, 0.04, -0.24)),
        Spine=(14, -16, -2), Chest=(8, -14, -2), Head=(-12, 16, 2),
        **sprayer_hold(-56, -34, -64, -40, 28), **stance,
    )
    sp_center = P(
        Root=((-2, 0, 0), (0, 0.08, -0.26)),
        Spine=(12, 0, 0), Chest=(6, 0, 0), Head=(-10, 0, 0),
        **sprayer_hold(-54, -38, -62, -44, 20), **stance,
    )
    sp_right = P(
        Root=((0, 20, 2), (0, 0.04, -0.24)),
        Spine=(14, 16, 2), Chest=(8, 14, 2), Head=(-12, -16, -2),
        **sprayer_hold(-56, -34, -64, -40, 14), **stance,
    )
    sp_end_l = P(
        Root=((-2, -14, -2), (0, 0.06, -0.22)),
        Spine=(13, -12, -2), Chest=(7, -10, -2), Head=(-11, 12, 2),
        **sprayer_hold(-52, -36, -60, -42, 24), **stance,
    )
    sp_ease = P(
        Root=((0, -4, 0), (0, 0.02, -0.10)),
        Spine=(12, -4, 0), Chest=(8, -3, 0), Head=(-8, 4, 0),
        **sprayer_hold(-34, -38, -42, -46, 14), **legs(-14, 20, -4, 16),
    )

    # --- Hitstun (18f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-4, 4, -2), (0, 0.16, -0.06)),
        Spine=(-10, 6, -3), Chest=(-12, 8, -3), Head=(-14, -6, 4),
        **sprayer_hold(8, -32, 6, -34, -4), **legs(2, 10, 2, 10),
    )
    hit_peak = P(
        Root=((-6, 6, -4), (0.04, 0.26, -0.10)),
        Spine=(-16, 10, -5), Chest=(-18, 12, -5), Head=(-22, -10, 6),
        **sprayer_hold(16, -28, 14, -30, -10), **legs(6, 12, 4, 12),
    )
    hit_catch = P(
        Root=((3, 2, 1), (0, 0.08, -0.14)),
        Spine=(16, 2, 2), Chest=(10, 2, 2), Head=(-10, -2, -2),
        **sprayer_hold(-28, -42, -36, -50, 12), **legs(-16, 24, -12, 20),
    )

    # --- Death_Artillero (40f: heavy glass-flask backpack collapse, Root z = -1.80) ---
    d_shock = P(
        Root=((-6, -5, 2), (0, 0.16, -0.08)),
        Spine=(-12, -6, 3), Chest=(-14, -8, 3), Head=(-18, 8, -4),
        **sprayer_hold(10, -26, 8, -28, 4), **legs(2, 12, -4, 14),
    )
    d_sag = P(
        Root=((6, -4, 2), (0, 0.10, -0.72)),
        Spine=(24, -4, 2), Chest=(14, -4, 2), Head=(18, 6, -4),
        **sprayer_hold(-6, -12, -4, -16, 16), **legs(-62, 98, -56, 92),
    )
    d_crash = P(
        Root=((-86, -6, 0), (0, 1.42, -1.82)),
        Spine=(-6, 0, 0), Chest=(-4, 0, 0), Head=(-12, -10, 0),
        **sprayer_hold(-42, -10, -46, -16, 22), **legs(-26, 28, -14, 18),
    )
    d_rest = P(
        Root=((-84, -6, 0), (0, 1.40, -1.80)),
        Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-10, -10, 0),
        **sprayer_hold(-40, -10, -44, -16, 20), **legs(-24, 26, -12, 16),
    )

    return [
        {
            "name": "Idle_Artillero",
            "cyclic": True,
            "keys": [(1, guard), (15, idle_15), (29, idle_29), (43, idle_43), (57, guard)],
            "overrides": {
                "Sprayer": [(1, (0, 0, 10)), (18, (2, 0, 8)), (32, (4, 0, 6)), (46, (-1, 0, 12)), (57, (0, 0, 10))],
                "Head": [(1, (-6, 0, 0)), (18, (-5, -14, 5)), (32, (-10, 3, -2)), (46, (-5, 14, -5)), (57, (-6, 0, 0))],
            },
        },
        {
            "name": "Walk_Artillero",
            "cyclic": True,
            "keys": [
                (1, walk_contact(1)), (5, walk_down(1)), (9, walk_passing(1)), (13, walk_up(1)),
                (17, walk_contact(-1)), (21, walk_down(-1)), (25, walk_passing(-1)), (29, walk_up(-1)),
                (33, walk_contact(1)),
            ],
            "overrides": {
                "Sprayer": [
                    (1, (0, 0, 10)), (7, (4, 0, 6)), (15, (-2, 0, 12)),
                    (23, (4, 0, 14)), (31, (-2, 0, 8)), (33, (0, 0, 10)),
                ],
            },
        },
        {
            "name": "Mortar",
            "keys": [(1, guard), (5, m_dip), (11, m_raise), (17, m_aim), (20, m_kick), (25, m_follow), (34, guard)],
        },
        {
            "name": "Spray_Artillero",
            "keys": [
                (1, guard), (5, sp_pump), (10, sp_left), (15, sp_left),
                (21, sp_center), (27, sp_right), (33, sp_end_l), (39, sp_ease), (44, guard),
            ],
        },
        {
            "name": "Hitstun",
            "keys": [(1, guard), (3, hit_shock), (5, hit_peak), (10, hit_catch), (15, guard), (19, guard)],
            "overrides": {
                "Sprayer": [(1, (0, 0, 10)), (4, (-6, 0, 14)), (7, (-12, 0, 18)), (12, (6, 0, 6)), (19, (0, 0, 10))],
            },
        },
        {
            "name": "Death_Artillero",
            "keys": [(1, guard), (6, d_shock), (14, d_sag), (26, d_crash), (31, d_rest), (41, d_rest)],
        },
    ]


# =============================================================================
# 3. PREDICADOR DE RELIQUIAS (`EnemyGothicPreacher_Detailed.blend`, SCALE = 1.32)
# =============================================================================

def preacher_specs():
    bones = [
        "Root", "Spine", "Chest", "Head", "Cloak",
        "UpperArm_L", "Forearm_L", "Staff",
        "UpperArm_R", "Forearm_R",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    hover_base = P(
        Root=((0, 0, 0), (0, 0, 0.28)),
        Spine=(4, 0, 0), Chest=(2, 0, 0), Head=(-4, 0, 0), Cloak=(12, 0, 0),
        UpperArm_L=(-24, 0, -18), Forearm_L=(-22, 0, 0), Staff=(8, 0, -6),
        UpperArm_R=(10, 0, 22), Forearm_R=(-18, 0, 0),
        Thigh_L=(-12, 0, -4), Shin_L=(22, 0, 0), Thigh_R=(-4, 0, 4), Shin_R=(12, 0, 0),
    )

    # --- Idle_Preacher (56f cyclic: serene figure-8 levitation with delayed Staff & Cloak) ---
    id_15 = P(
        Root=((-2, 4, -2), (0.05, 0, 0.42)),
        Spine=(2, 4, -2), Chest=(-1, 4, -1), Head=(-2, -10, 2),
        UpperArm_L=(-30, 0, -22), Forearm_L=(-26, 0, 0),
        UpperArm_R=(14, 0, 28), Forearm_R=(-22, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(28, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )
    id_29 = P(
        Root=((1, 0, 0), (0, 0.02, 0.24)),
        Spine=(5, 0, 0), Chest=(3, 0, 0), Head=(-5, 2, 0),
        UpperArm_L=(-22, 0, -17), Forearm_L=(-20, 0, 0),
        UpperArm_R=(8, 0, 20), Forearm_R=(-16, 0, 0),
        Thigh_L=(-10, 0, -4), Shin_L=(20, 0, 0), Thigh_R=(-6, 0, 4), Shin_R=(14, 0, 0),
    )
    id_43 = P(
        Root=((-2, -4, 2), (-0.05, 0, 0.44)),
        Spine=(2, -4, 2), Chest=(-2, -4, 1), Head=(-2, 10, -2),
        UpperArm_L=(-28, 0, -20), Forearm_L=(-24, 0, 0),
        UpperArm_R=(16, 0, 30), Forearm_R=(-24, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(26, 0, 0), Thigh_R=(-10, 0, 4), Shin_R=(20, 0, 0),
    )

    # --- Walk_Preacher (32f cyclic: floating liturgical procession glide, Thigh_L swings >16 deg) ---
    def glide_phase(s, lift):
        return P(
            Root=((2, s * 5, s * 3), (s * 0.05, 0, 0.34 + lift)),
            Spine=(13, -s * 4, -s * 2), Chest=(5, -s * 3, -s * 1), Head=(-13, s * 4, s * 1),
            UpperArm_L=(-20, 0, -20), Forearm_L=(-26, 0, 0),
            UpperArm_R=(20 - s * 4, 0, 26), Forearm_R=(-14, 0, 0),
            Thigh_L=(-18 - s * 10, 0, -4), Shin_L=(32 + s * 6, 0, 0),
            Thigh_R=(-10 + s * 10, 0, 4), Shin_R=(24 - s * 6, 0, 0),
        )

    # --- Channel_Preacher (42f exact: windup 0..19 -> Blender 1..20, strike 19..41 -> Blender 20..42) ---
    ch_bow = P(
        Root=((4, 6, 0), (0, 0.04, 0.24)),
        Spine=(10, 6, 0), Chest=(6, 6, 0), Head=(4, -6, 0),
        UpperArm_L=(-42, 0, -22), Forearm_L=(-36, 0, 0), Staff=(18, 0, -8),
        UpperArm_R=(-18, 0, 26), Forearm_R=(-36, 0, 0),
        Thigh_L=(-16, 0, -5), Shin_L=(28, 0, 0), Thigh_R=(-10, 0, 5), Shin_R=(20, 0, 0),
    )
    ch_rise = P(
        Root=((-4, 8, 0), (0, 0.02, 0.44)),
        Spine=(-6, 10, 0), Chest=(-8, 10, 0), Head=(-12, -8, 0),
        UpperArm_L=(-80, 0, -26), Forearm_L=(-22, 0, 0), Staff=(14, 0, -8),
        UpperArm_R=(-40, 0, 44), Forearm_R=(-24, 0, 0),
        Thigh_L=(-14, 0, -5), Shin_L=(24, 0, 0), Thigh_R=(-10, 0, 5), Shin_R=(18, 0, 0),
    )
    ch_zenith = P(
        Root=((-8, 0, 0), (0, 0, 0.62)),
        Spine=(-14, 0, 0), Chest=(-16, 0, 0), Head=(-20, 0, 0),
        UpperArm_L=(-120, 0, -18), Forearm_L=(-10, 0, 0), Staff=(8, 0, -6),
        UpperArm_R=(-58, 0, 62), Forearm_R=(-14, 0, 0),
        Thigh_L=(-10, 0, -6), Shin_L=(18, 0, 0), Thigh_R=(-10, 0, 6), Shin_R=(18, 0, 0),
    )
    ch_pulse = P(
        Root=((-4, -6, 0), (0, -0.10, 0.56)),
        Spine=(-6, -6, 0), Chest=(-8, -6, 0), Head=(-14, 6, 0),
        UpperArm_L=(-106, 0, -24), Forearm_L=(-16, 0, 0), Staff=(16, 0, -4),
        UpperArm_R=(-76, 0, 38), Forearm_R=(-8, 0, 0),
        Thigh_L=(-14, 0, -6), Shin_L=(24, 0, 0), Thigh_R=(-14, 0, 6), Shin_R=(24, 0, 0),
    )
    ch_hold = P(
        Root=((-4, 0, 0), (0, -0.04, 0.50)),
        Spine=(-8, 0, 0), Chest=(-10, 0, 0), Head=(-14, 0, 0),
        UpperArm_L=(-102, 0, -22), Forearm_L=(-18, 0, 0), Staff=(12, 0, -6),
        UpperArm_R=(-50, 0, 50), Forearm_R=(-18, 0, 0),
        Thigh_L=(-12, 0, -6), Shin_L=(22, 0, 0), Thigh_R=(-12, 0, 6), Shin_R=(22, 0, 0),
    )

    # --- Hitstun (16f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-5, 4, -2), (0, 0.18, 0.20)),
        Spine=(-12, 6, -3), Chest=(-14, 8, -3), Head=(-18, -6, 4),
        UpperArm_L=(10, 0, -30), Forearm_L=(-22, 0, 0), Staff=(16, 0, 0),
        UpperArm_R=(14, 0, 34), Forearm_R=(-22, 0, 0),
        Thigh_L=(-6, 0, 0), Shin_L=(14, 0, 0), Thigh_R=(-6, 0, 0), Shin_R=(14, 0, 0),
    )
    hit_peak = P(
        Root=((-8, 6, -4), (0.04, 0.28, 0.12)),
        Spine=(-18, 10, -5), Chest=(-20, 12, -5), Head=(-24, -10, 6),
        UpperArm_L=(18, 0, -38), Forearm_L=(-18, 0, 0), Staff=(24, 0, 0),
        UpperArm_R=(22, 0, 42), Forearm_R=(-18, 0, 0),
        Thigh_L=(-4, 0, 0), Shin_L=(12, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(12, 0, 0),
    )
    hit_catch = P(
        Root=((2, 2, 1), (0, 0.08, 0.22)),
        Spine=(10, 2, 2), Chest=(6, 2, 2), Head=(-8, -2, -2),
        UpperArm_L=(-26, 0, -22), Forearm_L=(-26, 0, 0), Staff=(10, 0, -6),
        UpperArm_R=(12, 0, 26), Forearm_R=(-22, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(26, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )

    # --- Death_Preacher (40f: falls from levitation, Root z = -1.86) ---
    d_shock = P(
        Root=((-8, -5, 2), (0, 0.18, 0.16)),
        Spine=(-14, -6, 3), Chest=(-16, -8, 3), Head=(-20, 8, -4), Cloak=(30, 0, 0),
        UpperArm_L=(14, 0, -34), Forearm_L=(-18, 0, 0), Staff=(22, 0, 0),
        UpperArm_R=(18, 0, 38), Forearm_R=(-18, 0, 0),
        Thigh_L=(-6, 0, 0), Shin_L=(16, 0, 0), Thigh_R=(-6, 0, 0), Shin_R=(16, 0, 0),
    )
    d_kneel = P(
        Root=((10, -4, 3), (0, 0.10, -0.78)),
        Spine=(26, -4, 2), Chest=(14, -4, 2), Head=(18, 6, -4), Cloak=(18, 0, 0),
        UpperArm_L=(-10, 0, -26), Forearm_L=(-32, 0, 0), Staff=(32, 0, 0),
        UpperArm_R=(12, 0, 28), Forearm_R=(-26, 0, 0),
        Thigh_L=(-68, 0, 0), Shin_L=(100, 0, 0), Thigh_R=(-62, 0, 0), Shin_R=(96, 0, 0),
    )
    d_crash = P(
        Root=((84, 0, 6), (0, -1.32, -1.88)),
        Spine=(8, 0, 0), Chest=(6, 0, 0), Head=(-18, 12, 0), Cloak=(10, 0, 0),
        UpperArm_L=(-147, 0, -30), Forearm_L=(-10, 0, 0), Staff=(42, 0, 0),
        UpperArm_R=(-157, 0, 34), Forearm_R=(-8, 0, 0),
        Thigh_L=(-8, 0, 0), Shin_L=(14, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(10, 0, 0),
    )
    d_rest = P(
        Root=((82, 0, 6), (0, -1.30, -1.86)),
        Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-18, 12, 0), Cloak=(6, 0, 0),
        UpperArm_L=(-145, 0, -28), Forearm_L=(-12, 0, 0), Staff=(40, 0, 0),
        UpperArm_R=(-155, 0, 32), Forearm_R=(-10, 0, 0),
        Thigh_L=(-8, 0, 0), Shin_L=(14, 0, 0), Thigh_R=(-4, 0, 0), Shin_R=(10, 0, 0),
    )

    return [
        {
            "name": "Idle_Preacher",
            "cyclic": True,
            "keys": [(1, hover_base), (15, id_15), (29, id_29), (43, id_43), (57, hover_base)],
            "overrides": {
                "Cloak": [(1, (12, 0, 0)), (18, (20, 0, -6)), (32, (10, 0, 0)), (46, (22, 0, 6)), (57, (12, 0, 0))],
                "Staff": [(1, (8, 0, -6)), (18, (3, 0, -9)), (32, (10, 0, -5)), (46, (4, 0, -8)), (57, (8, 0, -6))],
            },
        },
        {
            "name": "Walk_Preacher",
            "cyclic": True,
            "keys": [
                (1, glide_phase(1, 0.08)), (9, glide_phase(0, -0.04)),
                (17, glide_phase(-1, 0.08)), (25, glide_phase(0, -0.04)), (33, glide_phase(1, 0.08)),
            ],
            "overrides": {
                "Cloak": [(1, (26, 0, 6)), (11, (32, 0, -4)), (19, (26, 0, -8)), (27, (32, 0, 4)), (33, (26, 0, 6))],
                "Staff": [(1, (14, 0, -4)), (10, (10, 0, -7)), (18, (14, 0, -4)), (26, (10, 0, -7)), (33, (14, 0, -4))],
            },
        },
        {
            "name": "Channel_Preacher",
            "keys": [
                (1, hover_base), (6, ch_bow), (13, ch_rise), (20, ch_zenith),
                (24, ch_pulse), (32, ch_hold), (42, hover_base),
            ],
            "overrides": {
                "Cloak": [(1, (12, 0, 0)), (8, (16, 0, 0)), (20, (32, 0, 0)), (26, (40, 0, 0)), (34, (28, 0, 0)), (42, (12, 0, 0))],
            },
        },
        {
            "name": "Hitstun",
            "keys": [(1, hover_base), (3, hit_shock), (5, hit_peak), (10, hit_catch), (14, hover_base), (17, hover_base)],
            "overrides": {
                "Cloak": [(1, (12, 0, 0)), (4, (28, 0, 0)), (7, (38, 0, 0)), (12, (10, 0, 0)), (17, (12, 0, 0))],
            },
        },
        {
            "name": "Death_Preacher",
            "keys": [(1, hover_base), (6, d_shock), (14, d_kneel), (26, d_crash), (31, d_rest), (41, d_rest)],
        },
    ]


# =============================================================================
# 4. NIGROMANTE DEL OSARIO (`EnemyGothicNecromancer_Detailed.blend`, SCALE = 1.32)
# =============================================================================

def necromancer_specs():
    bones = [
        "Root", "Spine", "Chest", "Head", "Cloak",
        "UpperArm_L", "Forearm_L", "Staff",
        "UpperArm_R", "Forearm_R",
        "Thigh_L", "Shin_L", "Thigh_R", "Shin_R",
    ]
    neutral = {b: (0, 0, 0) for b in bones}
    neutral["Root"] = ((0, 0, 0), (0, 0, 0))

    def P(**over):
        d = dict(neutral)
        d.update(over)
        return d

    hover_base = P(
        Root=((0, 0, 0), (0, 0, 0.30)),
        Spine=(6, 0, 0), Chest=(4, 0, 0), Head=(-6, 0, 0), Cloak=(14, 0, 0),
        UpperArm_L=(-24, 0, -18), Forearm_L=(-24, 0, 0), Staff=(8, 0, -6),
        UpperArm_R=(-34, 0, 28), Forearm_R=(-36, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(26, 0, 0), Thigh_R=(-6, 0, 4), Shin_R=(14, 0, 0),
    )

    # --- Idle_Necromancer (56f cyclic: sinister levitating lich weaving necrotic energy) ---
    id_15 = P(
        Root=((-2, 5, -2), (0.05, 0, 0.48)),
        Spine=(2, 4, -2), Chest=(-2, 4, -2), Head=(-4, -12, 3),
        UpperArm_L=(-30, 0, -22), Forearm_L=(-28, 0, 0),
        UpperArm_R=(-46, 0, 36), Forearm_R=(-44, 0, 0),
        Thigh_L=(-18, 0, -4), Shin_L=(32, 0, 0), Thigh_R=(-10, 0, 4), Shin_R=(20, 0, 0),
    )
    id_29 = P(
        Root=((1, 0, 0), (0, 0.02, 0.26)),
        Spine=(7, 0, 0), Chest=(5, 0, 0), Head=(-7, 3, 0),
        UpperArm_L=(-22, 0, -16), Forearm_L=(-22, 0, 0),
        UpperArm_R=(-32, 0, 26), Forearm_R=(-34, 0, 0),
        Thigh_L=(-12, 0, -4), Shin_L=(24, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(16, 0, 0),
    )
    id_43 = P(
        Root=((-2, -5, 2), (-0.05, 0, 0.50)),
        Spine=(2, -4, 2), Chest=(-2, -4, 2), Head=(-4, 12, -3),
        UpperArm_L=(-28, 0, -20), Forearm_L=(-26, 0, 0),
        UpperArm_R=(-42, 0, 32), Forearm_R=(-48, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(30, 0, 0), Thigh_R=(-12, 0, 4), Shin_R=(22, 0, 0),
    )

    # --- Walk_Necromancer (32f cyclic: eerie hooded lich spectral glide, Thigh_L swings >16 deg) ---
    def glide_phase(s, lift):
        return P(
            Root=((2, s * 6, s * 3), (s * 0.05, 0, 0.38 + lift)),
            Spine=(15, -s * 5, -s * 2), Chest=(6, -s * 4, -s * 1), Head=(-14, s * 5, s * 1),
            UpperArm_L=(-22, 0, -20), Forearm_L=(-26, 0, 0),
            UpperArm_R=(-26 - s * 6, 0, 32), Forearm_R=(-32, 0, 0),
            Thigh_L=(-18 - s * 10, 0, -4), Shin_L=(34 + s * 6, 0, 0),
            Thigh_R=(-10 + s * 10, 0, 4), Shin_R=(24 - s * 6, 0, 0),
        )

    # --- Summon_Necromancer (40f exact: windup 0..18 -> Blender 1..19, strike 18..40 -> Blender 19..40) ---
    sum_dip = P(
        Root=((4, 0, 0), (0, 0.04, 0.22)),
        Spine=(14, 0, 0), Chest=(8, 0, 0), Head=(4, 0, 0),
        UpperArm_L=(-36, 0, -20), Forearm_L=(-38, 0, 0), Staff=(16, 0, -6),
        UpperArm_R=(-26, 0, 18), Forearm_R=(-52, 0, 0),
        Thigh_L=(-18, 0, -4), Shin_L=(34, 0, 0), Thigh_R=(-12, 0, 4), Shin_R=(24, 0, 0),
    )
    sum_ascend = P(
        Root=((-4, 0, 0), (0, 0.02, 0.48)),
        Spine=(-6, 0, 0), Chest=(-8, 0, 0), Head=(-12, 0, 0),
        UpperArm_L=(-84, 0, -18), Forearm_L=(-20, 0, 0), Staff=(12, 0, -4),
        UpperArm_R=(-56, 0, 38), Forearm_R=(-28, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(26, 0, 0), Thigh_R=(-12, 0, 4), Shin_R=(22, 0, 0),
    )
    sum_peak = P(
        Root=((-8, 0, 0), (0, 0, 0.64)),
        Spine=(-14, 0, 0), Chest=(-16, 0, 0), Head=(-20, 0, 0),
        UpperArm_L=(-118, 0, -16), Forearm_L=(-14, 0, 0), Staff=(6, 0, -4),
        UpperArm_R=(-78, 0, 50), Forearm_R=(-18, 0, 0),
        Thigh_L=(-12, 0, -4), Shin_L=(22, 0, 0), Thigh_R=(-12, 0, 4), Shin_R=(22, 0, 0),
    )
    sum_plant = P(
        Root=((8, 0, 0), (0, -0.14, 0.08)),
        Spine=(24, 0, 0), Chest=(16, 0, 0), Head=(-16, 0, 0),
        UpperArm_L=(-40, 0, -14), Forearm_L=(-16, 0, 0), Staff=(28, 0, -4),
        UpperArm_R=(-64, 0, 26), Forearm_R=(-10, 0, 0),
        Thigh_L=(-18, 0, -4), Shin_L=(34, 0, 0), Thigh_R=(-18, 0, 4), Shin_R=(34, 0, 0),
    )
    sum_shock = P(
        Root=((4, 0, 0), (0, -0.10, 0.16)),
        Spine=(18, 0, 0), Chest=(12, 0, 0), Head=(-12, 0, 0),
        UpperArm_L=(-44, 0, -16), Forearm_L=(-20, 0, 0), Staff=(24, 0, -4),
        UpperArm_R=(-58, 0, 30), Forearm_R=(-18, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(30, 0, 0), Thigh_R=(-16, 0, 4), Shin_R=(30, 0, 0),
    )

    # --- Cast_Necromancer (38f exact: impact=14 -> Blender f15, boneLink 0..16, spectralStep 14..26) ---
    cast_draw = P(
        Root=((0, 10, 0), (0, 0.04, 0.36)),
        Spine=(0, 8, 0), Chest=(0, 8, 0), Head=(-6, -8, 0),
        UpperArm_L=(-32, 0, -22), Forearm_L=(-24, 0, 0), Staff=(6, 0, -8),
        UpperArm_R=(-40, 0, 44), Forearm_R=(-48, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(24, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )
    cast_coil = P(
        Root=((-4, 18, -2), (0, 0.08, 0.48)),
        Spine=(-8, 16, -2), Chest=(-8, 16, -2), Head=(-10, -14, 2),
        UpperArm_L=(-40, 0, -26), Forearm_L=(-24, 0, 0), Staff=(4, 0, -8),
        UpperArm_R=(-56, 0, 58), Forearm_R=(-60, 0, 0),
        Thigh_L=(-14, 0, -4), Shin_L=(24, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )
    cast_thrust = P(
        Root=((4, -22, 4), (0, -0.16, 0.50)),
        Spine=(16, -18, 3), Chest=(12, -16, 2), Head=(-14, 18, -2),
        UpperArm_L=(-20, 0, -28), Forearm_L=(-20, 0, 0), Staff=(14, 0, -8),
        UpperArm_R=(-98, 0, 8), Forearm_R=(-8, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(28, 0, 0), Thigh_R=(-10, 0, 4), Shin_R=(20, 0, 0),
    )
    cast_hold = P(
        Root=((2, -14, 2), (0, -0.10, 0.44)),
        Spine=(12, -12, 2), Chest=(8, -10, 1), Head=(-10, 12, -1),
        UpperArm_L=(-22, 0, -24), Forearm_L=(-22, 0, 0), Staff=(12, 0, -6),
        UpperArm_R=(-86, 0, 14), Forearm_R=(-14, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(28, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )

    # --- Hitstun (18f: stunPose samples f5) ---
    hit_shock = P(
        Root=((-5, 4, -2), (0, 0.18, 0.24)),
        Spine=(-12, 6, -3), Chest=(-14, 8, -3), Head=(-16, -6, 4),
        UpperArm_L=(8, 0, -26), Forearm_L=(-22, 0, 0), Staff=(-8, 0, 0),
        UpperArm_R=(12, 0, 32), Forearm_R=(-22, 0, 0),
        Thigh_L=(-8, 0, -4), Shin_L=(18, 0, 0), Thigh_R=(-6, 0, 4), Shin_R=(14, 0, 0),
    )
    hit_peak = P(
        Root=((-8, 6, -4), (0.04, 0.28, 0.18)),
        Spine=(-18, 10, -5), Chest=(-20, 12, -5), Head=(-22, -10, 6),
        UpperArm_L=(16, 0, -34), Forearm_L=(-18, 0, 0), Staff=(-16, 0, 0),
        UpperArm_R=(20, 0, 40), Forearm_R=(-18, 0, 0),
        Thigh_L=(-6, 0, -4), Shin_L=(14, 0, 0), Thigh_R=(-4, 0, 4), Shin_R=(12, 0, 0),
    )
    hit_catch = P(
        Root=((2, 2, 1), (0, 0.08, 0.24)),
        Spine=(12, 2, 2), Chest=(8, 2, 2), Head=(-10, -2, -2),
        UpperArm_L=(-26, 0, -20), Forearm_L=(-26, 0, 0), Staff=(10, 0, -6),
        UpperArm_R=(-36, 0, 30), Forearm_R=(-38, 0, 0),
        Thigh_L=(-16, 0, -4), Shin_L=(28, 0, 0), Thigh_R=(-8, 0, 4), Shin_R=(18, 0, 0),
    )

    # --- Death_Necromancer (40f: falls from levitation onto back, Root z = -1.80) ---
    d_shock = P(
        Root=((-8, -5, 2), (0, 0.18, 0.18)),
        Spine=(-14, -6, 3), Chest=(-16, -8, 3), Head=(-20, 8, -4), Cloak=(28, 0, 0),
        UpperArm_L=(12, 0, -30), Forearm_L=(-18, 0, 0), Staff=(-10, 0, 0),
        UpperArm_R=(16, 0, 34), Forearm_R=(-18, 0, 0),
        Thigh_L=(-8, 0, -4), Shin_L=(18, 0, 0), Thigh_R=(-6, 0, 4), Shin_R=(14, 0, 0),
    )
    d_sag = P(
        Root=((8, -4, 2), (0, 0.14, -0.54)),
        Spine=(24, -4, 2), Chest=(14, -4, 2), Head=(18, 6, -4), Cloak=(10, 0, 0),
        UpperArm_L=(8, 0, -18), Forearm_L=(-14, 0, 0), Staff=(20, 0, 0),
        UpperArm_R=(8, 0, 18), Forearm_R=(-14, 0, 0),
        Thigh_L=(-50, 0, -4), Shin_L=(82, 0, 0), Thigh_R=(-44, 0, 4), Shin_R=(74, 0, 0),
    )
    d_crash = P(
        Root=((-88, -8, 0), (0, 1.46, -1.82)),
        Spine=(-6, 0, 0), Chest=(-4, 0, 0), Head=(-12, -12, 0), Cloak=(6, 0, 0),
        UpperArm_L=(-38, 0, -54), Forearm_L=(-10, 0, 0), Staff=(32, 0, 0),
        UpperArm_R=(-38, 0, 54), Forearm_R=(-10, 0, 0),
        Thigh_L=(-22, 0, -4), Shin_L=(24, 0, 0), Thigh_R=(-14, 0, 4), Shin_R=(16, 0, 0),
    )
    d_rest = P(
        Root=((-86, -8, 0), (0, 1.44, -1.80)),
        Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-10, -12, 0), Cloak=(4, 0, 0),
        UpperArm_L=(-36, 0, -52), Forearm_L=(-12, 0, 0), Staff=(30, 0, 0),
        UpperArm_R=(-36, 0, 52), Forearm_R=(-12, 0, 0),
        Thigh_L=(-20, 0, -4), Shin_L=(22, 0, 0), Thigh_R=(-12, 0, 4), Shin_R=(14, 0, 0),
    )

    return [
        {
            "name": "Idle_Necromancer",
            "cyclic": True,
            "keys": [(1, hover_base), (15, id_15), (29, id_29), (43, id_43), (57, hover_base)],
            "overrides": {
                "Cloak": [(1, (14, 0, 0)), (18, (24, 0, -7)), (32, (12, 0, 0)), (46, (24, 0, 7)), (57, (14, 0, 0))],
                "Staff": [(1, (8, 0, -6)), (18, (3, 0, -9)), (32, (10, 0, -5)), (46, (4, 0, -8)), (57, (8, 0, -6))],
            },
        },
        {
            "name": "Walk_Necromancer",
            "cyclic": True,
            "keys": [
                (1, glide_phase(1, 0.08)), (9, glide_phase(0, -0.04)),
                (17, glide_phase(-1, 0.08)), (25, glide_phase(0, -0.04)), (33, glide_phase(1, 0.08)),
            ],
            "overrides": {
                "Cloak": [(1, (28, 0, 6)), (11, (34, 0, -4)), (19, (28, 0, -8)), (27, (34, 0, 4)), (33, (28, 0, 6))],
                "Staff": [(1, (14, 0, -4)), (10, (10, 0, -7)), (18, (14, 0, -4)), (26, (10, 0, -7)), (33, (14, 0, -4))],
            },
        },
        {
            "name": "Summon_Necromancer",
            "keys": [
                (1, hover_base), (6, sum_dip), (13, sum_ascend), (19, sum_peak),
                (23, sum_plant), (28, sum_shock), (34, sum_dip), (40, hover_base),
            ],
            "overrides": {
                "Cloak": [(1, (14, 0, 0)), (8, (18, 0, 0)), (19, (34, 0, 0)), (25, (28, 0, 0)), (34, (20, 0, 0)), (40, (14, 0, 0))],
            },
        },
        {
            "name": "Cast_Necromancer",
            "keys": [
                (1, hover_base), (6, cast_draw), (11, cast_coil), (15, cast_coil),
                (18, cast_thrust), (24, cast_hold), (31, cast_draw), (38, hover_base),
            ],
            "overrides": {
                "Cloak": [(1, (14, 0, 0)), (11, (24, 0, -10)), (19, (36, 0, 14)), (26, (28, 0, 8)), (38, (14, 0, 0))],
            },
        },
        {
            "name": "Hitstun",
            "keys": [(1, hover_base), (3, hit_shock), (5, hit_peak), (10, hit_catch), (15, hover_base), (19, hover_base)],
            "overrides": {
                "Cloak": [(1, (14, 0, 0)), (4, (26, 0, 0)), (7, (36, 0, 0)), (12, (12, 0, 0)), (19, (14, 0, 0))],
            },
        },
        {
            "name": "Death_Necromancer",
            "keys": [(1, hover_base), (6, d_shock), (14, d_sag), (26, d_crash), (31, d_rest), (41, d_rest)],
        },
    ]


UP_GARGOYLE = {"Root", "Spine", "Chest", "Head", "Wing_L", "WingTip_L", "Wing_R", "WingTip_R"}
UP_ARTILLERO = {"Root", "Spine", "Chest", "Head"}
UP_CASTER = {"Root", "Spine", "Chest", "Head", "Staff"}

RIGS = [
    ("Gargoyle", "EnemyGothicGargoyle_Detailed.blend", 1.24, UP_GARGOYLE, "src/shared/features/enemies/gothic/GargoyleClips.luau", gargoyle_specs),
    ("Artillero", "EnemyGothicArtillero_Detailed.blend", 1.32, UP_ARTILLERO, "src/shared/features/enemies/gothic/ArtilleroClips.luau", artillero_specs),
    ("Preacher", "EnemyGothicPreacher_Detailed.blend", 1.32, UP_CASTER, "src/shared/features/enemies/gothic/PreacherClips.luau", preacher_specs),
    ("Necromancer", "EnemyGothicNecromancer_Detailed.blend", 1.32, UP_CASTER, "src/shared/features/enemies/gothic/NecromancerClips.luau", necromancer_specs),
]


def process_rig(rig_id: str, blend_name: str, scale: float, up_bones: set, out_rel: str, spec_fn):
    blend_path = os.path.join(SCRIPT_DIR, blend_name)
    print(f"\n=== REANIMATING {rig_id} ({blend_name}) ===")
    bpy.ops.wm.open_mainfile(filepath=blend_path)
    arm_obj = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    clear_all_actions(arm_obj)
    specs = spec_fn()
    acts = bake_fluid_actions(arm_obj, specs, up_bones=up_bones, scale_factor=scale)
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

    for rig_id, blend_name, scale, up_bones, out_rel, spec_fn in RIGS:
        if only and rig_id.lower() != only.lower():
            continue
        process_rig(rig_id, blend_name, scale, up_bones, out_rel, spec_fn)


if __name__ == "__main__":
    main()
