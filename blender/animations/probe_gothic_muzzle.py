"""
Prints where a Gothic Cazador's barrel ends in the two poses a shot leaves from, in the enemy
body's own space, for the `muzzle` / `beamMuzzle` fields of its GothicRig profile.

The server never animates bones, so it cannot read the muzzle off the skeleton: it spawns shots
at `body.CFrame * muzzle` instead, which is only right if these numbers come from the same clips
the client plays. Re-run after rebuilding a Cazador.

  - `muzzle`: `Fire_*` at authored frame 8, the aim key the fire slice starts from (GothicRig
    plays the recoil tail from frame 7, 0-based).
  - `beamMuzzle`: `Beam_Charge` at its last frame, the brace held while the rail-beam charges.

The tip is the centroid of the forward-most gun vertices (rigid on `Forearm_R`), skipping the
`IronHighlight` spikes so the rifle's bayonet does not count as its barrel.

Axis map as in export_gothic_clips.py: Blender (x, y, z) -> Roblox (-x, z, y). The rigs stand on
z = 0 and the body Part is centred half the kind's height up (Config.ENEMY_KINDS.ranged.size.Y / 2),
which is the last argument.

Run via:
    blender --background blender/animations/EnemyGothicRifle_Detailed.blend \
        --python blender/animations/probe_gothic_muzzle.py -- Rifle 2.5
"""

import sys

import bpy
from mathutils import Vector

TIP_DEPTH = 0.08


def main():
    argv = sys.argv[sys.argv.index("--") + 1 :]
    name, half_height = argv[0], float(argv[1])
    scene = bpy.context.scene
    arm = next(o for o in scene.objects if o.type == "ARMATURE")
    mesh = next(o for o in scene.objects if o.type == "MESH" and o.parent == arm)
    group = mesh.vertex_groups["Forearm_R"].index
    spikes = {
        vi
        for p in mesh.data.polygons
        if mesh.material_slots[p.material_index].name.startswith("IronHighlight")
        for vi in p.vertices
    }
    gun = [
        v.index
        for v in mesh.data.vertices
        if v.index not in spikes and any(g.group == group and g.weight > 0.5 for g in v.groups)
    ]

    ad = arm.animation_data
    for track in ad.nla_tracks:
        track.mute = True

    def tip(action_name, frame_of):
        act = bpy.data.actions.get(action_name)
        if act is None:
            return None
        ad.action = act
        try:
            if ad.action_slot is None and len(act.slots):
                ad.action_slot = act.slots[0]
        except AttributeError:
            pass
        scene.frame_set(frame_of(act))
        ev = mesh.evaluated_get(bpy.context.evaluated_depsgraph_get())
        pos = {i: ev.matrix_world @ ev.data.vertices[i].co for i in gun}
        front = min(p.y for p in pos.values())
        near = [pos[i] for i in gun if pos[i].y < front + TIP_DEPTH]
        c = sum(near, Vector()) / len(near)
        return (-c.x, c.z - half_height, c.y)

    def fmt(v):
        return "Vector3.new(" + ", ".join(f"{x:.2f}" for x in v) + ")"

    aim = tip(f"Fire_{name}", lambda act: int(act.frame_range[0]) + 7)
    print(f"MUZZLE {name} muzzle = {fmt(aim)}")
    beam = tip("Beam_Charge", lambda act: int(act.frame_range[1]))
    if beam:
        print(f"MUZZLE {name} beamMuzzle = {fmt(beam)}")


if __name__ == "__main__":
    main()
