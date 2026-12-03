"""
Shared skeleton, clips and build pipeline for the four Gothic Cazadores (`ranged` variants).

Every Cazador carries a two-handed gun rigid on `Forearm_R`. The gun is modelled in *held* space
(the pose `hold` below, barrel along -Y), carried back to rest by `bone_hold_frame`, and the left
hand is put on its foregrip by exact two-bone IK in every key (`grip_left_hand`), so no key ever
has to guess where the support hand goes.

The right upper arm is twisted (`twist_r`) so the trigger hand sits in front of the chest: these
rigs' arms are too short for the left hand to reach a gun held at the right hip. With the twist,
forearm pitch no longer maps simply onto barrel angle, so each key states the barrel elevation
it wants (`_elev`) and `level_gun` searches the forearm pitch that delivers it, measured on the
posed rig.

Clips, mapped to server phases by GothicRig: idle, walk (keep-away strafing), `Fire_*` (low
ready -> aim at `impact`, then the recoil tail), `Beam_Charge` (`beamCharge` windup, rifle and
cannon only), `Evade` (the back leap), hitstun, death.
"""

import math
import os
import sys

import bpy
from mathutils import Vector

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_rig_lib import (  # noqa: E402
    GothicMeshBuilder,
    attach_held_prop,
    bake_actions,
    bone_hold_frame,
    build_armature,
    export_all_formats,
    apply_pose,
    grip_left_hand,
    render_showcase_poses,
    reset_scene,
)

UP_BONES = {"Root", "Spine", "Chest", "Head"}


def humanoid_bones(extra=()):
    return [
        ("Root", None, (0.0, 0.0, 2.38), (0.0, 0.0, 2.68)),
        ("Spine", "Root", (0.0, 0.0, 2.40), (0.0, 0.0, 3.00)),
        ("Chest", "Spine", (0.0, 0.0, 3.00), (0.0, 0.0, 3.88)),
        ("Head", "Chest", (0.0, -0.04, 3.90), (0.0, -0.04, 4.70)),
        ("UpperArm_L", "Chest", (0.96, 0.0, 3.52), (0.98, -0.06, 2.66)),
        ("Forearm_L", "UpperArm_L", (0.98, -0.06, 2.66), (1.02, -0.28, 1.96)),
        ("UpperArm_R", "Chest", (-0.96, 0.0, 3.52), (-0.98, -0.06, 2.66)),
        ("Forearm_R", "UpperArm_R", (-0.98, -0.06, 2.66), (-1.02, -0.28, 1.96)),
        ("Thigh_L", "Root", (0.44, 0.0, 2.26), (0.46, 0.0, 1.24)),
        ("Shin_L", "Thigh_L", (0.46, 0.0, 1.24), (0.46, 0.0, 0.0)),
        ("Thigh_R", "Root", (-0.44, 0.0, 2.26), (-0.46, 0.0, 1.24)),
        ("Shin_R", "Thigh_R", (-0.46, 0.0, 1.24), (-0.46, 0.0, 0.0)),
    ] + list(extra)


class Style:
    """Per-variant numbers for the shared clips."""

    def __init__(self, **kw):
        self.hold_ua = -20.0  # UpperArm_R pitch at the carry
        self.aim_ua = -32.0  # UpperArm_R pitch with the gun raised to aim
        self.hold_total = -100.0  # starting guess for the arm's total pitch; `level_gun` refines it
        self.roll_r = -20.0  # right arm roll (negative brings the gun in toward the body)
        self.twist_r = 60.0  # right upper-arm twist that swings the forearm across the chest
        self.chest_yaw = -10.0  # torso turned a little so the left shoulder comes forward
        self.recoil = 14.0  # barrel kick in degrees on a shot
        self.recoil_push = 0.12  # how far a shot rocks the root back
        self.rapid = False  # minigun: a buzz of small kicks instead of one shot
        self.beam = False  # has the `beamCharge` windup
        self.cloak = None  # name of a cape bone that billows
        self.lean = 8.0
        self.__dict__.update(kw)


def build_variant(
    base, scale, accents, bones, style, build_body, build_weapon, grip_offset, renders, custom_clips=None
):
    """`build_body(b)` fills the body builder; `build_weapon(w, hand)` fills the prop builder in
    held space around `hand` (base units). `grip_offset` is the foregrip relative to `hand`."""
    probe = "--probe" in sys.argv
    reset_scene(accents)
    col = bpy.data.collections.new(base)
    bpy.context.scene.collection.children.link(col)

    b = GothicMeshBuilder(base)
    build_body(b)
    mesh_obj, _, _, min_z = b.finish(col, scale_factor=scale)
    arm_obj = build_armature(f"{base}Rig", bones, mesh_obj, col, scale_factor=scale, z_shift=min_z)

    # The torso leans here exactly as in `clips`, or "level" in held space would be tilted in game.
    hold = P(bones, Spine=(style.lean * 0.55, 0, 0), Chest=(style.lean * 0.45, style.chest_yaw, 0),
             **gun_arm(style, style.hold_ua, style.lean, 0.0))
    hold.pop("_elev")
    hand_world, rest_from_held = bone_hold_frame(arm_obj, "Forearm_R", hold, UP_BONES, scale)
    hand = (hand_world + Vector((0, 0, min_z))) / scale
    w = GothicMeshBuilder(f"{base}Weapon")
    w.set_bone("Forearm_R")
    build_weapon(w, hand)
    v_cnt, t_cnt = attach_held_prop(mesh_obj, w, col, rest_from_held, scale, min_z)

    if custom_clips is not None:
        defs = custom_clips(base, bones, arm_obj, scale, rest_from_held)
    else:
        grip_held = (hand + Vector(grip_offset)) * scale - Vector((0, 0, min_z))
        grip_rest = rest_from_held @ grip_held
        defs = clips(base, bones, style)
        off = level_gun(arm_obj, defs, scale, rest_from_held)
        print(f"{base} worst barrel elevation error={off:.1f} deg")
        miss = grip_left_hand(arm_obj, defs, UP_BONES, scale, grip_rest, skip={f"Death_{base[11:]}"})
        print(f"{base} HAND held={tuple(round(c, 2) for c in hand)} worst grip miss={miss:.3f}")
    if probe:
        return

    acts = bake_actions(arm_obj, defs, UP_BONES, scale_factor=scale)
    render_showcase_poses(arm_obj, acts, [(a, f, f"{base}_{n}", c, t) for a, f, n, c, t in renders], cam_scale=scale)
    export_all_formats(base, arm_obj, mesh_obj, acts, default_action=f"Fire_{base[11:]}")
    zs = [v.co.z for v in mesh_obj.data.vertices]
    print(f"{base} DONE: verts={v_cnt}, tris={t_cnt}, H={max(zs) - min(zs):.3f}")


def P(bones, **over):
    pose = {name: (0, 0, 0) for name, *_ in bones}
    pose["Root"] = ((0, 0, 0), (0, 0, 0))
    pose.update(over)
    return pose


def gun_arm(style, ua, lean, elevation):
    """Right arm for a gun at `elevation` degrees above level; `level_gun` settles the forearm."""
    return {"UpperArm_R": (ua, style.twist_r, style.roll_r), "Forearm_R": (style.hold_total - lean - elevation - ua, 0, 0),
            "_elev": elevation}


def level_gun(arm_obj, defs, scale, rest_from_held):
    """Per key, the Forearm_R pitch that points the barrel at the key's `_elev` (and still
    forward), found by sweeping it on the posed rig. Returns the worst residual in degrees."""
    fwd_rest = (rest_from_held.to_3x3() @ Vector((0, -1, 0))).normalized()
    worst = 0.0
    for _, keys in defs:
        for _, pose in keys:
            target = pose.pop("_elev", None)
            if target is None:
                continue
            best = None
            for p in range(-170, 12, 2):
                pose["Forearm_R"] = (p, 0, 0)
                apply_pose(arm_obj, pose, UP_BONES, scale)
                pb = arm_obj.pose.bones["Forearm_R"]
                d = pb.matrix.to_3x3() @ pb.bone.matrix_local.to_3x3().inverted() @ fwd_rest
                elev = math.degrees(math.asin(max(-1.0, min(1.0, d.z))))
                err = abs(elev - target) + (0.0 if d.y < -0.3 else 1000.0)
                if best is None or err < best[0]:
                    best = (err, p)
            pose["Forearm_R"] = (best[1], 0, 0)
            worst = max(worst, best[0])
    apply_pose(arm_obj, {}, UP_BONES, scale)
    return worst


def legs(tl, sl, tr, sr):
    return {"Thigh_L": (tl, 0, 0), "Shin_L": (sl, 0, 0), "Thigh_R": (tr, 0, 0), "Shin_R": (sr, 0, 0)}


def clips(base, bones, s):
    name = base[11:]  # EnemyGothicRifle -> Rifle

    def pose(lean, ua, elev, root=((0, 0, 0), (0, 0, 0)), head=0.0, cloak=0.0, chest_yaw=0.0, **rest):
        spine, chest = lean * 0.55, lean * 0.45
        extra = {s.cloak: (cloak, 0, 0)} if s.cloak else {}
        return P(bones, Root=root, Spine=(spine, 0, 0), Chest=(chest, s.chest_yaw + chest_yaw, 0),
                 Head=(-lean * 0.8 + head, -s.chest_yaw, 0),
                 **gun_arm(s, ua, lean, elev), **extra, **rest)

    stance = legs(-8, 12, 4, 10)
    idle_a = pose(s.lean, s.hold_ua, 0, **stance, cloak=4)
    idle_b = pose(s.lean + 3, s.hold_ua - 3, 1.5, root=((0, 0, 0), (0, 0, -0.04)), **legs(-10, 16, 2, 14), cloak=8)

    def step(k):
        return pose(s.lean + 2, s.hold_ua, 1.5 * k, root=((0, k * 5, 0), (0, 0, -0.10)), cloak=16,
                    **legs(-k * 28, 14, k * 24, 34))

    def passing(k):
        return pose(s.lean + 2, s.hold_ua, 0, root=((0, 0, 0), (0, 0, 0.0)), cloak=12,
                    **legs(-4 if k > 0 else -28, 58 if k < 0 else 10, -28 if k > 0 else -4, 58 if k > 0 else 10))

    low = pose(s.lean, s.hold_ua, -18, **stance, cloak=4)
    aim = pose(s.lean - 2, s.aim_ua, 0, **legs(-16, 20, 10, 18), cloak=6)
    kick = pose(s.lean - 10, s.aim_ua + 6, s.recoil, root=((0, 0, 0), (0, s.recoil_push, -0.02)), head=-4,
                **legs(-16, 20, 10, 18), cloak=10)
    fire = [(1, low), (8, aim)]
    if s.rapid:
        for i, f in enumerate(range(9, 21, 1)):
            k = 1 if i % 2 == 0 else -1
            fire.append((f, pose(s.lean - 4, s.aim_ua, 3 * k, root=((0, 0, k * 1.5), (k * 0.02, 0.05, -0.02)),
                                 **legs(-16, 20, 10, 18), cloak=8)))
        fire.append((24, aim))
    else:
        fire += [(10, kick), (20, aim)]

    brace = pose(s.lean - 4, s.aim_ua, 0, root=((0, 0, 0), (0, 0, -0.24)), **legs(-30, 40, 18, 12), cloak=6)
    beam = [(1, idle_a), (10, brace)]
    for i, f in enumerate(range(14, 41, 3)):
        k = 1 if i % 2 == 0 else -1
        beam.append((f, pose(s.lean - 4, s.aim_ua, 1.5 * k, root=((0, 0, k * 1.0), (0, 0, -0.26)),
                             **legs(-30, 40, 18, 12), cloak=6 + 4 * k)))

    crouch = pose(s.lean + 6, s.hold_ua, 0, root=((0, 0, 0), (0, 0, -0.32)), **legs(-40, 70, -32, 64), cloak=10)
    tuck = pose(s.lean - 14, s.hold_ua, 8, root=((0, 0, 0), (0, 0, 0.10)), **legs(-74, 104, -60, 96), cloak=46)

    flinch = pose(-14, s.hold_ua + 10, 20, root=((0, 0, 0), (0, 0.22, -0.06)), head=-6, **legs(4, 10, 4, 10), cloak=24)

    kneel = pose(22, s.hold_ua + 14, -40, root=((0, 0, 0), (0, 0.10, -0.74)), head=24, **legs(-62, 98, -56, 92), cloak=-6)
    kneel["UpperArm_L"], kneel["Forearm_L"] = (-10, 0, -18), (-20, 0, 0)
    fallen = P(bones, Root=((-84, -6, 0), (0, 1.40, -1.80)), Spine=(-4, 0, 0), Chest=(-2, 0, 0), Head=(-12, -10, 0),
               UpperArm_R=(-30, 0, 40), Forearm_R=(-20, 0, 0), UpperArm_L=(-40, 0, -50), Forearm_L=(-16, 0, 0),
               **legs(-24, 26, -12, 16), **({s.cloak: (-30, 0, 0)} if s.cloak else {}))

    out = [
        (f"Idle_{name}", [(1, idle_a), (25, idle_b), (49, idle_a)]),
        (f"Walk_{name}", [(1, step(1)), (8, passing(1)), (15, step(-1)), (22, passing(-1)), (29, step(1))]),
        (f"Fire_{name}", fire),
        ("Evade", [(1, crouch), (5, tuck), (10, crouch), (13, idle_a)]),
        ("Hitstun", [(1, idle_a), (4, flinch), (19, idle_a)]),
        (f"Death_{name}", [(1, idle_a), (12, kneel), (26, fallen), (41, fallen)]),
    ]
    if s.beam:
        out.insert(3, ("Beam_Charge", beam))
    return out
