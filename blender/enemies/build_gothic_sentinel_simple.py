"""
Builds & animates the simplified single-mesh Gothic-Cyberpunk Sentinel
(`EnemyGothicSentinel_Simple`) in Blender 5.3.

Structure:
- 1 unified low-poly Mesh (`EnemyGothicSentinel`, ~1,744 tris, flat-shaded)
- 1 clean 7-bone `Armature` (`Root`, `Torso`, `Head`, `Arm_L`, `Arm_R`, `Leg_L`, `Leg_R`)
  with exact rigid per-part vertex weights (zero armor warping or stretching!).
- 4 simple, clean game-ready animations (30 FPS) stored as Blender Actions & NLA strips
  and exported inside `EnemyGothicSentinel_Simple.fbx`:
    1. `Idle`   (40 frames, loop) — subtle breathing & weapon guard sway
    2. `Walk`   (32 frames, loop) — steady armored knight march
    3. `Attack` (28 frames)       — clear windup -> forward slash -> recover
    4. `Death`  (30 frames)       — knockback collapse onto the floor

Run via:
    blender --background --python blender/enemies/build_gothic_sentinel_simple.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler


SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BLEND_OUT = os.path.join(SCRIPT_DIR, "EnemyGothicSentinel_Simple.blend")
FBX_OUT = os.path.join(SCRIPT_DIR, "EnemyGothicSentinel_Simple.fbx")
RENDER_DIR = os.path.join(SCRIPT_DIR, "renders")
os.makedirs(RENDER_DIR, exist_ok=True)


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def rgb(r: int, g: int, b: int):
    return (srgb_to_linear(r / 255.0), srgb_to_linear(g / 255.0), srgb_to_linear(b / 255.0), 1.0)


MAT_SPECS = {
    "GothicCrimson": {"color": rgb(146, 24, 28), "metallic": 0.72, "roughness": 0.36},
    "GothicBloodDark": {"color": rgb(84, 14, 18), "metallic": 0.68, "roughness": 0.44},
    "ForgedIron": {"color": rgb(56, 52, 60), "metallic": 0.86, "roughness": 0.36},
    "IronHighlight": {"color": rgb(98, 92, 104), "metallic": 0.90, "roughness": 0.28},
    "DarkUndersuit": {"color": rgb(24, 22, 28), "metallic": 0.22, "roughness": 0.72},
    "CloakBrown": {"color": rgb(84, 66, 56), "metallic": 0.04, "roughness": 0.88},
    "CloakDark": {"color": rgb(52, 40, 35), "metallic": 0.04, "roughness": 0.90},
    "CyberCable": {"color": rgb(222, 160, 36), "metallic": 0.25, "roughness": 0.42},
    "EmissiveRed": {
        "color": rgb(255, 44, 24),
        "metallic": 0.0,
        "roughness": 0.10,
        "emission": rgb(255, 48, 22),
        "emission_strength": 11.5,
    },
    "EmissiveHotCore": {
        "color": rgb(255, 122, 52),
        "metallic": 0.0,
        "roughness": 0.10,
        "emission": rgb(255, 118, 44),
        "emission_strength": 13.5,
    },
}

MATERIALS = {}


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    MATERIALS.clear()
    for name, spec in MAT_SPECS.items():
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        bsdf = mat.node_tree.nodes.get("Principled BSDF")
        bsdf.inputs["Base Color"].default_value = spec["color"]
        bsdf.inputs["Metallic"].default_value = spec["metallic"]
        bsdf.inputs["Roughness"].default_value = spec["roughness"]
        if "emission" in spec:
            bsdf.inputs["Emission Color"].default_value = spec["emission"]
            bsdf.inputs["Emission Strength"].default_value = spec["emission_strength"]
        MATERIALS[name] = mat


def local_xform(origin: Vector, rot_deg, local_pos, local_rot=(0.0, 0.0, 0.0)):
    base_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
    m = Matrix.Translation(origin) @ base_m @ Matrix.Translation(Vector(local_pos))
    e = (base_m.to_euler().to_matrix() @ Euler([math.radians(a) for a in local_rot], "XYZ").to_matrix()).to_euler()
    return m.to_translation(), tuple(math.degrees(a) for a in e)


class RiggedSingleMeshBuilder:
    """
    Builds ONE single low-poly mesh while tagging every vertex with its exact rigid bone group
    so armor, sword, shield, and helmet animate cleanly with zero mesh deformation artifacts.
    """

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_list = []
        self.current_bone = "Torso"
        self.vert_bone_map = {}  # BMVert -> bone_name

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
            r_cur = radius * (0.75 if idx in (0, len(pts) - 1) else 1.0)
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

    def add_cloth_grid(self, grid_pts, thickness: float, mat_name: str):
        sub = bmesh.new()
        rows, cols = len(grid_pts), len(grid_pts[0])
        top_v, bot_v = [], []
        for r in range(rows):
            t_row, b_row = [], []
            for c in range(cols):
                p = Vector(grid_pts[r][c])
                pr = Vector(grid_pts[min(r + 1, rows - 1)][c]) - Vector(grid_pts[max(r - 1, 0)][c])
                pc = Vector(grid_pts[r][min(c + 1, cols - 1)]) - Vector(grid_pts[r][max(c - 1, 0)])
                n = pr.cross(pc)
                n = Vector((0, 0, 1)) if n.length < 1e-6 else n.normalized()
                t_row.append(sub.verts.new(p + n * (thickness * 0.5)))
                b_row.append(sub.verts.new(p - n * (thickness * 0.5)))
            top_v.append(t_row)
            bot_v.append(b_row)

        for r in range(rows - 1):
            for c in range(cols - 1):
                if (r + c) % 2 == 0:
                    sub.faces.new((top_v[r][c], top_v[r][c + 1], top_v[r + 1][c + 1]))
                    sub.faces.new((top_v[r][c], top_v[r + 1][c + 1], top_v[r + 1][c]))
                    sub.faces.new((bot_v[r][c], bot_v[r + 1][c + 1], bot_v[r][c + 1]))
                    sub.faces.new((bot_v[r][c], bot_v[r + 1][c], bot_v[r + 1][c + 1]))
                else:
                    sub.faces.new((top_v[r][c], top_v[r][c + 1], top_v[r + 1][c]))
                    sub.faces.new((top_v[r][c + 1], top_v[r + 1][c + 1], top_v[r + 1][c]))
                    sub.faces.new((bot_v[r][c], bot_v[r + 1][c], bot_v[r][c + 1]))
                    sub.faces.new((bot_v[r][c + 1], bot_v[r + 1][c], bot_v[r + 1][c + 1]))
        for c in range(cols - 1):
            sub.faces.new((bot_v[0][c], bot_v[0][c + 1], top_v[0][c + 1], top_v[0][c]))
            sub.faces.new((top_v[rows - 1][c], top_v[rows - 1][c + 1], bot_v[rows - 1][c + 1], bot_v[rows - 1][c]))
        for r in range(rows - 1):
            sub.faces.new((bot_v[r][0], top_v[r][0], top_v[r + 1][0], bot_v[r + 1][0]))
            sub.faces.new((top_v[r][cols - 1], bot_v[r][cols - 1], bot_v[r + 1][cols - 1], top_v[r + 1][cols - 1]))
        self._merge(sub, mat_name)

    def add_polygon_extrude(self, points_2d, thickness: float, plane: str, center, mat_name: str, rot_deg=(0.0, 0.0, 0.0)):
        sub = bmesh.new()
        half = thickness * 0.5
        v_a, v_b = [], []
        for p0, p1 in points_2d:
            if plane == "YZ":
                v_a.append(sub.verts.new((-half, p0, p1)))
                v_b.append(sub.verts.new((half, p0, p1)))
            else:
                v_a.append(sub.verts.new((p0, -half, p1)))
                v_b.append(sub.verts.new((p0, half, p1)))
        n = len(points_2d)
        sub.faces.new(list(reversed(v_a)))
        sub.faces.new(v_b)
        for i in range(n):
            ni = (i + 1) % n
            sub.faces.new((v_a[i], v_a[ni], v_b[ni], v_b[i]))
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(center)) @ rot, verts=sub.verts)
        self._merge(sub, mat_name)

    def build_single_object(self, collection) -> bpy.types.Object:
        self.bm.verts.ensure_lookup_table()
        # Capture vertex indices per bone BEFORE freeing BMesh
        bone_vert_indices = {}
        for idx, v in enumerate(self.bm.verts):
            bname = self.vert_bone_map.get(v, "Torso")
            bone_vert_indices.setdefault(bname, []).append(idx)

        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mat in self.mat_list:
            mesh.materials.append(mat)

        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        obj.location = Vector((0.0, 0.0, 0.0))

        # Assign exact 1.0 rigid vertex weights per bone!
        for bname, indices in bone_vert_indices.items():
            vg = obj.vertex_groups.new(name=bname)
            vg.add(indices, 1.0, "REPLACE")

        return obj


def build_mesh(col) -> bpy.types.Object:
    m = RiggedSingleMeshBuilder("EnemyGothicSentinel")

    # =====================================================================
    # 1. HEAD (Bone: Head)
    # =====================================================================
    m.set_bone("Head")
    m.add_loft([(0, 0.01, 3.76, 0.24, 0.24), (0, -0.01, 4.06, 0.23, 0.24)], "DarkUndersuit", segments=6)
    m.add_loft(
        [(0, -0.08, 4.02, 0.16, 0.21), (0, -0.03, 4.30, 0.28, 0.34), (0, 0.01, 4.66, 0.27, 0.32), (0, 0.03, 4.80, 0.15, 0.18)],
        "DarkUndersuit",
        segments=6,
    )

    nose_pts = [(-0.43, 4.58), (-0.48, 4.42), (-0.42, 4.04), (-0.33, 4.08), (-0.33, 4.56)]
    m.add_polygon_extrude(nose_pts, 0.08, "YZ", (0, 0, 0), "ForgedIron")
    m.add_box((0, -0.41, 4.58), (0.32, 0.12, 0.15), "GothicCrimson", rot_deg=(-14, 0, 0), taper_top=(0.6, 0.7))

    for side in (-1, 1):
        m.add_box((side * 0.21, -0.35, 4.33), (0.18, 0.14, 0.13), "GothicCrimson", rot_deg=(12, side * 14, side * -28))
        m.add_box((side * 0.10, -0.40, 4.18), (0.06, 0.075, 0.28), "ForgedIron", rot_deg=(14, 0, side * -12), taper_bot=(0.7, 0.7))
        m.add_box((side * 0.21, -0.34, 4.18), (0.06, 0.075, 0.26), "GothicCrimson", rot_deg=(14, 0, side * -34), taper_bot=(0.7, 0.7))
        m.add_box((side * 0.16, -0.42, 4.52), (0.24, 0.11, 0.085), "ForgedIron", rot_deg=(-12, side * 18, side * -18))
        m.add_box((side * 0.14, -0.43, 4.44), (0.19, 0.06, 0.078), "EmissiveRed", rot_deg=(0, side * -22, side * -24))
        m.add_box((side * 0.12, -0.45, 4.43), (0.09, 0.04, 0.042), "EmissiveHotCore", rot_deg=(0, side * -22, side * -24))

    hood_grid = []
    for y_c, rx, z_bot, z_peak in [
        (-0.44, 0.44, 4.00, 4.92),
        (-0.16, 0.50, 3.94, 5.02),
        (0.18, 0.50, 3.92, 4.94),
        (0.46, 0.36, 3.88, 4.62),
        (0.64, 0.12, 3.76, 4.02),
    ]:
        row = []
        for c in range(5):
            u = (c / 4.0) * 2.0 - 1.0
            ang = u * (math.pi * 0.64)
            row.append((math.sin(ang) * rx, y_c + abs(u) * 0.09, z_bot + (z_peak - z_bot) * ((1.0 - abs(u)) ** 1.32)))
        hood_grid.append(row)
    m.add_cloth_grid(hood_grid, thickness=0.05, mat_name="CloakBrown")

    m.add_spike((0.0, -0.35, 4.84), (0.0, -0.22, 1.0), 0.34, 0.055, "ForgedIron")
    for side in (-1, 1):
        m.add_spike((side * 0.25, -0.14, 4.86), (side * 0.26, -0.10, 1.0), 0.48, 0.068, "ForgedIron")

    # =====================================================================
    # 2. TORSO & CLOAK (Bone: Torso)
    # =====================================================================
    m.set_bone("Torso")
    m.add_loft(
        [(0, 0.02, 2.04, 0.48, 0.32), (0, 0.01, 2.52, 0.47, 0.33), (0, -0.02, 3.44, 0.75, 0.44), (0, 0.00, 3.82, 0.42, 0.32)],
        "DarkUndersuit",
        segments=6,
    )

    for side in (-1, 1):
        m.add_box((side * 0.34, -0.30, 3.36), (0.60, 0.18, 0.62), "GothicCrimson", rot_deg=(-10, side * -8, side * 16), taper_bot=(0.80, 0.85))
        m.add_box((side * 0.30, -0.28, 2.84), (0.48, 0.16, 0.48), "GothicBloodDark", rot_deg=(4, side * -6, side * 12), taper_bot=(0.76, 0.85))
    m.add_box((0, 0.40, 3.34), (1.12, 0.22, 0.90), "GothicBloodDark", rot_deg=(6, 0, 0), taper_bot=(0.74, 0.82))

    spine_pts = [(-0.46, 3.72), (-0.57, 3.48), (-0.50, 3.16), (-0.54, 2.82), (-0.45, 2.52), (-0.34, 2.58), (-0.36, 3.68)]
    m.add_polygon_extrude(spine_pts, 0.14, "YZ", (0, 0, 0), "IronHighlight")

    for zc, wx, dz, yf, rad in [(3.44, 0.72, 0.24, -0.51, 0.072), (3.12, 0.64, 0.20, -0.50, 0.066), (2.80, 0.52, 0.15, -0.47, 0.058)]:
        for side in (-1, 1):
            pts = [(side * 0.04, yf, zc), (side * (wx * 0.55), yf + 0.06, zc + dz * 0.65), (side * wx, yf + 0.30, zc + dz)]
            m.add_tube_path(pts, rad, "IronHighlight" if zc > 3.0 else "ForgedIron", segments=4)

    for side in (-1, 1):
        m.add_tube_path([(side * 0.48, -0.28, 3.04), (side * 0.66, -0.06, 2.90), (side * 0.54, 0.24, 2.94)], 0.036, "CyberCable", segments=4)

    m.add_loft([(0, 0.01, 2.30, 0.54, 0.38), (0, 0.01, 2.50, 0.56, 0.39)], "ForgedIron", segments=6)
    m.add_box((0, -0.43, 2.40), (0.30, 0.14, 0.26), "IronHighlight", taper_bot=(0.65, 0.8))
    m.add_spike((0, -0.47, 2.28), (0, -0.2, -1.0), 0.18, 0.05, "ForgedIron")

    tabard_grid = [
        [(-0.26, -0.39, 2.34), (0.00, -0.42, 2.34), (0.26, -0.39, 2.34)],
        [(-0.28, -0.43, 1.72), (0.00, -0.46, 1.72), (0.28, -0.41, 1.72)],
        [(-0.22, -0.45, 1.18), (-0.04, -0.48, 1.00), (0.20, -0.43, 1.10)],
    ]
    m.add_cloth_grid(tabard_grid, thickness=0.04, mat_name="CloakBrown")

    mantle_grid = [
        [(-0.52, -0.30, 3.88), (0.00, -0.38, 3.86), (0.64, -0.32, 3.96), (1.38, -0.04, 3.96), (2.20, 0.50, 3.74)],
        [(-0.42, -0.45, 3.70), (0.12, -0.52, 3.66), (0.86, -0.44, 3.76), (1.64, 0.06, 3.72), (2.42, 0.56, 3.56)],
        [(-0.18, -0.45, 3.56), (0.34, -0.51, 3.44), (1.02, -0.32, 3.40), (1.66, 0.24, 3.30), (2.06, 0.70, 3.38)],
    ]
    m.add_cloth_grid(mantle_grid, thickness=0.05, mat_name="CloakBrown")

    cape_grid = [
        [(-0.58, 0.42, 3.86), (-0.16, 0.52, 3.90), (0.34, 0.46, 3.92), (0.88, 0.52, 3.94), (1.36, 0.44, 3.82)],
        [(-0.70, 0.68, 2.66), (-0.22, 0.90, 2.64), (0.36, 0.72, 2.68), (0.94, 0.90, 2.62), (1.58, 0.80, 2.72)],
        [(-0.56, 0.94, 1.18), (-0.18, 1.20, 0.88), (0.34, 0.94, 1.44), (0.88, 1.22, 0.86), (1.44, 1.12, 1.18)],
    ]
    m.add_cloth_grid(cape_grid, thickness=0.048, mat_name="CloakDark")

    # =====================================================================
    # 3. LEGS (Bones: Leg_L (+X) & Leg_R (-X))
    # =====================================================================
    for side, bone_name in [(+1, "Leg_L"), (-1, "Leg_R")]:
        m.set_bone(bone_name)
        x_hip, x_knee, x_foot = side * 0.38, side * 0.42, side * 0.44
        m.add_loft(
            [(x_foot, 0.02, 0.34, 0.16, 0.18), (x_knee, 0.00, 1.28, 0.21, 0.22), (x_hip, 0.00, 2.28, 0.29, 0.30)],
            "DarkUndersuit",
            segments=6,
        )
        m.add_box((x_knee * 0.96, -0.26, 1.82), (0.44, 0.16, 0.62), "GothicCrimson", rot_deg=(-6, side * -6, side * -12), taper_bot=(0.76, 0.82))
        m.add_box((x_knee * 0.96 + side * 0.22, -0.04, 1.84), (0.14, 0.42, 0.58), "ForgedIron", rot_deg=(0, side * -10, 0), taper_bot=(0.72, 0.78))
        m.add_spike((x_knee * 0.96 + side * 0.28, -0.04, 2.04), (side * 1.0, -0.2, 0.35), 0.28, 0.055, "IronHighlight")
        m.add_spike((x_knee * 0.96 + side * 0.26, -0.04, 1.72), (side * 1.0, -0.2, 0.25), 0.22, 0.048, "ForgedIron")

        m.add_box((x_knee, -0.28, 1.28), (0.34, 0.20, 0.38), "GothicCrimson", rot_deg=(8, 0, 0), taper_top=(0.50, 0.7), taper_bot=(0.50, 0.7))
        m.add_box((x_knee, -0.35, 1.28), (0.14, 0.12, 0.40), "IronHighlight", rot_deg=(8, 0, 0), taper_top=(0.30, 0.5), taper_bot=(0.30, 0.5))

        m.add_box((x_foot * 0.97, -0.22, 0.76), (0.38, 0.20, 0.76), "GothicCrimson", rot_deg=(5, 0, 0), taper_bot=(0.74, 0.8))
        m.add_box((x_foot * 0.97, -0.32, 0.76), (0.12, 0.12, 0.74), "ForgedIron", rot_deg=(5, 0, 0), taper_bot=(0.65, 0.7))

        toe_yaw = side * -7.0
        m.add_box((x_foot, -0.02, 0.25), (0.40, 0.46, 0.24), "ForgedIron", rot_deg=(0, 0, toe_yaw), taper_top=(0.82, 0.86))
        m.add_box((x_foot + side * 0.03, -0.30, 0.17), (0.40, 0.58, 0.22), "GothicCrimson", rot_deg=(14, 0, toe_yaw), taper_front=(0.35, 0.45))
        m.add_box((x_foot + side * 0.02, -0.10, 0.045), (0.42, 0.84, 0.09), "DarkUndersuit", rot_deg=(0, 0, toe_yaw), taper_front=(0.55, 1.0))

    # =====================================================================
    # 4. RIGHT ARM + RUNE SWORD (Bone: Arm_R, -X)
    # =====================================================================
    m.set_bone("Arm_R")
    m.add_box((-0.94, 0.0, 3.52), (0.42, 0.42, 0.42), "DarkUndersuit")
    m.add_box((-1.14, 0.0, 3.66), (0.64, 0.78, 0.34), "GothicCrimson", rot_deg=(0, 26, 0), taper_top=(0.82, 0.84))
    m.add_box((-1.14, 0.0, 3.74), (0.58, 0.82, 0.10), "ForgedIron", rot_deg=(0, 26, 0))
    m.add_box((-1.22, 0.0, 3.34), (0.46, 0.68, 0.28), "GothicBloodDark", rot_deg=(0, 16, 0), taper_bot=(0.85, 0.85))
    for pos, d, ln, r in [
        ((-1.12, 0.00, 3.82), (-0.42, 0.00, 0.92), 0.56, 0.085),
        ((-1.28, -0.18, 3.70), (-0.78, -0.30, 0.62), 0.42, 0.070),
        ((-1.28, 0.18, 3.70), (-0.78, 0.30, 0.62), 0.42, 0.070),
        ((-1.36, 0.00, 3.50), (-0.95, 0.00, 0.34), 0.44, 0.068),
    ]:
        m.add_spike(pos, d, ln, r, "IronHighlight")

    m.add_loft([(-0.98, 0.00, 3.50, 0.22, 0.22), (-1.18, -0.14, 2.78, 0.18, 0.18)], "DarkUndersuit", segments=6)
    m.add_box((-1.14, -0.04, 3.04), (0.28, 0.36, 0.34), "GothicCrimson", rot_deg=(12, -8, 0))
    m.add_spike((-1.30, 0.04, 2.78), (-0.88, 0.30, 0.25), 0.32, 0.060, "IronHighlight")
    m.add_loft([(-1.18, -0.16, 2.78, 0.18, 0.18, 66), (-1.28, -0.82, 2.45, 0.15, 0.15, 66)], "DarkUndersuit", segments=6)
    m.add_box((-1.25, -0.48, 2.62), (0.34, 0.56, 0.32), "GothicCrimson", rot_deg=(-22, 0, 6), taper_front=(0.82, 0.82))
    m.add_spike((-1.38, -0.44, 2.64), (-0.92, 0.0, 0.35), 0.28, 0.052, "ForgedIron")
    m.add_box((-1.28, -0.86, 2.42), (0.26, 0.28, 0.26), "ForgedIron", rot_deg=(-18, 0, 0))

    sw_orig = Vector((-1.30, -0.90, 2.40))
    sw_rot = (10, 0, -10)
    p, r = local_xform(sw_orig, sw_rot, (0, 0.12, 0), (90, 0, 0))
    m.add_box(p, (0.14, 0.14, 0.62), "DarkUndersuit", rot_deg=r)
    p, r = local_xform(sw_orig, sw_rot, (0, 0.48, 0))
    m.add_box(p, (0.18, 0.22, 0.22), "ForgedIron", rot_deg=r, taper_back=(0.4, 0.4))
    p, r = local_xform(sw_orig, sw_rot, (0, -0.24, 0))
    m.add_box(p, (0.22, 0.26, 0.44), "ForgedIron", rot_deg=r)
    for sz in (-1, 1):
        wing_pts = [(-0.14, sz * 0.14), (-0.34, sz * 0.20), (-0.54, sz * 0.56), (-0.28, sz * 0.42), (-0.12, sz * 0.28)]
        m.add_polygon_extrude(wing_pts, 0.11, "YZ", sw_orig, "GothicCrimson", rot_deg=sw_rot)
    p, r = local_xform(sw_orig, sw_rot, (0, -0.24, 0))
    m.add_box(p, (0.26, 0.16, 0.16), "EmissiveHotCore", rot_deg=r)

    blade_pts = [
        (-0.32, 0.20), (-0.64, 0.28), (-0.82, 0.16), (-1.24, 0.25), (-1.42, 0.15),
        (-2.54, 0.17), (-3.14, 0.00), (-2.54, -0.17),
        (-1.42, -0.15), (-1.24, -0.25), (-0.82, -0.16), (-0.64, -0.28), (-0.32, -0.20),
    ]
    m.add_polygon_extrude(blade_pts, 0.105, "YZ", sw_orig, "ForgedIron", rot_deg=sw_rot)
    vein_pts = [(-0.38, 0.048), (-2.42, 0.032), (-2.84, 0.00), (-2.42, -0.032), (-0.38, -0.048)]
    m.add_polygon_extrude(vein_pts, 0.14, "YZ", sw_orig, "EmissiveRed", rot_deg=sw_rot)
    core_pts = [(-0.44, 0.022), (-2.26, 0.016), (-2.64, 0.00), (-2.26, -0.016), (-0.44, -0.022)]
    m.add_polygon_extrude(core_pts, 0.155, "YZ", sw_orig, "EmissiveHotCore", rot_deg=sw_rot)

    # =====================================================================
    # 5. LEFT ARM + GOTHIC SHIELD (Bone: Arm_L, +X)
    # =====================================================================
    m.set_bone("Arm_L")
    m.add_loft([(0.96, 0.00, 3.46, 0.20, 0.20), (1.16, -0.18, 2.78, 0.17, 0.17)], "DarkUndersuit", segments=6)
    m.add_box((1.14, -0.05, 3.10), (0.26, 0.36, 0.34), "ForgedIron", rot_deg=(12, 8, 0))
    m.add_loft([(1.16, -0.20, 2.78, 0.18, 0.18, 72), (1.20, -0.84, 2.54, 0.15, 0.15, 72)], "DarkUndersuit", segments=6)
    m.add_box((1.18, -0.52, 2.66), (0.32, 0.54, 0.30), "ForgedIron", rot_deg=(-18, 0, -4))
    m.add_box((1.20, -0.86, 2.52), (0.24, 0.26, 0.24), "ForgedIron", rot_deg=(-16, 0, 0))

    sh_orig = Vector((1.44, -0.78, 2.48))
    sh_rot = (-10, 8, -28)
    p, r = local_xform(sh_orig, sh_rot, (-0.12, 0.0, 0.04))
    m.add_box(p, (0.14, 0.54, 0.38), "DarkUndersuit", rot_deg=r)

    outer_pts = [(0.00, 1.06), (0.58, 0.84), (0.66, 0.28), (0.50, -0.52), (0.00, -1.24), (-0.50, -0.52), (-0.66, 0.28), (-0.58, 0.84)]
    m.add_polygon_extrude(outer_pts, 0.14, "YZ", sh_orig, "ForgedIron", rot_deg=sh_rot)

    inner_pts = [(0.00, 0.90), (0.46, 0.72), (0.53, 0.24), (0.39, -0.44), (0.00, -1.04), (-0.39, -0.44), (-0.53, 0.24), (-0.46, 0.72)]
    p, _ = local_xform(sh_orig, sh_rot, (0.06, 0.0, 0.0))
    m.add_polygon_extrude(inner_pts, 0.07, "YZ", p, "GothicCrimson", rot_deg=sh_rot)

    p, r = local_xform(sh_orig, sh_rot, (0.10, 0.0, -0.06))
    m.add_box(p, (0.09, 0.14, 1.94), "IronHighlight", rot_deg=r, taper_bot=(0.6, 0.6))
    for ry_sign in (-1, 1):
        for ang_deg, rib_len, z_off in [(38, 0.54, 0.24), (0, 0.52, 0.02), (-38, 0.46, -0.26)]:
            p, r = local_xform(sh_orig, sh_rot, (0.10, ry_sign * 0.26, z_off), (ry_sign * ang_deg, 0, 0))
            m.add_box(p, (0.085, rib_len, 0.075), "ForgedIron", rot_deg=r)

    base_rot_m = Euler([math.radians(a) for a in sh_rot], "XYZ").to_matrix()
    for lp, ld, slen in [
        ((0.02, 0.00, 1.06), (0.1, 0.0, 1.0), 0.26),
        ((0.02, 0.58, 0.84), (0.2, 0.7, 0.7), 0.22),
        ((0.02, -0.58, 0.84), (0.2, -0.7, 0.7), 0.22),
        ((0.02, 0.00, -1.24), (0.1, 0.0, -1.0), 0.24),
    ]:
        wp, _ = local_xform(sh_orig, sh_rot, lp)
        m.add_spike(wp, (base_rot_m @ Vector(ld)).normalized(), slen, 0.05, "IronHighlight")

    p, r = local_xform(sh_orig, sh_rot, (0.13, 0.0, 0.04))
    m.add_box(p, (0.10, 0.36, 0.50), "ForgedIron", rot_deg=r, taper_bot=(0.6, 0.7))
    p, r = local_xform(sh_orig, sh_rot, (0.185, 0.0, 0.15))
    m.add_box(p, (0.055, 0.28, 0.075), "EmissiveRed", rot_deg=r)
    p, r = local_xform(sh_orig, sh_rot, (0.185, 0.0, -0.02))
    m.add_box(p, (0.055, 0.085, 0.32), "EmissiveRed", rot_deg=r, taper_bot=(0.35, 0.35))
    p, r = local_xform(sh_orig, sh_rot, (0.20, 0.0, 0.11))
    m.add_box(p, (0.04, 0.11, 0.11), "EmissiveHotCore", rot_deg=r)

    return m.build_single_object(col)


# ---------------------------------------------------------------------------
# Clean 7-Bone Armature (rigidly aligned with world XYZ axes for intuitive posing)
# ---------------------------------------------------------------------------
def build_armature(col, mesh_obj):
    arm_data = bpy.data.armatures.new("SentinelRig")
    arm_obj = bpy.data.objects.new("SentinelRig", arm_data)
    col.objects.link(arm_obj)
    arm_obj.show_in_front = True

    bpy.context.view_layer.objects.active = arm_obj
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones

    # All bones oriented cleanly vertical (+Z) or downward (-Z) with zero roll so local XYZ
    # rotations map directly to Pitch (X), Roll (Y), Yaw (Z) for crisp simple keyframing!
    def add_bone(name, head, tail, parent=None):
        b = eb.new(name)
        b.head = Vector(head)
        b.tail = Vector(tail)
        b.roll = 0.0
        if parent is not None:
            b.parent = parent
        return b

    b_root = add_bone("Root", (0.0, 0.0, 2.35), (0.0, 0.0, 2.75))
    b_torso = add_bone("Torso", (0.0, 0.0, 2.38), (0.0, 0.0, 3.84), b_root)
    add_bone("Head", (0.0, -0.02, 3.88), (0.0, -0.02, 4.95), b_torso)
    add_bone("Arm_L", (0.96, 0.0, 3.52), (0.96, 0.0, 2.62), b_torso)
    add_bone("Arm_R", (-0.96, 0.0, 3.52), (-0.96, 0.0, 2.62), b_torso)
    add_bone("Leg_L", (0.38, 0.0, 2.28), (0.38, 0.0, 0.05), b_root)
    add_bone("Leg_R", (-0.38, 0.0, 2.28), (-0.38, 0.0, 0.05), b_root)

    bpy.ops.object.mode_set(mode="OBJECT")

    # Parent single mesh to Armature & bind via Armature modifier (using our exact vertex groups)
    mesh_obj.parent = arm_obj
    mod = mesh_obj.modifiers.new(name="Armature", type="ARMATURE")
    mod.object = arm_obj

    # Set Euler XYZ rotation mode on all pose bones for simple, predictable animation curves
    for pb in arm_obj.pose.bones:
        pb.rotation_mode = "XYZ"

    return arm_obj


# ---------------------------------------------------------------------------
# 4 Simple, Clean Game Animations (Idle, Walk, Attack, Death @ 30 FPS)
# ---------------------------------------------------------------------------
def build_animations(arm_obj):
    scene = bpy.context.scene
    scene.render.fps = 30
    arm_obj.animation_data_create()
    adt = arm_obj.animation_data

    def reset_pose():
        for pb in arm_obj.pose.bones:
            pb.location = (0.0, 0.0, 0.0)
            pb.rotation_euler = (0.0, 0.0, 0.0)

    def set_key(frame: int, bone_poses: dict):
        """
        World-intuitive keyframe helper!
        `bone_poses` maps bone_name -> (pitch_deg, yaw_deg, roll_deg)
        or                             ((pitch_deg, yaw_deg, roll_deg), (world_dx, world_dy, world_dz))

        Converts cleanly into each bone's exact Blender local pose space:
        - Upward bones (`Root`, `Torso`, `Head`, pointing +Z):
            local X = +X_world (pitch: + leans forward toward -Y, - leans back toward +Y)
            local Y = +Z_world (yaw:   + turns toward left/+X, - turns toward right/-X)
            local Z = -Y_world (roll:  + rolls right)
            location (lx, ly, lz) = (world_dx, world_dz, -world_dy)
        - Downward bones (`Arm_L`, `Arm_R`, `Leg_L`, `Leg_R`, pointing -Z):
            local X = +X_world (pitch: - swings forward/up toward -Y, + swings backward toward +Y)
            local Y = -Z_world (yaw:   - turns toward left/+X, + turns toward right/-X)
            local Z = +Y_world (abduct/roll)
        """
        up_bones = {"Root", "Torso", "Head"}
        for bname, val in bone_poses.items():
            pb = arm_obj.pose.bones[bname]
            if isinstance(val[0], tuple):
                rot_w, loc_w = val
                dx, dy, dz = loc_w
                if bname in up_bones:
                    pb.location = (dx, dz, -dy)
                else:
                    pb.location = (dx, -dz, dy)
                pb.keyframe_insert(data_path="location", frame=frame)
            else:
                rot_w = val

            pitch, yaw, roll = rot_w
            if bname in up_bones:
                pb.rotation_euler = (math.radians(pitch), math.radians(yaw), math.radians(roll))
            else:
                pb.rotation_euler = (math.radians(pitch), math.radians(-yaw), math.radians(roll))
            pb.keyframe_insert(data_path="rotation_euler", frame=frame)

    def create_action(name: str, keyframes: list, push_nla_start: int):
        act = bpy.data.actions.new(name=name)
        act.use_fake_user = True
        adt.action = act
        reset_pose()
        for frame, poses in keyframes:
            set_key(frame, poses)
        track = adt.nla_tracks.new()
        track.name = name
        strip = track.strips.new(name, push_nla_start, act)
        strip.name = name
        track.mute = True
        return act

    # 1. IDLE (40 frames, loop: gentle breathing & guard sway)
    act_idle = create_action(
        "Idle",
        [
            (1, {
                "Root": ((0, 0, 0), (0, 0, 0.00)),
                "Torso": (2, -3, 0),
                "Head": (-2, 3, 0),
                "Arm_L": (-6, -4, 4),
                "Arm_R": (-4, 4, -4),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
            }),
            (21, {
                "Root": ((0, 0, 0), (0, 0, 0.05)),
                "Torso": (-2, 2, 0),
                "Head": (2, -2, 0),
                "Arm_L": (-11, -8, 6),
                "Arm_R": (-9, 8, -6),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
            }),
            (41, {
                "Root": ((0, 0, 0), (0, 0, 0.00)),
                "Torso": (2, -3, 0),
                "Head": (-2, 3, 0),
                "Arm_L": (-6, -4, 4),
                "Arm_R": (-4, 4, -4),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
            }),
        ],
        push_nla_start=1,
    )

    # 2. WALK (32 frames, loop: steady armored knight march)
    act_walk = create_action(
        "Walk",
        [
            (1, {
                "Root": ((0, 0, 0), (0, 0, 0.00)),
                "Torso": (7, -8, 2),
                "Head": (-5, 7, 0),
                "Leg_L": (-26, 0, 0),   # Left leg forward
                "Leg_R": (24, 0, 0),    # Right leg back
                "Arm_L": (6, -6, 6),    # Shield counter-swings
                "Arm_R": (-16, 4, -4),  # Sword arm swings forward
            }),
            (9, {
                "Root": ((0, 0, 0), (0, 0, 0.10)),
                "Torso": (5, 0, 0),
                "Head": (-4, 0, 0),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
                "Arm_L": (-4, -6, 4),
                "Arm_R": (-4, 4, -4),
            }),
            (17, {
                "Root": ((0, 0, 0), (0, 0, 0.00)),
                "Torso": (7, 8, -2),
                "Head": (-5, -7, 0),
                "Leg_L": (24, 0, 0),    # Left leg back
                "Leg_R": (-26, 0, 0),   # Right leg forward
                "Arm_L": (-14, -10, 8), # Shield forward
                "Arm_R": (10, 8, -6),   # Sword arm back
            }),
            (25, {
                "Root": ((0, 0, 0), (0, 0, 0.10)),
                "Torso": (5, 0, 0),
                "Head": (-4, 0, 0),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
                "Arm_L": (-4, -6, 4),
                "Arm_R": (-4, 4, -4),
            }),
            (33, {
                "Root": ((0, 0, 0), (0, 0, 0.00)),
                "Torso": (7, -8, 2),
                "Head": (-5, 7, 0),
                "Leg_L": (-26, 0, 0),
                "Leg_R": (24, 0, 0),
                "Arm_L": (6, -6, 6),
                "Arm_R": (-16, 4, -4),
            }),
        ],
        push_nla_start=1,
    )

    # 3. ATTACK (28 frames: telegraphed windup -> clean horizontal-diagonal forward slash -> recover)
    act_attack = create_action(
        "Attack",
        [
            (1, {
                "Root": ((0, 0, 0), (0, 0, 0)),
                "Torso": (2, 0, 0),
                "Head": (-2, 0, 0),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
                "Arm_L": (-6, -4, 4),
                "Arm_R": (-4, 4, -4),
            }),
            # Peak windup (frame 10): coil torso right (+Y yaw turns left -> -Y yaw coils right arm back!)
            (10, {
                "Root": ((0, 0, 0), (0, 0.12, 0.04)),
                "Torso": (-8, -26, 0),   # Coils right shoulder back
                "Head": (6, 22, 0),      # Keeps eyes locked on target
                "Leg_L": (-14, 0, 0),
                "Leg_R": (16, 0, 0),
                "Arm_L": (-18, -16, 12), # Shield raised defensively
                "Arm_R": (-76, -24, -18),# Sword raised high & wide right!
            }),
            # Strike impact (frame 16): snappy forward-downward slash sweeping right-to-left across front!
            (16, {
                "Root": ((0, 0, 0), (0, -0.24, -0.06)),
                "Torso": (14, 28, -4),   # Twists torso forcefully left into the cut
                "Head": (-10, -24, 0),
                "Leg_L": (16, 0, 0),
                "Leg_R": (-20, 0, 0),
                "Arm_L": (12, 14, 16),   # Shield pulls slightly aside
                "Arm_R": (-4, 42, 12),   # Sword drives cleanly forward-low across the front!
            }),
            # Brief follow-through hold (frame 20)
            (20, {
                "Root": ((0, 0, 0), (0, -0.18, -0.05)),
                "Torso": (12, 24, -3),
                "Head": (-8, -20, 0),
                "Leg_L": (14, 0, 0),
                "Leg_R": (-18, 0, 0),
                "Arm_L": (8, 10, 12),
                "Arm_R": (-2, 34, 10),
            }),
            # Recover to guard (frame 29)
            (29, {
                "Root": ((0, 0, 0), (0, 0, 0)),
                "Torso": (2, 0, 0),
                "Head": (-2, 0, 0),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
                "Arm_L": (-6, -4, 4),
                "Arm_R": (-4, 4, -4),
            }),
        ],
        push_nla_start=1,
    )

    # 4. DEATH (30 frames: stagger back -> fall cleanly flat onto the floor at Z ~ 0.45!)
    act_death = create_action(
        "Death",
        [
            (1, {
                "Root": ((0, 0, 0), (0, 0, 0.00)),
                "Torso": (0, 0, 0),
                "Head": (0, 0, 0),
                "Leg_L": (0, 0, 0),
                "Leg_R": (0, 0, 0),
                "Arm_L": (0, 0, 0),
                "Arm_R": (0, 0, 0),
            }),
            # Stagger recoil (frame 9)
            (9, {
                "Root": ((-24, 0, 0), (0, 0.35, -0.18)),
                "Torso": (-10, -6, 0),
                "Head": (-18, 6, 0),
                "Leg_L": (-14, 0, 8),
                "Leg_R": (10, 0, -8),
                "Arm_L": (-28, 14, 24),
                "Arm_R": (-34, -14, -24),
            }),
            # Fallen flat onto the floor (frame 24: Root drops Z by -1.82 -> back rests cleanly on ground!)
            (24, {
                "Root": ((-86, 6, 0), (0, 1.45, -1.82)),
                "Torso": (-2, 0, 0),
                "Head": (-12, -8, 0),
                "Leg_L": (-8, 0, 10),
                "Leg_R": (-4, 0, -12),
                "Arm_L": (-18, 12, 34),
                "Arm_R": (-22, -14, -36),
            }),
            (31, {
                "Root": ((-86, 6, 0), (0, 1.45, -1.82)),
                "Torso": (-2, 0, 0),
                "Head": (-12, -8, 0),
                "Leg_L": (-8, 0, 10),
                "Leg_R": (-4, 0, -12),
                "Arm_L": (-18, 12, 34),
                "Arm_R": (-22, -14, -36),
            }),
        ],
        push_nla_start=1,
    )

    # Leave Walk active as default preview action in Blender timeline
    adt.action = act_walk
    scene.frame_start = 1
    scene.frame_end = 32
    return {"Idle": act_idle, "Walk": act_walk, "Attack": act_attack, "Death": act_death}


# ---------------------------------------------------------------------------
# Render Key Animation Poses & Export Animated BLEND + FBX
# ---------------------------------------------------------------------------
def render_poses_and_export(enemy_col, arm_obj, mesh_obj, actions):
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
    bg.inputs["Strength"].default_value = 0.75

    studio_col = bpy.data.collections.new("RenderStudio")
    scene.collection.children.link(studio_col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=10.0, depth=0.1, location=(0, 0, -0.05))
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
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    add_light("KeyLight", (-4.2, -6.4, 6.8), (0, 0, 2.4), 540, 3.6, (1.0, 0.92, 0.88))
    add_light("GothicRedBounce", (-5.5, -2.5, 2.2), (0, 0, 2.0), 260, 4.0, (1.0, 0.24, 0.20))
    add_light("CyberCyanRim", (5.2, 4.8, 5.8), (0, 0, 2.6), 520, 3.5, (0.45, 0.82, 1.0))

    cam_data = bpy.data.cameras.new("RenderCam")
    cam_obj = bpy.data.objects.new("RenderCam", cam_data)
    studio_col.objects.link(cam_obj)
    scene.camera = cam_obj

    # Render 4 signature keyframes to visually verify every animation!
    pose_shots = [
        ("anim_01_walk", "Walk", 1, (-4.8, -7.8, 3.6), (0.0, -0.2, 2.45), 46),
        ("anim_02_attack_windup", "Attack", 10, (-4.8, -7.8, 3.7), (0.0, -0.1, 2.55), 46),
        ("anim_03_attack_slash", "Attack", 16, (-4.8, -7.8, 3.6), (0.0, -0.3, 2.40), 46),
        ("anim_04_death", "Death", 24, (-5.4, -7.4, 4.2), (0.0, 1.2, 1.15), 44),
    ]
    for shot_name, act_name, frame, loc, target, lens in pose_shots:
        arm_obj.animation_data.action = actions[act_name]
        scene.frame_set(frame)
        bpy.context.view_layer.update()
        cam_obj.data.lens = lens
        cam_obj.location = Vector(loc)
        cam_obj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        out_png = os.path.join(RENDER_DIR, f"EnemyGothicSentinel_Simple_{shot_name}.png")
        scene.render.filepath = out_png
        bpy.ops.render.render(write_still=True)
        print(f"Rendered pose: {out_png}")

    # Restore clean Idle at frame 1 and unmute NLA? Keep Walk active on timeline + all 4 Actions cleanly saved
    arm_obj.animation_data.action = actions["Walk"]
    scene.frame_set(1)
    scene.frame_start = 1
    scene.frame_end = 32

    # Remove RenderStudio before exporting
    for obj in list(studio_col.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(studio_col)

    # Select Armature + single Mesh for animated FBX export (all 4 Actions baked cleanly!)
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.fbx(
        filepath=FBX_OUT,
        use_selection=True,
        global_scale=1.0,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="Z",
        axis_up="Y",
        use_mesh_modifiers=False,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=True,
        bake_anim_use_all_bones=True,
        bake_anim_use_nla_strips=False,
        bake_anim_use_all_actions=True,
        bake_anim_force_startend_keying=True,
        path_mode="AUTO",
    )
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"Exported animated single-mesh assets: {BLEND_OUT} & {FBX_OUT}")
    print(f"Actions saved: {[a.name for a in bpy.data.actions]}")


def main():
    reset_scene()
    scene = bpy.context.scene
    col = bpy.data.collections.new("EnemyGothicSentinel_Simple")
    scene.collection.children.link(col)

    mesh_obj = build_mesh(col)
    arm_obj = build_armature(col, mesh_obj)
    actions = build_animations(arm_obj)
    render_poses_and_export(col, arm_obj, mesh_obj, actions)


if __name__ == "__main__":
    main()
