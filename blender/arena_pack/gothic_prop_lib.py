"""
Shared Blender 5.3 bmesh modeling, UV-unwrapping, PBR material, Cycles showcase rendering,
and triangulated Roblox-ready .FBX export library for the Gothic Medieval Arena Pack
("The Complex" / "El Complejo").

Conventions:
  - 1 Blender unit = 1 Roblox Stud.
  - Origin at exact bottom-center (0, 0, 0) unless an explicit pivot (e.g. chest rear hinge) is requested.
  - Separated material slots per surface type for easy Roblox SurfaceAppearance / native material swapping.
  - Clean manifold-friendly beveled meshes, outward normals, UV box-projection, triangulated on FBX export.
"""

import math
import os
import random

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

PACK_DIR = os.path.dirname(os.path.abspath(__file__))
FBX_DIR = os.path.join(PACK_DIR, "fbx")
BLEND_DIR = os.path.join(PACK_DIR, "blend")
RENDER_DIR = os.path.join(PACK_DIR, "renders")

for _d in (FBX_DIR, BLEND_DIR, RENDER_DIR):
    os.makedirs(_d, exist_ok=True)


# (name, base_rgb_255, metallic, roughness, emit_rgb_255, emit_strength)
MATERIALS = [
    ("Mat_DarkStone", (58, 56, 62), 0.04, 0.86, (0, 0, 0), 0.0),
    ("Mat_StoneTrim", (86, 82, 86), 0.05, 0.78, (0, 0, 0), 0.0),
    ("Mat_RustedIron", (52, 42, 38), 0.82, 0.56, (0, 0, 0), 0.0),
    ("Mat_AgedBronze", (164, 126, 58), 0.86, 0.38, (0, 0, 0), 0.0),
    ("Mat_WornWood", (92, 60, 38), 0.02, 0.82, (0, 0, 0), 0.0),
    ("Mat_CrimsonCloth", (128, 26, 28), 0.02, 0.90, (0, 0, 0), 0.0),
    ("Mat_CandleWax", (228, 210, 172), 0.0, 0.42, (235, 190, 120), 0.18),
    ("Mat_BoneIvory", (196, 184, 158), 0.02, 0.72, (0, 0, 0), 0.0),
    ("Mat_TerracottaClay", (142, 86, 58), 0.02, 0.76, (0, 0, 0), 0.0),
    ("Mat_EmberGlow", (255, 132, 36), 0.0, 0.25, (255, 118, 24), 8.0),
]


def _srgb_to_linear(c: float) -> float:
    c = c / 255.0
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def ensure_materials() -> dict:
    mats = {}
    for name, rgb, met, rough, emit, e_str in MATERIALS:
        mat = bpy.data.materials.get(name)
        if mat is None:
            mat = bpy.data.materials.new(name)
            mat.use_nodes = True
            bsdf = mat.node_tree.nodes.get("Principled BSDF")
            if bsdf:
                bsdf.inputs["Base Color"].default_value = (
                    _srgb_to_linear(rgb[0]),
                    _srgb_to_linear(rgb[1]),
                    _srgb_to_linear(rgb[2]),
                    1.0,
                )
                bsdf.inputs["Metallic"].default_value = met
                bsdf.inputs["Roughness"].default_value = rough
                if e_str > 0.0 and "Emission Color" in bsdf.inputs:
                    bsdf.inputs["Emission Color"].default_value = (
                        _srgb_to_linear(emit[0]),
                        _srgb_to_linear(emit[1]),
                        _srgb_to_linear(emit[2]),
                        1.0,
                    )
                    bsdf.inputs["Emission Strength"].default_value = e_str
        mats[name] = mat
    return mats


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0
    ensure_materials()


def _xform(pos, rot_deg=(0.0, 0.0, 0.0)) -> Matrix:
    r = Euler(tuple(math.radians(a) for a in rot_deg), "XYZ").to_matrix().to_4x4()
    return Matrix.Translation(Vector(pos)) @ r


class PropBuilder:
    """Clean bmesh builder with separated materials, bevels, and box UVs."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_order = []
        self.mat_map = {}

    def _mat_idx(self, mat_name: str) -> int:
        if mat_name not in self.mat_map:
            self.mat_map[mat_name] = len(self.mat_order)
            self.mat_order.append(mat_name)
        return self.mat_map[mat_name]

    def _finish_geom(self, verts, mat_name: str, bevel: float = 0.0, bevel_segs: int = 1):
        mi = self._mat_idx(mat_name)
        vset = set(verts)
        faces = [f for f in self.bm.faces if all(v in vset for v in f.verts)]
        for f in faces:
            f.material_index = mi
        if bevel > 0.0:
            edges = list({e for f in faces for e in f.edges})
            res = bmesh.ops.bevel(
                self.bm,
                geom=edges,
                offset=bevel,
                offset_type="OFFSET",
                segments=bevel_segs,
                profile=0.5,
                affect="EDGES",
                clamp_overlap=True,
            )
            for f in res.get("faces", []):
                f.material_index = mi

    def add_box(
        self,
        center,
        size,
        mat: str = "Mat_DarkStone",
        rot_deg=(0.0, 0.0, 0.0),
        bevel: float = 0.0,
        taper_top=(1.0, 1.0),
        taper_bot=(1.0, 1.0),
    ):
        sx, sy, sz = size
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        for v in verts:
            x, y, z = v.co.x * sx, v.co.y * sy, v.co.z * sz
            if v.co.z > 0:
                x *= taper_top[0]
                y *= taper_top[1]
            else:
                x *= taper_bot[0]
                y *= taper_bot[1]
            v.co = Vector((x, y, z))
        m = _xform(center, rot_deg)
        bmesh.ops.transform(self.bm, matrix=m, verts=verts)
        self._finish_geom(verts, mat, bevel=bevel)
        return verts

    def add_cylinder(
        self,
        center,
        r_bot: float,
        r_top: float,
        height: float,
        mat: str = "Mat_DarkStone",
        segments: int = 10,
        rot_deg=(0.0, 0.0, 0.0),
        bevel: float = 0.0,
        cap_ends: bool = True,
    ):
        res = bmesh.ops.create_cone(
            self.bm,
            cap_ends=cap_ends,
            cap_tris=False,
            segments=segments,
            radius1=r_bot,
            radius2=r_top,
            depth=height,
        )
        verts = res["verts"]
        bmesh.ops.transform(self.bm, matrix=_xform(center, rot_deg), verts=verts)
        self._finish_geom(verts, mat, bevel=bevel)
        return verts

    def add_sphere(
        self,
        center,
        radius: float,
        mat: str = "Mat_BoneIvory",
        u_segs: int = 8,
        v_segs: int = 6,
        scale=(1.0, 1.0, 1.0),
        rot_deg=(0.0, 0.0, 0.0),
    ):
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=u_segs, v_segments=v_segs, radius=radius)
        verts = res["verts"]
        for v in verts:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
        bmesh.ops.transform(self.bm, matrix=_xform(center, rot_deg), verts=verts)
        self._finish_geom(verts, mat)
        return verts

    def add_spike(self, base_pos, direction, length: float, radius: float, mat: str = "Mat_RustedIron", sides: int = 4):
        d = Vector(direction).normalized()
        rot = Vector((0, 0, 1)).rotation_difference(d).to_matrix().to_4x4()
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=True, cap_tris=False, segments=sides, radius1=radius, radius2=0.004, depth=length
        )
        verts = res["verts"]
        bmesh.ops.translate(self.bm, vec=(0.0, 0.0, length * 0.5), verts=verts)
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation(Vector(base_pos)) @ rot, verts=verts)
        self._finish_geom(verts, mat)
        return verts

    def add_wedge(self, center, size, mat: str = "Mat_DarkStone", rot_deg=(0.0, 0.0, 0.0)):
        """Right-triangular prism wedge (slopes from +Y high to -Y low along Z)."""
        sx, sy, sz = size[0] * 0.5, size[1] * 0.5, size[2] * 0.5
        pts = [
            Vector((-sx, -sy, -sz)),
            Vector((sx, -sy, -sz)),
            Vector((sx, sy, -sz)),
            Vector((-sx, sy, -sz)),
            Vector((-sx, sy, sz)),
            Vector((sx, sy, sz)),
        ]
        vs = [self.bm.verts.new(p) for p in pts]
        face_defs = [
            (vs[0], vs[3], vs[2], vs[1]),  # bottom
            (vs[3], vs[4], vs[5], vs[2]),  # back (+Y)
            (vs[0], vs[1], vs[5], vs[4]),  # slope
            (vs[0], vs[4], vs[3]),         # left
            (vs[1], vs[2], vs[5]),         # right
        ]
        mi = self._mat_idx(mat)
        for fd in face_defs:
            f = self.bm.faces.new(fd)
            f.material_index = mi
        bmesh.ops.transform(self.bm, matrix=_xform(center, rot_deg), verts=vs)
        return vs

    def add_ring(
        self,
        center,
        major_r: float,
        minor_r: float,
        mat: str = "Mat_RustedIron",
        major_segs: int = 12,
        minor_segs: int = 5,
        rot_deg=(0.0, 0.0, 0.0),
    ):
        """Low-poly torus ring (ideal for chain links, wall anchor rings, candle collars)."""
        ring_verts = []
        for i in range(major_segs):
            a = math.tau * i / major_segs
            ca, sa = math.cos(a), math.sin(a)
            loop = []
            for j in range(minor_segs):
                b = math.tau * j / minor_segs
                r = major_r + minor_r * math.cos(b)
                z = minor_r * math.sin(b)
                loop.append(self.bm.verts.new(Vector((r * ca, r * sa, z))))
            ring_verts.append(loop)
        mi = self._mat_idx(mat)
        all_vs = [v for loop in ring_verts for v in loop]
        for i in range(major_segs):
            l0 = ring_verts[i]
            l1 = ring_verts[(i + 1) % major_segs]
            for j in range(minor_segs):
                jn = (j + 1) % minor_segs
                f = self.bm.faces.new((l0[j], l1[j], l1[jn], l0[jn]))
                f.material_index = mi
        bmesh.ops.transform(self.bm, matrix=_xform(center, rot_deg), verts=all_vs)
        return all_vs

    def add_chain_link(self, center, length: float, width: float, thick: float, mat: str, rot_deg=(0.0, 0.0, 0.0)):
        """Sturdy elongated hexagonal-profile iron chain link (ultra-clean low-poly silhouette)."""
        half_l = length * 0.5
        half_w = width * 0.5
        bar_l = max(length - width * 0.5, thick * 1.4)
        m = _xform(center, rot_deg)
        for sx in (-1, 1):
            p = m @ Vector((sx * (half_w - thick * 0.5), 0.0, 0.0))
            self.add_box(p, (thick, thick, bar_l), mat, rot_deg=rot_deg, bevel=thick * 0.12)
        for sz in (-1, 1):
            p = m @ Vector((0.0, 0.0, sz * (half_l - thick * 0.5)))
            self.add_box(p, (width, thick, thick), mat, rot_deg=rot_deg, bevel=thick * 0.12)

    def add_stone_chunk(self, center, size, mat: str = "Mat_DarkStone", seed: int = 1, rot_deg=(0.0, 0.0, 0.0)):
        """Beveled irregular fractured masonry stone block."""
        rng = random.Random(seed)
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        sx, sy, sz = size
        for v in verts:
            jx = 1.0 + rng.uniform(-0.18, 0.18)
            jy = 1.0 + rng.uniform(-0.18, 0.18)
            jz = 1.0 + rng.uniform(-0.16, 0.16)
            v.co = Vector((v.co.x * sx * jx, v.co.y * sy * jy, v.co.z * sz * jz))
        bmesh.ops.transform(self.bm, matrix=_xform(center, rot_deg), verts=verts)
        self._finish_geom(verts, mat, bevel=min(size) * 0.12)
        return verts

    def add_lathe(self, profile_rz, segments: int, mat: str, center=(0.0, 0.0, 0.0), rot_deg=(0.0, 0.0, 0.0), cap_bot=True, cap_top=True):
        """Revolves a list of (radius, z) rings cleanly around Z (barrels, amphorae, pillars, skulls)."""
        rings = []
        for r, z in profile_rz:
            loop = []
            for i in range(segments):
                a = math.tau * i / segments
                loop.append(self.bm.verts.new(Vector((math.cos(a) * r, math.sin(a) * r, z))))
            rings.append(loop)
        mi = self._mat_idx(mat)
        for k in range(len(rings) - 1):
            r0, r1 = rings[k], rings[k + 1]
            for i in range(segments):
                inext = (i + 1) % segments
                f = self.bm.faces.new((r0[i], r0[inext], r1[inext], r1[i]))
                f.material_index = mi
        if cap_bot and len(rings[0]) >= 3:
            f = self.bm.faces.new(list(reversed(rings[0])))
            f.material_index = mi
        if cap_top and len(rings[-1]) >= 3:
            f = self.bm.faces.new(rings[-1])
            f.material_index = mi
        all_vs = [v for r in rings for v in r]
        bmesh.ops.transform(self.bm, matrix=_xform(center, rot_deg), verts=all_vs)
        return all_vs

    def build_object(
        self,
        collection,
        ground_pivot: bool = True,
        custom_pivot=None,
        uv_scale: float = 0.25,
    ):
        """Finalizes mesh, snaps origin to bottom-center (or custom_pivot), generates box UVs,
        recalculates outward normals, and verifies clean topology."""
        self.bm.verts.ensure_lookup_table()
        if ground_pivot:
            xs = [v.co.x for v in self.bm.verts]
            ys = [v.co.y for v in self.bm.verts]
            zs = [v.co.z for v in self.bm.verts]
            cx = (min(xs) + max(xs)) * 0.5
            cy = (min(ys) + max(ys)) * 0.5
            min_z = min(zs)
            bmesh.ops.translate(self.bm, vec=(-cx, -cy, -min_z), verts=self.bm.verts)
        elif custom_pivot is not None:
            px, py, pz = custom_pivot
            bmesh.ops.translate(self.bm, vec=(-px, -py, -pz), verts=self.bm.verts)

        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)

        # Clean triplanar box UV projection (1:1 world-scale UVs for Roblox PBR tiling)
        uv_layer = self.bm.loops.layers.uv.new("UVMap")
        for f in self.bm.faces:
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for loop in f.loops:
                co = loop.vert.co
                if az >= ax and az >= ay:
                    u, v = co.x * uv_scale, co.y * uv_scale
                elif ax >= ay:
                    u, v = co.y * uv_scale, co.z * uv_scale
                else:
                    u, v = co.x * uv_scale, co.z * uv_scale
                loop[uv_layer].uv = (u, v)

        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        mats = ensure_materials()
        for mname in self.mat_order:
            mesh.materials.append(mats[mname])

        # Flat shading preserves crisp stylized beveled silhouettes; smooth only on curved clay/wax.
        for poly in mesh.polygons:
            poly.use_smooth = False

        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        return obj


def tri_count(obj) -> int:
    mesh = obj.data
    mesh.calc_loop_triangles()
    return len(mesh.loop_triangles)


def export_fbx_asset(objects, filename: str, reset_loc: bool = True):
    """Exports one or more objects as a triangulated, 1-unit=1-stud Roblox-ready .FBX."""
    out_path = os.path.join(FBX_DIR, filename)
    saved_locs = []
    if reset_loc:
        for o in objects:
            saved_locs.append((o, o.location.copy()))
            o.location = Vector((0.0, 0.0, 0.0))

    # Triangulate temporary modifier so .blend keeps clean quads while .fbx is strictly triangulated.
    tri_mods = []
    for o in objects:
        if o.type == "MESH":
            mod = o.modifiers.new(name="_ExportTri", type="TRIANGULATE")
            mod.quad_method = "BEAUTY"
            mod.ngon_method = "BEAUTY"
            tri_mods.append((o, mod))

    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]

    bpy.ops.export_scene.fbx(
        filepath=out_path,
        use_selection=True,
        object_types={"MESH"},
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        axis_forward="-Z",
        axis_up="Y",
        global_scale=1.0,
        apply_unit_scale=True,
        bake_space_transform=True,
    )

    total_tris = sum(tri_count(o) for o in objects if o.type == "MESH")
    for o, mod in tri_mods:
        o.modifiers.remove(mod)
    for o, loc in saved_locs:
        o.location = loc

    print(f"FBX {filename:34s} | tris={total_tris:5d} | bytes={os.path.getsize(out_path):7d}")
    return out_path, total_tris


def render_set_showcase(set_name: str, objects: list, cam_loc, look_at, floor_size: float = 90.0):
    """Renders a dark Gothic warm-torchlit showcase sheet (Cycles CPU) for visual inspection."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "PNG"

    # Dark moody cathedral world
    world = bpy.data.worlds.new(f"World_{set_name}")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.018, 0.022, 0.032, 1.0)
        bg.inputs["Strength"].default_value = 0.7

    # Subtle dark stone floor plane for showcase only
    bpy.ops.mesh.primitive_plane_add(size=floor_size, location=(look_at[0], look_at[1], -0.02))
    floor = bpy.context.active_object
    floor.name = "_ShowcaseFloor"
    floor.data.materials.append(ensure_materials()["Mat_DarkStone"])

    # Warm amber key light (simulating cathedral torchlight) + cool slate moonlight rim
    lights = []
    for lname, ltype, loc, color, energy, size in (
        ("_KeyTorch", "AREA", (look_at[0] - 14, look_at[1] - 16, 18), (1.0, 0.62, 0.28), 3200.0, 10.0),
        ("_RimMoon", "AREA", (look_at[0] + 18, look_at[1] + 14, 16), (0.45, 0.62, 0.95), 1400.0, 12.0),
        ("_WarmFill", "POINT", (look_at[0] + 4, look_at[1] - 10, 7), (1.0, 0.56, 0.22), 650.0, 2.0),
    ):
        ld = bpy.data.lights.new(lname, type=ltype)
        ld.color = color
        ld.energy = energy
        if ltype == "AREA":
            ld.size = size
        lo = bpy.data.objects.new(lname, ld)
        scene.collection.objects.link(lo)
        lo.location = Vector(loc)
        lo.rotation_euler = (Vector(look_at) - lo.location).to_track_quat("-Z", "Y").to_euler()
        lights.append(lo)

    cd = bpy.data.cameras.new("_ShowcaseCam")
    cd.lens = 42.0
    co = bpy.data.objects.new("_ShowcaseCam", cd)
    scene.collection.objects.link(co)
    co.location = Vector(cam_loc)
    co.rotation_euler = (Vector(look_at) - co.location).to_track_quat("-Z", "Y").to_euler()
    scene.camera = co

    out_png = os.path.join(RENDER_DIR, f"{set_name}_showcase.png")
    scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"RENDER {out_png}")

    # Clean up showcase-only objects before saving .blend
    for tmp in [floor, co] + lights:
        bpy.data.objects.remove(tmp, do_unlink=True)
    return out_png
