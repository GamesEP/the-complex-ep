"""
Shared Blender 5.3 procedural hard-surface & tactical armored soldier modeling library
for all enemies and bosses in The Complex.

Coordinate convention:
- Blender scene: character faces -Y (Front view = Numpad 1), +Z up, soles flush at Z = 0.000.
  * Soldier's LEFT side  = +X in Blender -> maps to -X in Roblox on FBX export.
  * Soldier's RIGHT side = -X in Blender -> maps to +X in Roblox on FBX export.
- FBX Export uses `axis_forward='Z', axis_up='Y', global_scale=1.0`:
  * Blender -Y (Front) -> Roblox -Z (Front)
  * Blender +Z (Up)    -> Roblox +Y (Up)
  * Blender -X (Right) -> Roblox +X (Right)
  * Blender +X (Left)  -> Roblox -X (Left)
- Every enemy model places `Body` at (0, 0, target_height / 2) and separates all meshes under
  the 6 Motor6D rig group Empties (`Group_torso`, `Group_head`, `Group_leftLeg`, `Group_rightLeg`,
  `Group_leftArm`, `Group_rightArm`) with emissive Neon meshes separated for Roblox Material support.
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler


SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
RENDER_DIR = os.path.join(SCRIPT_DIR, "renders")
os.makedirs(RENDER_DIR, exist_ok=True)


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def rgb(r: int, g: int, b: int):
    return (srgb_to_linear(r / 255.0), srgb_to_linear(g / 255.0), srgb_to_linear(b / 255.0), 1.0)


# Comprehensive material palette covering every enemy archetype and boss in The Complex
MAT_SPECS = {
    # Shared tactical base metals & undersuit
    "ChassisGunmetal": {"color": rgb(48, 53, 64), "metallic": 0.78, "roughness": 0.44},
    "UndersuitFabric": {"color": rgb(28, 32, 40), "metallic": 0.14, "roughness": 0.76},
    "StrapDark": {"color": rgb(24, 26, 32), "metallic": 0.15, "roughness": 0.72},
    "SteelMedium": {"color": rgb(90, 98, 114), "metallic": 0.86, "roughness": 0.28},
    "SteelLight": {"color": rgb(158, 168, 184), "metallic": 0.90, "roughness": 0.22},
    "HazardYellow": {"color": rgb(235, 182, 42), "metallic": 0.14, "roughness": 0.38},
    "Copper": {"color": rgb(182, 118, 56), "metallic": 0.88, "roughness": 0.28},

    # Sentinels & Boss Oh / OhMyGon crimson
    "ArmorCrimson": {"color": rgb(198, 52, 52), "metallic": 0.68, "roughness": 0.34},
    "ArmorDarkCrimson": {"color": rgb(132, 30, 36), "metallic": 0.62, "roughness": 0.42},
    "BossCrimson": {"color": rgb(152, 34, 44), "metallic": 0.72, "roughness": 0.32},

    # Ranged Hunters cobalt blue
    "ArmorBlue": {"color": rgb(58, 118, 218), "metallic": 0.68, "roughness": 0.32},
    "ArmorDarkBlue": {"color": rgb(34, 68, 138), "metallic": 0.64, "roughness": 0.40},

    # Artillero (Area) olive / dark slate
    "ArmorOlive": {"color": rgb(76, 98, 62), "metallic": 0.62, "roughness": 0.42},
    "ArmorDarkOlive": {"color": rgb(46, 58, 42), "metallic": 0.64, "roughness": 0.46},

    # Voltaico (Contact) indigo titanium
    "ArmorIndigo": {"color": rgb(52, 60, 108), "metallic": 0.72, "roughness": 0.34},
    "ArmorDarkIndigo": {"color": rgb(28, 34, 58), "metallic": 0.70, "roughness": 0.42},

    # Detonante (Exploder) orange, C4 tan, TNT red
    "ArmorOrange": {"color": rgb(232, 132, 32), "metallic": 0.56, "roughness": 0.38},
    "ArmorDarkOrange": {"color": rgb(158, 72, 20), "metallic": 0.58, "roughness": 0.44},
    "C4Tan": {"color": rgb(196, 178, 128), "metallic": 0.05, "roughness": 0.65},
    "TntRed": {"color": rgb(212, 42, 36), "metallic": 0.08, "roughness": 0.52},

    # Coloso (Grabber) purple & dark bio-armor
    "ArmorPurple": {"color": rgb(142, 42, 195), "metallic": 0.42, "roughness": 0.40},
    "ArmorDarkPurple": {"color": rgb(84, 24, 124), "metallic": 0.48, "roughness": 0.44},
    "GrabberDark": {"color": rgb(36, 30, 48), "metallic": 0.76, "roughness": 0.42},

    # Boss My violet
    "ArmorViolet": {"color": rgb(82, 46, 148), "metallic": 0.72, "roughness": 0.30},
    "ArmorDarkViolet": {"color": rgb(30, 24, 50), "metallic": 0.76, "roughness": 0.38},

    # Boss Gon emerald
    "ArmorEmerald": {"color": rgb(36, 104, 76), "metallic": 0.70, "roughness": 0.34},
    "ArmorDarkEmerald": {"color": rgb(24, 42, 38), "metallic": 0.74, "roughness": 0.42},

    # Emissive Neon materials
    "EmissiveVisor": {"color": rgb(255, 95, 45), "metallic": 0.0, "roughness": 0.12, "emission": rgb(255, 95, 45), "emission_strength": 8.0},
    "EmissiveBlade": {"color": rgb(255, 68, 50), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 68, 50), "emission_strength": 9.0},
    "EmissiveDual": {"color": rgb(255, 58, 98), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 58, 98), "emission_strength": 9.0},
    "EmissiveAxe": {"color": rgb(255, 115, 38), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 115, 38), "emission_strength": 9.0},
    "EmissiveMace": {"color": rgb(255, 158, 36), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 158, 36), "emission_strength": 9.0},
    "EmissiveCyan": {"color": rgb(65, 228, 255), "metallic": 0.0, "roughness": 0.10, "emission": rgb(65, 228, 255), "emission_strength": 8.5},
    "EmissiveCyanSoft": {"color": rgb(115, 200, 255), "metallic": 0.0, "roughness": 0.10, "emission": rgb(115, 200, 255), "emission_strength": 8.5},
    "EmissiveAmber": {"color": rgb(255, 192, 48), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 192, 48), "emission_strength": 8.5},
    "EmissiveLime": {"color": rgb(145, 255, 65), "metallic": 0.0, "roughness": 0.10, "emission": rgb(145, 255, 65), "emission_strength": 8.5},
    "EmissiveVoltYellow": {"color": rgb(255, 232, 72), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 232, 72), "emission_strength": 8.5},
    "EmissiveRedAlert": {"color": rgb(255, 48, 36), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 48, 36), "emission_strength": 9.5},
    "EmissiveMagenta": {"color": rgb(245, 76, 240), "metallic": 0.0, "roughness": 0.10, "emission": rgb(245, 76, 240), "emission_strength": 8.5},
    "EmissiveReactorHot": {"color": rgb(255, 212, 85), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 212, 85), "emission_strength": 9.5},
    "EmissiveEmerald": {"color": rgb(72, 255, 138), "metallic": 0.0, "roughness": 0.10, "emission": rgb(72, 255, 138), "emission_strength": 8.5},
    "EmissiveGold": {"color": rgb(255, 214, 68), "metallic": 0.0, "roughness": 0.10, "emission": rgb(255, 214, 68), "emission_strength": 9.0},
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


class PartBuilder:
    """Accumulates sculpted hard-surface & contoured organic elements into one clean mesh."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_list = []

    def is_empty(self) -> bool:
        return len(self.bm.verts) == 0

    def _mat_index(self, mat_name: str) -> int:
        mat = MATERIALS[mat_name]
        if mat not in self.mat_list:
            self.mat_list.append(mat)
        return self.mat_list.index(mat)

    def add_box(
        self,
        center,
        size,
        mat_name: str,
        rot_deg=(0.0, 0.0, 0.0),
        bevel: float = 0.022,
        bevel_segs: int = 1,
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

        if bevel > 0.0:
            bmesh.ops.bevel(
                sub,
                geom=list(sub.edges),
                offset=bevel,
                segments=bevel_segs,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )

        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xform = Matrix.Translation(Vector(center)) @ rot
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_loft(
        self,
        sections,
        mat_name: str,
        segments: int = 10,
        cap_ends: bool = True,
        rot_deg=(0.0, 0.0, 0.0),
        offset=(0.0, 0.0, 0.0),
        squircle: float = 0.0,
    ):
        sub = bmesh.new()
        rings = []
        for sec in sections:
            cx, cy, cz, rx, ry = sec[:5]
            tilt_x = math.radians(sec[5]) if len(sec) > 5 else 0.0
            ring = []
            for i in range(segments):
                ang = (i / segments) * math.tau
                ca, sa = math.cos(ang), math.sin(ang)
                if squircle > 0.0:
                    p = 2.0 + squircle * 2.2
                    denom = (abs(ca) ** p + abs(sa) ** p) ** (1.0 / p)
                    ca /= max(denom, 1e-6)
                    sa /= max(denom, 1e-6)
                lx = ca * rx
                ly = sa * ry
                lz = 0.0
                if abs(tilt_x) > 1e-6:
                    ny = ly * math.cos(tilt_x) - lz * math.sin(tilt_x)
                    nz = ly * math.sin(tilt_x) + lz * math.cos(tilt_x)
                    ly, lz = ny, nz
                ring.append(sub.verts.new((cx + lx, cy + ly, cz + lz)))
            rings.append(ring)

        for r_idx in range(len(rings) - 1):
            r0 = rings[r_idx]
            r1 = rings[r_idx + 1]
            for i in range(segments):
                ni = (i + 1) % segments
                sub.faces.new((r0[i], r0[ni], r1[ni], r1[i]))

        if cap_ends:
            sub.faces.new(list(reversed(rings[0])))
            sub.faces.new(rings[-1])

        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xform = Matrix.Translation(Vector(offset)) @ rot
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_curved_plate(
        self,
        center,
        width: float,
        height: float,
        thickness: float,
        curve_x: float,
        mat_name: str,
        rot_deg=(0.0, 0.0, 0.0),
        cols: int = 4,
        rows: int = 1,
        curve_z: float = 0.0,
        taper_top: float = 1.0,
        taper_bottom: float = 1.0,
        point_bottom: float = 0.0,
        point_top: float = 0.0,
        bevel: float = 0.015,
    ):
        sub = bmesh.new()
        front_grid = []
        back_grid = []

        for r in range(rows + 1):
            v_frac = r / rows
            v_norm = v_frac * 2.0 - 1.0
            width_scale = taper_bottom + (taper_top - taper_bottom) * v_frac
            f_row = []
            b_row = []
            for c in range(cols + 1):
                u = (c / cols) * 2.0 - 1.0
                x = u * (width * 0.5) * width_scale
                z_base = v_norm * (height * 0.5)
                if v_frac < 0.5:
                    z_base -= (1.0 - abs(u)) * point_bottom * (1.0 - v_frac * 2.0)
                else:
                    z_base += (1.0 - abs(u)) * point_top * ((v_frac - 0.5) * 2.0)
                bend_y = (u * u) * curve_x + (v_norm * v_norm) * curve_z
                f_row.append(sub.verts.new((x, bend_y - thickness * 0.5, z_base)))
                b_row.append(sub.verts.new((x, bend_y + thickness * 0.5, z_base)))
            front_grid.append(f_row)
            back_grid.append(b_row)

        for r in range(rows):
            for c in range(cols):
                sub.faces.new((front_grid[r][c], front_grid[r][c + 1], front_grid[r + 1][c + 1], front_grid[r + 1][c]))
                sub.faces.new((back_grid[r][c + 1], back_grid[r][c], back_grid[r + 1][c], back_grid[r + 1][c + 1]))

        for c in range(cols):
            sub.faces.new((back_grid[0][c], back_grid[0][c + 1], front_grid[0][c + 1], front_grid[0][c]))
            sub.faces.new((front_grid[rows][c], front_grid[rows][c + 1], back_grid[rows][c + 1], back_grid[rows][c]))
        for r in range(rows):
            sub.faces.new((back_grid[r][0], front_grid[r][0], front_grid[r + 1][0], back_grid[r + 1][0]))
            sub.faces.new((front_grid[r][cols], back_grid[r][cols], back_grid[r + 1][cols], front_grid[r + 1][cols]))

        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        if bevel > 0.0:
            bmesh.ops.bevel(
                sub,
                geom=list(sub.edges),
                offset=bevel,
                segments=1,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )

        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xform = Matrix.Translation(Vector(center)) @ rot
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_polygon_extrude(
        self,
        points_2d,
        thickness: float,
        plane: str,
        center,
        mat_name: str,
        rot_deg=(0.0, 0.0, 0.0),
        bevel: float = 0.012,
    ):
        sub = bmesh.new()
        half = thickness * 0.5
        v_a = []
        v_b = []
        for p0, p1 in points_2d:
            if plane == "YZ":
                v_a.append(sub.verts.new((-half, p0, p1)))
                v_b.append(sub.verts.new((half, p0, p1)))
            elif plane == "XY":
                v_a.append(sub.verts.new((p0, p1, -half)))
                v_b.append(sub.verts.new((p0, p1, half)))
            else:
                v_a.append(sub.verts.new((p0, -half, p1)))
                v_b.append(sub.verts.new((p0, half, p1)))

        n = len(points_2d)
        sub.faces.new(list(reversed(v_a)))
        sub.faces.new(v_b)
        for i in range(n):
            ni = (i + 1) % n
            sub.faces.new((v_a[i], v_a[ni], v_b[ni], v_b[i]))

        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        if bevel > 0.0:
            bmesh.ops.bevel(
                sub,
                geom=list(sub.edges),
                offset=bevel,
                segments=1,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )

        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xform = Matrix.Translation(Vector(center)) @ rot
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_cylinder(
        self,
        center,
        radius_top: float,
        radius_bot: float,
        depth: float,
        mat_name: str,
        rot_deg=(0.0, 0.0, 0.0),
        segments: int = 10,
        bevel: float = 0.01,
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
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        if bevel > 0.0:
            cap_edges = [
                e for e in sub.edges
                if len(e.link_faces) == 2 and abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-4
            ]
            if cap_edges:
                bmesh.ops.bevel(
                    sub,
                    geom=cap_edges,
                    offset=bevel,
                    segments=1,
                    profile=0.5,
                    affect="EDGES",
                    clamp_overlap=True,
                )
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xform = Matrix.Translation(Vector(center)) @ rot
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name)

    def add_sphere(self, center, radius, mat_name: str, scale=(1.0, 1.0, 1.0), segments=10, rings=8):
        sub = bmesh.new()
        bmesh.ops.create_uvsphere(sub, u_segments=segments, v_segments=rings, radius=radius)
        for v in sub.verts:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
        bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(center)), verts=sub.verts)
        self._merge(sub, mat_name)

    def add_torus_ring(self, center, major_r: float, minor_r: float, mat_name: str, rot_deg=(0.0, 0.0, 0.0), major_segs=14, minor_segs=6):
        sub = bmesh.new()
        rings = []
        for i in range(major_segs):
            th = (i / major_segs) * math.tau
            ct, st = math.cos(th), math.sin(th)
            ring = []
            for j in range(minor_segs):
                ph = (j / minor_segs) * math.tau
                cp, sp = math.cos(ph), math.sin(ph)
                r = major_r + minor_r * cp
                ring.append(sub.verts.new((r * ct, r * st, minor_r * sp)))
            rings.append(ring)
        for i in range(major_segs):
            ni = (i + 1) % major_segs
            for j in range(minor_segs):
                nj = (j + 1) % minor_segs
                sub.faces.new((rings[i][j], rings[ni][j], rings[ni][nj], rings[i][nj]))
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        xform = Matrix.Translation(Vector(center)) @ rot
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name)

    def _merge(self, sub: bmesh.types.BMesh, mat_name: str):
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        idx = self._mat_index(mat_name)
        vert_map = {}
        for v in sub.verts:
            vert_map[v] = self.bm.verts.new(v.co)
        for f in sub.faces:
            try:
                nf = self.bm.faces.new([vert_map[v] for v in f.verts])
                nf.material_index = idx
                nf.smooth = True
            except ValueError:
                pass
        sub.free()

    def build_object(self, pivot_world: Vector, parent_obj, collection, scale_vec=Vector((1.0, 1.0, 1.0))):
        if self.is_empty():
            self.bm.free()
            return None
        # Apply non-uniform/uniform archetype scaling around origin BEFORE shifting into pivot-local
        if scale_vec != Vector((1.0, 1.0, 1.0)):
            smat = Matrix.Diagonal((scale_vec.x, scale_vec.y, scale_vec.z, 1.0))
            bmesh.ops.transform(self.bm, matrix=smat, verts=self.bm.verts)
            scaled_pivot = Vector((pivot_world.x * scale_vec.x, pivot_world.y * scale_vec.y, pivot_world.z * scale_vec.z))
        else:
            scaled_pivot = pivot_world

        bmesh.ops.transform(self.bm, matrix=Matrix.Translation(-scaled_pivot), verts=self.bm.verts)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)

        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mat in self.mat_list:
            mesh.materials.append(mat)

        bm_sharp = bmesh.new()
        bm_sharp.from_mesh(mesh)
        thresh = math.radians(36.0)
        for e in bm_sharp.edges:
            if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > thresh:
                e.smooth = False
        bm_sharp.to_mesh(mesh)
        bm_sharp.free()

        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        obj.parent = parent_obj
        obj.location = Vector((0.0, 0.0, 0.0))
        return obj


# ---------------------------------------------------------------------------
# Transform helper for attached weapons / packs
# ---------------------------------------------------------------------------
def local_xform(origin: Vector, rot_deg, local_pos, local_rot=(0.0, 0.0, 0.0)):
    base_m = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
    m = Matrix.Translation(origin) @ base_m @ Matrix.Translation(Vector(local_pos))
    e = (base_m.to_euler().to_matrix() @ Euler([math.radians(a) for a in local_rot], "XYZ").to_matrix()).to_euler()
    return m.to_translation(), tuple(math.degrees(a) for a in e)


# ---------------------------------------------------------------------------
# Standard 5.0-stud Tactical Armored Soldier Base Anatomy (scalable cleanly!)
# ---------------------------------------------------------------------------
STD_PIVOTS = {
    "body": Vector((0.0, 0.0, 2.50)),
    "torso": Vector((0.0, 0.0, 2.38)),
    "head": Vector((0.0, -0.02, 3.88)),
    "leftLeg": Vector((0.36, 0.0, 2.24)),
    "rightLeg": Vector((-0.36, 0.0, 2.24)),
    "leftArm": Vector((0.96, 0.0, 3.58)),
    "rightArm": Vector((-0.96, 0.0, 3.58)),
}


def create_rig_hierarchy(model_name: str, pivots=None, scale_vec=Vector((1.0, 1.0, 1.0))):
    """Creates the root Collection, `Body` Empty, and 6 `Group_*` Empties at scaled pivots."""
    p = pivots or STD_PIVOTS
    scene = bpy.context.scene
    root_col = bpy.data.collections.new(model_name)
    scene.collection.children.link(root_col)

    def scaled(v: Vector) -> Vector:
        return Vector((v.x * scale_vec.x, v.y * scale_vec.y, v.z * scale_vec.z))

    def make_empty(name, world_loc, parent=None, group_attr=None):
        emp = bpy.data.objects.new(name, None)
        emp.empty_display_type = "ARROWS"
        emp.empty_display_size = 0.22 * scale_vec.z
        root_col.objects.link(emp)
        if parent is not None:
            emp.parent = parent
            emp.location = world_loc - parent.matrix_world.translation
        else:
            emp.location = world_loc
        if group_attr:
            emp["Group"] = group_attr
        return emp

    body = make_empty("Body", scaled(p["body"]))
    bpy.context.view_layer.update()

    groups = {
        "torso": make_empty("Group_torso", scaled(p["torso"]), body, "torso"),
        "head": make_empty("Group_head", scaled(p["head"]), body, "head"),
        "leftLeg": make_empty("Group_leftLeg", scaled(p["leftLeg"]), body, "leftLeg"),
        "rightLeg": make_empty("Group_rightLeg", scaled(p["rightLeg"]), body, "rightLeg"),
        "leftArm": make_empty("Group_leftArm", scaled(p["leftArm"]), body, "leftArm"),
        "rightArm": make_empty("Group_rightArm", scaled(p["rightArm"]), body, "rightArm"),
    }
    bpy.context.view_layer.update()
    return root_col, body, groups


def add_tactical_pauldron(pb: PartBuilder, side: int, primary_mat: str, dark_mat: str, accent_mat=None, accent_mode="trim", bulk: float = 1.0):
    """Ergonomic downward-wrapping tactical pauldron hugging the deltoid cleanly."""
    rz = 90.0 if side == +1 else -90.0
    ry = -26.0 if side == +1 else 26.0
    w = (0.74 if side == +1 else 0.78) * bulk
    h = (0.66 if side == +1 else 0.70) * bulk

    pb.add_curved_plate(
        center=(side * (1.13 * (0.94 + 0.06 * bulk)), 0.0, 3.54),
        width=w,
        height=h,
        thickness=0.11 * bulk,
        curve_x=0.20 * bulk,
        curve_z=0.12 * bulk,
        mat_name=primary_mat,
        rot_deg=(0, ry, rz),
        cols=4,
        rows=2,
        taper_top=0.80,
        taper_bottom=1.02,
        point_bottom=0.07 * bulk,
        bevel=0.018,
    )
    pb.add_box(
        center=(side * 0.98, 0.0, 3.74),
        size=(0.45 * bulk, 0.56 * bulk, 0.14 * bulk),
        mat_name=dark_mat,
        rot_deg=(0, side * 24, 0),
        bevel=0.028,
        taper_top=(0.82, 0.84),
    )
    if accent_mat:
        if accent_mode == "hazard":
            pb.add_curved_plate(
                center=(side * (1.21 * (0.94 + 0.06 * bulk)), 0.0, 3.58),
                width=0.64 * bulk,
                height=0.12 * bulk,
                thickness=0.045,
                curve_x=0.20 * bulk,
                curve_z=0.02,
                mat_name=accent_mat,
                rot_deg=(0, ry, rz),
                cols=4,
                rows=1,
                bevel=0.008,
            )
        else:
            pb.add_curved_plate(
                center=(side * (1.23 * (0.94 + 0.06 * bulk)), 0.0, 3.28),
                width=0.72 * bulk,
                height=0.10 * bulk,
                thickness=0.06,
                curve_x=0.19 * bulk,
                curve_z=0.02,
                mat_name=accent_mat,
                rot_deg=(0, ry * 0.75, rz),
                cols=4,
                rows=1,
                bevel=0.008,
            )


def add_soldier_head_base(
    pb: PartBuilder,
    em: PartBuilder,
    primary_mat: str,
    dark_mat: str,
    visor_mat: str,
    style: str = "assault",
    antenna: bool = True,
    crest_mat: str = None,
):
    """Sculpts a sleek tactical soldier helmet in several distinct combat-role variants."""
    # Ballistic neck undersuit & collar ring
    pb.add_loft(
        [
            (0, 0.01, 3.74, 0.25, 0.25),
            (0, 0.00, 3.90, 0.22, 0.22),
            (0, -0.01, 4.06, 0.23, 0.24),
        ],
        "UndersuitFabric",
        segments=10,
    )
    pb.add_cylinder((0, 0.00, 3.90), 0.25, 0.26, 0.06, "ChassisGunmetal", segments=10, bevel=0.008)

    # Helmet cranium shell
    dome_rx = 0.41 if style in ("artillery", "containment", "dreadnought") else (0.37 if style == "assassin" else 0.40)
    pb.add_loft(
        [
            (0, 0.05, 4.04, dome_rx * 0.75, 0.35),
            (0, 0.02, 4.24, dome_rx * 0.93, 0.41),
            (0, 0.02, 4.46, dome_rx, 0.44),
            (0, 0.05, 4.66, dome_rx * 0.93, 0.42),
            (0, 0.08, 4.82, dome_rx * 0.65, 0.30),
            (0, 0.09, 4.88, dome_rx * 0.35, 0.17),
        ],
        "ChassisGunmetal" if style not in ("artillery", "containment") else dark_mat,
        segments=10,
        squircle=0.25,
    )

    # Armored brow hood
    pb.add_curved_plate(
        center=(0, -0.44, 4.60),
        width=0.78,
        height=0.24,
        thickness=0.09,
        curve_x=0.24,
        curve_z=0.05,
        mat_name=primary_mat,
        rot_deg=(-16, 0, 0),
        cols=6,
        rows=1,
        taper_top=0.84,
        taper_bottom=1.04,
        point_bottom=0.09 if style != "artillery" else 0.03,
        bevel=0.014,
    )

    # Style-specific crown crest / fins / horns / beacon
    c_mat = crest_mat or primary_mat
    if style == "assault":
        crest_pts = [(-0.46, 4.68), (-0.24, 4.92), (0.20, 4.97), (0.48, 4.86), (0.50, 4.64), (0.26, 4.70), (-0.28, 4.62)]
        pb.add_polygon_extrude(crest_pts, thickness=0.18, plane="YZ", center=(0, 0, 0), mat_name=c_mat, bevel=0.018)
        trim_pts = [(-0.22, 4.90), (0.20, 4.98), (0.46, 4.88), (0.40, 4.82), (0.18, 4.91), (-0.18, 4.84)]
        pb.add_polygon_extrude(trim_pts, thickness=0.08, plane="YZ", center=(0, 0, 0), mat_name="SteelLight", bevel=0.008)
    elif style == "recon":
        # Sleeker low-profile sniper top plate
        pb.add_box((0, 0.04, 4.84), (0.46, 0.76, 0.14), primary_mat, rot_deg=(-4, 0, 0), bevel=0.025, taper_top=(0.75, 0.85))
    elif style == "electro":
        # Glowing electric fin crest
        fin_pts = [(-0.42, 4.72), (-0.16, 5.06), (0.32, 5.10), (0.54, 4.90), (0.48, 4.68), (-0.28, 4.65)]
        em.add_polygon_extrude(fin_pts, thickness=0.11, plane="YZ", center=(0, 0, 0), mat_name="EmissiveCyan", bevel=0.01)
    elif style == "exploder":
        # Flashing red hazard beacon dome on top of helmet!
        pb.add_cylinder((0, 0.02, 4.88), 0.18, 0.22, 0.10, "SteelMedium", segments=10, bevel=0.01)
        em.add_sphere((0, 0.02, 5.04), 0.19, "EmissiveRedAlert", scale=(1.0, 1.0, 0.85))
    elif style == "artillery":
        # Heavy domed ballistic helmet cap + monocle rangefinder lens on right eye (-X)
        pb.add_box((0, 0.04, 4.84), (0.56, 0.74, 0.16), primary_mat, bevel=0.03, taper_top=(0.78, 0.82))
        pb.add_cylinder((-0.22, -0.52, 4.40), 0.13, 0.14, 0.16, "SteelLight", rot_deg=(90, 0, 0), segments=8, bevel=0.01)
        em.add_sphere((-0.22, -0.60, 4.40), 0.10, "EmissiveLime")
    elif style == "dreadnought":
        # Swept crest + twin heavy armored horns!
        crest_pts = [(-0.48, 4.70), (-0.22, 5.02), (0.24, 5.08), (0.52, 4.92), (0.52, 4.66), (-0.30, 4.62)]
        pb.add_polygon_extrude(crest_pts, thickness=0.22, plane="YZ", center=(0, 0, 0), mat_name=c_mat, bevel=0.02)
        for s in (-1, 1):
            pb.add_box((s * 0.46, -0.18, 4.86), (0.16, 0.22, 0.56), "SteelLight", rot_deg=(24, s * 26, 0), bevel=0.02, taper_top=(0.45, 0.45))
    elif style == "assassin":
        # Swept-back glowing blade crest (Boss My)
        fin_pts = [(-0.44, 4.72), (-0.12, 5.14), (0.48, 5.26), (0.72, 5.02), (0.48, 4.68), (-0.28, 4.64)]
        em.add_polygon_extrude(fin_pts, thickness=0.12, plane="YZ", center=(0, 0, 0), mat_name="EmissiveMagenta", bevel=0.012)
    elif style == "containment":
        # Heavy containment collar dome + hazard brow bar
        pb.add_box((0, 0.02, 4.86), (0.62, 0.78, 0.18), primary_mat, bevel=0.03, taper_top=(0.78, 0.80))
        pb.add_box((0, -0.34, 4.74), (0.56, 0.18, 0.10), "HazardYellow", rot_deg=(-12, 0, 0), bevel=0.012)
    elif style == "triad":
        # Boss OhMyGon glowing gold crown crest + twin swept horns!
        fin_pts = [(-0.48, 4.72), (-0.16, 5.18), (0.42, 5.30), (0.68, 5.02), (0.48, 4.68), (-0.30, 4.64)]
        em.add_polygon_extrude(fin_pts, thickness=0.14, plane="YZ", center=(0, 0, 0), mat_name="EmissiveGold", bevel=0.014)
        for s in (-1, 1):
            pb.add_box((s * 0.46, -0.16, 4.92), (0.16, 0.22, 0.62), "SteelLight", rot_deg=(26, s * 28, 0), bevel=0.02, taper_top=(0.40, 0.40))

    # Cheek mandibles & ear pods
    for side in (-1, 1):
        pb.add_box(
            center=(side * 0.30, -0.24, 4.18),
            size=(0.18, 0.46, 0.26),
            mat_name=dark_mat,
            rot_deg=(14, side * 12, side * -24),
            bevel=0.02,
            taper_front=(0.76, 0.74),
        )
        pb.add_cylinder((side * 0.41, 0.04, 4.38), 0.13, 0.15, 0.12, "SteelMedium", rot_deg=(0, 90, 0), segments=8, bevel=0.012)
        pb.add_cylinder((side * 0.46, 0.04, 4.38), 0.075, 0.075, 0.05, primary_mat, rot_deg=(0, 90, 0), segments=8, bevel=0.006)

    if antenna:
        pb.add_cylinder((0.45, 0.14, 4.74), 0.016, 0.028, 0.58, "SteelLight", rot_deg=(14, 0, 0), segments=6, bevel=0.004)

    # Chin guard & respirator grille
    pb.add_box((0, -0.45, 4.12), (0.34, 0.22, 0.20), "ChassisGunmetal", rot_deg=(16, 0, 0), bevel=0.022, taper_bot=(0.70, 0.78))
    for i in (-1, 0, 1):
        pb.add_box((i * 0.08, -0.55, 4.11), (0.042, 0.05, 0.12), "SteelLight", rot_deg=(16, 0, 0), bevel=0.006)

    # Rear nape plate
    pb.add_curved_plate((0, 0.42, 4.20), 0.62, 0.28, 0.08, -0.16, dark_mat, rot_deg=(18, 0, 0), cols=4, rows=1, taper_bottom=0.84, bevel=0.014)

    # Bold proud wrap-around glowing visor
    pb.add_curved_plate((0, -0.45, 4.38), 0.76, 0.25, 0.06, 0.24, "UndersuitFabric", rot_deg=(-4, 0, 0), cols=6, rows=1, taper_bottom=0.88, point_bottom=0.07, bevel=0.008)
    em.add_curved_plate((0, -0.49, 4.38), 0.72, 0.20, 0.055, 0.24, visor_mat, rot_deg=(-4, 0, 0), cols=6, rows=1, taper_bottom=0.86, point_bottom=0.08, bevel=0.01)


def add_soldier_torso_base(
    pb: PartBuilder,
    em: PartBuilder,
    primary_mat: str,
    dark_mat: str,
    core_mat: str,
    chest_style: str = "tactical",
    pack_style: str = "thruster",
    hazard_belt: bool = False,
):
    """Sculpts athletic armored soldier torso + archetype-specific chest & dorsal pack."""
    # Athletic V-tapered undersuit torso
    pb.add_loft(
        [
            (0, 0.02, 2.04, 0.48, 0.31),
            (0, 0.01, 2.34, 0.52, 0.34),
            (0, 0.01, 2.66, 0.47, 0.32),
            (0, -0.01, 3.04, 0.60, 0.39),
            (0, -0.02, 3.44, 0.74, 0.43),
            (0, 0.00, 3.72, 0.64, 0.38),
            (0, 0.01, 3.84, 0.34, 0.29),
        ],
        "UndersuitFabric",
        segments=10,
        squircle=0.24,
    )

    # Gorget collar & shoulder harness
    pb.add_curved_plate((0, -0.32, 3.78), 0.72, 0.18, 0.08, 0.18, "ChassisGunmetal", rot_deg=(-18, 0, 0), cols=6, rows=1, taper_top=0.84, bevel=0.014)
    for side in (-1, 1):
        pb.add_box((side * 0.45, -0.01, 3.74), (0.24, 0.72, 0.12), primary_mat, rot_deg=(4, side * -14, 0), bevel=0.02)
        pb.add_box((side * 0.45, -0.22, 3.79), (0.12, 0.20, 0.06), "SteelLight", rot_deg=(-12, side * -14, 0), bevel=0.01)

    # Chest armor plates (customizable per archetype!)
    for side in (-1, 1):
        pb.add_box((side * 0.37, -0.39, 3.38), (0.58, 0.20, 0.56), primary_mat, rot_deg=(-11, side * -6, side * 14), bevel=0.028, taper_bot=(0.82, 0.88), taper_top=(0.90, 0.90))
        pb.add_box((side * 0.39, -0.47, 3.41), (0.40, 0.10, 0.36), dark_mat, rot_deg=(-13, side * -6, side * 14), bevel=0.018, taper_bot=(0.76, 0.9))
        pb.add_box((side * 0.61, -0.03, 3.06), (0.14, 0.58, 0.52), "ChassisGunmetal", rot_deg=(0, side * 12, 0), bevel=0.018, taper_bot=(0.84, 0.88))

    if chest_style == "tactical":
        pb.add_box((0, -0.45, 3.32), (0.38, 0.18, 0.46), "ChassisGunmetal", rot_deg=(-10, 0, 0), bevel=0.022, taper_bot=(0.74, 0.85))
        pb.add_box((0, -0.52, 3.33), (0.28, 0.08, 0.32), "SteelMedium", rot_deg=(-10, 0, 0), bevel=0.014, taper_bot=(0.75, 0.9))
        em.add_box((0, -0.56, 3.34), (0.19, 0.06, 0.20), core_mat, rot_deg=(-10, 0, 0), bevel=0.01, taper_bot=(0.72, 1.0))
    elif chest_style == "orb_core":
        # Voltaico / Boss Gon glowing energy sphere embedded in chest housing
        pb.add_cylinder((0, -0.48, 3.34), 0.28, 0.30, 0.14, "SteelMedium", rot_deg=(82, 0, 0), segments=10, bevel=0.014)
        em.add_sphere((0, -0.52, 3.34), 0.23, core_mat)
    elif chest_style == "reactor_titan":
        # Boss Oh diamond plasma reactor + hot center sphere
        pb.add_box((0, -0.48, 3.34), (0.46, 0.20, 0.46), "ChassisGunmetal", rot_deg=(-8, 45, 0), bevel=0.02)
        em.add_box((0, -0.55, 3.34), (0.34, 0.10, 0.34), core_mat, rot_deg=(-8, 45, 0), bevel=0.014)
        em.add_sphere((0, -0.60, 3.34), 0.15, "EmissiveReactorHot")
    elif chest_style == "gravity_ring":
        # Boss Gon large emerald gravity orb + yellow containment collar
        pb.add_torus_ring((0, -0.54, 3.34), 0.32, 0.06, "HazardYellow", rot_deg=(82, 0, 0), major_segs=12, minor_segs=6)
        em.add_sphere((0, -0.50, 3.34), 0.26, core_mat)
    elif chest_style == "tri_core":
        # Boss OhMyGon golden tri-core orb + armored containment frame
        pb.add_torus_ring((0, -0.55, 3.34), 0.34, 0.065, "SteelLight", rot_deg=(82, 0, 0), major_segs=12, minor_segs=6)
        em.add_sphere((0, -0.52, 3.34), 0.27, "EmissiveGold")
    elif chest_style == "c4_satchel":
        # Detonante strapped C4 demolition pack with timer display & blinking red beacon!
        pb.add_box((0, 0.00, 3.22), (1.34, 0.92, 0.18), "StrapDark", bevel=0.012)
        pb.add_box((0, -0.54, 3.26), (0.86, 0.28, 0.56), "C4Tan", rot_deg=(-8, 0, 0), bevel=0.025)
        pb.add_box((-0.14, -0.68, 3.28), (0.38, 0.08, 0.28), "StrapDark", rot_deg=(-8, 0, 0), bevel=0.01)
        em.add_box((-0.14, -0.71, 3.32), (0.28, 0.06, 0.12), "EmissiveAmber", rot_deg=(-8, 0, 0), bevel=0.006)
        em.add_sphere((0.24, -0.69, 3.30), 0.10, "EmissiveRedAlert")

    # Segmented abdominal plates
    for i, (z_pos, w, y_pos) in enumerate([(2.96, 0.72, -0.39), (2.78, 0.65, -0.37), (2.60, 0.60, -0.35)]):
        mat_ab = "HazardYellow" if (hazard_belt and i == 1) else (dark_mat if i % 2 == 0 else "ChassisGunmetal")
        pb.add_curved_plate((0, y_pos, z_pos), w, 0.14, 0.08, 0.11, mat_ab, rot_deg=(5, 0, 0), cols=4, rows=1, taper_bottom=0.90, bevel=0.014)

    # Tactical duty belt + buckle + side pouches + hip guards + groin plate
    pb.add_loft([(0, 0.01, 2.30, 0.55, 0.37), (0, 0.01, 2.48, 0.56, 0.38)], "HazardYellow" if hazard_belt else "ChassisGunmetal", segments=10, squircle=0.45)
    pb.add_box((0, -0.40, 2.39), (0.28, 0.10, 0.19), "SteelLight", bevel=0.016)
    pb.add_box((0, -0.44, 2.39), (0.14, 0.05, 0.10), primary_mat, bevel=0.008)

    for side in (-1, 1):
        pb.add_box((side * 0.48, -0.22, 2.36), (0.16, 0.20, 0.24), dark_mat, rot_deg=(0, 0, side * 24), bevel=0.018)
        pb.add_box((side * 0.56, 0.06, 2.36), (0.16, 0.24, 0.26), "ChassisGunmetal", rot_deg=(0, 0, side * 6), bevel=0.018)
        pb.add_box((side * 0.58, -0.02, 2.12), (0.11, 0.44, 0.30), primary_mat, rot_deg=(0, side * 16, 0), bevel=0.018, taper_bot=(0.8, 0.78))

    pb.add_box((0, -0.28, 2.12), (0.36, 0.26, 0.38), dark_mat, rot_deg=(14, 0, 0), bevel=0.025, taper_bot=(0.45, 0.72))
    pb.add_box((0, 0.34, 2.16), (0.74, 0.18, 0.34), "ChassisGunmetal", rot_deg=(-10, 0, 0), bevel=0.022, taper_bot=(0.82, 0.85))

    # Dorsal Equipment Pack (archetype signature!)
    if pack_style == "thruster":
        pb.add_box((0, 0.54, 3.30), (0.94, 0.40, 0.86), "ChassisGunmetal", rot_deg=(6, 0, 0), bevel=0.03, taper_top=(0.86, 0.82), taper_bot=(0.76, 0.78))
        pb.add_box((0, 0.62, 3.54), (0.82, 0.28, 0.34), primary_mat, rot_deg=(14, 0, 0), bevel=0.024, taper_top=(0.80, 0.75))
        for side in (-1, 1):
            pb.add_box((side * 0.48, 0.58, 3.28), (0.20, 0.36, 0.64), "SteelMedium", rot_deg=(10, side * 12, side * -8), bevel=0.02, taper_bot=(0.75, 0.75))
            pb.add_cylinder((side * 0.27, 0.57, 2.80), 0.12, 0.16, 0.20, "SteelMedium", rot_deg=(24, side * -8, 0), segments=8, bevel=0.01)
            em.add_cylinder((side * 0.28, 0.62, 2.71), 0.095, 0.095, 0.05, core_mat, rot_deg=(24, side * -8, 0), segments=8, bevel=0.004)
        em.add_box((0, 0.76, 3.40), (0.56, 0.08, 0.16), core_mat, rot_deg=(8, 0, 0), bevel=0.01)

    elif pack_style == "capacitor":
        # Cazador sleek vertical energy capacitor backpack
        pb.add_box((0, 0.52, 3.28), (0.82, 0.38, 0.94), "ChassisGunmetal", rot_deg=(4, 0, 0), bevel=0.028, taper_top=(0.85, 0.82))
        pb.add_box((0, 0.64, 3.58), (0.72, 0.22, 0.26), primary_mat, rot_deg=(10, 0, 0), bevel=0.02)
        em.add_box((0, 0.72, 3.22), (0.28, 0.10, 0.62), core_mat, rot_deg=(4, 0, 0), bevel=0.012)
        for side in (-1, 1):
            pb.add_cylinder((side * 0.30, 0.62, 3.24), 0.09, 0.09, 0.72, "SteelLight", segments=8, bevel=0.008)

    elif pack_style == "mortar":
        # Artillero twin dorsal mortar launch tubes + glowing lime plasma canister!
        pb.add_box((0, 0.58, 3.30), (1.12, 0.54, 0.96), "ChassisGunmetal", rot_deg=(4, 0, 0), bevel=0.03)
        em.add_cylinder((0, 0.86, 2.98), 0.19, 0.19, 0.86, "EmissiveLime", rot_deg=(0, 90, 0), segments=10, bevel=0.01)
        for side in (-1, 1):
            t_orig = Vector((side * 0.42, 0.62, 4.10))
            t_rot = (24, side * 10, 0)
            p, r = local_xform(t_orig, t_rot, (0, 0, 0))
            pb.add_cylinder(p, 0.20, 0.22, 1.35, "SteelMedium", rot_deg=r, segments=10, bevel=0.012)
            p, r = local_xform(t_orig, t_rot, (0, 0, 0.45))
            pb.add_cylinder(p, 0.26, 0.26, 0.18, "HazardYellow", rot_deg=r, segments=10, bevel=0.01)
            p, r = local_xform(t_orig, t_rot, (0, 0, 0.68))
            em.add_cylinder(p, 0.17, 0.17, 0.12, "EmissiveLime", rot_deg=r, segments=10, bevel=0.008)

    elif pack_style == "tesla":
        # Voltaico dorsal dynamo ring + twin angled copper Tesla coil pylons with cyan/yellow rings & orbs!
        pb.add_box((0, 0.54, 3.28), (0.88, 0.42, 0.84), "ChassisGunmetal", bevel=0.028)
        em.add_cylinder((0, 0.76, 3.28), 0.34, 0.34, 0.12, "EmissiveVoltYellow", rot_deg=(90, 0, 0), segments=10, bevel=0.01)
        for side in (-1, 1):
            p_orig = Vector((side * 0.62, 0.44, 4.02))
            p_rot = (16, side * 26, 0)
            p, r = local_xform(p_orig, p_rot, (0, 0, 0))
            pb.add_cylinder(p, 0.11, 0.13, 1.24, "Copper", rot_deg=r, segments=8, bevel=0.008)
            for idx_r, zr in enumerate((-0.26, 0.04, 0.34)):
                rad = 0.24 - idx_r * 0.025
                mat_r = "EmissiveVoltYellow" if idx_r == 1 else "EmissiveCyan"
                p, r = local_xform(p_orig, p_rot, (0, 0, zr))
                em.add_cylinder(p, rad, rad, 0.09, mat_r, rot_deg=r, segments=10, bevel=0.006)
            p, _ = local_xform(p_orig, p_rot, (0, 0, 0.68))
            em.add_sphere(p, 0.20, "EmissiveCyan")

    elif pack_style == "tnt_bundle":
        # Detonante 3 red TNT dynamite sticks strapped across the spine + burning fuse spark!
        for x_off in (-0.30, 0.0, 0.30):
            pb.add_cylinder((x_off, 0.56, 3.28), 0.145, 0.145, 1.06, "TntRed", segments=10, bevel=0.01)
        pb.add_box((0, 0.56, 3.56), (0.94, 0.34, 0.12), "StrapDark", bevel=0.01)
        pb.add_box((0, 0.56, 3.00), (0.94, 0.34, 0.12), "StrapDark", bevel=0.01)
        pb.add_cylinder((0, 0.56, 3.92), 0.03, 0.03, 0.24, "C4Tan", segments=6, bevel=0.002)
        em.add_sphere((0, 0.56, 4.08), 0.16, "EmissiveAmber")

    elif pack_style == "exhaust_stacks":
        # Boss Oh twin heavy dorsal reactor exhaust chimneys
        pb.add_box((0, 0.56, 3.30), (1.06, 0.44, 0.90), "ChassisGunmetal", bevel=0.03)
        for side in (-1, 1):
            p_orig = Vector((side * 0.44, 0.66, 3.92))
            p_rot = (-14, side * 6, 0)
            p, r = local_xform(p_orig, p_rot, (0, 0, 0))
            pb.add_box(p, (0.34, 0.34, 1.15), "SteelMedium", rot_deg=r, bevel=0.025)
            p, r = local_xform(p_orig, p_rot, (0, 0, 0.60))
            em.add_box(p, (0.24, 0.24, 0.16), core_mat, rot_deg=r, bevel=0.01)

    elif pack_style == "photonic_wings":
        # Boss My swept angular dorsal photonic thruster wings!
        pb.add_box((0, 0.50, 3.36), (0.86, 0.36, 0.78), dark_mat, bevel=0.026)
        for side in (-1, 1):
            w_orig = Vector((side * 1.15, 0.68, 3.82))
            w_rot = (-14, side * -22, side * 24)
            p, r = local_xform(w_orig, w_rot, (0, 0, 0))
            pb.add_box(p, (1.65, 0.42, 0.24), dark_mat, rot_deg=r, bevel=0.02, taper_front=(0.85, 0.85))
            p, r = local_xform(w_orig, w_rot, (side * 0.22, 0.28, 0.06))
            em.add_box(p, (1.92, 0.26, 0.10), "EmissiveMagenta", rot_deg=r, bevel=0.01)
            p, r = local_xform(w_orig, w_rot, (side * -0.40, 0.16, -0.14))
            em.add_box(p, (0.58, 0.16, 0.14), "EmissiveCyan", rot_deg=r, bevel=0.01)

    elif pack_style == "containment_pylons":
        # Boss Gon twin heavy dorsal gravity containment mortar pylons
        pb.add_box((0, 0.58, 3.32), (1.08, 0.52, 0.96), dark_mat, bevel=0.03)
        for side in (-1, 1):
            p_orig = Vector((side * 0.56, 0.58, 4.16))
            p_rot = (20, side * 14, 0)
            p, r = local_xform(p_orig, p_rot, (0, 0, 0))
            pb.add_cylinder(p, 0.24, 0.28, 1.48, "SteelMedium", rot_deg=r, segments=10, bevel=0.014)
            p, r = local_xform(p_orig, p_rot, (0, 0, 0.46))
            em.add_cylinder(p, 0.31, 0.31, 0.22, "EmissiveLime", rot_deg=r, segments=10, bevel=0.01)

    elif pack_style == "fusion_back":
        # Boss OhMyGon fused back: My's cyan photonic wings + Gon's emerald pylons + rear emerald halo!
        pb.add_box((0, 0.54, 3.34), (1.04, 0.46, 0.92), "ChassisGunmetal", bevel=0.03)
        em.add_torus_ring((0, 0.90, 3.40), 0.62, 0.08, "EmissiveEmerald", rot_deg=(90, 0, 0), major_segs=14, minor_segs=6)
        for side in (-1, 1):
            w_orig = Vector((side * 1.28, 0.72, 3.84))
            w_rot = (-14, side * -20, side * 22)
            p, r = local_xform(w_orig, w_rot, (0, 0, 0))
            pb.add_box(p, (1.82, 0.44, 0.24), "ChassisGunmetal", rot_deg=r, bevel=0.02)
            p, r = local_xform(w_orig, w_rot, (side * 0.24, 0.28, 0.06))
            em.add_box(p, (2.06, 0.28, 0.10), "EmissiveCyan", rot_deg=r, bevel=0.01)
            p_orig = Vector((side * 0.62, 0.56, 4.24))
            p_rot = (18, side * 14, 0)
            p, r = local_xform(p_orig, p_rot, (0, 0, 0))
            pb.add_cylinder(p, 0.20, 0.23, 1.32, "SteelMedium", rot_deg=r, segments=8, bevel=0.012)
            p, r = local_xform(p_orig, p_rot, (0, 0, 0.42))
            em.add_cylinder(p, 0.27, 0.27, 0.18, "EmissiveEmerald", rot_deg=r, segments=8, bevel=0.01)


def add_soldier_leg_base(
    pb: PartBuilder,
    em: PartBuilder,
    side: int,
    primary_mat: str,
    dark_mat: str,
    knee_mat: str = None,
    shin_glow_mat: str = None,
    knee_glow_mat: str = None,
):
    """Athletic tactical armored soldier leg with combat boot planted flush at Z = 0.000."""
    x_hip = side * 0.36
    x_knee = side * 0.39
    x_foot = side * 0.42
    k_mat = knee_mat or dark_mat

    pb.add_loft(
        [
            (x_foot, 0.02, 0.36, 0.16, 0.18),
            (x_foot * 0.96, 0.06, 0.86, 0.22, 0.24),
            (x_knee, 0.00, 1.28, 0.21, 0.22),
            (x_knee * 0.96, -0.02, 1.76, 0.27, 0.29),
            (x_hip, 0.00, 2.26, 0.29, 0.30),
        ],
        "UndersuitFabric",
        segments=10,
        squircle=0.14,
    )

    # Curved front thigh plate (clean clearance!) + outer plate + strap
    pb.add_curved_plate((x_knee * 0.96, -0.30, 1.76), 0.48, 0.62, 0.09, 0.17, primary_mat, rot_deg=(-4, side * -3, side * -10), cols=4, rows=1, taper_bottom=0.84, bevel=0.016)
    pb.add_box((x_knee * 0.96 + side * 0.21, 0.02, 1.76), (0.12, 0.38, 0.54), "ChassisGunmetal", rot_deg=(0, side * -6, 0), bevel=0.018, taper_bot=(0.85, 0.85))
    pb.add_cylinder((x_knee * 0.96, -0.01, 1.64), 0.28, 0.28, 0.07, "SteelMedium", segments=10, bevel=0.008)

    # Knee pad
    pb.add_box((x_knee, -0.25, 1.28), (0.33, 0.18, 0.32), k_mat, rot_deg=(5, 0, 0), bevel=0.028, taper_top=(0.80, 0.85), taper_bot=(0.74, 0.85))
    if knee_glow_mat and em is not None:
        em.add_box((x_knee, -0.34, 1.29), (0.24, 0.07, 0.14), knee_glow_mat, rot_deg=(5, 0, 0), bevel=0.01)
    else:
        pb.add_box((x_knee, -0.32, 1.29), (0.20, 0.07, 0.16), "SteelLight", rot_deg=(5, 0, 0), bevel=0.014)

    # Contoured armored greave + front ridge + rear calf shell
    pb.add_curved_plate((x_foot * 0.97, -0.21, 0.76), 0.44, 0.74, 0.10, 0.15, "ChassisGunmetal", rot_deg=(4, 0, 0), cols=4, rows=1, taper_top=0.98, taper_bottom=0.80, bevel=0.016)
    pb.add_box((x_foot * 0.97, -0.27, 0.78), (0.20, 0.10, 0.60), primary_mat, rot_deg=(5, 0, 0), bevel=0.018, taper_bot=(0.76, 0.9))
    if shin_glow_mat and em is not None:
        em.add_box((x_foot * 0.97 + side * 0.14, -0.24, 0.80), (0.08, 0.08, 0.56), shin_glow_mat, rot_deg=(5, 0, 0), bevel=0.008)
    pb.add_curved_plate((x_foot * 0.97, 0.23, 0.82), 0.38, 0.58, 0.08, -0.12, "ChassisGunmetal", rot_deg=(-8, 0, 0), cols=4, rows=1, taper_bottom=0.76, bevel=0.014)

    # Heavy tactical combat boot flush at Z = 0.000
    toe_yaw = side * -5.0
    pb.add_box((x_foot, -0.02, 0.28), (0.42, 0.48, 0.24), "ChassisGunmetal", rot_deg=(0, 0, toe_yaw), bevel=0.022, taper_top=(0.86, 0.88))
    pb.add_box((x_foot + side * 0.02, -0.24, 0.20), (0.42, 0.52, 0.24), "SteelMedium", rot_deg=(12, 0, toe_yaw), bevel=0.028, taper_front=(0.76, 0.60))
    pb.add_box((x_foot + side * 0.04, -0.46, 0.14), (0.36, 0.24, 0.18), dark_mat, rot_deg=(8, 0, toe_yaw), bevel=0.024, taper_front=(0.74, 0.72))
    pb.add_box((x_foot + side * 0.03, -0.30, 0.05), (0.44, 0.50, 0.10), "UndersuitFabric", rot_deg=(0, 0, toe_yaw), bevel=0.01, taper_front=(0.80, 1.0))
    pb.add_box((x_foot - side * 0.01, 0.13, 0.055), (0.42, 0.32, 0.11), "UndersuitFabric", rot_deg=(0, 0, toe_yaw), bevel=0.01)
    pb.add_box((x_foot, -0.04, 0.07), (0.34, 0.18, 0.08), "SteelMedium", rot_deg=(0, 0, toe_yaw), bevel=0.008)
    pb.add_box((x_foot - side * 0.02, 0.24, 0.17), (0.34, 0.12, 0.16), "SteelMedium", rot_deg=(0, 0, toe_yaw), bevel=0.014)


def add_soldier_arm_base(
    pb: PartBuilder,
    side: int,
    primary_mat: str,
    dark_mat: str,
    accent_mat=None,
    accent_mode="trim",
    stance: str = "combat",
    bracer: bool = False,
    bulk: float = 1.0,
):
    """
    Sculpts an athletic tactical arm (shoulder socket, pauldron, upper arm, elbow, forearm, gauntlet).
    Returns the hand grip world position `Vector` so weapons attach seamlessly!
    stance:
      - 'combat': forearm forward (-Y) at hip/chest height for swords/axes/maces/shield
      - 'aim_right': right arm raised level for firearm grip
      - 'aim_left': left support arm angled inward toward rifle/shotgun/minigun foregrip
      - 'sprint': arms bent/flailing slightly for Exploder runner
      - 'cannon': heavy forward straight emitter arm
    """
    pb.add_sphere((side * 0.90, 0.0, 3.52), 0.25 * bulk, "UndersuitFabric")
    add_tactical_pauldron(pb, side, primary_mat, dark_mat, accent_mat=accent_mat, accent_mode=accent_mode, bulk=bulk)

    if stance == "aim_left":
        # Left support arm reaching forward-inward toward firearm foregrip (near X = -0.35, Y = -1.15)
        pb.add_loft(
            [
                (0.96, 0.00, 3.52, 0.21, 0.21),
                (0.98, -0.14, 3.16, 0.19, 0.19),
                (0.92, -0.34, 2.86, 0.17, 0.17),
            ],
            "UndersuitFabric",
            segments=8,
        )
        pb.add_box((0.98, -0.14, 3.18), (0.24, 0.34, 0.36), "ChassisGunmetal", rot_deg=(24, 6, 0), bevel=0.02)
        pb.add_box((0.96, -0.26, 2.82), (0.24, 0.22, 0.22), dark_mat, rot_deg=(30, 0, 0), bevel=0.022)
        pb.add_loft(
            [
                (0.92, -0.36, 2.86, 0.17, 0.17, 78),
                (0.42, -0.78, 2.84, 0.17, 0.17, 78),
                (-0.18, -1.18, 2.84, 0.15, 0.15, 78),
            ],
            "UndersuitFabric",
            segments=8,
        )
        pb.add_box((0.46, -0.76, 2.84), (0.28, 0.56, 0.26), "ChassisGunmetal", rot_deg=(0, 0, 48), bevel=0.024)
        pb.add_box((-0.24, -1.22, 2.84), (0.22, 0.24, 0.22), "SteelMedium", rot_deg=(0, 0, 32), bevel=0.024)
        return Vector((-0.26, -1.24, 2.84))

    elif stance == "aim_right":
        # Right firing arm holding firearm stock/grip level toward -Y
        pb.add_loft(
            [
                (-0.96, 0.00, 3.52, 0.21, 0.21),
                (-1.02, -0.06, 3.18, 0.19, 0.19),
                (-1.02, -0.18, 2.86, 0.17, 0.17),
            ],
            "UndersuitFabric",
            segments=8,
        )
        pb.add_box((-1.04, -0.05, 3.18), (0.24, 0.34, 0.36), "ChassisGunmetal", rot_deg=(14, -6, 0), bevel=0.02)
        pb.add_box((-1.04, -0.06, 2.84), (0.24, 0.22, 0.22), dark_mat, rot_deg=(24, 0, 0), bevel=0.022)
        pb.add_loft(
            [
                (-1.02, -0.20, 2.86, 0.18, 0.18, 86),
                (-0.94, -0.52, 2.86, 0.18, 0.18, 86),
                (-0.84, -0.84, 2.86, 0.15, 0.15, 86),
            ],
            "UndersuitFabric",
            segments=8,
        )
        pb.add_box((-0.94, -0.52, 2.86), (0.30, 0.52, 0.28), "ChassisGunmetal", rot_deg=(0, 0, -14), bevel=0.024)
        pb.add_box((-0.82, -0.88, 2.86), (0.23, 0.25, 0.23), "SteelMedium", bevel=0.026)
        return Vector((-0.82, -0.92, 2.88))

    elif stance == "sprint":
        # Compact frantic runner arm bent slightly forward-outward
        pb.add_loft(
            [
                (side * 0.96, 0.00, 3.52, 0.21, 0.21),
                (side * 1.08, -0.08, 3.14, 0.19, 0.19),
                (side * 1.14, -0.22, 2.78, 0.17, 0.17),
            ],
            "UndersuitFabric",
            segments=8,
        )
        pb.add_box((side * 1.10, -0.08, 3.14), (0.24, 0.34, 0.34), primary_mat, rot_deg=(16, side * 8, 0), bevel=0.02)
        pb.add_loft(
            [
                (side * 1.14, -0.24, 2.78, 0.17, 0.17, 64),
                (side * 1.10, -0.52, 2.66, 0.17, 0.17, 64),
                (side * 1.04, -0.78, 2.56, 0.15, 0.15, 64),
            ],
            "UndersuitFabric",
            segments=8,
        )
        pb.add_box((side * 1.10, -0.52, 2.66), (0.28, 0.48, 0.26), "ChassisGunmetal", rot_deg=(-20, 0, side * -6), bevel=0.024)
        pb.add_box((side * 1.04, -0.84, 2.54), (0.22, 0.24, 0.22), "SteelMedium", bevel=0.026)
        return Vector((side * 1.04, -0.86, 2.54))

    else:
        # Default 'combat' / 'cannon' stance: forearm held forward cleanly
        pb.add_loft(
            [
                (side * 0.96, 0.00, 3.52, 0.22 * bulk, 0.22 * bulk),
                (side * 1.08, -0.05, 3.16, 0.20 * bulk, 0.20 * bulk),
                (side * 1.14, -0.14, 2.82, 0.18 * bulk, 0.18 * bulk),
            ],
            "UndersuitFabric",
            segments=10,
        )
        pb.add_box((side * 1.12, -0.04, 3.16), (0.24 * bulk, 0.38 * bulk, 0.38 * bulk), "ChassisGunmetal", rot_deg=(12, side * 8, 0), bevel=0.022)
        pb.add_box((side * 1.16, 0.00, 2.78), (0.26 * bulk, 0.22 * bulk, 0.22 * bulk), dark_mat, rot_deg=(28, 0, 0), bevel=0.024)
        pb.add_loft(
            [
                (side * 1.14, -0.16, 2.82, 0.18 * bulk, 0.18 * bulk, 70),
                (side * 1.16, -0.50, 2.68, 0.19 * bulk, 0.19 * bulk, 70),
                (side * 1.18, -0.84, 2.54, 0.15 * bulk, 0.15 * bulk, 70),
            ],
            "UndersuitFabric",
            segments=10,
        )
        pb.add_box((side * 1.16, -0.50, 2.68), (0.34 * bulk, 0.56 * bulk, 0.32 * bulk), "ChassisGunmetal", rot_deg=(-18, 0, side * -4), bevel=0.026, taper_front=(0.82, 0.82))
        if bracer:
            # Reinforced steel/crimson gauntlet bracer (for Axe/Mace off-hand)
            pb.add_box((side * 1.24, -0.54, 2.68), (0.18 * bulk, 0.52 * bulk, 0.38 * bulk), "SteelMedium", rot_deg=(-18, 0, side * -4), bevel=0.024)
            pb.add_box((side * 1.32, -0.54, 2.68), (0.08 * bulk, 0.34 * bulk, 0.18 * bulk), primary_mat, rot_deg=(-18, 0, side * -4), bevel=0.014)
        else:
            pb.add_box((side * 1.20, -0.50, 2.80), (0.14 * bulk, 0.44 * bulk, 0.10 * bulk), primary_mat, rot_deg=(-18, 0, side * -4), bevel=0.015)

        pb.add_box((side * 1.18, -0.90, 2.50), (0.25 * bulk, 0.28 * bulk, 0.25 * bulk), "SteelMedium", rot_deg=(-14, 0, 0), bevel=0.028)
        pb.add_box((side * 1.22, -0.94, 2.58), (0.20 * bulk, 0.20 * bulk, 0.09 * bulk), dark_mat, rot_deg=(-14, 0, 0), bevel=0.014)
        return Vector((side * 1.18, -0.92, 2.50))


# ---------------------------------------------------------------------------
# Studio Render & Export Pipeline (clean .blend + Roblox-ready .fbx + renders)
# ---------------------------------------------------------------------------
def finalize_and_export(model_name: str, all_meshes, render_scale: float = 1.0, center_z: float = 2.45):
    """
    Logs exact triangle counts & bounds, renders 2 crisp preview angles (3/4 front & isometric game),
    then strips the studio and saves clean `<model_name>.blend` and `<model_name>.fbx`.
    """
    bpy.context.view_layer.update()
    valid_meshes = [m for m in all_meshes if m is not None]

    total_tris = 0
    min_co = Vector((1e9, 1e9, 1e9))
    max_co = Vector((-1e9, -1e9, -1e9))
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in valid_meshes:
        eval_obj = obj.evaluated_get(deps)
        m = eval_obj.to_mesh()
        m.calc_loop_triangles()
        tris = len(m.loop_triangles)
        total_tris += tris
        for v in m.vertices:
            w = obj.matrix_world @ v.co
            min_co.x = min(min_co.x, w.x)
            min_co.y = min(min_co.y, w.y)
            min_co.z = min(min_co.z, w.z)
            max_co.x = max(max_co.x, w.x)
            max_co.y = max(max_co.y, w.y)
            max_co.z = max(max_co.z, w.z)
        eval_obj.to_mesh_clear()

    dims = max_co - min_co
    print(f"[{model_name}] TRIS={total_tris} | H={dims.z:.3f} (Z:[{min_co.z:.3f},{max_co.z:.3f}]) | W={dims.x:.3f} x D={dims.y:.3f}")

    # Studio setup for fast, crisp Cycles preview renders
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 32
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 768
    scene.render.resolution_y = 768
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "AgX"

    world = bpy.data.worlds.new("StudioWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.045, 0.052, 0.068, 1.0)
    bg.inputs["Strength"].default_value = 0.85

    studio_col = bpy.data.collections.new("RenderStudio")
    scene.collection.children.link(studio_col)

    s = render_scale
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=9.0 * s, depth=0.1 * s, location=(0, 0, -0.05 * s))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    for c in list(floor.users_collection):
        c.objects.unlink(floor)
    studio_col.objects.link(floor)
    fmat = bpy.data.materials.new("FloorMat")
    fmat.use_nodes = True
    bsdf = fmat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.032, 0.036, 0.045, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.52
    bsdf.inputs["Metallic"].default_value = 0.25
    floor.data.materials.append(fmat)

    def add_area_light(name, loc, target, energy, size, color):
        ld = bpy.data.lights.new(name=name, type="AREA")
        ld.energy = energy * (s * s)
        ld.size = size * s
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        studio_col.objects.link(lo)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()

    add_area_light("KeyLight", (-4.8 * s, -5.8 * s, 7.2 * s), (0, 0, center_z), 540, 4.0, (1.0, 0.96, 0.92))
    add_area_light("FillLight", (5.5 * s, -3.5 * s, 4.4 * s), (0, 0, center_z), 220, 5.0, (0.72, 0.86, 1.0))
    add_area_light("RimLight", (2.5 * s, 6.2 * s, 6.2 * s), (0, 0, center_z), 460, 3.5, (0.85, 0.92, 1.0))

    cam_data = bpy.data.cameras.new("RenderCam")
    cam_obj = bpy.data.objects.new("RenderCam", cam_data)
    studio_col.objects.link(cam_obj)
    scene.camera = cam_obj

    views = [
        ("01_front_34", (-4.8 * s, -7.8 * s, 3.8 * s), (0.0, -0.25 * s, center_z), 48),
        ("02_iso", (6.2 * s, -7.0 * s, 8.0 * s), (0.0, -0.35 * s, center_z * 0.94), 50),
    ]
    for vname, loc, target, lens in views:
        cam_obj.data.lens = lens
        cam_obj.location = Vector(loc)
        cam_obj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        out_png = os.path.join(RENDER_DIR, f"{model_name}_{vname}.png")
        scene.render.filepath = out_png
        bpy.ops.render.render(write_still=True)

    # Strip studio before exporting clean .fbx and .blend
    for obj in list(studio_col.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(studio_col)

    bpy.ops.object.select_all(action="DESELECT")
    enemy_col = bpy.data.collections[model_name]
    for obj in enemy_col.all_objects:
        obj.select_set(True)

    fbx_out = os.path.join(SCRIPT_DIR, f"{model_name}.fbx")
    blend_out = os.path.join(SCRIPT_DIR, f"{model_name}.blend")

    bpy.ops.export_scene.fbx(
        filepath=fbx_out,
        use_selection=True,
        global_scale=1.0,
        apply_unit_scale=True,
        apply_scale_options="FBX_SCALE_ALL",
        axis_forward="Z",
        axis_up="Y",
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="AUTO",
    )
    bpy.ops.wm.save_as_mainfile(filepath=blend_out)
    print(f"[{model_name}] Saved {blend_out} & {fbx_out}")
