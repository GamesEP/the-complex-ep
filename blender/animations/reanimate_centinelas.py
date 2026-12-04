"""
Animation-only overhaul for all 4 Gothic Centinelas (`Sentinel`, `Dual`, `Axe`, `Mace`) in Blender 5.3.

Opens each shipped `*_Detailed.blend` file WITHOUT modifying a single mesh vertex or rest bone,
replaces its NLA actions with fluid, weighted, overlapping-action 30 FPS animations (true 8-phase
walk cycles with pelvic sway/tilt, living multi-beat idle breathing, anticipation -> breakdown ->
whip-through -> recoil combat arcs, staggered head/weapon/cloak drag, and cyclic Bezier tangent
matching), saves the `.blend`, and exports dense clips to `src/shared/features/enemies/gothic/`.

Run via:
    blender --background --python blender/animations/reanimate_centinelas.py
    blender --background --python blender/animations/reanimate_centinelas.py -- --only Sentinel
"""

import math
import os
import subprocess
import sys
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_rig_lib import _set_bone, carry_clearance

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


def _shift_override_entries(entries: list, offset):
    dp, dy, dr = offset
    out = []
    for f, val in entries:
        if isinstance(val[0], (tuple, list)):
            (p, y, r), loc = val
            out.append((f, ((p + dp, y + dy, r + dr), loc)))
        else:
            p, y, r = val
            out.append((f, (p + dp, y + dy, r + dr)))
    return out


def clear_all_actions(arm_obj):
    if arm_obj.animation_data:
        for t in list(arm_obj.animation_data.nla_tracks):
            arm_obj.animation_data.nla_tracks.remove(t)
        arm_obj.animation_data.action = None
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act, do_unlink=True)


def bake_fluid_actions(arm_obj, specs: list, scale_factor: float):
    """
    specs: list of dicts:
      {
        "name": str,
        "keys": [(frame, pose_dict), ...],
        "overrides": { bone_name: [(frame, val), ...] },   # optional staggered bone curves
        "cyclic": bool,                                    # continuous tangent across loop seam
        "linear_bones": set[str],                          # e.g. {"Root"} for constant-speed spin
      }
    """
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
        linear_bones = spec.get("linear_bones") or set()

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

        # Configure smooth Bezier handles, linear spin channels, and cyclic wrap-around tangents
        for fc in _iter_fcurves(act):
            is_linear = any(f'pose.bones["{lb}"]' in fc.data_path for lb in linear_bones)
            for kp in fc.keyframe_points:
                if is_linear:
                    kp.interpolation = "LINEAR"
                else:
                    kp.interpolation = "BEZIER"
                    kp.handle_left_type = "AUTO_CLAMPED"
                    kp.handle_right_type = "AUTO_CLAMPED"
            if cyclic and not is_linear and len(fc.keyframe_points) >= 3:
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
        track.mute = True
        actions[name] = act

    return actions


def apply_carry_clearance_specs(specs: list, guard: dict, offsets: dict, carry_actions: set):
    """Applies weapon carry-clearance offsets to both main keys AND bone overrides cleanly."""
    # First shift main keys via existing `carry_clearance` logic
    pairs = [(s["name"], s["keys"]) for s in specs]
    shifted_pairs = carry_clearance(pairs, guard, offsets, carry_actions)
    for spec, (_, new_keys) in zip(specs, shifted_pairs):
        spec["keys"] = new_keys
        overrides = spec.get("overrides")
        if overrides and spec["name"] in carry_actions:
            for bone, off in offsets.items():
                if bone in overrides:
                    overrides[bone] = _shift_override_entries(overrides[bone], off)
        elif overrides:
            # Also shift frame 1 & end guard keys in attack overrides if they match guard!
            for bone, off in offsets.items():
                if bone in overrides:
                    g_val = guard.get(bone, (0, 0, 0))
                    dp, dy, dr = off
                    new_ov = []
                    for f, val in overrides[bone]:
                        if val == g_val:
                            new_ov.append((f, (val[0] + dp, val[1] + dy, val[2] + dr)))
                        else:
                            new_ov.append((f, val))
                    overrides[bone] = new_ov


# =============================================================================
# 1. CENTINELA ESPADA (`GothicSentinel`, 14 bones, scale = 1.0)
#    Clips: Idle_Detailed (60f), Walk_Detailed (32f), Attack_Combo (48f, impact=9),
#           PhantomStep (36f, from=6..16), Hitstun (20f), Death_Detailed (44f)
# =============================================================================
def sentinel_specs():
    guard = {
        "Root": ((0, -4, 0), (0, 0, -0.07)),
        "Spine": (5, -5, -1),
        "Chest": (4, -6, 1),
        "Head": (-6, 12, 0),
        "Cloak_Tail": (7, 0, 2),
        "Thigh_L": (-16, 0, 3),
        "Shin_L": (22, 0, 0),
        "Thigh_R": (-9, 0, -3),
        "Shin_R": (14, 0, 0),
        "UpperArm_L": (-12, -10, 7),
        "Forearm_L": (-16, -12, 0),
        "UpperArm_R": (8, 7, -7),
        "Forearm_R": (-18, 5, 0),
        "Sword": (-7, 0, -3),
    }

    walk_f1 = {
        "Root": ((3, 10, -4), (0.04, 0.0, -0.09)),
        "Spine": (7, -6, 3),
        "Chest": (6, -13, -3),
        "Head": (-8, 9, 0),
        "Cloak_Tail": (12, 4, 4),
        "Thigh_L": (-33, 0, 2),
        "Shin_L": (8, 0, 0),
        "Thigh_R": (25, 0, -2),
        "Shin_R": (28, 0, 0),
        "UpperArm_L": (8, -6, 7),
        "Forearm_L": (-16, -10, 0),
        "UpperArm_R": (-16, 5, -9),
        "Forearm_R": (-14, 3, 0),
        "Sword": (4, 0, -2),
    }

    return [
        {
            "name": "Idle_Detailed",
            "cyclic": True,
            "keys": [
                (1, guard),
                (
                    16,
                    {
                        **guard,
                        "Root": ((0, -2, 1.8), (0.04, 0.01, -0.01)),
                        "Spine": (2, -3, 1.5),
                        "Chest": (-1, -3, 1.5),
                        "Head": (-2, 17, -2),
                        "UpperArm_L": (-16, -12, 10),
                        "Forearm_L": (-21, -14, 0),
                        "UpperArm_R": (3, 10, -10),
                        "Forearm_R": (-23, 7, 0),
                        "Thigh_L": (-13, 0, 3),
                        "Shin_L": (16, 0, 0),
                        "Thigh_R": (-7, 0, -3),
                        "Shin_R": (10, 0, 0),
                    },
                ),
                (
                    31,
                    {
                        **guard,
                        "Root": ((0, -6, -1.8), (-0.04, -0.01, -0.10)),
                        "Spine": (7, -8, -2),
                        "Chest": (6, -9, -1),
                        "Head": (-7, 6, 2),
                        "UpperArm_L": (-8, -7, 5),
                        "Forearm_L": (-12, -9, 0),
                        "UpperArm_R": (11, 5, -5),
                        "Forearm_R": (-14, 3, 0),
                        "Thigh_L": (-18, 0, 3),
                        "Shin_L": (26, 0, 0),
                        "Thigh_R": (-11, 0, -3),
                        "Shin_R": (18, 0, 0),
                    },
                ),
                (
                    46,
                    {
                        **guard,
                        "Root": ((0, -3, 1.2), (0.03, 0.01, -0.02)),
                        "Spine": (2, -4, 1),
                        "Chest": (0, -2, 1),
                        "Head": (-3, -6, 1),
                        "UpperArm_L": (-15, -11, 9),
                        "Forearm_L": (-20, -13, 0),
                        "UpperArm_R": (4, 9, -9),
                        "Forearm_R": (-22, 6, 0),
                        "Thigh_L": (-14, 0, 3),
                        "Shin_L": (18, 0, 0),
                        "Thigh_R": (-8, 0, -3),
                        "Shin_R": (12, 0, 0),
                    },
                ),
                (61, guard),
            ],
            "overrides": {
                "Sword": [(1, (-7, 0, -3)), (19, (-14, 3, -6)), (34, (-3, -3, -1)), (49, (-13, 2, -5)), (61, (-7, 0, -3))],
                "Cloak_Tail": [(1, (7, 0, 2)), (20, (16, 3, 5)), (35, (4, -3, -2)), (50, (17, 2, 4)), (61, (7, 0, 2))],
            },
        },
        {
            "name": "Walk_Detailed",
            "cyclic": True,
            "keys": [
                (1, walk_f1),
                # F5: Left Down (armored weight absorption!)
                (
                    5,
                    {
                        "Root": ((5, 6, -6), (0.08, 0.0, -0.21)),
                        "Spine": (10, -3, 5),
                        "Chest": (9, -8, -4),
                        "Head": (-12, 5, 1),
                        "Thigh_L": (-25, 0, 2),
                        "Shin_L": (34, 0, 0),
                        "Thigh_R": (10, 0, -2),
                        "Shin_R": (50, 0, 0),
                        "UpperArm_L": (3, -9, 8),
                        "Forearm_L": (-23, -12, 0),
                        "UpperArm_R": (-11, 3, -12),
                        "Forearm_R": (-18, 3, 0),
                    },
                ),
                # F9: Left Passing (hip rise, right knee driving forward)
                (
                    9,
                    {
                        "Root": ((2, -2, 2), (0.04, 0.0, 0.05)),
                        "Spine": (6, 1, -1),
                        "Chest": (4, 1, 1),
                        "Head": (-6, 0, 0),
                        "Thigh_L": (4, 0, 2),
                        "Shin_L": (6, 0, 0),
                        "Thigh_R": (-31, 0, -2),
                        "Shin_R": (48, 0, 0),
                        "UpperArm_L": (-9, -11, 7),
                        "Forearm_L": (-20, -10, 0),
                        "UpperArm_R": (5, 5, -9),
                        "Forearm_R": (-13, 3, 0),
                    },
                ),
                # F13: Left Up / push-off reach
                (
                    13,
                    {
                        "Root": ((4, -7, 4), (-0.01, 0.0, 0.06)),
                        "Spine": (6, 4, -3),
                        "Chest": (5, 9, 2),
                        "Head": (-7, -6, 0),
                        "Thigh_L": (18, 0, 2),
                        "Shin_L": (14, 0, 0),
                        "Thigh_R": (-35, 0, -2),
                        "Shin_R": (16, 0, 0),
                        "UpperArm_L": (-17, -13, 9),
                        "Forearm_L": (-18, -10, 0),
                        "UpperArm_R": (11, 7, -11),
                        "Forearm_R": (-10, 2, 0),
                    },
                ),
                # F17: Right Contact
                (
                    17,
                    {
                        "Root": ((3, -10, 4), (-0.04, 0.0, -0.09)),
                        "Spine": (7, 6, -3),
                        "Chest": (6, 13, 3),
                        "Head": (-8, -9, 0),
                        "Thigh_L": (25, 0, 2),
                        "Shin_L": (28, 0, 0),
                        "Thigh_R": (-33, 0, -2),
                        "Shin_R": (8, 0, 0),
                        "UpperArm_L": (-20, -13, 10),
                        "Forearm_L": (-20, -10, 0),
                        "UpperArm_R": (13, 8, -11),
                        "Forearm_R": (-11, 2, 0),
                    },
                ),
                # F21: Right Down
                (
                    21,
                    {
                        "Root": ((5, -6, 6), (-0.08, 0.0, -0.21)),
                        "Spine": (10, 3, -5),
                        "Chest": (9, 8, 4),
                        "Head": (-12, -5, -1),
                        "Thigh_L": (10, 0, 2),
                        "Shin_L": (50, 0, 0),
                        "Thigh_R": (-25, 0, -2),
                        "Shin_R": (34, 0, 0),
                        "UpperArm_L": (-15, -11, 10),
                        "Forearm_L": (-26, -12, 0),
                        "UpperArm_R": (8, 5, -12),
                        "Forearm_R": (-16, 2, 0),
                    },
                ),
                # F25: Right Passing
                (
                    25,
                    {
                        "Root": ((2, 2, -2), (-0.04, 0.0, 0.05)),
                        "Spine": (6, -1, 1),
                        "Chest": (4, -1, -1),
                        "Head": (-6, 0, 0),
                        "Thigh_L": (-31, 0, 2),
                        "Shin_L": (48, 0, 0),
                        "Thigh_R": (4, 0, -2),
                        "Shin_R": (6, 0, 0),
                        "UpperArm_L": (-5, -9, 7),
                        "Forearm_L": (-20, -10, 0),
                        "UpperArm_R": (-6, 5, -9),
                        "Forearm_R": (-14, 3, 0),
                    },
                ),
                # F29: Right Up
                (
                    29,
                    {
                        "Root": ((4, 7, -4), (0.01, 0.0, 0.06)),
                        "Spine": (6, -4, 3),
                        "Chest": (5, -9, -2),
                        "Head": (-7, 6, 0),
                        "Thigh_L": (-35, 0, 2),
                        "Shin_L": (16, 0, 0),
                        "Thigh_R": (18, 0, -2),
                        "Shin_R": (14, 0, 0),
                        "UpperArm_L": (4, -6, 7),
                        "Forearm_L": (-16, -10, 0),
                        "UpperArm_R": (-14, 5, -9),
                        "Forearm_R": (-13, 3, 0),
                    },
                ),
                (33, walk_f1),
            ],
            "overrides": {
                "Sword": [(1, (4, 0, -2)), (7, (11, -3, -5)), (15, (-2, 2, -1)), (23, (12, 3, -5)), (31, (3, 0, -2)), (33, (4, 0, -2))],
                "Cloak_Tail": [(1, (10, -2, -2)), (5, (18, 6, 6)), (13, (9, 2, 2)), (21, (18, -6, -6)), (29, (9, -2, -2)), (33, (10, -2, -2))],
            },
        },
        {
            "name": "Attack_Combo",
            "cyclic": False,
            "keys": [
                (1, guard),
                # F5: Early weight-shift ease-in
                (
                    5,
                    {
                        **guard,
                        "Root": ((-2, -12, -2), (0.06, 0.10, -0.14)),
                        "Spine": (-1, -14, -2),
                        "Chest": (-4, -18, -3),
                        "Head": (4, 24, 0),
                        "Thigh_L": (-22, 0, 4),
                        "Shin_L": (26, 0, 0),
                        "Thigh_R": (8, 0, -4),
                        "Shin_R": (16, 0, 0),
                        "UpperArm_L": (-18, -16, 9),
                        "Forearm_L": (-24, -18, 0),
                        "UpperArm_R": (-34, -16, -18),
                        "Forearm_R": (-32, -6, 0),
                    },
                ),
                # F10 (0-based 9 = exact `impact` handover!): Deep coiled overhead windup peak!
                (
                    10,
                    {
                        **guard,
                        "Root": ((-4, -20, -4), (0.10, 0.22, -0.22)),
                        "Spine": (-6, -20, -4),
                        "Chest": (-12, -26, -5),
                        "Head": (14, 42, -2),
                        "Thigh_L": (-28, 0, 5),
                        "Shin_L": (34, 0, 0),
                        "Thigh_R": (20, 0, -5),
                        "Shin_R": (22, 0, 0),
                        "UpperArm_L": (-26, -22, 11),
                        "Forearm_L": (-30, -24, 0),
                        "UpperArm_R": (-76, -26, -26),
                        "Forearm_R": (-42, -12, 0),
                    },
                ),
                # F13: Breakdown mid-slash (hips snap ahead while sword arm whips!)
                (
                    13,
                    {
                        **guard,
                        "Root": ((6, 10, 4), (-0.04, -0.24, -0.18)),
                        "Spine": (8, 10, 3),
                        "Chest": (6, 4, 2),
                        "Head": (-10, -12, 0),
                        "Thigh_L": (8, 0, 3),
                        "Shin_L": (18, 0, 0),
                        "Thigh_R": (-28, 0, -3),
                        "Shin_R": (28, 0, 0),
                        "UpperArm_L": (6, 8, 16),
                        "Forearm_L": (-14, 0, 0),
                        "UpperArm_R": (-56, 12, -8),
                        "Forearm_R": (-16, 8, 0),
                    },
                ),
                # F16: Hit 1 Explosive diagonal cleave follow-through!
                (
                    16,
                    {
                        **guard,
                        "Root": ((8, 18, 5), (-0.08, -0.40, -0.14)),
                        "Spine": (10, 16, 4),
                        "Chest": (12, 22, 5),
                        "Head": (-16, -32, 2),
                        "Thigh_L": (22, 0, 3),
                        "Shin_L": (14, 0, 0),
                        "Thigh_R": (-34, 0, -3),
                        "Shin_R": (36, 0, 0),
                        "UpperArm_L": (20, 18, 22),
                        "Forearm_L": (-10, 10, 0),
                        "UpperArm_R": (-42, 36, 14),
                        "Forearm_R": (-14, 16, 0),
                    },
                ),
                # F24: Hit 2 Low-left reverse load
                (
                    24,
                    {
                        **guard,
                        "Root": ((10, 24, 6), (-0.10, -0.30, -0.26)),
                        "Spine": (14, 22, 5),
                        "Chest": (14, 30, 7),
                        "Head": (-20, -44, 2),
                        "Thigh_L": (14, 0, 4),
                        "Shin_L": (28, 0, 0),
                        "Thigh_R": (-38, 0, -4),
                        "Shin_R": (46, 0, 0),
                        "UpperArm_L": (12, 14, 18),
                        "Forearm_L": (-24, -8, 0),
                        "UpperArm_R": (-22, 52, 26),
                        "Forearm_R": (-26, 20, 0),
                    },
                ),
                # F28: Hit 2 Breakdown mid-arc
                (
                    28,
                    {
                        **guard,
                        "Root": ((6, -6, -3), (0.02, -0.44, -0.14)),
                        "Spine": (8, -6, -2),
                        "Chest": (8, -10, -3),
                        "Head": (-10, 20, 0),
                        "Thigh_L": (-20, 0, 4),
                        "Shin_L": (24, 0, 0),
                        "Thigh_R": (8, 0, -4),
                        "Shin_R": (20, 0, 0),
                        "UpperArm_L": (-12, -16, 10),
                        "Forearm_L": (-26, -18, 0),
                        "UpperArm_R": (-52, -10, -10),
                        "Forearm_R": (-14, -4, 0),
                    },
                ),
                # F31: Hit 2 Backhand Finisher Peak!
                (
                    31,
                    {
                        **guard,
                        "Root": ((4, -22, -5), (0.08, -0.50, -0.06)),
                        "Spine": (6, -18, -4),
                        "Chest": (4, -28, -6),
                        "Head": (-12, 42, -2),
                        "Thigh_L": (-28, 0, 4),
                        "Shin_L": (24, 0, 0),
                        "Thigh_R": (20, 0, -4),
                        "Shin_R": (16, 0, 0),
                        "UpperArm_L": (-24, -26, 12),
                        "Forearm_L": (-24, -22, 0),
                        "UpperArm_R": (-52, -46, -32),
                        "Forearm_R": (-10, -18, 0),
                    },
                ),
                # F38: Springy recoil settle
                (
                    38,
                    {
                        **guard,
                        "Root": ((2, -14, -2), (0.04, -0.24, -0.12)),
                        "Spine": (6, -12, -2),
                        "Chest": (4, -18, -2),
                        "Head": (-8, 28, 0),
                        "Thigh_L": (-20, 0, 3),
                        "Shin_L": (24, 0, 0),
                        "Thigh_R": (6, 0, -3),
                        "Shin_R": (16, 0, 0),
                        "UpperArm_L": (-16, -16, 9),
                        "Forearm_L": (-20, -14, 0),
                        "UpperArm_R": (-14, -20, -14),
                        "Forearm_R": (-12, -4, 0),
                    },
                ),
                (49, guard),
            ],
            "overrides": {
                "Sword": [
                    (1, (-7, 0, -3)),
                    (10, (-38, -6, -16)),
                    (13, (-26, -4, -10)),
                    (16, (16, 18, 14)),
                    (24, (-20, 24, 16)),
                    (28, (-18, 10, 6)),
                    (31, (16, -24, -16)),
                    (38, (4, -10, -6)),
                    (49, (-7, 0, -3)),
                ],
                "Cloak_Tail": [
                    (1, (7, 0, 2)),
                    (12, (24, 20, 14)),
                    (19, (22, -22, -14)),
                    (27, (12, -18, -10)),
                    (34, (26, 22, 16)),
                    (42, (11, 6, 4)),
                    (49, (7, 0, 2)),
                ],
            },
        },
        {
            "name": "PhantomStep",
            "cyclic": False,
            "keys": [
                (1, guard),
                (
                    7,
                    {
                        **guard,
                        "Root": ((6, -10, 0), (0.0, 0.16, -0.48)),
                        "Spine": (24, -12, 0),
                        "Chest": (20, -16, 0),
                        "Head": (-34, 26, 0),
                        "Thigh_L": (-50, 0, 6),
                        "Shin_L": (68, 0, 0),
                        "Thigh_R": (-18, 0, -6),
                        "Shin_R": (58, 0, 0),
                        "UpperArm_L": (-22, -28, 12),
                        "Forearm_L": (-30, -24, 0),
                        "UpperArm_R": (30, -22, -28),
                        "Forearm_R": (-16, -12, 0),
                    },
                ),
                (
                    12,
                    {
                        **guard,
                        "Root": ((10, -14, -3), (0.0, -0.34, -0.32)),
                        "Spine": (24, -14, -2),
                        "Chest": (20, -18, -2),
                        "Head": (-36, 30, 0),
                        "Thigh_L": (-42, 0, 5),
                        "Shin_L": (48, 0, 0),
                        "Thigh_R": (38, 0, -5),
                        "Shin_R": (40, 0, 0),
                        "UpperArm_L": (-16, -24, 14),
                        "Forearm_L": (-26, -22, 0),
                        "UpperArm_R": (36, -24, -34),
                        "Forearm_R": (-18, -12, 0),
                    },
                ),
                (
                    17,
                    {
                        **guard,
                        "Root": ((10, -16, -4), (0.0, -0.66, -0.26)),
                        "Spine": (22, -16, -2),
                        "Chest": (18, -20, -2),
                        "Head": (-34, 32, 0),
                        "Thigh_L": (-36, 0, 4),
                        "Shin_L": (40, 0, 0),
                        "Thigh_R": (48, 0, -4),
                        "Shin_R": (36, 0, 0),
                        "UpperArm_L": (-14, -22, 14),
                        "Forearm_L": (-24, -20, 0),
                        "UpperArm_R": (34, -24, -38),
                        "Forearm_R": (-16, -12, 0),
                    },
                ),
                (
                    23,
                    {
                        **guard,
                        "Root": ((8, 20, 6), (-0.06, -0.82, -0.16)),
                        "Spine": (12, 18, 4),
                        "Chest": (12, 26, 6),
                        "Head": (-20, -38, 2),
                        "Thigh_L": (24, 0, 4),
                        "Shin_L": (18, 0, 0),
                        "Thigh_R": (-40, 0, -4),
                        "Shin_R": (40, 0, 0),
                        "UpperArm_L": (18, 20, 24),
                        "Forearm_L": (-12, 10, 0),
                        "UpperArm_R": (-48, 40, 16),
                        "Forearm_R": (-14, 18, 0),
                    },
                ),
                (37, guard),
            ],
            "overrides": {
                "Sword": [(1, (-7, 0, -3)), (7, (-14, -10, -8)), (17, (-18, -14, -12)), (23, (18, 20, 16)), (37, (-7, 0, -3))],
                "Cloak_Tail": [(1, (7, 0, 2)), (8, (-6, 0, 4)), (16, (18, 6, 8)), (26, (22, -22, -14)), (37, (7, 0, 2))],
            },
        },
        {
            "name": "Hitstun",
            "cyclic": False,
            "keys": [
                (1, guard),
                (
                    4,
                    {
                        **guard,
                        "Root": ((-6, 8, 4), (0.04, 0.32, -0.16)),
                        "Spine": (-16, 12, 6),
                        "Chest": (-22, 18, 7),
                        "Thigh_L": (-24, 0, 8),
                        "Shin_L": (26, 0, 0),
                        "Thigh_R": (12, 0, -8),
                        "Shin_R": (22, 0, 0),
                        "UpperArm_L": (-28, 22, 30),
                        "Forearm_L": (-18, 14, 0),
                        "UpperArm_R": (-34, -24, -30),
                        "Forearm_R": (-20, -14, 0),
                    },
                ),
                (
                    11,
                    {
                        **guard,
                        "Root": ((-2, 4, 2), (0.02, 0.14, -0.12)),
                        "Spine": (-4, 4, 2),
                        "Chest": (-6, 6, 2),
                        "Thigh_L": (-18, 0, 4),
                        "Shin_L": (22, 0, 0),
                        "Thigh_R": (-2, 0, -4),
                        "Shin_R": (16, 0, 0),
                        "UpperArm_L": (-14, 4, 14),
                        "Forearm_L": (-16, -2, 0),
                        "UpperArm_R": (-10, -4, -14),
                        "Forearm_R": (-16, 0, 0),
                    },
                ),
                (21, guard),
            ],
            "overrides": {
                "Head": [(1, (-6, 12, 0)), (6, (-28, -22, -10)), (13, (-10, -4, 0)), (21, (-6, 12, 0))],
                "Sword": [(1, (-7, 0, -3)), (6, (-22, -10, -12)), (13, (-10, -4, -4)), (21, (-7, 0, -3))],
                "Cloak_Tail": [(1, (7, 0, 2)), (5, (-14, -14, -8)), (13, (18, 8, 6)), (21, (7, 0, 2))],
            },
        },
        {
            "name": "Death_Detailed",
            "cyclic": False,
            "keys": [
                (1, guard),
                (
                    7,
                    {
                        **guard,
                        "Root": ((-14, 4, 2), (0.0, 0.28, -0.16)),
                        "Spine": (-12, -8, 0),
                        "Chest": (-18, -12, 0),
                        "Head": (-24, 14, 0),
                        "Thigh_L": (-22, 0, 6),
                        "Shin_L": (28, 0, 0),
                        "Thigh_R": (14, 0, -6),
                        "Shin_R": (22, 0, 0),
                        "UpperArm_L": (-24, 18, 26),
                        "Forearm_L": (-24, 10, 0),
                        "UpperArm_R": (-30, -20, -28),
                        "Forearm_R": (-26, -12, 0),
                    },
                ),
                (
                    17,
                    {
                        **guard,
                        "Root": ((10, -4, 0), (0.0, 0.44, -0.84)),
                        "Spine": (20, -6, 0),
                        "Chest": (22, -8, 0),
                        "Head": (14, 6, 0),
                        "Thigh_L": (-66, 0, 6),
                        "Shin_L": (70, 0, 0),
                        "Thigh_R": (8, 0, -6),
                        "Shin_R": (90, 0, 0),
                        "UpperArm_L": (-8, -14, 18),
                        "Forearm_L": (-14, -8, 0),
                        "UpperArm_R": (12, -8, -18),
                        "Forearm_R": (10, 0, 0),
                    },
                ),
                (
                    32,
                    {
                        **guard,
                        "Root": ((-85, 6, 0), (0.0, 1.52, -1.82)),
                        "Spine": (-3, 0, 0),
                        "Chest": (-3, 0, 0),
                        "Head": (-10, -10, 0),
                        "Thigh_L": (-10, 0, 10),
                        "Shin_L": (14, 0, 0),
                        "Thigh_R": (-4, 0, -12),
                        "Shin_R": (10, 0, 0),
                        "UpperArm_L": (-12, 14, 38),
                        "Forearm_L": (-18, 10, 0),
                        "UpperArm_R": (-16, -16, -42),
                        "Forearm_R": (-14, -10, 0),
                    },
                ),
                (
                    45,
                    {
                        **guard,
                        "Root": ((-87, 6, 0), (0.0, 1.55, -1.85)),
                        "Spine": (0, 0, 0),
                        "Chest": (0, 0, 0),
                        "Head": (-8, -12, 0),
                        "Thigh_L": (-8, 0, 12),
                        "Shin_L": (10, 0, 0),
                        "Thigh_R": (-2, 0, -14),
                        "Shin_R": (6, 0, 0),
                        "UpperArm_L": (-8, 16, 44),
                        "Forearm_L": (-14, 12, 0),
                        "UpperArm_R": (-12, -18, -48),
                        "Forearm_R": (-10, -12, 0),
                    },
                ),
            ],
            "overrides": {
                "Sword": [(1, (-7, 0, -3)), (8, (-14, 0, -6)), (18, (18, 0, 4)), (35, (22, -12, 0)), (45, (26, -16, 0))],
                "Cloak_Tail": [(1, (7, 0, 2)), (9, (-10, 0, 0)), (19, (-6, 0, 4)), (34, (12, 0, 0)), (45, (-3, 0, 0))],
            },
        },
    ]


# =============================================================================
# 2. CENTINELA DOBLE HOJA (`GothicDual`, 15 bones, scale = 1.28)
#    Clips: Idle_Dual (56f), Walk_Dual (28f), Attack_CrossSlash (42f, impact=9),
#           Tornado_Spin (24f), Hitstun (20f), Death_Dual (40f)
# =============================================================================
def dual_specs():
    guard = {
        "Root": ((2, -6, 0), (0, 0, -0.22)),
        "Spine": (10, -10, -1),
        "Chest": (8, -10, 1),
        "Head": (-14, 18, 0),
        "Cloak_Tail": (12, -10, 6),
        "Thigh_L": (-28, 0, 8),
        "Shin_L": (36, 0, 0),
        "Thigh_R": (-10, 0, -10),
        "Shin_R": (24, 0, 0),
        "UpperArm_L": (-64, 24, 34),
        "Forearm_L": (-22, 12, 0),
        "Sword_L": (-14, 10, 8),
        "UpperArm_R": (10, -16, -24),
        "Forearm_R": (-14, -8, 0),
        "Sword_R": (8, -6, -8),
    }

    walk_f1 = {
        "Root": ((5, 13, -5), (0.04, 0.0, -0.18)),
        "Spine": (14, -7, 4),
        "Chest": (12, -17, -4),
        "Head": (-20, 12, 0),
        "Cloak_Tail": (18, 6, 7),
        "Thigh_L": (-38, 0, 4),
        "Shin_L": (12, 0, 0),
        "Thigh_R": (30, 0, -4),
        "Shin_R": (38, 0, 0),
        "UpperArm_L": (20, 12, 18),
        "Forearm_L": (-26, 8, 0),
        "Sword_L": (6, 0, 0),
        "UpperArm_R": (-30, -14, -18),
        "Forearm_R": (-24, -8, 0),
        "Sword_R": (6, 0, 0),
    }

    specs = [
        {
            "name": "Idle_Dual",
            "cyclic": True,
            "keys": [
                (1, guard),
                (
                    15,
                    {
                        **guard,
                        "Root": ((0, -2, 2.5), (0.05, 0.02, -0.13)),
                        "Spine": (7, -6, 2),
                        "Chest": (5, -6, 1),
                        "Head": (-10, 24, -3),
                        "Thigh_L": (-24, 0, 8),
                        "Shin_L": (29, 0, 0),
                        "Thigh_R": (-8, 0, -10),
                        "Shin_R": (19, 0, 0),
                        "UpperArm_L": (-72, 28, 40),
                        "Forearm_L": (-28, 14, 0),
                        "UpperArm_R": (4, -12, -30),
                        "Forearm_R": (-20, -10, 0),
                    },
                ),
                (
                    29,
                    {
                        **guard,
                        "Root": ((4, -9, -2.5), (-0.05, -0.02, -0.26)),
                        "Spine": (13, -13, -2),
                        "Chest": (11, -14, -1),
                        "Head": (-18, 14, 3),
                        "Thigh_L": (-32, 0, 8),
                        "Shin_L": (42, 0, 0),
                        "Thigh_R": (-13, 0, -10),
                        "Shin_R": (30, 0, 0),
                        "UpperArm_L": (-58, 20, 30),
                        "Forearm_L": (-18, 10, 0),
                        "UpperArm_R": (14, -20, -22),
                        "Forearm_R": (-12, -6, 0),
                    },
                ),
                (
                    43,
                    {
                        **guard,
                        "Root": ((1, -4, 2.0), (0.04, 0.01, -0.15)),
                        "Spine": (8, -8, 1),
                        "Chest": (6, -7, 1),
                        "Head": (-11, 2, -2),
                        "Thigh_L": (-25, 0, 8),
                        "Shin_L": (31, 0, 0),
                        "Thigh_R": (-8, 0, -10),
                        "Shin_R": (21, 0, 0),
                        "UpperArm_L": (-68, 26, 38),
                        "Forearm_L": (-25, 13, 0),
                        "UpperArm_R": (6, -14, -28),
                        "Forearm_R": (-18, -9, 0),
                    },
                ),
                (57, guard),
            ],
            "overrides": {
                "Sword_L": [(1, (-14, 10, 8)), (18, (-22, 16, 12)), (32, (-8, 6, 4)), (46, (-20, 14, 10)), (57, (-14, 10, 8))],
                "Sword_R": [(1, (8, -6, -8)), (18, (2, -12, -14)), (32, (14, -2, -4)), (46, (4, -10, -12)), (57, (8, -6, -8))],
                "Cloak_Tail": [(1, (12, -10, 6)), (19, (22, -18, 12)), (33, (8, -6, 2)), (47, (20, -14, 10)), (57, (12, -10, 6))],
            },
        },
        {
            "name": "Walk_Dual",
            "cyclic": True,
            "keys": [
                (1, walk_f1),
                # F4: Left Down (agile predator compression)
                (
                    4,
                    {
                        "Root": ((7, 8, -7), (0.08, 0.0, -0.30)),
                        "Spine": (18, -4, 6),
                        "Chest": (15, -10, -5),
                        "Head": (-24, 6, 2),
                        "Thigh_L": (-30, 0, 4),
                        "Shin_L": (42, 0, 0),
                        "Thigh_R": (14, 0, -4),
                        "Shin_R": (60, 0, 0),
                        "UpperArm_L": (14, 10, 20),
                        "Forearm_L": (-32, 10, 0),
                        "UpperArm_R": (-22, -12, -20),
                        "Forearm_R": (-28, -10, 0),
                    },
                ),
                # F8: Left Passing
                (
                    8,
                    {
                        "Root": ((4, -2, 2), (0.04, 0.0, -0.02)),
                        "Spine": (11, 2, -2),
                        "Chest": (9, 2, 2),
                        "Head": (-14, -2, 0),
                        "Thigh_L": (8, 0, 4),
                        "Shin_L": (10, 0, 0),
                        "Thigh_R": (-38, 0, -4),
                        "Shin_R": (58, 0, 0),
                        "UpperArm_L": (-12, 14, 22),
                        "Forearm_L": (-26, 8, 0),
                        "UpperArm_R": (12, -14, -22),
                        "Forearm_R": (-22, -8, 0),
                    },
                ),
                # F12: Left Up
                (
                    12,
                    {
                        "Root": ((5, -9, 4), (-0.02, 0.0, 0.00)),
                        "Spine": (12, 6, -3),
                        "Chest": (11, 12, 3),
                        "Head": (-17, -8, 0),
                        "Thigh_L": (22, 0, 4),
                        "Shin_L": (18, 0, 0),
                        "Thigh_R": (-40, 0, -4),
                        "Shin_R": (22, 0, 0),
                        "UpperArm_L": (-26, 14, 19),
                        "Forearm_L": (-24, 8, 0),
                        "UpperArm_R": (18, -12, -19),
                        "Forearm_R": (-22, -8, 0),
                    },
                ),
                # F15: Right Contact
                (
                    15,
                    {
                        "Root": ((5, -13, 5), (-0.04, 0.0, -0.18)),
                        "Spine": (14, 7, -4),
                        "Chest": (12, 17, 4),
                        "Head": (-20, -12, 0),
                        "Thigh_L": (30, 0, 4),
                        "Shin_L": (38, 0, 0),
                        "Thigh_R": (-38, 0, -4),
                        "Shin_R": (12, 0, 0),
                        "UpperArm_L": (-30, 14, 18),
                        "Forearm_L": (-24, 8, 0),
                        "UpperArm_R": (20, -12, -18),
                        "Forearm_R": (-26, -8, 0),
                    },
                ),
                # F18: Right Down
                (
                    18,
                    {
                        "Root": ((7, -8, 7), (-0.08, 0.0, -0.30)),
                        "Spine": (18, 4, -6),
                        "Chest": (15, 10, 5),
                        "Head": (-24, -6, -2),
                        "Thigh_L": (14, 0, 4),
                        "Shin_L": (60, 0, 0),
                        "Thigh_R": (-30, 0, -4),
                        "Shin_R": (42, 0, 0),
                        "UpperArm_L": (-22, 12, 20),
                        "Forearm_L": (-28, 10, 0),
                        "UpperArm_R": (14, -10, -20),
                        "Forearm_R": (-32, -10, 0),
                    },
                ),
                # F22: Right Passing
                (
                    22,
                    {
                        "Root": ((4, 2, -2), (-0.04, 0.0, -0.02)),
                        "Spine": (11, -2, 2),
                        "Chest": (9, -2, -2),
                        "Head": (-14, 2, 0),
                        "Thigh_L": (-38, 0, 4),
                        "Shin_L": (58, 0, 0),
                        "Thigh_R": (8, 0, -4),
                        "Shin_R": (10, 0, 0),
                        "UpperArm_L": (12, 14, 22),
                        "Forearm_L": (-22, 8, 0),
                        "UpperArm_R": (-12, -14, -22),
                        "Forearm_R": (-26, -8, 0),
                    },
                ),
                # F26: Right Up
                (
                    26,
                    {
                        "Root": ((5, 9, -4), (0.02, 0.0, 0.00)),
                        "Spine": (12, -6, 3),
                        "Chest": (11, -12, -3),
                        "Head": (-17, 8, 0),
                        "Thigh_L": (-40, 0, 4),
                        "Shin_L": (22, 0, 0),
                        "Thigh_R": (22, 0, -4),
                        "Shin_R": (18, 0, 0),
                        "UpperArm_L": (18, 12, 19),
                        "Forearm_L": (-22, 8, 0),
                        "UpperArm_R": (-26, -14, -19),
                        "Forearm_R": (-24, -8, 0),
                    },
                ),
                (29, walk_f1),
            ],
            "overrides": {
                "Sword_L": [(1, (6, 0, 0)), (6, (16, 4, 4)), (13, (-4, -2, 0)), (20, (14, -4, -4)), (27, (5, 0, 0)), (29, (6, 0, 0))],
                "Sword_R": [(1, (6, 0, 0)), (6, (-4, 2, 0)), (13, (16, -4, -4)), (20, (-4, -2, 0)), (27, (12, 4, 4)), (29, (6, 0, 0))],
                "Cloak_Tail": [(1, (16, -4, -4)), (5, (24, 10, 8)), (12, (14, 4, 4)), (19, (24, -10, -8)), (26, (14, -4, -4)), (29, (16, -4, -4))],
            },
        },
        {
            "name": "Attack_CrossSlash",
            "cyclic": False,
            "keys": [
                (1, guard),
                # F5: Coiled crouch gather
                (
                    5,
                    {
                        **guard,
                        "Root": ((-2, 0, 0), (0, 0.10, -0.18)),
                        "Spine": (-3, 0, 0),
                        "Chest": (-5, 0, 0),
                        "Head": (8, 0, 0),
                        "Thigh_L": (-26, 0, 8),
                        "Shin_L": (32, 0, 0),
                        "Thigh_R": (6, 0, -8),
                        "Shin_R": (22, 0, 0),
                        "UpperArm_L": (-54, 34, 38),
                        "Forearm_L": (-24, 16, 0),
                        "UpperArm_R": (-26, -32, -34),
                        "Forearm_R": (-20, -14, 0),
                    },
                ),
                # F10 (0-based 9 = exact `impact` handover!): Wide twin-wing anticipation flare!
                (
                    10,
                    {
                        **guard,
                        "Root": ((-6, 0, 0), (0, 0.24, -0.14)),
                        "Spine": (-10, 0, 0),
                        "Chest": (-14, 0, 0),
                        "Head": (18, 0, 0),
                        "Thigh_L": (-24, 0, 9),
                        "Shin_L": (28, 0, 0),
                        "Thigh_R": (18, 0, -9),
                        "Shin_R": (24, 0, 0),
                        "UpperArm_L": (-52, 46, 48),
                        "Forearm_L": (-26, 22, 0),
                        "UpperArm_R": (-52, -46, -48),
                        "Forearm_R": (-26, -22, 0),
                    },
                ),
                # F13: Breakdown mid-lunge (hips & chest snap forward as blades converge!)
                (
                    13,
                    {
                        **guard,
                        "Root": ((8, 0, 0), (0, -0.26, -0.24)),
                        "Spine": (14, 0, 0),
                        "Chest": (12, 0, 0),
                        "Head": (-20, 0, 0),
                        "Thigh_L": (8, 0, 6),
                        "Shin_L": (24, 0, 0),
                        "Thigh_R": (-30, 0, -6),
                        "Shin_R": (38, 0, 0),
                        "UpperArm_L": (-48, 4, 14),
                        "Forearm_L": (-20, 0, 0),
                        "UpperArm_R": (-48, -4, -14),
                        "Forearm_R": (-20, 0, 0),
                    },
                ),
                # F16: Explosive Twin X-Slash Impact!
                (
                    16,
                    {
                        **guard,
                        "Root": ((10, 0, 0), (0, -0.52, -0.28)),
                        "Spine": (20, 0, 0),
                        "Chest": (18, 0, 0),
                        "Head": (-28, 0, 0),
                        "Thigh_L": (22, 0, 6),
                        "Shin_L": (24, 0, 0),
                        "Thigh_R": (-38, 0, -6),
                        "Shin_R": (46, 0, 0),
                        "UpperArm_L": (-44, -40, -14),
                        "Forearm_L": (-18, -20, 0),
                        "UpperArm_R": (-44, 40, 14),
                        "Forearm_R": (-18, 20, 0),
                    },
                ),
                # F21: Coiled low cross hold before rip
                (
                    21,
                    {
                        **guard,
                        "Root": ((12, 0, 0), (0, -0.46, -0.32)),
                        "Spine": (22, 0, 0),
                        "Chest": (20, 0, 0),
                        "Head": (-30, 0, 0),
                        "Thigh_L": (18, 0, 7),
                        "Shin_L": (28, 0, 0),
                        "Thigh_R": (-40, 0, -7),
                        "Shin_R": (50, 0, 0),
                        "UpperArm_L": (-40, -44, -16),
                        "Forearm_L": (-24, -22, 0),
                        "UpperArm_R": (-40, 44, 16),
                        "Forearm_R": (-24, 22, 0),
                    },
                ),
                # F26: Explosive outward twin scissor rip follow-through!
                (
                    26,
                    {
                        **guard,
                        "Root": ((4, 0, 0), (0, -0.36, -0.14)),
                        "Spine": (8, 0, 0),
                        "Chest": (6, 0, 0),
                        "Head": (-12, 0, 0),
                        "Thigh_L": (-24, 0, 9),
                        "Shin_L": (28, 0, 0),
                        "Thigh_R": (14, 0, -9),
                        "Shin_R": (20, 0, 0),
                        "UpperArm_L": (-34, 52, 56),
                        "Forearm_L": (-8, 16, 0),
                        "UpperArm_R": (-34, -52, -56),
                        "Forearm_R": (-8, -16, 0),
                    },
                ),
                # F33: Springy settle
                (
                    33,
                    {
                        **guard,
                        "Root": ((2, -4, 0), (0, -0.18, -0.20)),
                        "Spine": (9, -6, 0),
                        "Chest": (8, -6, 0),
                        "Head": (-14, 10, 0),
                        "Thigh_L": (-26, 0, 8),
                        "Shin_L": (34, 0, 0),
                        "Thigh_R": (-4, 0, -9),
                        "Shin_R": (24, 0, 0),
                        "UpperArm_L": (-52, 34, 42),
                        "Forearm_L": (-16, 12, 0),
                        "UpperArm_R": (-8, -28, -32),
                        "Forearm_R": (-12, -10, 0),
                    },
                ),
                (43, guard),
            ],
            "overrides": {
                "Sword_L": [(1, (-14, 10, 8)), (10, (-28, 18, 14)), (13, (-22, 12, 8)), (16, (18, -24, -18)), (21, (-20, -24, -14)), (26, (14, 24, 18)), (43, (-14, 10, 8))],
                "Sword_R": [(1, (8, -6, -8)), (10, (-28, -18, -14)), (13, (-22, -12, -8)), (16, (18, 24, 18)), (21, (-20, 24, 14)), (26, (14, -24, -18)), (43, (8, -6, -8))],
                "Cloak_Tail": [(1, (12, -10, 6)), (11, (6, 0, 0)), (18, (28, 0, 0)), (28, (24, 0, 0)), (43, (12, -10, 6))],
            },
        },
        {
            # Constant-speed 360-degree dual-blade whirl (LINEAR Root yaw = zero 90-deg hiccup!)
            "name": "Tornado_Spin",
            "cyclic": True,
            "linear_bones": {"Root"},
            "keys": [
                (1, {"Root": ((0, 0, 0), (0, 0, -0.22)), "Spine": (13, 0, 0), "Chest": (11, 0, 0), "Head": (-18, 0, 0), "Cloak_Tail": (22, -24, 16), "Thigh_L": (-26, 0, -10), "Shin_L": (34, 0, 0), "Thigh_R": (22, 0, 10), "Shin_R": (30, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
                (7, {"Root": ((0, 90, 0), (0, 0, -0.18)), "Spine": (15, 0, 2), "Chest": (12, 0, 2), "Head": (-20, 0, 0), "Cloak_Tail": (26, -28, 20), "Thigh_L": (-22, 0, -10), "Shin_L": (30, 0, 0), "Thigh_R": (24, 0, 10), "Shin_R": (32, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
                (13, {"Root": ((0, 180, 0), (0, 0, -0.22)), "Spine": (13, 0, 0), "Chest": (11, 0, 0), "Head": (-18, 0, 0), "Cloak_Tail": (22, -24, 16), "Thigh_L": (-26, 0, -10), "Shin_L": (34, 0, 0), "Thigh_R": (22, 0, 10), "Shin_R": (30, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
                (19, {"Root": ((0, 270, 0), (0, 0, -0.18)), "Spine": (15, 0, -2), "Chest": (12, 0, -2), "Head": (-20, 0, 0), "Cloak_Tail": (26, -28, 20), "Thigh_L": (-22, 0, -10), "Shin_L": (30, 0, 0), "Thigh_R": (24, 0, 10), "Shin_R": (32, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
                (25, {"Root": ((0, 360, 0), (0, 0, -0.22)), "Spine": (13, 0, 0), "Chest": (11, 0, 0), "Head": (-18, 0, 0), "Cloak_Tail": (22, -24, 16), "Thigh_L": (-26, 0, -10), "Shin_L": (34, 0, 0), "Thigh_R": (22, 0, 10), "Shin_R": (30, 0, 0), "UpperArm_L": (-1, 1, -96), "Forearm_L": (8, 0, 7), "Sword_L": (32, 7, 24), "UpperArm_R": (-1, -1, 96), "Forearm_R": (8, 0, -7), "Sword_R": (32, -7, -24)}),
            ],
        },
        {
            "name": "Hitstun",
            "cyclic": False,
            "keys": [
                (1, guard),
                (4, {**guard, "Root": ((-6, 8, 4), (0.04, 0.32, -0.18)), "Spine": (-16, 12, 6), "Chest": (-22, 18, 7), "Thigh_L": (-22, 0, 8), "Shin_L": (26, 0, 0), "Thigh_R": (10, 0, -8), "Shin_R": (22, 0, 0), "UpperArm_L": (-28, 22, 34), "Forearm_L": (-18, 12, 0), "UpperArm_R": (-32, -22, -34), "Forearm_R": (-18, -12, 0)}),
                (11, {**guard, "Root": ((-1, 2, 1), (0.02, 0.14, -0.20)), "Spine": (2, 2, 2), "Chest": (0, 2, 2), "Thigh_L": (-24, 0, 8), "Shin_L": (32, 0, 0), "Thigh_R": (-2, 0, -9), "Shin_R": (22, 0, 0), "UpperArm_L": (-48, 22, 34), "Forearm_L": (-20, 12, 0), "UpperArm_R": (-8, -18, -28), "Forearm_R": (-16, -10, 0)}),
                (21, guard),
            ],
            "overrides": {
                "Head": [(1, (-14, 18, 0)), (6, (-28, -20, -8)), (13, (-14, 6, 0)), (21, (-14, 18, 0))],
                "Sword_L": [(1, (-14, 10, 8)), (6, (-20, 4, 0)), (21, (-14, 10, 8))],
                "Sword_R": [(1, (8, -6, -8)), (6, (-16, -4, 0)), (21, (8, -6, -8))],
                "Cloak_Tail": [(1, (12, -10, 6)), (5, (-12, -14, -8)), (13, (22, -4, 10)), (21, (12, -10, 6))],
            },
        },
        {
            "name": "Death_Dual",
            "cyclic": False,
            "keys": [
                (1, guard),
                (6, {**guard, "Root": ((-14, 8, 4), (0, 0.26, -0.16)), "Spine": (-12, -10, 0), "Chest": (-18, -14, 0), "Head": (-22, 14, 0), "Thigh_L": (-22, 0, 8), "Shin_L": (28, 0, 0), "Thigh_R": (14, 0, -8), "Shin_R": (22, 0, 0), "UpperArm_L": (-22, 20, 30), "Forearm_L": (-22, 12, 0), "UpperArm_R": (-26, -20, -30), "Forearm_R": (-22, -12, 0)}),
                (16, {**guard, "Root": ((10, -4, 0), (0, 0.40, -0.84)), "Spine": (20, -6, 0), "Chest": (22, -6, 0), "Head": (14, 4, 0), "Thigh_L": (-64, 0, 6), "Shin_L": (70, 0, 0), "Thigh_R": (6, 0, -6), "Shin_R": (88, 0, 0), "UpperArm_L": (10, 10, 18), "Forearm_L": (10, 0, 0), "UpperArm_R": (10, -10, -18), "Forearm_R": (10, 0, 0)}),
                (32, {**guard, "Root": ((-85, 6, 0), (0, 1.50, -1.82)), "Spine": (-2, 0, 0), "Chest": (-2, 0, 0), "Head": (-10, -10, 0), "Thigh_L": (-10, 0, 12), "Shin_L": (12, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (10, 0, 0), "UpperArm_L": (-10, 16, 44), "Forearm_L": (-12, 10, 0), "UpperArm_R": (-12, -16, -44), "Forearm_R": (-12, -10, 0)}),
                (41, {**guard, "Root": ((-87, 6, 0), (0, 1.52, -1.84)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -12, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (6, 0, 0), "UpperArm_L": (-8, 16, 46), "Forearm_L": (-10, 10, 0), "UpperArm_R": (-10, -16, -46), "Forearm_R": (-10, -10, 0)}),
            ],
            "overrides": {
                "Sword_L": [(1, (-14, 10, 8)), (18, (14, 0, 0)), (34, (18, 12, 0)), (41, (22, 16, 0))],
                "Sword_R": [(1, (8, -6, -8)), (18, (14, 0, 0)), (34, (18, -12, 0)), (41, (22, -16, 0))],
                "Cloak_Tail": [(1, (12, -10, 6)), (8, (-10, 0, 0)), (18, (-6, 0, 0)), (34, (10, 0, 0)), (41, (-4, 0, 0))],
            },
        },
    ]
    apply_carry_clearance_specs(
        specs,
        guard,
        {"UpperArm_R": (0, 0, 20), "UpperArm_L": (0, 0, -20)},
        {"Idle_Dual", "Walk_Dual", "Hitstun"},
    )
    return specs


# =============================================================================
# 3. CENTINELA HACHA (`GothicAxe`, 14 bones, scale = 1.44)
#    Clips: Idle_Axe (60f), Walk_Axe (34f), Attack_Cleave (44f, impact=12),
#           Axe_Throw (38f, from=0..15 / 15..38), Hitstun (20f), Death_Axe (42f)
# =============================================================================
def axe_specs():
    guard = {
        "Root": ((0, -5, 0), (0, 0, -0.07)),
        "Spine": (5, -8, -1),
        "Chest": (4, -8, 1),
        "Head": (-7, 15, 0),
        "Cloak_Tail": (7, 0, 1),
        "Thigh_L": (-15, 0, 3),
        "Shin_L": (20, 0, 0),
        "Thigh_R": (-8, 0, -3),
        "Shin_R": (13, 0, 0),
        "UpperArm_L": (4, -8, 10),
        "Forearm_L": (-16, -6, 0),
        "UpperArm_R": (8, 8, -12),
        "Forearm_R": (-14, 4, 0),
        "Axe": (10, 0, 0),
    }

    walk_f1 = {
        "Root": ((3, 10, -4), (0.04, 0.0, -0.10)),
        "Spine": (7, -6, 3),
        "Chest": (6, -14, -3),
        "Head": (-9, 10, 0),
        "Thigh_L": (-30, 0, 2),
        "Shin_L": (9, 0, 0),
        "Thigh_R": (22, 0, -2),
        "Shin_R": (30, 0, 0),
        "UpperArm_L": (14, -8, 10),
        "Forearm_L": (-18, -4, 0),
        "UpperArm_R": (-14, 6, -12),
        "Forearm_R": (-14, 4, 0),
    }

    specs = [
        {
            "name": "Idle_Axe",
            "cyclic": True,
            "keys": [
                (1, guard),
                (
                    16,
                    {
                        **guard,
                        "Root": ((0, -3, 1.5), (0.04, 0.01, -0.02)),
                        "Spine": (2, -5, 1),
                        "Chest": (0, -5, 1),
                        "Head": (-3, 20, -2),
                        "UpperArm_L": (0, -10, 12),
                        "Forearm_L": (-20, -8, 0),
                        "UpperArm_R": (4, 10, -14),
                        "Forearm_R": (-18, 6, 0),
                        "Thigh_L": (-12, 0, 3),
                        "Shin_L": (15, 0, 0),
                        "Thigh_R": (-6, 0, -3),
                        "Shin_R": (10, 0, 0),
                    },
                ),
                (
                    31,
                    {
                        **guard,
                        "Root": ((1, -7, -1.5), (-0.04, -0.01, -0.12)),
                        "Spine": (8, -11, -2),
                        "Chest": (7, -11, -1),
                        "Head": (-10, 10, 2),
                        "UpperArm_L": (8, -6, 8),
                        "Forearm_L": (-13, -4, 0),
                        "UpperArm_R": (12, 6, -10),
                        "Forearm_R": (-11, 2, 0),
                        "Thigh_L": (-18, 0, 3),
                        "Shin_L": (25, 0, 0),
                        "Thigh_R": (-10, 0, -3),
                        "Shin_R": (17, 0, 0),
                    },
                ),
                (
                    46,
                    {
                        **guard,
                        "Root": ((0, -4, 1.0), (0.03, 0.01, -0.03)),
                        "Spine": (3, -6, 1),
                        "Chest": (1, -4, 1),
                        "Head": (-4, 0, 1),
                        "UpperArm_L": (1, -9, 11),
                        "Forearm_L": (-19, -7, 0),
                        "UpperArm_R": (5, 9, -13),
                        "Forearm_R": (-17, 5, 0),
                        "Thigh_L": (-13, 0, 3),
                        "Shin_L": (16, 0, 0),
                        "Thigh_R": (-7, 0, -3),
                        "Shin_R": (11, 0, 0),
                    },
                ),
                (61, guard),
            ],
            "overrides": {
                "Axe": [(1, (10, 0, 0)), (20, (4, 2, -2)), (35, (16, -2, 2)), (50, (6, 1, -1)), (61, (10, 0, 0))],
                "Cloak_Tail": [(1, (7, 0, 1)), (20, (15, 2, 4)), (35, (4, -2, -2)), (50, (14, 2, 3)), (61, (7, 0, 1))],
            },
        },
        {
            "name": "Walk_Axe",
            "cyclic": True,
            "keys": [
                (1, walk_f1),
                (5, {"Root": ((5, 6, -6), (0.08, 0.0, -0.22)), "Spine": (10, -3, 5), "Chest": (9, -9, -4), "Head": (-13, 6, 1), "Thigh_L": (-23, 0, 2), "Shin_L": (34, 0, 0), "Thigh_R": (10, 0, -2), "Shin_R": (50, 0, 0), "UpperArm_L": (8, -10, 11), "Forearm_L": (-23, -6, 0), "UpperArm_R": (-8, 4, -14), "Forearm_R": (-18, 4, 0)}),
                (9, {"Root": ((2, -2, 2), (0.04, 0.0, 0.05)), "Spine": (5, 1, -1), "Chest": (4, 1, 1), "Head": (-6, 0, 0), "Thigh_L": (4, 0, 2), "Shin_L": (7, 0, 0), "Thigh_R": (-28, 0, -2), "Shin_R": (46, 0, 0), "UpperArm_L": (-9, -8, 10), "Forearm_L": (-20, -4, 0), "UpperArm_R": (5, 8, -12), "Forearm_R": (-14, 4, 0)}),
                (14, {"Root": ((4, -7, 4), (-0.01, 0.0, 0.05)), "Spine": (6, 4, -3), "Chest": (5, 9, 2), "Head": (-8, -6, 0), "Thigh_L": (16, 0, 2), "Shin_L": (15, 0, 0), "Thigh_R": (-32, 0, -2), "Shin_R": (16, 0, 0), "UpperArm_L": (-16, -10, 12), "Forearm_L": (-19, -5, 0), "UpperArm_R": (12, 9, -13), "Forearm_R": (-11, 4, 0)}),
                (18, {"Root": ((3, -10, 4), (-0.04, 0.0, -0.10)), "Spine": (7, 6, -3), "Chest": (6, 14, 3), "Head": (-9, -10, 0), "Thigh_L": (22, 0, 2), "Shin_L": (30, 0, 0), "Thigh_R": (-30, 0, -2), "Shin_R": (9, 0, 0), "UpperArm_L": (-20, -10, 12), "Forearm_L": (-20, -6, 0), "UpperArm_R": (16, 10, -14), "Forearm_R": (-10, 4, 0)}),
                (22, {"Root": ((5, -6, 6), (-0.08, 0.0, -0.22)), "Spine": (10, 3, -5), "Chest": (9, 9, 4), "Head": (-13, -6, -1), "Thigh_L": (10, 0, 2), "Shin_L": (50, 0, 0), "Thigh_R": (-23, 0, -2), "Shin_R": (34, 0, 0), "UpperArm_L": (-14, -10, 12), "Forearm_L": (-25, -6, 0), "UpperArm_R": (10, 8, -14), "Forearm_R": (-15, 4, 0)}),
                (26, {"Root": ((2, 2, -2), (-0.04, 0.0, 0.05)), "Spine": (5, -1, 1), "Chest": (4, -1, -1), "Head": (-6, 0, 0), "Thigh_L": (-28, 0, 2), "Shin_L": (46, 0, 0), "Thigh_R": (4, 0, -2), "Shin_R": (7, 0, 0), "UpperArm_L": (-6, -8, 10), "Forearm_L": (-19, -4, 0), "UpperArm_R": (-5, 8, -12), "Forearm_R": (-14, 4, 0)}),
                (31, {"Root": ((4, 7, -4), (0.01, 0.0, 0.05)), "Spine": (6, -4, 3), "Chest": (5, -9, -2), "Head": (-8, 6, 0), "Thigh_L": (-32, 0, 2), "Shin_L": (16, 0, 0), "Thigh_R": (16, 0, -2), "Shin_R": (15, 0, 0), "UpperArm_L": (8, -8, 10), "Forearm_L": (-18, -4, 0), "UpperArm_R": (-12, 6, -12), "Forearm_R": (-14, 4, 0)}),
                (35, walk_f1),
            ],
            "overrides": {
                "Axe": [(1, (12, 0, 0)), (7, (18, -2, -2)), (16, (5, 2, 1)), (24, (19, 2, -2)), (33, (11, 0, 0)), (35, (12, 0, 0))],
                "Cloak_Tail": [(1, (10, -2, -2)), (6, (17, 5, 5)), (14, (8, 2, 2)), (23, (17, -5, -5)), (32, (9, -2, -2)), (35, (10, -2, -2))],
            },
        },
        {
            "name": "Attack_Cleave",
            "cyclic": False,
            "keys": [
                (1, guard),
                # F6: Heavy gather
                (6, {**guard, "Root": ((-2, -14, -3), (0.06, 0.12, -0.14)), "Spine": (-2, -16, -2), "Chest": (-5, -20, -3), "Head": (6, 28, 0), "Thigh_L": (-22, 0, 4), "Shin_L": (26, 0, 0), "Thigh_R": (6, 0, -4), "Shin_R": (16, 0, 0), "UpperArm_L": (-14, -16, 14), "Forearm_L": (-22, -10, 0), "UpperArm_R": (-42, -20, -20), "Forearm_R": (-28, -6, 0)}),
                # F13 (0-based 12 = exact `impact` handover!): Brutal executioner overhead-right coil!
                (13, {**guard, "Root": ((-6, -24, -5), (0.12, 0.26, -0.22)), "Spine": (-10, -24, -5), "Chest": (-14, -30, -5), "Head": (18, 50, -2), "Thigh_L": (-28, 0, 5), "Shin_L": (34, 0, 0), "Thigh_R": (18, 0, -5), "Shin_R": (22, 0, 0), "UpperArm_L": (-32, -24, 18), "Forearm_L": (-26, -16, 0), "UpperArm_R": (-88, -34, -30), "Forearm_R": (-38, -12, 0)}),
                # F16: Breakdown — hips & torso drive forward while heavy axe lags behind!
                (16, {**guard, "Root": ((8, 8, 4), (-0.04, -0.22, -0.22)), "Spine": (10, 8, 3), "Chest": (8, 4, 2), "Head": (-12, -12, 0), "Thigh_L": (6, 0, 3), "Shin_L": (22, 0, 0), "Thigh_R": (-28, 0, -3), "Shin_R": (32, 0, 0), "UpperArm_L": (6, 8, 22), "Forearm_L": (-14, 2, 0), "UpperArm_R": (-64, 8, -12), "Forearm_R": (-20, 4, 0)}),
                # F20: Explosive executioner cleave impact!
                (20, {**guard, "Root": ((12, 22, 6), (-0.10, -0.48, -0.26)), "Spine": (16, 18, 5), "Chest": (16, 26, 7), "Head": (-24, -40, 2), "Thigh_L": (18, 0, 4), "Shin_L": (22, 0, 0), "Thigh_R": (-38, 0, -4), "Shin_R": (44, 0, 0), "UpperArm_L": (22, 20, 28), "Forearm_L": (-12, 10, 0), "UpperArm_R": (-40, 38, 16), "Forearm_R": (-12, 16, 0)}),
                # F28: Heavy iron follow-through dip (weapon weight settles!)
                (28, {**guard, "Root": ((10, 16, 4), (-0.06, -0.34, -0.20)), "Spine": (12, 14, 3), "Chest": (12, 18, 4), "Head": (-18, -28, 0), "Thigh_L": (12, 0, 4), "Shin_L": (20, 0, 0), "Thigh_R": (-30, 0, -4), "Shin_R": (36, 0, 0), "UpperArm_L": (12, 12, 20), "Forearm_L": (-14, 4, 0), "UpperArm_R": (-26, 26, 10), "Forearm_R": (-10, 10, 0)}),
                (45, guard),
            ],
            "overrides": {
                "Axe": [(1, (10, 0, 0)), (13, (-34, -4, -18)), (16, (-28, -2, -12)), (20, (22, 18, 16)), (28, (14, 12, 10)), (45, (10, 0, 0))],
                "Cloak_Tail": [(1, (7, 0, 1)), (14, (20, 18, 10)), (22, (22, -22, -12)), (32, (12, -10, -6)), (45, (7, 0, 1))],
            },
        },
        {
            "name": "Axe_Throw",
            "cyclic": False,
            "keys": [
                (1, guard),
                # F8: Stepping back into javelin load
                (8, {**guard, "Root": ((-4, -16, -3), (0.06, 0.14, -0.12)), "Spine": (-6, -18, -2), "Chest": (-8, -20, -3), "Head": (10, 32, 0), "Thigh_L": (-22, 0, 4), "Shin_L": (24, 0, 0), "Thigh_R": (12, 0, -4), "Shin_R": (20, 0, 0), "UpperArm_L": (-34, -20, 12), "Forearm_L": (-16, -10, 0), "UpperArm_R": (-68, -24, -24), "Forearm_R": (-32, -8, 0)}),
                # F16 (0-based 15 = exact `axeThrowWindup` handover!): Deep archer/javelin peak coil!
                (16, {**guard, "Root": ((-8, -28, -5), (0.12, 0.28, -0.16)), "Spine": (-14, -30, -5), "Chest": (-16, -36, -5), "Head": (20, 58, -2), "Thigh_L": (-30, 0, 4), "Shin_L": (30, 0, 0), "Thigh_R": (24, 0, -4), "Shin_R": (28, 0, 0), "UpperArm_L": (-60, -30, 14), "Forearm_L": (-12, -12, 0), "UpperArm_R": (-128, -38, -34), "Forearm_R": (-42, -12, 0)}),
                # F19: Breakdown — hips & chest whip forward before hand releases!
                (19, {**guard, "Root": ((8, 6, 4), (-0.04, -0.22, -0.20)), "Spine": (10, 8, 3), "Chest": (8, 4, 2), "Head": (-10, -10, 0), "Thigh_L": (6, 0, 4), "Shin_L": (22, 0, 0), "Thigh_R": (-28, 0, -4), "Shin_R": (32, 0, 0), "UpperArm_L": (4, 6, 20), "Forearm_L": (-16, 4, 0), "UpperArm_R": (-82, 4, -14), "Forearm_R": (-14, 4, 0)}),
                # F23: Full-extension whip release!
                (23, {**guard, "Root": ((12, 24, 6), (-0.10, -0.50, -0.22)), "Spine": (20, 24, 5), "Chest": (20, 28, 7), "Head": (-28, -46, 2), "Thigh_L": (24, 0, 4), "Shin_L": (24, 0, 0), "Thigh_R": (-40, 0, -4), "Shin_R": (44, 0, 0), "UpperArm_L": (24, 22, 26), "Forearm_L": (-16, 10, 0), "UpperArm_R": (-34, 28, 12), "Forearm_R": (10, 14, 0)}),
                # F29: Follow-through balance catch
                (29, {**guard, "Root": ((8, 14, 3), (-0.04, -0.26, -0.16)), "Spine": (12, 12, 2), "Chest": (12, 14, 3), "Head": (-18, -22, 0), "Thigh_L": (10, 0, 4), "Shin_L": (20, 0, 0), "Thigh_R": (-26, 0, -4), "Shin_R": (30, 0, 0), "UpperArm_L": (14, 10, 16), "Forearm_L": (-16, 4, 0), "UpperArm_R": (-18, 16, 4), "Forearm_R": (-4, 8, 0)}),
                (39, guard),
            ],
            "overrides": {
                "Axe": [(1, (10, 0, 0)), (16, (-36, -4, -14)), (19, (-24, 0, -6)), (23, (30, 12, 10)), (39, (10, 0, 0))],
                "Cloak_Tail": [(1, (7, 0, 1)), (17, (14, 22, 10)), (25, (24, -24, -12)), (39, (7, 0, 1))],
            },
        },
        {
            "name": "Hitstun",
            "cyclic": False,
            "keys": [
                (1, guard),
                (4, {**guard, "Root": ((-6, 8, 4), (0.04, 0.30, -0.16)), "Spine": (-16, 12, 5), "Chest": (-22, 18, 6), "Thigh_L": (-22, 0, 8), "Shin_L": (26, 0, 0), "Thigh_R": (10, 0, -8), "Shin_R": (22, 0, 0), "UpperArm_L": (-26, 20, 30), "Forearm_L": (-18, 12, 0), "UpperArm_R": (-30, -20, -10), "Forearm_R": (-18, -10, 0)}),
                (11, {**guard, "Root": ((-2, 3, 2), (0.02, 0.14, -0.12)), "Spine": (-4, 4, 2), "Chest": (-6, 5, 2), "Thigh_L": (-17, 0, 4), "Shin_L": (22, 0, 0), "Thigh_R": (-2, 0, -4), "Shin_R": (16, 0, 0), "UpperArm_L": (-10, 4, 16), "Forearm_L": (-16, -2, 0), "UpperArm_R": (-8, -4, -18), "Forearm_R": (-16, 0, 0)}),
                (21, guard),
            ],
            "overrides": {
                "Head": [(1, (-7, 15, 0)), (6, (-26, -20, -8)), (13, (-10, 2, 0)), (21, (-7, 15, 0))],
                "Axe": [(1, (10, 0, 0)), (6, (-18, -6, -8)), (13, (2, -2, -2)), (21, (10, 0, 0))],
                "Cloak_Tail": [(1, (7, 0, 1)), (5, (-12, -10, -6)), (13, (16, 6, 4)), (21, (7, 0, 1))],
            },
        },
        {
            "name": "Death_Axe",
            "cyclic": False,
            "keys": [
                (1, guard),
                (7, {**guard, "Root": ((-14, 4, 2), (0, 0.28, -0.16)), "Spine": (-12, -8, 0), "Chest": (-18, -10, 0), "Head": (-22, 12, 0), "Thigh_L": (-22, 0, 6), "Shin_L": (28, 0, 0), "Thigh_R": (14, 0, -6), "Shin_R": (22, 0, 0), "UpperArm_L": (-20, 16, 24), "Forearm_L": (-22, 10, 0), "UpperArm_R": (-26, -18, -26), "Forearm_R": (-24, -10, 0)}),
                (17, {**guard, "Root": ((10, -4, 0), (0, 0.42, -0.84)), "Spine": (20, -6, 0), "Chest": (22, -6, 0), "Head": (14, 4, 0), "Thigh_L": (-64, 0, 6), "Shin_L": (70, 0, 0), "Thigh_R": (6, 0, -6), "Shin_R": (88, 0, 0), "UpperArm_L": (-10, -10, 16), "Forearm_L": (-14, -6, 0), "UpperArm_R": (12, -6, -18), "Forearm_R": (10, 0, 0)}),
                (34, {**guard, "Root": ((-85, 6, 0), (0, 1.54, -1.84)), "Spine": (-2, 0, 0), "Chest": (-2, 0, 0), "Head": (-10, -10, 0), "Thigh_L": (-10, 0, 12), "Shin_L": (12, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (10, 0, 0), "UpperArm_L": (-10, 16, 42), "Forearm_L": (-14, 12, 0), "UpperArm_R": (-14, -18, -46), "Forearm_R": (-12, -10, 0)}),
                (43, {**guard, "Root": ((-87, 6, 0), (0, 1.56, -1.86)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -12, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (6, 0, 0), "UpperArm_L": (-8, 16, 44), "Forearm_L": (-12, 12, 0), "UpperArm_R": (-12, -18, -48), "Forearm_R": (-10, -10, 0)}),
            ],
            "overrides": {
                "Axe": [(1, (10, 0, 0)), (19, (20, 0, 0)), (36, (22, -10, 0)), (43, (25, -14, 0))],
                "Cloak_Tail": [(1, (7, 0, 1)), (9, (-10, 0, 0)), (19, (-6, 0, 0)), (36, (10, 0, 0)), (43, (-4, 0, 0))],
            },
        },
    ]
    apply_carry_clearance_specs(specs, guard, {"UpperArm_R": (0, 0, 20)}, {"Idle_Axe", "Walk_Axe", "Hitstun"})
    return specs


# =============================================================================
# 4. CENTINELA MAZA (`GothicMace`, 14 bones, scale = 1.60)
#    Clips: Idle_Mace (60f), Walk_Mace (36f), Attack_Smash (46f, impact=13),
#           Slam_Windup (44f, from=0..17 / 17..44), Hitstun (22f), Death_Mace (44f)
# =============================================================================
def mace_specs():
    guard = {
        "Root": ((0, -4, 0), (0, 0, -0.06)),
        "Spine": (5, -8, -1),
        "Chest": (4, -6, 1),
        "Head": (-6, 13, 0),
        "Cloak_Tail": (6, 0, 1),
        "Thigh_L": (-13, 0, 4),
        "Shin_L": (17, 0, 0),
        "Thigh_R": (-8, 0, -4),
        "Shin_R": (12, 0, 0),
        "UpperArm_L": (-14, -18, 6),
        "Forearm_L": (-24, -16, 0),
        "UpperArm_R": (6, 10, -8),
        "Forearm_R": (-16, 8, 0),
        "Mace": (8, 0, 0),
    }

    walk_f1 = {
        "Root": ((4, 9, -6), (0.06, 0.0, -0.10)),
        "Spine": (7, -6, 4),
        "Chest": (6, -12, -4),
        "Head": (-9, 8, 0),
        "Thigh_L": (-27, 0, 3),
        "Shin_L": (9, 0, 0),
        "Thigh_R": (19, 0, -3),
        "Shin_R": (28, 0, 0),
        "UpperArm_L": (10, -12, 8),
        "Forearm_L": (-18, -10, 0),
        "UpperArm_R": (-12, 8, -10),
        "Forearm_R": (-14, 6, 0),
    }

    specs = [
        {
            "name": "Idle_Mace",
            "cyclic": True,
            "keys": [
                (1, guard),
                (
                    16,
                    {
                        **guard,
                        "Root": ((0, -2, 2.0), (0.05, 0.01, -0.01)),
                        "Spine": (2, -5, 1.5),
                        "Chest": (0, -4, 1.5),
                        "Head": (-3, 18, -2),
                        "UpperArm_L": (-18, -20, 8),
                        "Forearm_L": (-28, -18, 0),
                        "UpperArm_R": (2, 12, -10),
                        "Forearm_R": (-20, 10, 0),
                        "Thigh_L": (-10, 0, 4),
                        "Shin_L": (13, 0, 0),
                        "Thigh_R": (-6, 0, -4),
                        "Shin_R": (9, 0, 0),
                    },
                ),
                (
                    31,
                    {
                        **guard,
                        "Root": ((2, -7, -2.0), (-0.05, -0.01, -0.12)),
                        "Spine": (9, -11, -2),
                        "Chest": (7, -9, -1.5),
                        "Head": (-11, 9, 2),
                        "UpperArm_L": (-10, -15, 5),
                        "Forearm_L": (-20, -14, 0),
                        "UpperArm_R": (11, 8, -6),
                        "Forearm_R": (-12, 6, 0),
                        "Thigh_L": (-16, 0, 4),
                        "Shin_L": (23, 0, 0),
                        "Thigh_R": (-10, 0, -4),
                        "Shin_R": (17, 0, 0),
                    },
                ),
                (
                    46,
                    {
                        **guard,
                        "Root": ((0, -3, 1.5), (0.04, 0.01, -0.02)),
                        "Spine": (3, -6, 1),
                        "Chest": (1, -4, 1),
                        "Head": (-4, 1, 1),
                        "UpperArm_L": (-17, -19, 7),
                        "Forearm_L": (-26, -17, 0),
                        "UpperArm_R": (3, 11, -9),
                        "Forearm_R": (-19, 9, 0),
                        "Thigh_L": (-11, 0, 4),
                        "Shin_L": (14, 0, 0),
                        "Thigh_R": (-6, 0, -4),
                        "Shin_R": (10, 0, 0),
                    },
                ),
                (61, guard),
            ],
            "overrides": {
                # Immense lantern-mace weight lags 5 frames behind breathing!
                "Mace": [(1, (8, 0, 0)), (21, (2, 2, -2)), (36, (16, -2, 2)), (51, (4, 1, -1)), (61, (8, 0, 0))],
                "Cloak_Tail": [(1, (6, 0, 1)), (21, (13, 2, 3)), (36, (3, -2, -2)), (51, (12, 2, 3)), (61, (6, 0, 1))],
            },
        },
        {
            "name": "Walk_Mace",
            "cyclic": True,
            "keys": [
                (1, walk_f1),
                # F5: Heavy Juggernaut Down Crunch!
                (5, {"Root": ((6, 5, -8), (0.10, 0.0, -0.24)), "Spine": (11, -3, 6), "Chest": (9, -8, -5), "Head": (-14, 5, 1), "Thigh_L": (-21, 0, 3), "Shin_L": (34, 0, 0), "Thigh_R": (9, 0, -3), "Shin_R": (46, 0, 0), "UpperArm_L": (4, -14, 9), "Forearm_L": (-24, -12, 0), "UpperArm_R": (-7, 6, -12), "Forearm_R": (-18, 6, 0)}),
                (10, {"Root": ((2, -2, 2), (0.05, 0.0, 0.05)), "Spine": (4, 1, -1), "Chest": (4, 1, 1), "Head": (-6, 0, 0), "Thigh_L": (4, 0, 3), "Shin_L": (7, 0, 0), "Thigh_R": (-25, 0, -3), "Shin_R": (44, 0, 0), "UpperArm_L": (-9, -14, 8), "Forearm_L": (-22, -10, 0), "UpperArm_R": (5, 10, -10), "Forearm_R": (-16, 6, 0)}),
                (15, {"Root": ((4, -6, 5), (-0.02, 0.0, 0.04)), "Spine": (6, 4, -3), "Chest": (5, 8, 3), "Head": (-8, -5, 0), "Thigh_L": (14, 0, 3), "Shin_L": (16, 0, 0), "Thigh_R": (-29, 0, -3), "Shin_R": (14, 0, 0), "UpperArm_L": (-14, -16, 10), "Forearm_L": (-22, -11, 0), "UpperArm_R": (12, 11, -11), "Forearm_R": (-13, 6, 0)}),
                (19, {"Root": ((4, -9, 6), (-0.06, 0.0, -0.10)), "Spine": (7, 6, -4), "Chest": (6, 12, 4), "Head": (-9, -8, 0), "Thigh_L": (19, 0, 3), "Shin_L": (28, 0, 0), "Thigh_R": (-27, 0, -3), "Shin_R": (9, 0, 0), "UpperArm_L": (-18, -16, 10), "Forearm_L": (-24, -12, 0), "UpperArm_R": (16, 12, -10), "Forearm_R": (-11, 6, 0)}),
                (23, {"Root": ((6, -5, 8), (-0.10, 0.0, -0.24)), "Spine": (11, 3, -6), "Chest": (9, 8, 5), "Head": (-14, -5, -1), "Thigh_L": (9, 0, 3), "Shin_L": (46, 0, 0), "Thigh_R": (-21, 0, -3), "Shin_R": (34, 0, 0), "UpperArm_L": (-12, -16, 10), "Forearm_L": (-28, -12, 0), "UpperArm_R": (10, 10, -12), "Forearm_R": (-16, 6, 0)}),
                (28, {"Root": ((2, 2, -2), (-0.05, 0.0, 0.05)), "Spine": (4, -1, 1), "Chest": (4, -1, -1), "Head": (-6, 0, 0), "Thigh_L": (-25, 0, 3), "Shin_L": (44, 0, 0), "Thigh_R": (4, 0, -3), "Shin_R": (7, 0, 0), "UpperArm_L": (-6, -12, 8), "Forearm_L": (-20, -10, 0), "UpperArm_R": (-5, 8, -10), "Forearm_R": (-14, 6, 0)}),
                (33, {"Root": ((4, 6, -5), (0.02, 0.0, 0.04)), "Spine": (6, -4, 3), "Chest": (5, -8, -3), "Head": (-8, 5, 0), "Thigh_L": (-29, 0, 3), "Shin_L": (14, 0, 0), "Thigh_R": (14, 0, -3), "Shin_R": (16, 0, 0), "UpperArm_L": (6, -12, 8), "Forearm_L": (-18, -10, 0), "UpperArm_R": (-10, 8, -10), "Forearm_R": (-14, 6, 0)}),
                (37, walk_f1),
            ],
            "overrides": {
                "Mace": [(1, (12, 0, 0)), (7, (20, -2, -2)), (16, (4, 2, 1)), (25, (20, 2, -2)), (34, (11, 0, 0)), (37, (12, 0, 0))],
                "Cloak_Tail": [(1, (10, -2, -2)), (7, (16, 5, 5)), (16, (8, 2, 2)), (25, (16, -5, -5)), (34, (9, -2, -2)), (37, (10, -2, -2))],
            },
        },
        {
            "name": "Attack_Smash",
            "cyclic": False,
            "keys": [
                (1, guard),
                (7, {**guard, "Root": ((-2, -12, -3), (0.06, 0.12, -0.14)), "Spine": (-2, -14, -2), "Chest": (-5, -18, -3), "Head": (6, 24, 0), "Thigh_L": (-20, 0, 5), "Shin_L": (24, 0, 0), "Thigh_R": (6, 0, -5), "Shin_R": (16, 0, 0), "UpperArm_L": (-30, -20, 10), "Forearm_L": (-30, -18, 0), "UpperArm_R": (-44, -18, -16), "Forearm_R": (-28, -4, 0)}),
                # F14 (0-based 13 = exact `impact` handover!): Deep coiled juggernaut smash windup!
                (14, {**guard, "Root": ((-6, -24, -5), (0.12, 0.26, -0.24)), "Spine": (-10, -24, -5), "Chest": (-14, -28, -5), "Head": (16, 46, -2), "Thigh_L": (-26, 0, 6), "Shin_L": (34, 0, 0), "Thigh_R": (16, 0, -6), "Shin_R": (24, 0, 0), "UpperArm_L": (-48, -26, 14), "Forearm_L": (-36, -22, 0), "UpperArm_R": (-92, -30, -24), "Forearm_R": (-40, -10, 0)}),
                # F18: Breakdown — heavy hips & chest whip forward while mace lags!
                (18, {**guard, "Root": ((10, 6, 4), (-0.04, -0.22, -0.26)), "Spine": (12, 8, 3), "Chest": (10, 4, 2), "Head": (-14, -12, 0), "Thigh_L": (4, 0, 4), "Shin_L": (24, 0, 0), "Thigh_R": (-28, 0, -4), "Shin_R": (36, 0, 0), "UpperArm_L": (4, 8, 18), "Forearm_L": (-18, 2, 0), "UpperArm_R": (-58, 10, -10), "Forearm_R": (-16, 4, 0)}),
                # F22: Crushing Sledgehammer Impact!
                (22, {**guard, "Root": ((14, 20, 6), (-0.10, -0.46, -0.32)), "Spine": (20, 18, 5), "Chest": (20, 24, 7), "Head": (-28, -36, 2), "Thigh_L": (16, 0, 5), "Shin_L": (26, 0, 0), "Thigh_R": (-38, 0, -5), "Shin_R": (48, 0, 0), "UpperArm_L": (18, 20, 24), "Forearm_L": (-16, 10, 0), "UpperArm_R": (-26, 36, 12), "Forearm_R": (-6, 14, 0)}),
                # F31: Heavy momentum drag settle
                (31, {**guard, "Root": ((10, 14, 4), (-0.06, -0.34, -0.24)), "Spine": (14, 12, 3), "Chest": (14, 16, 4), "Head": (-20, -24, 0), "Thigh_L": (10, 0, 4), "Shin_L": (22, 0, 0), "Thigh_R": (-30, 0, -4), "Shin_R": (38, 0, 0), "UpperArm_L": (8, 10, 16), "Forearm_L": (-18, 4, 0), "UpperArm_R": (-20, 24, 6), "Forearm_R": (-10, 8, 0)}),
                (47, guard),
            ],
            "overrides": {
                "Mace": [(1, (8, 0, 0)), (14, (-30, -4, -16)), (18, (-24, -2, -10)), (22, (32, 16, 12)), (31, (24, 10, 6)), (47, (8, 0, 0))],
                "Cloak_Tail": [(1, (6, 0, 1)), (15, (18, 18, 10)), (24, (18, -20, -10)), (34, (10, -10, -4)), (47, (6, 0, 1))],
            },
        },
        {
            "name": "Slam_Windup",
            "cyclic": False,
            "keys": [
                (1, guard),
                # F9: Heavy brace before hoisting the furnace-mace overhead
                (9, {**guard, "Root": ((4, -4, 0), (0, 0.12, -0.18)), "Spine": (4, -6, 0), "Chest": (2, -6, 0), "Head": (-4, 10, 0), "Thigh_L": (-22, 0, 6), "Shin_L": (30, 0, 0), "Thigh_R": (-10, 0, -6), "Shin_R": (24, 0, 0), "UpperArm_L": (-58, -18, 12), "Forearm_L": (-34, -20, 0), "UpperArm_R": (-66, -12, -14), "Forearm_R": (-34, 4, 0)}),
                # F18 (0-based 17 = exact `slamWindup` peak handover!): Towering sky-high overhead hoist!
                (18, {**guard, "Root": ((-10, -6, 0), (0, 0.18, 0.12)), "Spine": (-16, -8, 0), "Chest": (-18, -8, 0), "Head": (22, 14, 0), "Thigh_L": (-16, 0, 6), "Shin_L": (20, 0, 0), "Thigh_R": (12, 0, -6), "Shin_R": (16, 0, 0), "UpperArm_L": (-124, -18, 14), "Forearm_L": (-28, -22, 0), "UpperArm_R": (-146, -8, -14), "Forearm_R": (-26, 10, 0)}),
                # F22: Explosive downward drop breakdown!
                (22, {**guard, "Root": ((10, 2, 0), (0, -0.18, -0.26)), "Spine": (14, 4, 0), "Chest": (12, 4, 0), "Head": (-18, -6, 0), "Thigh_L": (-34, 0, 8), "Shin_L": (46, 0, 0), "Thigh_R": (-12, 0, -8), "Shin_R": (40, 0, 0), "UpperArm_L": (-76, 6, 18), "Forearm_L": (-20, 4, 0), "UpperArm_R": (-84, 6, -10), "Forearm_R": (-14, 8, 0)}),
                # F25: Earth-shattering floor slam impact!
                (25, {**guard, "Root": ((18, 4, 0), (0, -0.40, -0.58)), "Spine": (28, 6, 0), "Chest": (26, 8, 0), "Head": (-38, -10, 0), "Thigh_L": (-52, 0, 9), "Shin_L": (68, 0, 0), "Thigh_R": (-26, 0, -9), "Shin_R": (60, 0, 0), "UpperArm_L": (-26, 24, 20), "Forearm_L": (-14, 16, 0), "UpperArm_R": (-22, 16, -6), "Forearm_R": (-4, 8, 0)}),
                # F33: Heavy ground-quake shock hold & slow haul up
                (33, {**guard, "Root": ((14, 2, 0), (0, -0.30, -0.46)), "Spine": (22, 4, 0), "Chest": (20, 6, 0), "Head": (-30, -8, 0), "Thigh_L": (-44, 0, 8), "Shin_L": (58, 0, 0), "Thigh_R": (-20, 0, -8), "Shin_R": (50, 0, 0), "UpperArm_L": (-24, 16, 14), "Forearm_L": (-16, 12, 0), "UpperArm_R": (-20, 10, -6), "Forearm_R": (-10, 6, 0)}),
                (45, guard),
            ],
            "overrides": {
                "Mace": [(1, (8, 0, 0)), (18, (-36, 0, 0)), (22, (-22, 0, 0)), (25, (44, 0, 0)), (33, (34, 0, 0)), (45, (8, 0, 0))],
                "Cloak_Tail": [(1, (6, 0, 1)), (18, (-8, 0, 0)), (26, (20, 0, 0)), (35, (6, 0, 0)), (45, (6, 0, 1))],
            },
        },
        {
            "name": "Hitstun",
            "cyclic": False,
            "keys": [
                (1, guard),
                (5, {**guard, "Root": ((-6, 8, 4), (0.04, 0.30, -0.16)), "Spine": (-16, 10, 5), "Chest": (-20, 14, 6), "Thigh_L": (-20, 0, 8), "Shin_L": (24, 0, 0), "Thigh_R": (8, 0, -8), "Shin_R": (20, 0, 0), "UpperArm_L": (-24, 18, 28), "Forearm_L": (-16, 10, 0), "UpperArm_R": (-28, -18, -4), "Forearm_R": (-18, -10, 0)}),
                (12, {**guard, "Root": ((-2, 3, 2), (0.02, 0.14, -0.10)), "Spine": (-4, 3, 2), "Chest": (-5, 4, 2), "Thigh_L": (-16, 0, 5), "Shin_L": (20, 0, 0), "Thigh_R": (-2, 0, -5), "Shin_R": (16, 0, 0), "UpperArm_L": (-16, -2, 14), "Forearm_L": (-20, -6, 0), "UpperArm_R": (-8, 0, -14), "Forearm_R": (-16, 0, 0)}),
                (23, guard),
            ],
            "overrides": {
                "Head": [(1, (-6, 13, 0)), (7, (-24, -18, -7)), (14, (-8, 2, 0)), (23, (-6, 13, 0))],
                "Mace": [(1, (8, 0, 0)), (7, (-16, -6, -6)), (14, (2, -2, -2)), (23, (8, 0, 0))],
                "Cloak_Tail": [(1, (6, 0, 1)), (6, (-12, -10, -5)), (14, (14, 6, 4)), (23, (6, 0, 1))],
            },
        },
        {
            "name": "Death_Mace",
            "cyclic": False,
            "keys": [
                (1, guard),
                (7, {**guard, "Root": ((-14, 4, 2), (0, 0.26, -0.16)), "Spine": (-12, -8, 0), "Chest": (-18, -10, 0), "Head": (-22, 12, 0), "Thigh_L": (-20, 0, 8), "Shin_L": (26, 0, 0), "Thigh_R": (12, 0, -8), "Shin_R": (22, 0, 0), "UpperArm_L": (-20, 14, 22), "Forearm_L": (-22, 10, 0), "UpperArm_R": (-24, -16, -24), "Forearm_R": (-22, -10, 0)}),
                (18, {**guard, "Root": ((10, -4, 0), (0, 0.38, -0.84)), "Spine": (20, -6, 0), "Chest": (22, -6, 0), "Head": (14, 4, 0), "Thigh_L": (-62, 0, 8), "Shin_L": (70, 0, 0), "Thigh_R": (6, 0, -8), "Shin_R": (88, 0, 0), "UpperArm_L": (-12, -12, 16), "Forearm_L": (-16, -8, 0), "UpperArm_R": (14, -6, -16), "Forearm_R": (10, 0, 0)}),
                (35, {**guard, "Root": ((-85, 6, 0), (0, 1.56, -1.86)), "Spine": (-2, 0, 0), "Chest": (-2, 0, 0), "Head": (-10, -10, 0), "Thigh_L": (-10, 0, 12), "Shin_L": (12, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (10, 0, 0), "UpperArm_L": (-10, 16, 42), "Forearm_L": (-14, 12, 0), "UpperArm_R": (-14, -18, -46), "Forearm_R": (-12, -10, 0)}),
                (45, {**guard, "Root": ((-87, 6, 0), (0, 1.58, -1.88)), "Spine": (0, 0, 0), "Chest": (0, 0, 0), "Head": (-8, -12, 0), "Thigh_L": (-8, 0, 12), "Shin_L": (10, 0, 0), "Thigh_R": (-4, 0, -14), "Shin_R": (6, 0, 0), "UpperArm_L": (-8, 16, 44), "Forearm_L": (-12, 12, 0), "UpperArm_R": (-12, -18, -48), "Forearm_R": (-10, -10, 0)}),
            ],
            "overrides": {
                "Mace": [(1, (8, 0, 0)), (20, (20, 0, 0)), (37, (22, -10, 0)), (45, (25, -14, 0))],
                "Cloak_Tail": [(1, (6, 0, 1)), (9, (-10, 0, 0)), (20, (-6, 0, 0)), (37, (10, 0, 0)), (45, (-4, 0, 0))],
            },
        },
    ]
    apply_carry_clearance_specs(
        specs,
        guard,
        {"UpperArm_R": (0, 0, 20), "Mace": (-10, 0, 0)},
        {"Idle_Mace", "Walk_Mace", "Hitstun"},
    )
    return specs


TARGETS = [
    (
        "Sentinel",
        os.path.join(SCRIPT_DIR, "EnemyGothicSentinel_Anim_Detailed.blend"),
        1.0,
        sentinel_specs,
        "Attack_Combo",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/SentinelClips.luau"),
    ),
    (
        "Dual",
        os.path.join(SCRIPT_DIR, "EnemyGothicDual_Detailed.blend"),
        1.28,
        dual_specs,
        "Attack_CrossSlash",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/DualClips.luau"),
    ),
    (
        "Axe",
        os.path.join(SCRIPT_DIR, "EnemyGothicAxe_Detailed.blend"),
        1.44,
        axe_specs,
        "Attack_Cleave",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/AxeClips.luau"),
    ),
    (
        "Mace",
        os.path.join(SCRIPT_DIR, "EnemyGothicMace_Detailed.blend"),
        1.60,
        mace_specs,
        "Attack_Smash",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/MaceClips.luau"),
    ),
]


def main():
    only = None
    if "--" in sys.argv:
        extra = sys.argv[sys.argv.index("--") + 1 :]
        if "--only" in extra:
            only = extra[extra.index("--only") + 1]

    exporter = os.path.join(SCRIPT_DIR, "export_gothic_clips.py")
    blender_exe = bpy.app.binary_path

    for rig_id, blend_path, scale, spec_fn, default_act, clip_out in TARGETS:
        if only and rig_id.lower() != only.lower():
            continue
        print(f"\n=== Re-animating {rig_id}: {blend_path} ===")
        bpy.ops.wm.open_mainfile(filepath=blend_path)
        arm_obj = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        clear_all_actions(arm_obj)
        actions = bake_fluid_actions(arm_obj, spec_fn(), scale_factor=scale)
        arm_obj.animation_data.action = actions[default_act]
        bpy.context.scene.frame_set(1)
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)
        print(f"Saved animated blend ({len(actions)} actions): {blend_path}")

        # Export high-density clips directly into Luau
        res = subprocess.run(
            [blender_exe, "--background", blend_path, "--python", exporter, "--", rig_id, clip_out],
            capture_output=True,
            text=True,
        )
        for line in res.stdout.splitlines():
            if line.startswith("CLIP") or line.startswith("WROTE"):
                print(" ", line)
        if res.returncode != 0:
            print(res.stderr)
            raise RuntimeError(f"Clip export failed for {rig_id}")


if __name__ == "__main__":
    main()
