"""
Shared single-mesh low-poly gothic-cyberpunk builder, 14/15-bone articulated rig,
keyframe baker, Cycles studio renderer, and multi-format exporter (.blend + .fbx + PBR .glb)
for the Gothic Sentinel melee roster (`Mace`, `Dual`, `Axe`).
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
RENDER_DIR = os.path.join(SCRIPT_DIR, "renders")
TEX_DIR = os.path.join(SCRIPT_DIR, "textures")
os.makedirs(RENDER_DIR, exist_ok=True)
os.makedirs(TEX_DIR, exist_ok=True)


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def rgb(r: int, g: int, b: int):
    return (srgb_to_linear(r / 255.0), srgb_to_linear(g / 255.0), srgb_to_linear(b / 255.0), 1.0)


# Unified 12-material Gothic-Cyberpunk palette (matches EnemyGothicSentinel + adds SilverSteel & FurnaceGold).
PALETTE_SPECS = [
    ("GothicCrimson", (152, 26, 30), 0.72, 0.36, (0, 0, 0), 0.0),
    ("GothicBloodDark", (86, 14, 18), 0.68, 0.44, (0, 0, 0), 0.0),
    ("ForgedIron", (56, 52, 60), 0.86, 0.36, (0, 0, 0), 0.0),
    ("IronHighlight", (102, 96, 110), 0.90, 0.28, (0, 0, 0), 0.0),
    ("SilverSteel", (162, 166, 178), 0.94, 0.22, (0, 0, 0), 0.0),
    ("DarkUndersuit", (24, 22, 28), 0.22, 0.72, (0, 0, 0), 0.0),
    ("CloakBrown", (82, 64, 54), 0.04, 0.88, (0, 0, 0), 0.0),
    ("CloakDark", (48, 37, 32), 0.04, 0.90, (0, 0, 0), 0.0),
    ("CyberCable", (222, 160, 36), 0.25, 0.42, (0, 0, 0), 0.0),
    ("EmissiveRed", (255, 52, 28), 0.00, 0.10, (255, 48, 22), 11.5),
    ("EmissiveHotCore", (255, 134, 58), 0.00, 0.10, (255, 122, 46), 13.5),
    ("FurnaceGold", (255, 194, 84), 0.00, 0.08, (255, 176, 68), 15.0),
]

# The palette the current build bakes into its texture grid: the 12 shared colours above, in the
# same cells, plus up to 4 per-model accents. The shared cells never move, so a model that takes no
# accents (the four Centinelas) exports exactly the textures it always did.
PALETTE_GRID = 4
ACTIVE_PALETTE = list(PALETTE_SPECS)

MATERIALS = {}


def reset_scene(accents=()):
    """`accents`: extra `PALETTE_SPECS`-shaped entries for this model only (orange, violet...)."""
    assert len(PALETTE_SPECS) + len(accents) <= PALETTE_GRID * PALETTE_GRID, "palette grid is full"
    ACTIVE_PALETTE[:] = list(PALETTE_SPECS) + list(accents)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATERIALS.clear()
    for name, srgb, metallic, roughness, em_srgb, em_str in ACTIVE_PALETTE:
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = rgb(*srgb)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if em_str > 0.0:
            bsdf.inputs["Emission Color"].default_value = rgb(*em_srgb)
            bsdf.inputs["Emission Strength"].default_value = em_str
        MATERIALS[name] = mat


def local_xform(origin: Vector, rot_deg, local_pos, local_rot=(0.0, 0.0, 0.0)):
    base_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
    m = Matrix.Translation(origin) @ base_m @ Matrix.Translation(Vector(local_pos))
    e = (base_m.to_euler().to_matrix() @ Euler([math.radians(a) for a in local_rot], "XYZ").to_matrix()).to_euler()
    return m.to_translation(), tuple(math.degrees(a) for a in e)


class GothicMeshBuilder:
    """
    Single low-poly flat-shaded mesh builder that tags every vertex with its exact rigid bone
    group so heavy gothic plates, weapons, chains, and lanterns animate with zero warping.
    """

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_list = []
        self.current_bone = "Chest"
        self.vert_bone_map = {}

    def set_bone(self, bone_name: str):
        self.current_bone = bone_name

    def _mat_idx(self, mat_name: str) -> int:
        mat = MATERIALS[mat_name]
        if mat not in self.mat_list:
            self.mat_list.append(mat)
        return self.mat_list.index(mat)

    def _merge(self, sub: bmesh.types.BMesh, mat_name: str):
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        idx = self._mat_idx(mat_name)
        vmap = {}
        for v in sub.verts:
            nv = self.bm.verts.new(v.co)
            vmap[v] = nv
            self.vert_bone_map[nv] = self.current_bone
        for f in sub.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
                nf.material_index = idx
                nf.smooth = False
            except ValueError:
                pass
        sub.free()

    def add_box(
        self,
        center,
        size,
        mat_name: str,
        rot_deg=(0.0, 0.0, 0.0),
        taper_top=(1.0, 1.0),
        taper_bot=(1.0, 1.0),
        taper_front=(1.0, 1.0),
        taper_back=(1.0, 1.0),
    ):
        sub = bmesh.new()
        bmesh.ops.create_cube(sub, size=1.0)
        sx, sy, sz = size
        for v in sub.verts:
            x, y, z = v.co.x, v.co.y, v.co.z
            if z > 0:
                x *= taper_top[0]
                y *= taper_top[1]
            else:
                x *= taper_bot[0]
                y *= taper_bot[1]
            if y < 0:
                x *= taper_front[0]
                z *= taper_front[1]
            else:
                x *= taper_back[0]
                z *= taper_back[1]
            v.co = Vector((x * sx, y * sy, z * sz))
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(center)) @ rot, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_cylinder(
        self,
        center,
        radius_bot: float,
        radius_top: float,
        depth: float,
        mat_name: str,
        rot_deg=(0.0, 0.0, 0.0),
        segments: int = 8,
    ):
        sub = bmesh.new()
        bmesh.ops.create_cone(
            sub,
            cap_ends=True,
            cap_tris=False,
            segments=segments,
            radius1=radius_bot,
            radius2=radius_top,
            depth=depth,
        )
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(center)) @ rot, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_spike(self, base_pos, direction, length: float, base_radius: float, mat_name: str, sides: int = 4):
        sub = bmesh.new()
        d = Vector(direction).normalized()
        rot_q = Vector((0, 0, 1)).rotation_difference(d)

        base_ring = []
        for i in range(sides):
            ang = (i / sides) * math.tau + math.pi / sides
            base_ring.append(sub.verts.new((math.cos(ang) * base_radius, math.sin(ang) * base_radius, 0.0)))
        tip = sub.verts.new((0.0, 0.0, length))

        sub.faces.new(list(reversed(base_ring)))
        for i in range(sides):
            ni = (i + 1) % sides
            sub.faces.new((base_ring[i], base_ring[ni], tip))

        xform = Matrix.Translation(Vector(base_pos)) @ rot_q.to_matrix().to_4x4()
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_loft(self, sections, mat_name: str, segments: int = 6):
        sub = bmesh.new()
        rings = []
        for sec in sections:
            cx, cy, cz, rx, ry = sec[:5]
            tilt_x = math.radians(sec[5]) if len(sec) > 5 else 0.0
            ring = []
            for i in range(segments):
                ang = (i / segments) * math.tau
                lx, ly, lz = math.cos(ang) * rx, math.sin(ang) * ry, 0.0
                if abs(tilt_x) > 1e-6:
                    ly, lz = ly * math.cos(tilt_x) - lz * math.sin(tilt_x), ly * math.sin(tilt_x) + lz * math.cos(tilt_x)
                ring.append(sub.verts.new((cx + lx, cy + ly, cz + lz)))
            rings.append(ring)

        for r_idx in range(len(rings) - 1):
            r0, r1 = rings[r_idx], rings[r_idx + 1]
            for i in range(segments):
                ni = (i + 1) % segments
                sub.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
        sub.faces.new(list(reversed(rings[0])))
        sub.faces.new(rings[-1])
        self._merge(sub, mat_name)

    def add_sphere(self, center, radius: float, mat_name: str, rings: int = 6, segments: int = 8):
        """Faceted low-poly sphere (flat-capped poles) for bombs, cores and knobs."""
        c = Vector(center)
        sections = []
        for i in range(1, rings):
            ang = math.pi * i / rings
            r = math.sin(ang) * radius
            sections.append((c.x, c.y, c.z - math.cos(ang) * radius, r, r))
        self.add_loft(sections, mat_name, segments=segments)

    def add_ring(self, center, radius: float, thickness: float, mat_name: str, rot_deg=(0.0, 0.0, 0.0), segments: int = 10):
        """Closed ring in the local XY plane (axis +Z) turned by `rot_deg`: cage hoops, coil windings."""
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix()
        c = Vector(center)
        pts = [
            c + rot @ Vector((math.cos(math.tau * i / segments) * radius, math.sin(math.tau * i / segments) * radius, 0.0))
            for i in range(segments + 1)
        ]
        self.add_tube_path(pts, thickness, mat_name, segments=4)

    def add_tube_path(self, points, radius: float, mat_name: str, segments: int = 4):
        sub = bmesh.new()
        pts = [Vector(p) for p in points]
        rings = []
        for idx, pt in enumerate(pts):
            if idx == 0:
                tangent = (pts[1] - pts[0]).normalized()
            elif idx == len(pts) - 1:
                tangent = (pts[-1] - pts[-2]).normalized()
            else:
                tangent = ((pts[idx + 1] - pts[idx]).normalized() + (pts[idx] - pts[idx - 1]).normalized()).normalized()
            up = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
            side1 = tangent.cross(up).normalized()
            side2 = tangent.cross(side1).normalized()
            r_cur = radius * (0.8 if idx in (0, len(pts) - 1) else 1.0)
            ring = []
            for i in range(segments):
                ang = (i / segments) * math.tau + math.pi / segments
                ring.append(sub.verts.new(pt + (side1 * math.cos(ang) + side2 * math.sin(ang)) * r_cur))
            rings.append(ring)

        for r_idx in range(len(rings) - 1):
            r0, r1 = rings[r_idx], rings[r_idx + 1]
            for i in range(segments):
                ni = (i + 1) % segments
                sub.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
        sub.faces.new(list(reversed(rings[0])))
        sub.faces.new(rings[-1])
        self._merge(sub, mat_name)

    def add_chain(self, points, link_len: float = 0.14, link_w: float = 0.085, mat_name: str = "ForgedIron"):
        """Builds crisp low-poly alternating flat chain links along a polyline."""
        pts = [Vector(p) for p in points]
        link_idx = 0
        for s in range(len(pts) - 1):
            a, b = pts[s], pts[s + 1]
            seg_vec = b - a
            seg_len = seg_vec.length
            if seg_len < 1e-4:
                continue
            steps = max(1, int(round(seg_len / (link_len * 0.85))))
            t_dir = seg_vec.normalized()
            rot_q = Vector((0, 0, 1)).rotation_difference(t_dir)
            for k in range(steps):
                frac = (k + 0.5) / steps
                pos = a.lerp(b, frac)
                twist = 0.0 if (link_idx % 2 == 0) else 90.0
                rot_e = (rot_q.to_matrix() @ Euler((0.0, 0.0, math.radians(twist)), "XYZ").to_matrix()).to_euler()
                self.add_box(
                    pos,
                    (link_w, link_w * 0.42, link_len),
                    mat_name,
                    rot_deg=tuple(math.degrees(v) for v in rot_e),
                    taper_top=(0.72, 0.85),
                    taper_bot=(0.72, 0.85),
                )
                link_idx += 1

    def add_lantern(self, top_pos, scale: float = 1.0, rot_deg=(0.0, 0.0, 0.0)):
        """Builds a hanging gothic cage lantern with a glowing molten core."""
        o = Vector(top_pos)
        # Hanging ring + top cap
        p, r = local_xform(o, rot_deg, (0, 0, -0.06 * scale))
        self.add_box(p, (0.20 * scale, 0.20 * scale, 0.09 * scale), "ForgedIron", rot_deg=r, taper_top=(0.55, 0.55))
        # Glowing warm lantern core
        p, r = local_xform(o, rot_deg, (0, 0, -0.22 * scale))
        self.add_box(p, (0.14 * scale, 0.14 * scale, 0.22 * scale), "FurnaceGold", rot_deg=r, taper_bot=(0.82, 0.82))
        # 4 corner cage bars
        for sx in (-1, 1):
            for sy in (-1, 1):
                p, r = local_xform(o, rot_deg, (sx * 0.085 * scale, sy * 0.085 * scale, -0.22 * scale))
                self.add_box(p, (0.032 * scale, 0.032 * scale, 0.26 * scale), "ForgedIron", rot_deg=r)
        # Bottom finial base
        p, r = local_xform(o, rot_deg, (0, 0, -0.36 * scale))
        self.add_box(p, (0.18 * scale, 0.18 * scale, 0.07 * scale), "ForgedIron", rot_deg=r, taper_bot=(0.45, 0.45))

    def add_faceted_blade(
        self,
        origin: Vector,
        rot_deg,
        length: float,
        width: float,
        thickness: float,
        mat_body: str = "ForgedIron",
        mat_edge: str = "IronHighlight",
        mat_core: str = "EmissiveHotCore",
        guard_w: float = 0.68,
    ):
        """Builds a crisp jagged gothic-cyberpunk glowing-core sword in local -Y blade axis."""
        # Pommel + grip
        p, r = local_xform(origin, rot_deg, (0, 0.44, 0))
        self.add_box(p, (0.14, 0.16, 0.18), mat_body, rot_deg=r, taper_back=(0.55, 0.55))
        p, r = local_xform(origin, rot_deg, (0, 0.14, 0))
        self.add_box(p, (0.10, 0.50, 0.11), "DarkUndersuit", rot_deg=r)
        # Gothic spiked crossguard + glowing core diamond
        p, r = local_xform(origin, rot_deg, (0, -0.14, 0))
        self.add_box(p, (0.17, 0.20, guard_w), mat_body, rot_deg=r, taper_front=(0.82, 0.72))
        for sz in (-1, 1):
            p, r = local_xform(origin, rot_deg, (0, -0.22, sz * guard_w * 0.48), (sz * -28, 0, 0))
            self.add_box(p, (0.09, 0.34, 0.12), "GothicCrimson", rot_deg=r, taper_front=(0.35, 0.35))
        p, r = local_xform(origin, rot_deg, (0, -0.20, 0))
        self.add_box(p, (0.19, 0.16, 0.16), mat_core, rot_deg=r)

        # Blade spine + tapered tip
        seg_len = length * 0.74
        tip_len = length * 0.26
        p, r = local_xform(origin, rot_deg, (0, -0.24 - seg_len * 0.5, 0))
        self.add_box(p, (thickness, seg_len, width), mat_body, rot_deg=r, taper_front=(0.75, 0.78))
        p, r = local_xform(origin, rot_deg, (0, -0.24 - seg_len - tip_len * 0.5, 0))
        self.add_box(p, (thickness * 0.72, tip_len, width * 0.78), mat_edge, rot_deg=r, taper_front=(0.12, 0.08))

        # Blazing crimson-orange plasma fuller running down the blade center
        p, r = local_xform(origin, rot_deg, (0, -0.28 - seg_len * 0.52, 0))
        self.add_box(p, (thickness * 1.18, seg_len * 0.88, width * 0.28), mat_core, rot_deg=r, taper_front=(0.45, 0.35))

        # Jagged gothic serrations along blade edges
        for t_frac in (0.22, 0.48, 0.72):
            for sz in (-1, 1):
                p, r = local_xform(
                    origin,
                    rot_deg,
                    (0, -0.24 - seg_len * t_frac, sz * width * (0.48 - t_frac * 0.08)),
                    (sz * -26, 0, 0),
                )
                self.add_box(p, (thickness * 0.65, 0.20, 0.13), mat_edge, rot_deg=r, taper_front=(0.25, 0.20))

    def finish(self, collection, scale_factor: float = 1.0, ground_shift=None):
        """`ground_shift`: drop by this instead of snapping the lowest vertex to Z=0 (a held prop
        must share the body's shift, not sit on the floor itself)."""
        # Uniformly scale around Z=0 so feet stay flush at exact Z=0.000!
        if abs(scale_factor - 1.0) > 1e-5:
            bmesh.ops.scale(self.bm, vec=(scale_factor, scale_factor, scale_factor), verts=self.bm.verts)

        self.bm.verts.ensure_lookup_table()
        min_z = min(v.co.z for v in self.bm.verts) if ground_shift is None else ground_shift
        if abs(min_z) > 1e-5:
            bmesh.ops.translate(self.bm, vec=(0.0, 0.0, -min_z), verts=self.bm.verts)

        self.bm.verts.ensure_lookup_table()
        bone_indices = {}
        for idx, v in enumerate(self.bm.verts):
            bname = self.vert_bone_map.get(v, "Chest")
            bone_indices.setdefault(bname, []).append(idx)

        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mat in self.mat_list:
            mesh.materials.append(mat)
        for poly in mesh.polygons:
            poly.use_smooth = False

        mesh.calc_loop_triangles()
        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)

        for bname, v_indices in bone_indices.items():
            vg = obj.vertex_groups.new(name=bname)
            vg.add(v_indices, 1.0, "REPLACE")

        return obj, len(mesh.vertices), len(mesh.loop_triangles), min_z


def build_armature(rig_name: str, bone_specs: list, mesh_obj, collection, scale_factor: float = 1.0, z_shift: float = 0.0):
    arm_data = bpy.data.armatures.new(rig_name)
    arm_obj = bpy.data.objects.new(rig_name, arm_data)
    collection.objects.link(arm_obj)
    arm_obj.show_in_front = True

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    ebones = {}
    for name, parent_name, head, tail in bone_specs:
        eb = arm_data.edit_bones.new(name)
        hx, hy, hz = head
        tx, ty, tz = tail
        eb.head = Vector((hx * scale_factor, hy * scale_factor, hz * scale_factor - z_shift))
        eb.tail = Vector((tx * scale_factor, ty * scale_factor, tz * scale_factor - z_shift))
        eb.roll = 0.0
        ebones[name] = eb
    for name, parent_name, _, _ in bone_specs:
        if parent_name:
            ebones[name].parent = ebones[parent_name]
            ebones[name].use_connect = False

    bpy.ops.object.mode_set(mode="OBJECT")
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj
    mod.use_vertex_groups = True
    return arm_obj


def _set_bone(pb, bname: str, val, up_bones: set, scale_factor: float) -> bool:
    """Writes one authoring-table entry onto a pose bone. Returns whether it set a location."""
    pb.rotation_mode = "XYZ"
    wrote_loc = False
    if isinstance(val[0], (tuple, list)):
        rot_w, loc_w = val
        dx, dy, dz = (loc_w[0] * scale_factor, loc_w[1] * scale_factor, loc_w[2] * scale_factor)
        pb.location = (dx, dz, -dy) if bname in up_bones else (dx, -dz, dy)
        wrote_loc = True
    else:
        rot_w = val
        if bname == "Root":
            pb.location = (0.0, 0.0, 0.0)
            wrote_loc = True
    pitch, yaw, roll = rot_w
    if bname in up_bones:
        pb.rotation_euler = (math.radians(pitch), math.radians(yaw), math.radians(roll))
    else:
        pb.rotation_euler = (math.radians(pitch), math.radians(-yaw), math.radians(roll))
    return wrote_loc


def carry_clearance(action_defs: list, base: dict, offsets: dict, carry_actions: set) -> list:
    """Adds `offsets` ({bone: (pitch, yaw, roll)} in authoring degrees) to every key of the
    `carry_actions` and to every key that *is* the `base` guard pose in any other action, so an
    attack still starts and ends where the idle stands. Returns new tables; `base` is untouched.

    The carried weapon hung inside the thigh in the idle, walk and hitstun clips (measured with
    probe_weapon_clearance.py); opening the weapon arm keeps it clear without re-authoring every
    key. See docs/combat.md, "Weapon clearance"."""

    def shifted(pose: dict) -> dict:
        out = dict(pose)
        for bone, (dp, dy, dr) in offsets.items():
            val = out.get(bone, (0, 0, 0))
            if isinstance(val[0], (tuple, list)):
                (p, y, r), loc = val
                out[bone] = ((p + dp, y + dy, r + dr), loc)
            else:
                p, y, r = val
                out[bone] = (p + dp, y + dy, r + dr)
        return out

    return [
        (name, [(f, shifted(pose) if name in carry_actions or pose is base else pose) for f, pose in keys])
        for name, keys in action_defs
    ]


def apply_pose(arm_obj, pose: dict, up_bones: set, scale_factor: float = 1.0):
    """Poses the armature from an authoring-table pose (no keys), resetting every other bone."""
    if arm_obj.animation_data:
        arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    for bname, val in pose.items():
        pb = arm_obj.pose.bones.get(bname)
        if pb:
            _set_bone(pb, bname, val, up_bones, scale_factor)
    bpy.context.view_layer.update()


def bone_hold_frame(arm_obj, bone_name: str, hold_pose: dict, up_bones: set, scale_factor: float):
    """Where `bone_name` ends up in `hold_pose`: (tail position, rest-from-held matrix). Geometry
    modelled in held space and multiplied by the matrix rides that bone rigidly at rest."""
    apply_pose(arm_obj, hold_pose, up_bones, scale_factor)
    pb = arm_obj.pose.bones[bone_name]
    rest_from_held = pb.bone.matrix_local @ pb.matrix.inverted()
    tail = pb.tail.copy()
    apply_pose(arm_obj, {}, up_bones, scale_factor)
    return tail, rest_from_held


def attach_held_prop(mesh_obj, prop_builder, collection, rest_from_held, scale_factor: float, ground_shift: float):
    """Finishes a prop modelled in held-pose space (base units) and joins it into the body mesh,
    carried back to rest by `rest_from_held` so it is rigid on the bone it was built on."""
    prop_obj, _, _, _ = prop_builder.finish(collection, scale_factor=scale_factor, ground_shift=ground_shift)
    prop_obj.data.transform(rest_from_held)
    bpy.ops.object.select_all(action="DESELECT")
    prop_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_obj
    bpy.ops.object.join()
    mesh_obj.data.calc_loop_triangles()
    return len(mesh_obj.data.vertices), len(mesh_obj.data.loop_triangles)


def _aim_bone(pb, target: Vector):
    cur = (pb.tail - pb.head).normalized()
    q = cur.rotation_difference((target - pb.head).normalized())
    m = pb.matrix.copy()
    rot = q.to_matrix().to_4x4() @ m.to_3x3().to_4x4()
    rot.translation = m.translation
    pb.matrix = rot
    bpy.context.view_layer.update()


def solve_two_bone(arm_obj, upper: str, lower: str, target: Vector, pole: Vector):
    """Analytic two-bone IK: lands `lower`'s tail on `target` (clamped to reach) with the elbow
    bent toward `pole`. Returns both bones' authoring eulers (p, y, r) in degrees, in the
    non-up-bone convention of `_set_bone` (yaw negated)."""
    ua, fa = arm_obj.pose.bones[upper], arm_obj.pose.bones[lower]
    s = ua.head.copy()
    l1, l2 = (ua.tail - ua.head).length, (fa.tail - fa.head).length
    dv = target - s
    d = min(max(dv.length, abs(l1 - l2) + 1e-3), l1 + l2 - 1e-3)
    u = dv.normalized()
    a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    h = math.sqrt(max(l1 * l1 - a * a, 0.0))
    pv = pole - s
    v = (pv - u * pv.dot(u)).normalized()
    _aim_bone(ua, s + u * a + v * h)
    _aim_bone(fa, s + u * d)

    def authoring(pb):
        e = pb.rotation_euler
        return (round(math.degrees(e.x), 2), round(-math.degrees(e.y), 2), round(math.degrees(e.z), 2))

    return authoring(ua), authoring(fa)


def grip_left_hand(arm_obj, action_defs: list, up_bones: set, scale_factor: float, grip_rest: Vector,
                   carry_bone: str = "Forearm_R", pole_offset=(1.2, 0.6, -1.4), skip=()):
    """Rewrites `UpperArm_L`/`Forearm_L` in every key of every action (except `skip`) so the left
    hand lands on `grip_rest` (a rest-space point rigid on `carry_bone`): the support hand on a
    two-handed gun, solved exactly rather than guessed. Returns the worst miss distance."""
    worst = 0.0
    for name, keys in action_defs:
        if name in skip:
            continue
        for _, pose in keys:
            apply_pose(arm_obj, pose, up_bones, scale_factor)
            cb = arm_obj.pose.bones[carry_bone]
            grip = cb.matrix @ cb.bone.matrix_local.inverted() @ grip_rest
            shoulder = arm_obj.pose.bones["UpperArm_L"].head.copy()
            pole = shoulder + Vector(pole_offset) * scale_factor
            pose["UpperArm_L"], pose["Forearm_L"] = solve_two_bone(arm_obj, "UpperArm_L", "Forearm_L", grip, pole)
            apply_pose(arm_obj, pose, up_bones, scale_factor)
            worst = max(worst, (arm_obj.pose.bones["Forearm_L"].tail - grip).length)
    apply_pose(arm_obj, {}, up_bones, scale_factor)
    return worst


def bake_actions(arm_obj, action_defs: list, up_bones: set, scale_factor: float = 1.0):
    """
    Bakes a list of `(action_name, keyframes)` onto `arm_obj` as Actions + muted NLA tracks.
    Each keyframe is `(frame, { bone_name: (pitch, yaw, roll) | ((p,y,r), (dx,dy,dz)) })`.
    """
    scene = bpy.context.scene
    scene.render.fps = 30

    if not arm_obj.animation_data:
        arm_obj.animation_data_create()
    adt = arm_obj.animation_data

    def reset_pose():
        for pb in arm_obj.pose.bones:
            pb.rotation_mode = "XYZ"
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)
            pb.scale = (1.0, 1.0, 1.0)

    def set_key(frame: int, bone_poses: dict):
        for bname, val in bone_poses.items():
            pb = arm_obj.pose.bones.get(bname)
            if not pb:
                continue
            if _set_bone(pb, bname, val, up_bones, scale_factor):
                pb.keyframe_insert(data_path="location", frame=frame)
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)

    actions = {}
    for name, keyframes in action_defs:
        act = bpy.data.actions.new(name=name)
        act.use_fake_user = True
        adt.action = act
        reset_pose()
        for frame, poses in keyframes:
            set_key(frame, poses)
        track = adt.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, 1, act)
        strip.name = name
        track.mute = True
        actions[name] = act

    return actions


def render_showcase_poses(arm_obj, actions: dict, render_jobs: list, cam_scale: float = 1.30):
    """Renders hero & action poses cleanly with dark wet-slate gothic studio lighting."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 36
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 800
    scene.render.resolution_y = 800
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("GothicWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.025, 0.032, 0.055, 1.0)
    bg.inputs["Strength"].default_value = 0.78

    studio_col = bpy.data.collections.new("RenderStudio")
    scene.collection.children.link(studio_col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=14.0, depth=0.1, location=(0, 0, -0.05))
    floor = bpy.context.active_object
    floor.name = "GothicFloor"
    for c in list(floor.users_collection):
        c.objects.unlink(floor)
    studio_col.objects.link(floor)
    fmat = bpy.data.materials.new("WetSlateFloor")
    fmat.use_nodes = True
    bsdf = fmat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.024, 0.026, 0.036, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.28
    bsdf.inputs["Metallic"].default_value = 0.35
    floor.data.materials.append(fmat)

    def add_light(name, loc, target, energy, size, color):
        ld = bpy.data.lights.new(name=name, type="AREA")
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        studio_col.objects.link(lo)
        lo.location = Vector(loc) * cam_scale
        lo.rotation_euler = (Vector(target) * cam_scale - lo.location).to_track_quat("-Z", "Y").to_euler()

    add_light("Key", (-4.8, -6.5, 6.2), (0, 0, 2.5), 520, 4.0, (0.90, 0.94, 1.0))
    add_light("Fill", (5.5, -5.0, 3.8), (0, 0, 2.4), 240, 5.0, (1.0, 0.62, 0.56))
    add_light("Rim", (0.5, 6.5, 5.6), (0, 0, 2.7), 440, 3.5, (0.68, 0.80, 1.0))

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 50
    cam_o = bpy.data.objects.new("Cam", cam_d)
    studio_col.objects.link(cam_o)
    scene.camera = cam_o

    saved_paths = []
    for act_name, frame, filename, cam_loc, target in render_jobs:
        if act_name is None:
            arm_obj.animation_data.action = None
            for pb in arm_obj.pose.bones:
                pb.location = (0, 0, 0)
                pb.rotation_euler = (0, 0, 0)
        else:
            arm_obj.animation_data.action = actions[act_name]
            scene.frame_set(frame)
        bpy.context.view_layer.update()

        cam_o.location = Vector(cam_loc) * cam_scale
        cam_o.rotation_euler = (Vector(target) * cam_scale - cam_o.location).to_track_quat("-Z", "Y").to_euler()
        out_path = os.path.join(RENDER_DIR, filename)
        scene.render.filepath = out_path
        bpy.ops.render.render(write_still=True)
        saved_paths.append(out_path)
        print(f"Rendered: {out_path}")

    # Clean studio objects before exporting assets!
    for o in list(studio_col.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    bpy.data.collections.remove(studio_col)
    return saved_paths


def _make_palette_png(name: str, filepath: str, cell_rgba_fn, colorspace: str = "sRGB", size: int = 256, grid: int = 4):
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    img.colorspace_settings.name = colorspace
    cell = size // grid
    pixels = [0.0] * (size * size * 4)
    for idx, spec in enumerate(ACTIVE_PALETTE):
        gx = idx % grid
        gy = idx // grid
        r, g, b, a = cell_rgba_fn(spec)
        for py in range(gy * cell, (gy + 1) * cell):
            row_off = py * size * 4
            for px in range(gx * cell, (gx + 1) * cell):
                off = row_off + px * 4
                pixels[off] = r
                pixels[off + 1] = g
                pixels[off + 2] = b
                pixels[off + 3] = a
    img.pixels.foreach_set(pixels)
    img.filepath_raw = filepath
    img.file_format = "PNG"
    img.save()
    img.pack()
    return img


def export_all_formats(base_name: str, arm_obj, mesh_obj, actions: dict, default_action: str):
    """Exports `.blend`, `.fbx`, and Roblox-ready 1-material PBR-textured `.glb`."""
    blend_out = os.path.join(SCRIPT_DIR, f"{base_name}_Detailed.blend")
    fbx_out = os.path.join(SCRIPT_DIR, f"{base_name}_Detailed.fbx")
    glb_out = os.path.join(SCRIPT_DIR, f"{base_name}_Roblox.glb")

    # 1. Reset to default showcase action for .blend + .fbx export
    arm_obj.animation_data.action = actions[default_action]
    bpy.context.scene.frame_set(1)
    bpy.context.view_layer.update()

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.fbx(
        filepath=fbx_out,
        use_selection=True,
        object_types={"ARMATURE", "MESH"},
        use_mesh_modifiers=False,
        add_leaf_bones=False,
        bake_anim=True,
        bake_anim_use_all_bones=True,
        bake_anim_use_nla_strips=True,
        bake_anim_use_all_actions=True,
        bake_anim_force_startend_keying=True,
        axis_forward="Z",
        axis_up="Y",
        global_scale=1.0,
    )
    bpy.ops.wm.save_as_mainfile(filepath=blend_out)
    print(f"Saved: {blend_out} & {fbx_out}")

    # 2. Convert in-memory copy to 1 unified PBR palette material for clean Roblox GLB import
    arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()

    name_to_idx = {spec[0]: idx for idx, spec in enumerate(ACTIVE_PALETTE)}
    grid = PALETTE_GRID
    img_col = _make_palette_png(
        f"{base_name}_Color",
        os.path.join(TEX_DIR, f"{base_name}_Color.png"),
        lambda s: (s[1][0] / 255.0, s[1][1] / 255.0, s[1][2] / 255.0, 1.0),
        colorspace="sRGB",
    )
    img_met = _make_palette_png(
        f"{base_name}_Metallic",
        os.path.join(TEX_DIR, f"{base_name}_Metallic.png"),
        lambda s: (s[2], s[2], s[2], 1.0),
        colorspace="Non-Color",
    )
    img_rgh = _make_palette_png(
        f"{base_name}_Roughness",
        os.path.join(TEX_DIR, f"{base_name}_Roughness.png"),
        lambda s: (s[3], s[3], s[3], 1.0),
        colorspace="Non-Color",
    )
    img_emi = _make_palette_png(
        f"{base_name}_Emissive",
        os.path.join(TEX_DIR, f"{base_name}_Emissive.png"),
        lambda s: (s[4][0] / 255.0, s[4][1] / 255.0, s[4][2] / 255.0, 1.0),
        colorspace="sRGB",
    )

    mesh = mesh_obj.data
    slot_names = [m.name if m else "ForgedIron" for m in mesh.materials]
    uv_layer = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        mname = slot_names[poly.material_index] if poly.material_index < len(slot_names) else "ForgedIron"
        idx = name_to_idx.get(mname, 2)
        gx, gy = idx % grid, idx // grid
        u, v = (gx + 0.5) / grid, (gy + 0.5) / grid
        for loop_idx in poly.loop_indices:
            uv_layer.data[loop_idx].uv = (u, v)

    mat = bpy.data.materials.new(name=f"{base_name}Mat")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Emission Strength"].default_value = 3.0
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    for img, inp in ((img_col, "Base Color"), (img_met, "Metallic"), (img_rgh, "Roughness"), (img_emi, "Emission Color")):
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        tn.interpolation = "Closest"
        nt.links.new(tn.outputs["Color"], bsdf.inputs[inp])

    mesh.materials.clear()
    mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.material_index = 0

    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.export_scene.gltf(
        filepath=glb_out,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
        export_image_format="AUTO",
        export_texcoords=True,
        export_normals=True,
        export_skins=True,
        export_all_influences=False,
        export_def_bones=False,
        export_animations=True,
        export_nla_strips=True,
        export_bake_animation=True,
    )
    print(f"Saved Roblox GLB: {glb_out} ({os.path.getsize(glb_out)} bytes)")
    return blend_out, fbx_out, glb_out
