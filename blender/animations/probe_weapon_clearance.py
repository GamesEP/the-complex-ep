"""
Measures how much a Gothic melee rig's weapon cuts into its own body while carried: for every
other frame of the carry clips (idle, walk, hitstun) it counts the weapon triangles that intersect
the legs and torso, and the ones closer than CLOSE to them.

A weapon resting inside a thigh reads as "stuck to the model" from the isometric camera; this is
what the carry poses in build_gothic_<rig>.py are tuned against. Run it before and after a change:

    blender --background blender/animations/EnemyGothicMace_Detailed.blend \
        --python blender/animations/probe_weapon_clearance.py -- Mace Idle_Mace Walk_Mace Hitstun
"""

import sys

import bpy
from mathutils.bvhtree import BVHTree

CLOSE = 0.2
WEAPON_BONES = {"Sword", "Sword_L", "Sword_R", "Mace", "Axe"}
BODY_BONES = {"Root", "Spine", "Thigh_L", "Shin_L", "Thigh_R", "Shin_R"}


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :]
    name, actions = argv[0], argv[1:]
    scene = bpy.context.scene
    arm = next(o for o in scene.objects if o.type == "ARMATURE")
    mesh = next(o for o in scene.objects if o.type == "MESH" and o.parent == arm)
    groups = {g.index: g.name for g in mesh.vertex_groups}

    def owner(v):
        best = max(v.groups, key=lambda g: g.weight, default=None)
        return groups.get(best.group) if best else None

    owners = [owner(v) for v in mesh.data.vertices]

    def faces_of(bones):
        return [list(p.vertices) for p in mesh.data.polygons if all(owners[i] in bones for i in p.vertices)]

    weapon_faces = faces_of(WEAPON_BONES)
    body_faces = faces_of(BODY_BONES)
    ad = arm.animation_data
    for track in ad.nla_tracks:
        track.mute = True

    worst = (0, 0, "")
    for action_name in actions:
        act = bpy.data.actions[action_name]
        ad.action = act
        try:
            if ad.action_slot is None and len(act.slots):
                ad.action_slot = act.slots[0]
        except AttributeError:
            pass
        f0, f1 = int(act.frame_range[0]), int(act.frame_range[1])
        cut_total = close_total = frames = 0
        for f in range(f0, f1 + 1, 2):
            scene.frame_set(f)
            ev = mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
            co = [v.co.copy() for v in ev.data.vertices]
            weapon = BVHTree.FromPolygons(co, weapon_faces)
            body = BVHTree.FromPolygons(co, body_faces)
            near = BVHTree.FromPolygons(co, body_faces, epsilon=CLOSE)
            cut = len({a for a, _ in weapon.overlap(body)})
            close = len({a for a, _ in weapon.overlap(near)})
            cut_total += cut
            close_total += close
            frames += 1
            if (cut, close) > worst[:2]:
                worst = (cut, close, f"{action_name}@{f - f0}")
        print(f"CLEAR {name} {action_name}: avg cut={cut_total / frames:.1f} avg close={close_total / frames:.1f} tris/frame")
    print(f"CLEAR {name} worst frame {worst[2]}: cut={worst[0]} close={worst[1]}")


if __name__ == "__main__":
    main()
