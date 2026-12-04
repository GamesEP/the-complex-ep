"""
Animation-only overhaul for all 4 Gothic Cazadores (`Rifle`, `Shotgun`, `Cannon`, `Minigun`)
in Blender 5.3.

Opens each shipped `*_Detailed.blend` file WITHOUT touching a single mesh vertex or rest bone,
replaces its NLA actions with fluid, weighted, overlapping-action 30 FPS animations:
- Two-handed gunners (`Rifle`, `Shotgun`, `Minigun`): full 8-phase combat walk with pelvic sway
  & knee absorption, living 4-beat vigilant idle with staggered head scan & cloak breeze, snappy
  aim -> recoil -> rebound settle (or rapid-fire shudder on Minigun), acrobatic Evade back-leap,
  escalating Beam_Charge (Rifle), whiplash Hitstun, and 4-stage Death — with `level_gun` +
  analytic two-bone `grip_left_hand` IK solving every key to 0.000 grip miss!
- Floating Mage (`Cannon` / Mago de Vitral): serene figure-8 levitation Idle, banked aerial glide
  Walk with trailing legs, dramatic arcane shard cast, ascending levitation Beam_Charge, ethereal
  Evade surge, weightless Hitstun reel, and fall-from-levitation Death — with upright staff
  solved by `solve_staff_orientation`.

Saves each `.blend`, probes exact `muzzle` / `beamMuzzle` coordinates, and exports dense
`STRIDE = 2, MAX_STEP_DEG = 22.0` clips to `src/shared/features/enemies/gothic/`.

Run via:
    blender --background --python blender/animations/reanimate_cazadores.py
    blender --background --python blender/animations/reanimate_cazadores.py -- --only Cannon
"""

import math
import os
import subprocess
import sys
import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.abspath(os.path.join(SCRIPT_DIR, "..", ".."))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_ranged_kit import P, Style, gun_arm, humanoid_bones, legs, level_gun
from gothic_rig_lib import _set_bone, apply_pose, bone_hold_frame, grip_left_hand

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
        track.mute = True
        actions[name] = act

    return actions


def compute_rest_from_held(arm_obj, bones, style, scale):
    hold = P(
        bones,
        Spine=(style.lean * 0.55, 0, 0),
        Chest=(style.lean * 0.45, style.chest_yaw, 0),
        **gun_arm(style, style.hold_ua, style.lean, 0.0),
    )
    hold.pop("_elev")
    hand_world, rest_from_held = bone_hold_frame(arm_obj, "Forearm_R", hold, UP_BONES, scale)
    return hand_world, rest_from_held


# =============================================================================
# 1. TWO-HANDED GUNNERS: Rifle (Ballesta), Shotgun (Trabuco), Minigun (Órgano)
# =============================================================================
def build_gunner_specs(name: str, bones, s: Style, arm_obj, scale: float, grip_offset):
    # Compute exact rest-space foregrip point from the existing armature's Forearm_R!
    hand_world, rest_from_held = compute_rest_from_held(arm_obj, bones, s, scale)
    grip_held = hand_world + Vector(grip_offset) * scale
    grip_rest = rest_from_held @ grip_held

    def pose(
        lean,
        ua,
        elev,
        root=((0, 0, 0), (0, 0, 0)),
        spine_yaw=0.0,
        spine_roll=0.0,
        chest_yaw=0.0,
        chest_roll=0.0,
        head_p=0.0,
        head_y=0.0,
        head_r=0.0,
        cloak=(0.0, 0.0, 0.0),
        **rest,
    ):
        sp, ch = lean * 0.55, lean * 0.45
        extra = {s.cloak: cloak} if s.cloak else {}
        return P(
            bones,
            Root=root,
            Spine=(sp, spine_yaw, spine_roll),
            Chest=(ch, s.chest_yaw + chest_yaw, chest_roll),
            Head=(-lean * 0.78 + head_p, -s.chest_yaw + head_y, head_r),
            **gun_arm(s, ua, lean, elev),
            **extra,
            **rest,
        )

    stance = legs(-10, 14, 4, 12)
    idle_1 = pose(s.lean, s.hold_ua, -1.0, root=((0, -3, 0), (0, 0, -0.04)), **stance, cloak=(5, 0, 1))
    idle_2 = pose(
        s.lean - 2.5,
        s.hold_ua - 3.5,
        2.0,
        root=((0, -1, 1.5), (0.04, 0.01, 0.01)),
        spine_roll=1.2,
        chest_yaw=3.0,
        head_p=2.0,
        head_y=9.0,
        head_r=-2.0,
        **legs(-7, 10, 5, 9),
        cloak=(10, 2, 3),
    )
    idle_3 = pose(
        s.lean + 3.0,
        s.hold_ua + 2.0,
        -3.0,
        root=((1, -5, -1.5), (-0.04, -0.01, -0.09)),
        spine_roll=-1.5,
        chest_yaw=-3.0,
        head_p=-2.0,
        head_y=-5.0,
        head_r=2.0,
        **legs(-13, 19, 2, 16),
        cloak=(4, -2, -1),
    )
    idle_4 = pose(
        s.lean - 1.5,
        s.hold_ua - 2.5,
        1.5,
        root=((0, -2, 1.0), (0.03, 0.01, 0.0)),
        spine_roll=1.0,
        chest_yaw=2.0,
        head_p=1.5,
        head_y=-12.0,
        head_r=1.0,
        **legs(-8, 12, 4, 10),
        cloak=(11, 1, 2),
    )

    # Full 8-phase weighted gun-carry combat walk (Contact -> Down -> Passing -> Up x2)!
    heavy = 1.18 if s.rapid else (1.08 if s.recoil >= 20 else 1.0)
    w_f1 = pose(
        s.lean + 2.5,
        s.hold_ua,
        1.5,
        root=((3, 8, -3.5 * heavy), (0.04, 0.0, -0.09 * heavy)),
        spine_yaw=-4,
        spine_roll=2.5 * heavy,
        chest_yaw=-5,
        chest_roll=-2,
        head_y=6,
        **legs(-30, 10, 24, 28),
        cloak=(14, 4, 4),
    )
    w_down_l = pose(
        s.lean + 5.0,
        s.hold_ua + 2.0,
        -1.5,
        root=((5, 5, -5.0 * heavy), (0.07, 0.0, -0.19 * heavy)),
        spine_yaw=-2,
        spine_roll=4.0 * heavy,
        chest_yaw=-3,
        chest_roll=-3,
        head_p=-2,
        head_y=3,
        **legs(-22, 32, 10, 48),
        cloak=(18, 6, 5),
    )
    w_pass_l = pose(
        s.lean + 1.5,
        s.hold_ua - 1.0,
        1.0,
        root=((2, -1, 1.5), (0.03, 0.0, 0.04)),
        spine_yaw=1,
        spine_roll=-1,
        chest_yaw=1,
        chest_roll=1,
        head_y=0,
        **legs(4, 8, -30, 52),
        cloak=(11, 0, 0),
    )
    w_up_l = pose(
        s.lean + 3.0,
        s.hold_ua,
        0.5,
        root=((3, -6, 3.0 * heavy), (-0.01, 0.0, 0.04)),
        spine_yaw=3,
        spine_roll=-2.5,
        chest_yaw=4,
        chest_roll=2,
        head_y=-4,
        **legs(18, 16, -33, 18),
        cloak=(13, -3, -3),
    )
    w_f15 = pose(
        s.lean + 2.5,
        s.hold_ua,
        -1.5,
        root=((3, -8, 3.5 * heavy), (-0.04, 0.0, -0.09 * heavy)),
        spine_yaw=4,
        spine_roll=-2.5 * heavy,
        chest_yaw=5,
        chest_roll=2,
        head_y=-6,
        **legs(24, 28, -30, 10),
        cloak=(14, -4, -4),
    )
    w_down_r = pose(
        s.lean + 5.0,
        s.hold_ua + 2.0,
        1.0,
        root=((5, -5, 5.0 * heavy), (-0.07, 0.0, -0.19 * heavy)),
        spine_yaw=2,
        spine_roll=-4.0 * heavy,
        chest_yaw=3,
        chest_roll=3,
        head_p=-2,
        head_y=-3,
        **legs(10, 48, -22, 32),
        cloak=(18, -6, -5),
    )
    w_pass_r = pose(
        s.lean + 1.5,
        s.hold_ua - 1.0,
        -1.0,
        root=((2, 1, -1.5), (-0.03, 0.0, 0.04)),
        spine_yaw=-1,
        spine_roll=1,
        chest_yaw=-1,
        chest_roll=-1,
        head_y=0,
        **legs(-30, 52, 4, 8),
        cloak=(11, 0, 0),
    )
    w_up_r = pose(
        s.lean + 3.0,
        s.hold_ua,
        -0.5,
        root=((3, 6, -3.0 * heavy), (0.01, 0.0, 0.04)),
        spine_yaw=-3,
        spine_roll=2.5,
        chest_yaw=-4,
        chest_roll=-2,
        head_y=4,
        **legs(-33, 18, 18, 16),
        cloak=(13, 3, 3),
    )

    # Fire_* (F1 low carry -> F5 raise anticipation -> F8 aim handover -> kick -> rebound -> aim!)
    low = pose(s.lean + 2, s.hold_ua + 2, -20.0, root=((0, -4, 0), (0, 0, -0.05)), **stance, cloak=(5, 0, 1))
    raise_mid = pose(
        s.lean,
        (s.hold_ua + s.aim_ua) * 0.5,
        -6.0,
        root=((0, -2, 0), (0, -0.04, -0.08)),
        **legs(-14, 18, 8, 16),
        cloak=(7, 0, 2),
    )
    # Exact aim key at frame 8 (= 0-based frame 7 = `impact` & `probe_gothic_muzzle` frame!)
    aim = pose(
        s.lean - 2,
        s.aim_ua,
        0.0,
        root=((0, 0, 0), (0, -0.02, -0.06)),
        **legs(-16, 20, 10, 18),
        cloak=(6, 0, 0),
    )
    kick = pose(
        s.lean - 11,
        s.aim_ua + 7,
        s.recoil,
        root=((-4, -3, -2), (0, s.recoil_push, -0.02)),
        chest_yaw=-4,
        head_p=-5,
        **legs(-14, 18, 12, 22),
        cloak=(18, -6, -4),
    )
    rebound = pose(
        s.lean + 1,
        s.aim_ua - 2,
        -3.5,
        root=((2, 1, 1), (0, -0.04, -0.09)),
        head_p=2,
        **legs(-18, 23, 10, 18),
        cloak=(10, 2, 2),
    )

    fire_keys = [(1, low), (5, raise_mid), (8, aim)]
    if s.rapid:
        # Minigun: heavy braced lean-in + alternating high-energy 6-barrel shudder + cool-down dip!
        for i, f in enumerate(range(9, 21, 1)):
            k = 1 if i % 2 == 0 else -1
            ramp = 0.65 + 0.35 * min(i / 4.0, 1.0)
            fire_keys.append(
                (
                    f,
                    pose(
                        s.lean - 5 * ramp,
                        s.aim_ua + 1.5 * k,
                        (2.8 * k + 2.0) * ramp,
                        root=((-2 * ramp, k * 2.0, k * 2.2), (k * 0.03, 0.07 * ramp, -0.06)),
                        chest_yaw=k * 2.5,
                        head_p=-2 * ramp,
                        **legs(-20, 26, 12, 20),
                        cloak=(14, -4 * k, 4 * k),
                    ),
                )
            )
        fire_keys.append((22, rebound))
        fire_keys.append((24, aim))
    else:
        fire_keys += [(10, kick), (15, rebound), (20, aim)]

    # Escalating Beam_Charge (Rifle: drops into heavy marksman stance, builds rising tension!)
    brace_in = pose(s.lean - 1, s.aim_ua, -3, root=((0, 0, 0), (0, 0.04, -0.16)), **legs(-22, 30, 14, 14), cloak=(9, 0, 2))
    brace = pose(s.lean - 4, s.aim_ua, 0, root=((-2, 0, 0), (0, 0.06, -0.25)), **legs(-30, 42, 18, 12), cloak=(8, 0, 0))
    beam_keys = [(1, idle_1), (6, brace_in), (10, brace)]
    for i, f in enumerate(range(14, 41, 3)):
        k = 1 if i % 2 == 0 else -1
        amp = 0.6 + 0.4 * ((f - 14) / 26.0)
        beam_keys.append(
            (
                f,
                pose(
                    s.lean - 4 - 2.5 * amp,
                    s.aim_ua,
                    1.6 * k * amp,
                    root=((-2 - 2 * amp, k * 1.2, k * 1.4 * amp), (0, 0.08 * amp, -0.26 - 0.04 * amp)),
                    **legs(-32, 44, 18, 12),
                    cloak=(10 + 8 * amp, -4 * k, 3 * k),
                ),
            )
        )

    # Acrobatic Evade back-leap (deep spring crouch -> airborne tuck apex -> cushioned landing -> guard!)
    ev_crouch = pose(
        s.lean + 9,
        s.hold_ua + 4,
        -6,
        root=((6, 0, 0), (0, -0.06, -0.36)),
        **legs(-44, 76, -34, 68),
        cloak=(12, 0, 2),
    )
    ev_launch = pose(
        s.lean - 8,
        s.hold_ua,
        4,
        root=((-10, 0, 0), (0, 0.08, 0.02)),
        **legs(-58, 84, -44, 76),
        cloak=(36, 0, 4),
    )
    ev_tuck = pose(
        s.lean - 18,
        s.hold_ua - 4,
        12,
        root=((-16, 0, 0), (0, 0.16, 0.22)),
        head_p=-8,
        **legs(-78, 110, -64, 100),
        cloak=(54, 0, -4),
    )
    ev_land = pose(
        s.lean + 10,
        s.hold_ua + 2,
        -8,
        root=((8, 0, 0), (0, 0.04, -0.34)),
        **legs(-42, 74, -30, 64),
        cloak=(26, 0, 2),
    )

    # Crisp staggered Hitstun (snappy impact -> recoil settle -> guard!)
    flinch = pose(
        -16,
        s.hold_ua + 12,
        22,
        root=((-8, 8, 4), (0.04, 0.26, -0.10)),
        chest_yaw=10,
        head_p=-8,
        head_y=-14,
        **legs(6, 14, 4, 14),
        cloak=(-10, -10, -6),
    )
    flinch_rec = pose(
        s.lean - 2,
        s.hold_ua + 4,
        6,
        root=((-2, 3, 2), (0.02, 0.10, -0.08)),
        **legs(-10, 18, 4, 16),
        cloak=(18, 6, 4),
    )

    # 4-stage cinematic Death (lethal recoil -> drop to knee -> collapse -> final limb settle!)
    d_recoil = pose(
        -18,
        s.hold_ua + 14,
        26,
        root=((-14, 6, 3), (0, 0.24, -0.10)),
        head_p=-14,
        **legs(-8, 18, 10, 18),
        cloak=(-12, 0, 0),
    )
    kneel = pose(
        22,
        s.hold_ua + 14,
        -40,
        root=((10, -4, 0), (0, 0.16, -0.78)),
        head_p=24,
        **legs(-64, 100, -56, 92),
        cloak=(-8, 0, 4),
    )
    kneel["UpperArm_L"], kneel["Forearm_L"] = (-10, 0, -18), (-20, 0, 0)
    fallen_1 = P(
        bones,
        Root=((-84, -6, 0), (0, 1.38, -1.78)),
        Spine=(-5, 0, 0),
        Chest=(-4, 0, 0),
        Head=(-14, -10, 0),
        UpperArm_R=(-34, 0, 38),
        Forearm_R=(-22, 0, 0),
        UpperArm_L=(-44, 0, -48),
        Forearm_L=(-18, 0, 0),
        **legs(-26, 28, -14, 18),
        **({s.cloak: (10, 0, 0)} if s.cloak else {}),
    )
    fallen_2 = P(
        bones,
        Root=((-87, -6, 0), (0, 1.44, -1.84)),
        Spine=(0, 0, 0),
        Chest=(0, 0, 0),
        Head=(-10, -14, 0),
        UpperArm_R=(-28, 0, 44),
        Forearm_R=(-18, 0, 0),
        UpperArm_L=(-36, 0, -54),
        Forearm_L=(-14, 0, 0),
        **legs(-22, 24, -10, 14),
        **({s.cloak: (-26, 0, 0)} if s.cloak else {}),
    )

    raw_defs = [
        (f"Idle_{name}", [(1, idle_1), (13, idle_2), (25, idle_3), (37, idle_4), (49, idle_1)]),
        (
            f"Walk_{name}",
            [
                (1, w_f1),
                (5, w_down_l),
                (8, w_pass_l),
                (12, w_up_l),
                (15, w_f15),
                (19, w_down_r),
                (22, w_pass_r),
                (26, w_up_r),
                (29, w_f1),
            ],
        ),
        (f"Fire_{name}", fire_keys),
        ("Evade", [(1, ev_crouch), (3, ev_launch), (6, ev_tuck), (10, ev_land), (13, idle_1)]),
        ("Hitstun", [(1, idle_1), (4, flinch), (11, flinch_rec), (19, idle_1)]),
        (f"Death_{name}", [(1, idle_1), (6, d_recoil), (15, kneel), (28, fallen_1), (41, fallen_2)]),
    ]
    if s.beam:
        raw_defs.insert(3, ("Beam_Charge", beam_keys))

    # Solve exact barrel elevation & analytic 2-bone left-hand foregrip IK on EVERY keyframe!
    off = level_gun(arm_obj, raw_defs, scale, rest_from_held)
    miss = grip_left_hand(arm_obj, raw_defs, UP_BONES, scale, grip_rest, skip={f"Death_{name}"})
    print(f"  {name}: barrel_err={off:.2f} deg, left_hand_grip_miss={miss:.4f}")

    # Wrap into fluid specs with staggered Head/Cloak overlap (never alters solved gun/arms!)
    cyclic_names = {f"Idle_{name}", f"Walk_{name}"}
    specs = []
    for act_name, keys in raw_defs:
        overrides = {}
        if act_name == "Hitstun":
            # Head lags 2 frames behind chest snap for whiplash feel!
            h0 = keys[0][1]["Head"]
            overrides["Head"] = [(1, h0), (6, (-26, -24, -10)), (13, (-8, -4, 0)), (19, h0)]
            if s.cloak:
                c0 = keys[0][1][s.cloak]
                overrides[s.cloak] = [(1, c0), (5, (-14, -12, -8)), (13, (22, 8, 6)), (19, c0)]
        elif act_name == f"Walk_{name}" and s.cloak:
            overrides[s.cloak] = [(1, (13, -3, -3)), (6, (21, 6, 6)), (13, (11, 2, 2)), (20, (21, -6, -6)), (27, (12, -3, -3)), (29, (13, -3, -3))]
        elif act_name == f"Idle_{name}" and s.cloak:
            overrides[s.cloak] = [(1, (5, 0, 1)), (16, (13, 3, 4)), (28, (3, -2, -2)), (40, (12, 2, 3)), (49, (5, 0, 1))]
        specs.append({"name": act_name, "keys": keys, "overrides": overrides, "cyclic": act_name in cyclic_names})
    return specs


# =============================================================================
# 2. FLOATING MAGE: Mago de Vitral (`Cannon`, upright báculo + ethereal levitation!)
# =============================================================================
def solve_staff_orientation(arm_obj, raw_defs, scale, rest_from_held):
    fwd_rest = (rest_from_held.to_3x3() @ Vector((0, -1, 0))).normalized()
    worst_deg = 0.0
    for _, keys in raw_defs:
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


def build_cannon_mage_specs(bones, style: Style, arm_obj, scale: float):
    _, rest_from_held = compute_rest_from_held(arm_obj, bones, style, scale)

    def float_pose(
        hover_z,
        lean=4.0,
        yaw=0.0,
        roll=0.0,
        root_x=0.0,
        root_y=0.0,
        head_p=0.0,
        head_y=0.0,
        ua_r=(-26.0, -10.0, 10.0),
        ua_l=(-24.0, 10.0, -16.0),
        fa_l=(-32.0, 0.0, 0.0),
        staff_dir=(-0.06, -0.22, 0.97),
        leg_pose=(14.0, 22.0, 18.0, 26.0),
    ):
        tl, sl, tr, sr = leg_pose
        return P(
            bones,
            Root=((0.0, yaw, roll), (root_x, root_y, hover_z)),
            Spine=(lean * 0.55, -yaw * 0.25, -roll * 0.3),
            Chest=(lean * 0.45, -yaw * 0.35, roll * 0.2),
            Head=(-lean * 0.72 + head_p, yaw * 0.4 + head_y, -roll * 0.4),
            UpperArm_R=ua_r,
            Forearm_R=(0.0, 0.0, 0.0),
            UpperArm_L=ua_l,
            Forearm_L=fa_l,
            **legs(tl, sl, tr, sr),
            _staff_dir=staff_dir,
        )

    # Serene figure-8 levitation Idle (4 distinct beats with asynchronous trailing legs & arcane hand!)
    idle_1 = float_pose(1.04, lean=3.5, yaw=2.0, roll=1.5, root_x=0.02, ua_r=(-24, -8, 12), ua_l=(-26, 12, -18), fa_l=(-36, 0, 0), staff_dir=(-0.06, -0.20, 0.98), leg_pose=(14, 22, 20, 30))
    idle_2 = float_pose(1.24, lean=1.0, yaw=-4.0, roll=-2.5, root_x=-0.04, head_y=8.0, ua_r=(-30, -8, 15), ua_l=(-36, 16, -24), fa_l=(-44, 0, 0), staff_dir=(-0.05, -0.15, 0.99), leg_pose=(20, 30, 14, 22))
    idle_3 = float_pose(1.06, lean=4.0, yaw=-2.0, roll=-1.5, root_x=-0.02, head_y=-4.0, ua_r=(-23, -8, 11), ua_l=(-24, 10, -16), fa_l=(-32, 0, 0), staff_dir=(-0.07, -0.22, 0.97), leg_pose=(16, 26, 22, 32))
    idle_4 = float_pose(1.26, lean=1.5, yaw=5.0, roll=2.5, root_x=0.04, head_y=-8.0, ua_r=(-28, -8, 14), ua_l=(-34, 14, -22), fa_l=(-42, 0, 0), staff_dir=(-0.05, -0.16, 0.99), leg_pose=(22, 32, 13, 20))

    # Sweeping ethereal levitation glide Walk (4-beat banked wave, trailing robes/legs, ZERO stepping!)
    gl_1 = float_pose(1.16, lean=15.0, yaw=6.0, roll=4.5, root_x=0.05, ua_r=(-20, -10, 12), ua_l=(-34, 16, -20), fa_l=(-34, 0, 0), staff_dir=(-0.08, -0.26, 0.96), leg_pose=(26, 26, 18, 32))
    gl_2 = float_pose(1.30, lean=13.0, yaw=0.0, roll=1.5, root_x=0.0, ua_r=(-24, -10, 14), ua_l=(-40, 18, -24), fa_l=(-40, 0, 0), staff_dir=(-0.06, -0.22, 0.97), leg_pose=(20, 34, 24, 26))
    gl_3 = float_pose(1.18, lean=16.0, yaw=-6.0, roll=-4.5, root_x=-0.05, ua_r=(-22, -10, 13), ua_l=(-36, 16, -22), fa_l=(-36, 0, 0), staff_dir=(-0.07, -0.24, 0.97), leg_pose=(18, 32, 26, 26))
    gl_4 = float_pose(1.30, lean=13.0, yaw=0.0, roll=-1.5, root_x=0.0, ua_r=(-26, -10, 15), ua_l=(-42, 18, -26), fa_l=(-42, 0, 0), staff_dir=(-0.05, -0.20, 0.98), leg_pose=(24, 26, 20, 34))

    # Dramatic Arcane Shard Cast (gather -> coil -> explosive left-hand thrust & staff pulse -> rebound -> poise!)
    cast_prep = float_pose(1.08, lean=4.0, yaw=12.0, roll=3.0, ua_r=(-34, -6, 10), ua_l=(-10, 28, -26), fa_l=(-58, 0, 0), staff_dir=(-0.06, -0.18, 0.98), leg_pose=(14, 24, 22, 30))
    cast_coil = float_pose(1.18, lean=0.0, yaw=16.0, roll=4.0, ua_r=(-42, -2, 14), ua_l=(-32, 30, -28), fa_l=(-62, 0, 0), staff_dir=(-0.05, -0.32, 0.95), leg_pose=(10, 20, 24, 34))
    # Frame 8 = aim handover (probe_gothic_muzzle frame!)
    cast_aim = float_pose(1.26, lean=8.0, yaw=-10.0, roll=-3.0, ua_r=(-50, 4, 16), ua_l=(-80, -14, -12), fa_l=(-16, 0, 0), staff_dir=(-0.04, -0.62, 0.78), leg_pose=(12, 20, 24, 34))
    cast_kick = float_pose(1.36, lean=-8.0, yaw=-14.0, roll=-4.0, root_y=0.16, head_p=-6.0, ua_r=(-36, 0, 22), ua_l=(-92, -20, -24), fa_l=(-8, 0, 0), staff_dir=(-0.06, -0.16, 0.98), leg_pose=(20, 28, 28, 38))
    cast_settle = float_pose(1.22, lean=6.0, yaw=-6.0, roll=-1.0, ua_r=(-46, 2, 16), ua_l=(-72, -10, -14), fa_l=(-20, 0, 0), staff_dir=(-0.04, -0.54, 0.84), leg_pose=(14, 22, 22, 32))

    # Ascending Levitation Beam_Charge (rises higher with escalating arcane surge!)
    beam_rise = float_pose(1.32, lean=4.0, yaw=-4.0, ua_r=(-46, 2, 16), ua_l=(-48, -14, -18), fa_l=(-36, 0, 0), staff_dir=(-0.05, -0.48, 0.88), leg_pose=(-8, 30, -4, 24))
    beam_a = float_pose(1.44, lean=2.0, yaw=-6.0, ua_r=(-58, 6, 20), ua_l=(-64, -22, -20), fa_l=(-30, 0, 0), staff_dir=(-0.04, -0.68, 0.73), leg_pose=(-18, 36, -12, 30))
    beam_keys = [(1, idle_1), (5, beam_rise), (10, beam_a)]
    for i, f in enumerate(range(14, 41, 3)):
        k = 1 if i % 2 == 0 else -1
        amp = 0.5 + 0.5 * ((f - 14) / 26.0)
        beam_keys.append(
            (
                f,
                float_pose(
                    1.46 + 0.08 * amp + 0.03 * k,
                    lean=0.0 - 2.0 * amp,
                    yaw=-6.0 + 2.0 * k,
                    roll=3.0 * k * amp,
                    ua_r=(-58 - 4 * amp, 6, 20 + 2 * k),
                    ua_l=(-66 - 4 * amp, -22 - 3 * k, -22 - 4 * k),
                    fa_l=(-32 - 4 * k, 0, 0),
                    staff_dir=(-0.04, -0.68 - 0.02 * k, 0.73 - 0.02 * k),
                    leg_pose=(-18 - 4 * amp, 38 + 4 * k, -12 - 4 * amp, 32 - 4 * k),
                ),
            )
        )

    # Ethereal Evade aerial surge
    ev_in = float_pose(0.98, lean=12.0, ua_r=(-28, -8, 14), ua_l=(-34, 10, -24), fa_l=(-40, 0, 0), staff_dir=(-0.08, -0.18, 0.98), leg_pose=(-34, 62, -28, 56))
    ev_apex = float_pose(1.56, lean=-18.0, roll=4.0, ua_r=(-46, -10, 24), ua_l=(-60, 20, -38), fa_l=(-24, 0, 0), staff_dir=(-0.10, -0.08, 0.99), leg_pose=(-70, 100, -58, 92))
    ev_out = float_pose(1.06, lean=10.0, ua_r=(-30, -8, 14), ua_l=(-36, 12, -22), fa_l=(-38, 0, 0), staff_dir=(-0.08, -0.20, 0.98), leg_pose=(-26, 52, -20, 46))

    # Weightless mid-air Hitstun reel
    flinch = float_pose(1.22, lean=-18.0, yaw=12.0, roll=6.0, root_y=0.26, head_p=-10.0, head_y=-14.0, ua_r=(-16, -16, 30), ua_l=(-24, 22, -36), fa_l=(-16, 0, 0), staff_dir=(-0.14, 0.18, 0.97), leg_pose=(8, 14, 12, 18))
    flinch_rec = float_pose(1.10, lean=-4.0, yaw=4.0, roll=2.0, root_y=0.10, ua_r=(-22, -10, 18), ua_l=(-26, 14, -24), fa_l=(-28, 0, 0), staff_dir=(-0.08, -0.10, 0.99), leg_pose=(14, 22, 16, 24))

    # Dramatic fall from levitation to cathedral floor!
    d_shock = float_pose(1.30, lean=-20.0, yaw=-8.0, root_y=0.22, head_p=-16.0, ua_r=(-18, -14, 28), ua_l=(-20, 20, -34), fa_l=(-18, 0, 0), staff_dir=(-0.12, 0.14, 0.98), leg_pose=(4, 12, 10, 18))
    kneel = float_pose(-0.72, lean=24.0, head_p=24.0, root_y=0.12, ua_r=(-10, -6, 18), ua_l=(-12, 8, -22), fa_l=(-24, 0, 0), staff_dir=(-0.20, -0.40, 0.89), leg_pose=(-62, 98, -56, 92))
    fallen_1 = P(bones, Root=((-84.0, -6.0, 0.0), (0.0, 1.38, -1.78)), Spine=(-5.0, 0.0, 0.0), Chest=(-4.0, 0.0, 0.0), Head=(-14.0, -10.0, 0.0), UpperArm_R=(-34.0, 0.0, 38.0), Forearm_R=(-22.0, 0.0, 0.0), UpperArm_L=(-44.0, 0.0, -48.0), Forearm_L=(-18.0, 0.0, 0.0), **legs(-26.0, 28.0, -14.0, 18.0))
    fallen_2 = P(bones, Root=((-87.0, -6.0, 0.0), (0.0, 1.44, -1.84)), Spine=(0.0, 0.0, 0.0), Chest=(0.0, 0.0, 0.0), Head=(-10.0, -14.0, 0.0), UpperArm_R=(-28.0, 0.0, 44.0), Forearm_R=(-18.0, 0.0, 0.0), UpperArm_L=(-36.0, 0.0, -54.0), Forearm_L=(-14.0, 0.0, 0.0), **legs(-22.0, 24.0, -10.0, 14.0))

    raw_defs = [
        ("Idle_Cannon", [(1, idle_1), (13, idle_2), (25, idle_3), (37, idle_4), (49, idle_1)]),
        ("Walk_Cannon", [(1, gl_1), (8, gl_2), (15, gl_3), (22, gl_4), (29, gl_1)]),
        ("Fire_Cannon", [(1, cast_prep), (4, cast_coil), (8, cast_aim), (10, cast_kick), (15, cast_settle), (20, cast_aim)]),
        ("Beam_Charge", beam_keys),
        ("Evade", [(1, ev_in), (5, ev_apex), (10, ev_out), (13, idle_1)]),
        ("Hitstun", [(1, idle_1), (4, flinch), (11, flinch_rec), (19, idle_1)]),
        ("Death_Cannon", [(1, idle_1), (6, d_shock), (15, kneel), (28, fallen_1), (41, fallen_2)]),
    ]
    worst = solve_staff_orientation(arm_obj, raw_defs, scale, rest_from_held)
    print(f"  Cannon: upright-staff worst_err={worst:.2f} deg")

    cyclic_names = {"Idle_Cannon", "Walk_Cannon"}
    specs = []
    for act_name, keys in raw_defs:
        overrides = {}
        if act_name == "Hitstun":
            h0 = keys[0][1]["Head"]
            overrides["Head"] = [(1, h0), (6, (-26, -22, -10)), (13, (-8, -4, 0)), (19, h0)]
        specs.append({"name": act_name, "keys": keys, "overrides": overrides, "cyclic": act_name in cyclic_names})
    return specs


TARGETS = [
    (
        "Rifle",
        os.path.join(SCRIPT_DIR, "EnemyGothicRifle_Detailed.blend"),
        1.28,
        humanoid_bones(extra=[("Cloak", "Chest", (0.0, 0.46, 3.74), (0.0, 0.72, 1.40))]),
        Style(beam=True, cloak="Cloak", recoil=16),
        (0, -0.68, -0.06),
        "Fire_Rifle",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/RifleClips.luau"),
    ),
    (
        "Shotgun",
        os.path.join(SCRIPT_DIR, "EnemyGothicShotgun_Detailed.blend"),
        1.28,
        humanoid_bones(),
        Style(recoil=22, recoil_push=0.18, lean=10),
        (0, -0.62, -0.08),
        "Fire_Shotgun",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/ShotgunClips.luau"),
    ),
    (
        "Cannon",
        os.path.join(SCRIPT_DIR, "EnemyGothicCannon_Detailed.blend"),
        1.28,
        humanoid_bones(),
        Style(beam=True, recoil=12),
        (0, -0.66, -0.02),
        "Fire_Cannon",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/CannonClips.luau"),
    ),
    (
        "Minigun",
        os.path.join(SCRIPT_DIR, "EnemyGothicMinigun_Detailed.blend"),
        1.36,
        humanoid_bones(),
        Style(rapid=True, recoil=4, recoil_push=0.06, lean=10),
        (0, -0.62, -0.12),
        "Fire_Minigun",
        os.path.join(REPO_ROOT, "src/shared/features/enemies/gothic/MinigunClips.luau"),
    ),
]


def main():
    only = None
    if "--" in sys.argv:
        extra = sys.argv[sys.argv.index("--") + 1 :]
        if "--only" in extra:
            only = extra[extra.index("--only") + 1]

    exporter = os.path.join(SCRIPT_DIR, "export_gothic_clips.py")
    prober = os.path.join(SCRIPT_DIR, "probe_gothic_muzzle.py")
    blender_exe = bpy.app.binary_path

    for rig_id, blend_path, scale, bones, style, grip_offset, default_act, clip_out in TARGETS:
        if only and rig_id.lower() != only.lower():
            continue
        print(f"\n=== Re-animating {rig_id}: {blend_path} ===")
        bpy.ops.wm.open_mainfile(filepath=blend_path)
        arm_obj = next(o for o in bpy.data.objects if o.type == "ARMATURE")
        clear_all_actions(arm_obj)
        if rig_id == "Cannon":
            specs = build_cannon_mage_specs(bones, style, arm_obj, scale)
        else:
            specs = build_gunner_specs(rig_id, bones, style, arm_obj, scale, grip_offset)
        actions = bake_fluid_actions(arm_obj, specs, scale_factor=scale)
        arm_obj.animation_data.action = actions[default_act]
        bpy.context.scene.frame_set(1)
        bpy.ops.wm.save_as_mainfile(filepath=blend_path)
        print(f"Saved animated blend ({len(actions)} actions): {blend_path}")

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

        pres = subprocess.run(
            [blender_exe, "--background", blend_path, "--python", prober, "--", rig_id, "2.5"],
            capture_output=True,
            text=True,
        )
        for line in pres.stdout.splitlines():
            if line.startswith("MUZZLE"):
                print(" ", line)


if __name__ == "__main__":
    main()
