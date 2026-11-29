"""
Builds the Tactical Armored Soldier — Centinela de una Espada (`EnemyMelee`) in Blender 5.3.

Design & Roblox compatibility:
- Aesthetic: Athletic armored tactical soldier ("Complex Enforcer") with heroic humanoid
  proportions, ballistic undersuit, layered crimson/gunmetal armor plates, wrap-around tactical
  visor, dorsal Paso Fantasma thruster pack, forearm assault kite-buckler, and cyber-plasma sword.
- Total height: ~4.95 Blender units (= 4.95 Roblox studs), soles flush on Z = 0.000.
- Facing: -Y in Blender (Front view = Numpad 1), Z-up.
  * Soldier's RIGHT arm (sword) sits at -X in Blender (maps to +X in Roblox when facing -Z).
  * Soldier's LEFT arm (buckler shield) sits at +X in Blender (maps to -X in Roblox when facing -Z).
- Organized into 6 rig groups matching `EnemyAnimator` Motor6D groups:
  `Group_torso`, `Group_head`, `Group_leftLeg`, `Group_rightLeg`, `Group_leftArm`, `Group_rightArm`
  parented under `Body` at (0, 0, 2.50).
- Preserves `BladeBody` and `BladeTip` mesh names for `PhantomBladeRibbon` trail VFX, and separates
  emissive (`Neon`) meshes per group so Roblox can apply `Enum.Material.Neon` independently.

Run via:
    blender --background --python blender/enemies/build_sentinel_sword.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler


# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------
SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BLEND_OUT = os.path.join(SCRIPT_DIR, "EnemyMelee.blend")
FBX_OUT = os.path.join(SCRIPT_DIR, "EnemyMelee.fbx")
RENDER_DIR = os.path.join(SCRIPT_DIR, "renders")
os.makedirs(RENDER_DIR, exist_ok=True)


# ---------------------------------------------------------------------------
# Color Palette (faithful to `scripts/generate-models.luau` EnemyMelee)
# ---------------------------------------------------------------------------
def srgb_to_linear(c):
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def rgb(r, g, b):
    return (srgb_to_linear(r / 255.0), srgb_to_linear(g / 255.0), srgb_to_linear(b / 255.0), 1.0)


MAT_SPECS = {
    "ArmorCrimson": {
        "color": rgb(198, 52, 52),
        "metallic": 0.68,
        "roughness": 0.34,
    },
    "ArmorDarkCrimson": {
        "color": rgb(132, 30, 36),
        "metallic": 0.62,
        "roughness": 0.42,
    },
    "ChassisGunmetal": {
        "color": rgb(48, 53, 64),
        "metallic": 0.78,
        "roughness": 0.44,
    },
    "UndersuitFabric": {
        "color": rgb(28, 32, 40),
        "metallic": 0.14,
        "roughness": 0.76,
    },
    "SteelMedium": {
        "color": rgb(90, 98, 114),
        "metallic": 0.86,
        "roughness": 0.28,
    },
    "SteelLight": {
        "color": rgb(156, 166, 182),
        "metallic": 0.90,
        "roughness": 0.22,
    },
    "HazardYellow": {
        "color": rgb(235, 182, 42),
        "metallic": 0.12,
        "roughness": 0.38,
    },
    "EmissiveVisor": {
        "color": rgb(255, 95, 45),
        "metallic": 0.0,
        "roughness": 0.12,
        "emission": rgb(255, 95, 45),
        "emission_strength": 8.0,
    },
    "EmissiveBlade": {
        "color": rgb(255, 68, 50),
        "metallic": 0.0,
        "roughness": 0.10,
        "emission": rgb(255, 68, 50),
        "emission_strength": 9.0,
    },
}

MATERIALS = {}


def clear_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def create_materials():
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


# ---------------------------------------------------------------------------
# BMesh Sculpting Helpers (clean low-poly hard-surface + tactical anatomy)
# ---------------------------------------------------------------------------
class PartBuilder:
    """Accumulates sculpted sub-elements with per-face material indices into one clean mesh."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_list = []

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
        bevel: float = 0.024,
        bevel_segs: int = 1,
        taper_top=(1.0, 1.0),
        taper_bot=(1.0, 1.0),
        taper_front=(1.0, 1.0),
        taper_back=(1.0, 1.0),
    ):
        """Creates a sculpted, tapered, chamfered hard-surface armor plate."""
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
            if y < 0:  # front (-Y)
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
        """
        Smooth lofted undersuit / contoured shell through cross-sections.
        Each section: (cx, cy, cz, rx, ry) or (cx, cy, cz, rx, ry, tilt_x_deg).
        """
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
        rows: int = 2,
        curve_z: float = 0.0,
        taper_top: float = 1.0,
        taper_bottom: float = 1.0,
        point_bottom: float = 0.0,
        point_top: float = 0.0,
        bevel: float = 0.018,
    ):
        """
        Bi-axially curved tactical armor plate (convex face ALWAYS points toward -Y!).
        - `curve_x > 0`: left/right edges wrap toward +Y (hugging cylinder/body behind -Y).
        - `curve_z > 0`: top/bottom edges wrap toward +Y (forming ergonomic dome/pauldron!).
        """
        sub = bmesh.new()
        front_grid = []
        back_grid = []

        for r in range(rows + 1):
            v_frac = r / rows  # 0 = bottom, 1 = top
            v_norm = v_frac * 2.0 - 1.0  # -1 .. +1
            width_scale = taper_bottom + (taper_top - taper_bottom) * v_frac
            f_row = []
            b_row = []
            for c in range(cols + 1):
                u = (c / cols) * 2.0 - 1.0  # -1 .. +1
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

        # Front & back surfaces
        for r in range(rows):
            for c in range(cols):
                sub.faces.new((front_grid[r][c], front_grid[r][c + 1], front_grid[r + 1][c + 1], front_grid[r + 1][c]))
                sub.faces.new((back_grid[r][c + 1], back_grid[r][c], back_grid[r + 1][c], back_grid[r + 1][c + 1]))

        # Perimeter border caps
        for c in range(cols):
            # Bottom
            sub.faces.new((back_grid[0][c], back_grid[0][c + 1], front_grid[0][c + 1], front_grid[0][c]))
            # Top
            sub.faces.new((front_grid[rows][c], front_grid[rows][c + 1], back_grid[rows][c + 1], back_grid[rows][c]))
        for r in range(rows):
            # Left (-X)
            sub.faces.new((back_grid[r][0], front_grid[r][0], front_grid[r + 1][0], back_grid[r + 1][0]))
            # Right (+X)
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
        bevel: float = 0.014,
    ):
        sub = bmesh.new()
        half = thickness * 0.5
        v_a = []
        v_b = []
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
        bevel: float = 0.012,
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

    def build_object(self, pivot_world: Vector, parent_obj, collection) -> bpy.types.Object:
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation(-pivot_world), verts=self.bm.verts)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)

        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mat in self.mat_list:
            mesh.materials.append(mat)

        # Crisp hard-surface edge splitting by angle (36 deg)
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
# Heroic Athletic Tactical Soldier Pivots (Height ~4.95 studs, feet at Z = 0.0)
# ---------------------------------------------------------------------------
PIVOT_BODY = Vector((0.0, 0.0, 2.50))
PIVOT_TORSO = Vector((0.0, 0.0, 2.38))      # Athletic waist pivot
PIVOT_HEAD = Vector((0.0, -0.02, 3.88))     # Neck base
PIVOT_LEFT_LEG = Vector((0.36, 0.0, 2.24))  # Hip joint (+X = Soldier Left)
PIVOT_RIGHT_LEG = Vector((-0.36, 0.0, 2.24))# Hip joint (-X = Soldier Right)
PIVOT_LEFT_ARM = Vector((0.96, 0.0, 3.58))  # Left Shoulder (shield side)
PIVOT_RIGHT_ARM = Vector((-0.96, 0.0, 3.58))# Right Shoulder (sword side)


# ---------------------------------------------------------------------------
# 1. HEAD — Sleek Ballistic Tactical Helmet & Bold Wrap-Around Visor (head)
# ---------------------------------------------------------------------------
def build_head(group_empty, col):
    pb = PartBuilder("Head_Helmet")
    em = PartBuilder("Head_Visor")

    # Athletic ballistic neck undersuit + 2 armored collar rings
    pb.add_loft(
        [
            (0, 0.01, 3.74, 0.25, 0.25),
            (0, 0.00, 3.90, 0.22, 0.22),
            (0, -0.01, 4.06, 0.23, 0.24),
        ],
        "UndersuitFabric",
        segments=10,
    )
    pb.add_cylinder((0, 0.00, 3.90), 0.25, 0.26, 0.06, "ChassisGunmetal", segments=10, bevel=0.01)

    # Sleek human-proportioned ballistic helmet cranium (recessed at front for the proud visor!)
    pb.add_loft(
        [
            (0, 0.05, 4.04, 0.30, 0.35),  # Lower skull base
            (0, 0.02, 4.24, 0.37, 0.41),  # Cheek / temple level
            (0, 0.02, 4.46, 0.40, 0.44),  # Brow level (slightly pulled back so visor sits cleanly proud!)
            (0, 0.05, 4.66, 0.37, 0.42),  # Crown
            (0, 0.08, 4.82, 0.26, 0.30),  # Upper dome
            (0, 0.09, 4.88, 0.14, 0.17),  # Apex
        ],
        "ChassisGunmetal",
        segments=12,
        squircle=0.25,
    )

    # Aggressive angular crimson armored brow visor-hood (projects forward over the visor!)
    pb.add_curved_plate(
        center=(0, -0.44, 4.60),
        width=0.78,
        height=0.24,
        thickness=0.09,
        curve_x=0.24,
        curve_z=0.05,
        mat_name="ArmorCrimson",
        rot_deg=(-16, 0, 0),
        cols=6,
        rows=2,
        taper_top=0.84,
        taper_bottom=1.04,
        point_bottom=0.09,  # sharp angry tactical V-brow!
        bevel=0.016,
    )

    # Sculpted tactical helmet crest (bold top-down silhouette)
    crest_pts = [
        (-0.46, 4.68),
        (-0.24, 4.92),
        (0.20, 4.97),
        (0.48, 4.86),
        (0.50, 4.64),
        (0.26, 4.70),
        (-0.28, 4.62),
    ]
    pb.add_polygon_extrude(crest_pts, thickness=0.18, plane="YZ", center=(0, 0, 0), mat_name="ArmorCrimson", bevel=0.02)
    # Brushed steel spine strip on crest
    crest_trim = [
        (-0.22, 4.90),
        (0.20, 4.98),
        (0.46, 4.88),
        (0.40, 4.82),
        (0.18, 4.91),
        (-0.18, 4.84),
    ]
    pb.add_polygon_extrude(crest_trim, thickness=0.08, plane="YZ", center=(0, 0, 0), mat_name="SteelLight", bevel=0.008)

    # Sculpted cheek / mandible armor wrapping forward toward chin respirator
    for side in (-1, 1):
        pb.add_box(
            center=(side * 0.30, -0.24, 4.18),
            size=(0.18, 0.46, 0.26),
            mat_name="ArmorDarkCrimson",
            rot_deg=(14, side * 12, side * -24),
            bevel=0.022,
            taper_front=(0.76, 0.74),
        )
        # Tactical ear comms housing
        pb.add_cylinder(
            center=(side * 0.41, 0.04, 4.38),
            radius_top=0.13,
            radius_bot=0.15,
            depth=0.12,
            mat_name="SteelMedium",
            rot_deg=(0, 90, 0),
            segments=8,
            bevel=0.015,
        )
        pb.add_cylinder(
            center=(side * 0.46, 0.04, 4.38),
            radius_top=0.075,
            radius_bot=0.075,
            depth=0.05,
            mat_name="ArmorCrimson",
            rot_deg=(0, 90, 0),
            segments=8,
            bevel=0.008,
        )

    # Tactical comm antenna on left ear pod (+X)
    pb.add_cylinder((0.45, 0.14, 4.74), 0.016, 0.028, 0.56, "SteelLight", rot_deg=(14, 0, 0), segments=6, bevel=0.004)

    # Chin guard & angled tactical respirator mouthpiece
    pb.add_box(
        center=(0, -0.45, 4.12),
        size=(0.34, 0.22, 0.20),
        mat_name="ChassisGunmetal",
        rot_deg=(16, 0, 0),
        bevel=0.024,
        taper_bot=(0.70, 0.78),
    )
    for i in (-1, 0, 1):
        pb.add_box((i * 0.08, -0.55, 4.11), (0.042, 0.05, 0.12), "SteelLight", rot_deg=(16, 0, 0), bevel=0.006)

    # Rear nape ballistic plate
    pb.add_curved_plate(
        center=(0, 0.42, 4.20),
        width=0.62,
        height=0.28,
        thickness=0.08,
        curve_x=-0.16,
        mat_name="ArmorDarkCrimson",
        rot_deg=(18, 0, 0),
        cols=4,
        rows=1,
        taper_bottom=0.84,
        bevel=0.015,
    )

    # --- BOLD WRAP-AROUND GLOWING TACTICAL VISOR (proud & unobstructed!) ---
    # Dark recessed visor frame slightly behind the glowing glass
    pb.add_curved_plate(
        center=(0, -0.45, 4.38),
        width=0.76,
        height=0.25,
        thickness=0.06,
        curve_x=0.24,
        mat_name="UndersuitFabric",
        rot_deg=(-4, 0, 0),
        cols=6,
        rows=1,
        taper_bottom=0.88,
        point_bottom=0.07,
        bevel=0.008,
    )
    # Bright glowing wrap-around orange-red combat visor (clearly visible from front, 3/4, & iso!)
    em.add_curved_plate(
        center=(0, -0.49, 4.38),
        width=0.72,
        height=0.20,
        thickness=0.055,
        curve_x=0.24,
        mat_name="EmissiveVisor",
        rot_deg=(-4, 0, 0),
        cols=6,
        rows=1,
        taper_bottom=0.86,
        point_bottom=0.08,
        bevel=0.01,
    )

    return [
        pb.build_object(PIVOT_HEAD, group_empty, col),
        em.build_object(PIVOT_HEAD, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# 2. TORSO — Athletic Tactical Vest, Chest Core & Thruster Pack (torso)
# ---------------------------------------------------------------------------
def build_torso(group_empty, col):
    pb = PartBuilder("Torso_Armor")
    em = PartBuilder("Torso_Emissive")

    # Heroic athletic soldier undersuit (strong V-taper: broad chest, slim waist, contoured pelvis)
    pb.add_loft(
        [
            (0, 0.02, 2.04, 0.48, 0.31),  # Pelvis lower
            (0, 0.01, 2.34, 0.52, 0.34),  # Hips
            (0, 0.01, 2.66, 0.47, 0.32),  # Slim athletic waist
            (0, -0.01, 3.04, 0.60, 0.39), # Lower ribcage
            (0, -0.02, 3.44, 0.74, 0.43), # Broad athletic chest / lats
            (0, 0.00, 3.72, 0.64, 0.38),  # Trapezius / collar
            (0, 0.01, 3.84, 0.34, 0.29),  # Neck base
        ],
        "UndersuitFabric",
        segments=12,
        squircle=0.24,
    )

    # Armored tactical collar / gorget
    pb.add_curved_plate(
        center=(0, -0.32, 3.78),
        width=0.72,
        height=0.18,
        thickness=0.08,
        curve_x=0.18,
        mat_name="ChassisGunmetal",
        rot_deg=(-18, 0, 0),
        cols=6,
        rows=1,
        taper_top=0.84,
        bevel=0.015,
    )

    # Clavicle tactical harness straps & metallic buckles
    for side in (-1, 1):
        pb.add_box(
            center=(side * 0.45, -0.01, 3.74),
            size=(0.24, 0.72, 0.12),
            mat_name="ArmorCrimson",
            rot_deg=(4, side * -14, 0),
            bevel=0.022,
        )
        pb.add_box(
            center=(side * 0.45, -0.22, 3.79),
            size=(0.12, 0.20, 0.06),
            mat_name="SteelLight",
            rot_deg=(-12, side * -14, 0),
            bevel=0.01,
        )

    # Sculpted tactical ballistic vest / split chest plates (sleeker, form-fitting!)
    for side in (-1, 1):
        pb.add_box(
            center=(side * 0.37, -0.39, 3.38),
            size=(0.58, 0.20, 0.56),
            mat_name="ArmorCrimson",
            rot_deg=(-11, side * -6, side * 14),
            bevel=0.032,
            taper_bot=(0.82, 0.88),
            taper_top=(0.90, 0.90),
        )
        # Layered dark crimson reactive ballistic insert
        pb.add_box(
            center=(side * 0.39, -0.47, 3.41),
            size=(0.40, 0.10, 0.36),
            mat_name="ArmorDarkCrimson",
            rot_deg=(-13, side * -6, side * 14),
            bevel=0.02,
            taper_bot=(0.76, 0.9),
        )
        # Side cummerbund / ribcage armor plates
        pb.add_box(
            center=(side * 0.61, -0.03, 3.06),
            size=(0.14, 0.58, 0.52),
            mat_name="ChassisGunmetal",
            rot_deg=(0, side * 12, 0),
            bevel=0.02,
            taper_bot=(0.84, 0.88),
        )

    # Central sternum housing & glowing tactical core
    pb.add_box(
        center=(0, -0.45, 3.32),
        size=(0.38, 0.18, 0.46),
        mat_name="ChassisGunmetal",
        rot_deg=(-10, 0, 0),
        bevel=0.024,
        taper_bot=(0.74, 0.85),
    )
    pb.add_box(
        center=(0, -0.52, 3.33),
        size=(0.28, 0.08, 0.32),
        mat_name="SteelMedium",
        rot_deg=(-10, 0, 0),
        bevel=0.015,
        taper_bot=(0.75, 0.9),
    )
    em.add_box(
        center=(0, -0.56, 3.34),
        size=(0.19, 0.06, 0.20),
        mat_name="EmissiveVisor",
        rot_deg=(-10, 0, 0),
        bevel=0.012,
        taper_bot=(0.72, 1.0),
    )

    # Segmented athletic abdominal plates (3 overlapping sleek plates)
    for i, (z_pos, w, y_pos) in enumerate([(2.96, 0.72, -0.39), (2.78, 0.65, -0.37), (2.60, 0.60, -0.35)]):
        pb.add_curved_plate(
            center=(0, y_pos, z_pos),
            width=w,
            height=0.14,
            thickness=0.08,
            curve_x=0.11,
            mat_name="ArmorDarkCrimson" if i % 2 == 0 else "ChassisGunmetal",
            rot_deg=(5, 0, 0),
            cols=4,
            rows=1,
            taper_bottom=0.90,
            bevel=0.015,
        )

    # Tactical duty belt + buckle + side utility pouches + contoured hip guards
    pb.add_loft(
        [
            (0, 0.01, 2.30, 0.55, 0.37),
            (0, 0.01, 2.48, 0.56, 0.38),
        ],
        "ChassisGunmetal",
        segments=12,
        squircle=0.45,
    )
    pb.add_box((0, -0.40, 2.39), (0.28, 0.10, 0.19), "SteelLight", bevel=0.018)
    pb.add_box((0, -0.44, 2.39), (0.14, 0.05, 0.10), "ArmorCrimson", bevel=0.008)

    for side in (-1, 1):
        # Tactical magazine/utility pouches on belt
        pb.add_box((side * 0.48, -0.22, 2.36), (0.16, 0.20, 0.24), "ArmorDarkCrimson", rot_deg=(0, 0, side * 24), bevel=0.02)
        pb.add_box((side * 0.56, 0.06, 2.36), (0.16, 0.24, 0.26), "ChassisGunmetal", rot_deg=(0, 0, side * 6), bevel=0.02)
        # Short angled hip armor tasset
        pb.add_box(
            center=(side * 0.58, -0.02, 2.12),
            size=(0.11, 0.44, 0.30),
            mat_name="ArmorCrimson",
            rot_deg=(0, side * 16, 0),
            bevel=0.02,
            taper_bot=(0.8, 0.78),
        )

    # Armored pelvic / groin guard
    pb.add_box(
        center=(0, -0.28, 2.12),
        size=(0.36, 0.26, 0.38),
        mat_name="ArmorDarkCrimson",
        rot_deg=(14, 0, 0),
        bevel=0.028,
        taper_bot=(0.45, 0.72),
    )
    pb.add_box(
        center=(0, 0.34, 2.16),
        size=(0.74, 0.18, 0.34),
        mat_name="ChassisGunmetal",
        rot_deg=(-10, 0, 0),
        bevel=0.025,
        taper_bot=(0.82, 0.85),
    )

    # Sleek Dorsal Paso-Fantasma Thruster Pack
    pb.add_box(
        center=(0, 0.54, 3.30),
        size=(0.94, 0.40, 0.86),
        mat_name="ChassisGunmetal",
        rot_deg=(6, 0, 0),
        bevel=0.036,
        taper_top=(0.86, 0.82),
        taper_bot=(0.76, 0.78),
    )
    pb.add_box(
        center=(0, 0.62, 3.54),
        size=(0.82, 0.28, 0.34),
        mat_name="ArmorCrimson",
        rot_deg=(14, 0, 0),
        bevel=0.028,
        taper_top=(0.80, 0.75),
    )
    for side in (-1, 1):
        pb.add_box(
            center=(side * 0.48, 0.58, 3.28),
            size=(0.20, 0.36, 0.64),
            mat_name="SteelMedium",
            rot_deg=(10, side * 12, side * -8),
            bevel=0.024,
            taper_bot=(0.75, 0.75),
        )
        pb.add_cylinder(
            center=(side * 0.27, 0.57, 2.80),
            radius_top=0.12,
            radius_bot=0.16,
            depth=0.20,
            mat_name="SteelMedium",
            rot_deg=(24, side * -8, 0),
            segments=8,
            bevel=0.012,
        )
        em.add_cylinder(
            center=(side * 0.28, 0.62, 2.71),
            radius_top=0.095,
            radius_bot=0.095,
            depth=0.05,
            mat_name="EmissiveVisor",
            rot_deg=(24, side * -8, 0),
            segments=8,
            bevel=0.004,
        )
    em.add_box(
        center=(0, 0.76, 3.40),
        size=(0.56, 0.08, 0.16),
        mat_name="EmissiveVisor",
        rot_deg=(8, 0, 0),
        bevel=0.012,
    )

    return [
        pb.build_object(PIVOT_TORSO, group_empty, col),
        em.build_object(PIVOT_TORSO, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# 3 & 4. LEGS — Athletic Tactical Soldier Legs & Combat Boots (leftLeg / rightLeg)
# ---------------------------------------------------------------------------
def build_leg(side_name: str, side: int, pivot: Vector, group_empty, col):
    """side = +1 for soldier's Left (+X), -1 for soldier's Right (-X)."""
    pb = PartBuilder(f"{side_name}_Mesh")
    # Subtle natural athletic stance widening slightly from hip (0.36) to boot (0.42)
    x_hip = side * 0.36
    x_knee = side * 0.39
    x_foot = side * 0.42

    # Athletic muscular undersuit leg (longer, leaner human proportions!)
    pb.add_loft(
        [
            (x_foot, 0.02, 0.36, 0.16, 0.18),  # Ankle
            (x_foot * 0.96, 0.06, 0.86, 0.22, 0.24),  # Calf muscle
            (x_knee, 0.00, 1.28, 0.21, 0.22),  # Knee joint
            (x_knee * 0.96, -0.02, 1.76, 0.27, 0.29), # Quad / mid-thigh
            (x_hip, 0.00, 2.26, 0.29, 0.30),   # Hip socket
        ],
        "UndersuitFabric",
        segments=10,
        squircle=0.14,
    )

    # Sculpted curved thigh armor plate (clean clearance outside quad undersuit) + outer tactical guard
    pb.add_curved_plate(
        center=(x_knee * 0.96, -0.30, 1.76),
        width=0.48,
        height=0.62,
        thickness=0.09,
        curve_x=0.17,
        mat_name="ArmorCrimson",
        rot_deg=(-4, side * -3, side * -10),
        cols=4,
        rows=1,
        taper_bottom=0.84,
        bevel=0.018,
    )
    pb.add_box(
        center=(x_knee * 0.96 + side * 0.21, 0.02, 1.76),
        size=(0.12, 0.38, 0.54),
        mat_name="ChassisGunmetal",
        rot_deg=(0, side * -6, 0),
        bevel=0.02,
        taper_bot=(0.85, 0.85),
    )
    # Thigh retention strap
    pb.add_cylinder((x_knee * 0.96, -0.01, 1.64), 0.28, 0.28, 0.07, "SteelMedium", segments=10, bevel=0.008)

    # Sculpted hexagonal tactical knee pad
    pb.add_box(
        center=(x_knee, -0.25, 1.28),
        size=(0.33, 0.18, 0.32),
        mat_name="ArmorDarkCrimson",
        rot_deg=(5, 0, 0),
        bevel=0.032,
        taper_top=(0.80, 0.85),
        taper_bot=(0.74, 0.85),
    )
    pb.add_box(
        center=(x_knee, -0.32, 1.29),
        size=(0.20, 0.07, 0.16),
        mat_name="SteelLight",
        rot_deg=(5, 0, 0),
        bevel=0.015,
    )

    # Contoured armored greaves (sleek athletic lower-leg armor)
    pb.add_curved_plate(
        center=(x_foot * 0.97, -0.21, 0.76),
        width=0.44,
        height=0.74,
        thickness=0.10,
        curve_x=0.15,
        mat_name="ChassisGunmetal",
        rot_deg=(4, 0, 0),
        cols=4,
        rows=1,
        taper_top=0.98,
        taper_bottom=0.80,
        bevel=0.018,
    )
    pb.add_box(
        center=(x_foot * 0.97, -0.27, 0.78),
        size=(0.20, 0.10, 0.60),
        mat_name="ArmorCrimson",
        rot_deg=(5, 0, 0),
        bevel=0.02,
        taper_bot=(0.76, 0.9),
    )
    # Rear calf armor shell
    pb.add_curved_plate(
        center=(x_foot * 0.97, 0.23, 0.82),
        width=0.38,
        height=0.58,
        thickness=0.08,
        curve_x=-0.12,
        mat_name="ChassisGunmetal",
        rot_deg=(-8, 0, 0),
        cols=4,
        rows=1,
        taper_bottom=0.76,
        bevel=0.015,
    )

    # Sleek heavy sci-fi tactical combat boot (planted FLUSH at Z = 0.000!)
    toe_yaw = side * -5.0  # slight natural outward toe angle!
    pb.add_box(
        center=(x_foot, -0.02, 0.28),
        size=(0.42, 0.48, 0.24),
        mat_name="ChassisGunmetal",
        rot_deg=(0, 0, toe_yaw),
        bevel=0.025,
        taper_top=(0.86, 0.88),
    )
    pb.add_box(
        center=(x_foot + side * 0.02, -0.24, 0.20),
        size=(0.42, 0.52, 0.24),
        mat_name="SteelMedium",
        rot_deg=(12, 0, toe_yaw),
        bevel=0.032,
        taper_front=(0.76, 0.60),
    )
    pb.add_box(
        center=(x_foot + side * 0.04, -0.46, 0.14),
        size=(0.36, 0.24, 0.18),
        mat_name="ArmorDarkCrimson",
        rot_deg=(8, 0, toe_yaw),
        bevel=0.028,
        taper_front=(0.74, 0.72),
    )
    # Split tread sole (bottom face sits at EXACTLY Z = 0.000)
    pb.add_box(
        center=(x_foot + side * 0.03, -0.30, 0.05),
        size=(0.44, 0.50, 0.10),
        mat_name="UndersuitFabric",
        rot_deg=(0, 0, toe_yaw),
        bevel=0.012,
        taper_front=(0.80, 1.0),
    )
    pb.add_box(
        center=(x_foot - side * 0.01, 0.13, 0.055),
        size=(0.42, 0.32, 0.11),
        mat_name="UndersuitFabric",
        rot_deg=(0, 0, toe_yaw),
        bevel=0.012,
    )
    pb.add_box((x_foot, -0.04, 0.07), (0.34, 0.18, 0.08), "SteelMedium", rot_deg=(0, 0, toe_yaw), bevel=0.008)
    pb.add_box((x_foot - side * 0.02, 0.24, 0.17), (0.34, 0.12, 0.16), "SteelMedium", rot_deg=(0, 0, toe_yaw), bevel=0.015)

    return [pb.build_object(pivot, group_empty, col)]


# ---------------------------------------------------------------------------
# Sculpted Tactical Pauldron Helper (convex side ALWAYS faces OUT & UP!)
# ---------------------------------------------------------------------------
def add_tactical_pauldron(pb: PartBuilder, side: int, with_hazard: bool = False):
    """
    Builds a form-fitting, downward-curving tactical shoulder pauldron hugging the deltoid.
    side = +1 (Left arm, +X) or -1 (Right arm, -X).
    `add_curved_plate` has its convex face toward -Y; rotating around Z by:
      * side = +1 (+X outward): rot_z = +90 deg turns -Y -> +X!
      * side = -1 (-X outward): rot_z = -90 deg turns -Y -> -X!
    Then tilting outward top-edge inward over the shoulder:
      * side = +1: rot_y = -24 deg tilts top toward -X (over the shoulder!)
      * side = -1: rot_y = +24 deg tilts top toward +X (over the shoulder!)
    """
    rz = 90.0 if side == +1 else -90.0
    ry = -26.0 if side == +1 else 26.0

    # Main ergonomic deltoid shell hugging the shoulder & upper bicep
    pb.add_curved_plate(
        center=(side * 1.13, 0.0, 3.54),
        width=0.74 if side == +1 else 0.78,
        height=0.66 if side == +1 else 0.70,
        thickness=0.11,
        curve_x=0.20,
        curve_z=0.12,
        mat_name="ArmorCrimson",
        rot_deg=(0, ry, rz),
        cols=5,
        rows=3,
        taper_top=0.80,
        taper_bottom=1.02,
        point_bottom=0.07,
        bevel=0.02,
    )
    # Sleek upper shoulder crown armor cap hugging flush over the deltoid (no fin poke-out)
    pb.add_box(
        center=(side * 0.98, 0.0, 3.74),
        size=(0.44 if side == +1 else 0.48, 0.56, 0.14),
        mat_name="ArmorDarkCrimson",
        rot_deg=(0, side * 24, 0),
        bevel=0.032,
        taper_top=(0.82, 0.84),
    )

    if with_hazard:
        # Clean yellow industrial hazard accent strip flush on the outer pauldron face
        pb.add_curved_plate(
            center=(side * 1.21, 0.0, 3.58),
            width=0.64,
            height=0.12,
            thickness=0.045,
            curve_x=0.20,
            curve_z=0.02,
            mat_name="HazardYellow",
            rot_deg=(0, ry, rz),
            cols=5,
            rows=1,
            bevel=0.008,
        )
    else:
        # Right heavy assault pauldron steel lip trim
        pb.add_curved_plate(
            center=(side * 1.23, 0.0, 3.28),
            width=0.72,
            height=0.10,
            thickness=0.06,
            curve_x=0.19,
            curve_z=0.02,
            mat_name="SteelLight",
            rot_deg=(0, ry * 0.75, rz),
            cols=5,
            rows=1,
            bevel=0.008,
        )


# ---------------------------------------------------------------------------
# 5. LEFT ARM + TACTICAL ASSAULT BUCKLER SHIELD (Group: leftArm, +X side)
# ---------------------------------------------------------------------------
def build_left_arm(group_empty, col):
    arm = PartBuilder("LeftArm_Mesh")
    shield = PartBuilder("LeftShield_Mesh")
    sh_em = PartBuilder("LeftShield_Emissive")

    # Deltoid undersuit socket
    arm.add_sphere((0.90, 0.0, 3.52), 0.25, "UndersuitFabric")
    add_tactical_pauldron(arm, side=+1, with_hazard=True)

    # Athletic upper arm -> elbow -> braced forearm
    arm.add_loft(
        [
            (0.96, 0.00, 3.52, 0.22, 0.22),
            (1.06, -0.06, 3.16, 0.20, 0.20),
            (1.12, -0.16, 2.82, 0.18, 0.18),
        ],
        "UndersuitFabric",
        segments=10,
    )
    # Bicep armor guard
    arm.add_box((1.10, -0.05, 3.16), (0.24, 0.36, 0.38), "ChassisGunmetal", rot_deg=(12, 8, 0), bevel=0.024)
    # Elbow pad
    arm.add_box((1.15, -0.02, 2.78), (0.26, 0.22, 0.22), "ArmorDarkCrimson", rot_deg=(28, 0, 0), bevel=0.026)

    # Forearm running forward to shield handle
    arm.add_loft(
        [
            (1.12, -0.18, 2.82, 0.18, 0.18, 74),
            (1.14, -0.50, 2.72, 0.19, 0.19, 74),
            (1.16, -0.82, 2.62, 0.15, 0.15, 74),
        ],
        "UndersuitFabric",
        segments=10,
    )
    arm.add_box(
        center=(1.16, -0.50, 2.72),
        size=(0.32, 0.54, 0.30),
        mat_name="ChassisGunmetal",
        rot_deg=(-16, 0, -4),
        bevel=0.028,
        taper_front=(0.82, 0.82),
    )
    # Tactical gloved fist gripping shield handle
    arm.add_box((1.16, -0.86, 2.60), (0.24, 0.26, 0.24), "SteelMedium", rot_deg=(-16, 0, 0), bevel=0.03)

    # --- TACTICAL ASSAULT KITE-BUCKLER SHIELD (hugged tightly to left forearm) ---
    sh_center = Vector((1.40, -0.78, 2.62))
    sh_rot = Euler((math.radians(-14), math.radians(10), math.radians(-26)), "XYZ").to_matrix().to_4x4()

    def sh_xform(local_pos, local_rot=(0, 0, 0)):
        m = Matrix.Translation(sh_center) @ sh_rot @ Matrix.Translation(Vector(local_pos))
        e = (sh_rot.to_euler().to_matrix() @ Euler([math.radians(a) for a in local_rot], "XYZ").to_matrix()).to_euler()
        return m.to_translation(), tuple(math.degrees(a) for a in e)

    # Forearm clamp bracket
    pos, rot = sh_xform((-0.13, 0.0, 0.0))
    shield.add_box(pos, (0.14, 0.58, 0.38), "ChassisGunmetal", rot_deg=rot, bevel=0.018)

    # Main angular kite-shield body
    outer_profile = [
        (-0.54, 0.66),
        (0.54, 0.66),
        (0.60, 0.24),
        (0.46, -0.42),
        (0.00, -0.92),
        (-0.46, -0.42),
        (-0.60, 0.24),
    ]
    pos, rot = sh_xform((0.0, 0.0, 0.0))
    shield.add_polygon_extrude(outer_profile, thickness=0.14, plane="YZ", center=pos, mat_name="ArmorDarkCrimson", rot_deg=rot, bevel=0.024)

    # Recessed brushed-steel central armor plate
    inner_profile = [
        (-0.40, 0.52),
        (0.40, 0.52),
        (0.44, 0.18),
        (0.32, -0.32),
        (0.00, -0.68),
        (-0.32, -0.32),
        (-0.44, 0.18),
    ]
    pos, rot = sh_xform((0.07, 0.0, 0.0))
    shield.add_polygon_extrude(inner_profile, thickness=0.07, plane="YZ", center=pos, mat_name="SteelMedium", rot_deg=rot, bevel=0.016)

    # Top armored brow + yellow hazard bar
    pos, rot = sh_xform((0.09, 0.0, 0.56))
    shield.add_box(pos, (0.11, 1.02, 0.15), "ArmorCrimson", rot_deg=rot, bevel=0.018)
    pos, rot = sh_xform((0.12, 0.0, 0.41))
    shield.add_box(pos, (0.055, 0.84, 0.12), "HazardYellow", rot_deg=rot, bevel=0.008)

    # Central energy emitter housing + 4 steel armor bolts
    pos, rot = sh_xform((0.12, 0.0, 0.02), (0, 90, 0))
    shield.add_cylinder(pos, 0.22, 0.27, 0.09, "SteelLight", rot_deg=rot, segments=8, bevel=0.012)
    for ry, rz in [(-0.32, 0.24), (0.32, 0.24), (-0.22, -0.28), (0.22, -0.28)]:
        pos, rot = sh_xform((0.12, ry, rz), (0, 90, 0))
        shield.add_cylinder(pos, 0.05, 0.06, 0.045, "SteelLight", rot_deg=rot, segments=6, bevel=0.006)

    # Glowing energy deflector core
    pos, rot = sh_xform((0.165, 0.0, 0.02), (0, 90, 0))
    sh_em.add_cylinder(pos, 0.14, 0.16, 0.06, "EmissiveBlade", rot_deg=rot, segments=8, bevel=0.008)

    return [
        arm.build_object(PIVOT_LEFT_ARM, group_empty, col),
        shield.build_object(PIVOT_LEFT_ARM, group_empty, col),
        sh_em.build_object(PIVOT_LEFT_ARM, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# 6. RIGHT ARM + TACTICAL CYBER-SWORD (Group: rightArm, -X side)
# ---------------------------------------------------------------------------
def build_right_arm(group_empty, col):
    arm = PartBuilder("RightArm_Mesh")
    hilt = PartBuilder("Sword_Hilt")
    blade_body = PartBuilder("BladeBody")
    blade_tip = PartBuilder("BladeTip")
    blade_edge = PartBuilder("BladeEdge")

    # Deltoid undersuit socket
    arm.add_sphere((-0.90, 0.0, 3.52), 0.25, "UndersuitFabric")
    add_tactical_pauldron(arm, side=-1, with_hazard=False)

    # Athletic upper arm -> elbow -> sword-bearing forearm
    arm.add_loft(
        [
            (-0.96, 0.00, 3.52, 0.22, 0.22),
            (-1.08, -0.05, 3.16, 0.20, 0.20),
            (-1.14, -0.14, 2.82, 0.18, 0.18),
        ],
        "UndersuitFabric",
        segments=10,
    )
    arm.add_box((-1.12, -0.04, 3.16), (0.24, 0.38, 0.38), "ChassisGunmetal", rot_deg=(12, -8, 0), bevel=0.024)
    arm.add_box((-1.16, 0.00, 2.78), (0.26, 0.22, 0.22), "ArmorDarkCrimson", rot_deg=(28, 0, 0), bevel=0.026)

    # Forearm angled forward holding the cyber-sword
    arm.add_loft(
        [
            (-1.14, -0.16, 2.82, 0.18, 0.18, 70),
            (-1.16, -0.50, 2.68, 0.19, 0.19, 70),
            (-1.18, -0.84, 2.54, 0.15, 0.15, 70),
        ],
        "UndersuitFabric",
        segments=10,
    )
    arm.add_box(
        center=(-1.16, -0.50, 2.68),
        size=(0.34, 0.56, 0.32),
        mat_name="ChassisGunmetal",
        rot_deg=(-18, 0, 4),
        bevel=0.028,
        taper_front=(0.82, 0.82),
    )
    arm.add_box((-1.20, -0.50, 2.80), (0.14, 0.44, 0.10), "ArmorCrimson", rot_deg=(-18, 0, 4), bevel=0.016)

    # Armored gauntlet fist closed tightly around sword grip
    arm.add_box((-1.18, -0.90, 2.50), (0.25, 0.28, 0.25), "SteelMedium", rot_deg=(-14, 0, 0), bevel=0.03)
    arm.add_box((-1.22, -0.94, 2.58), (0.20, 0.20, 0.09), "ArmorDarkCrimson", rot_deg=(-14, 0, 0), bevel=0.015)

    # --- TACTICAL CYBER-SWORD (extends forward along -Y in Blender = -Z in Roblox) ---
    sw_origin = Vector((-1.18, -0.92, 2.50))
    sw_rot = Euler((math.radians(8), 0.0, math.radians(-6)), "XYZ").to_matrix().to_4x4()

    def sw_xform(local_pos, local_rot=(0, 0, 0)):
        m = Matrix.Translation(sw_origin) @ sw_rot @ Matrix.Translation(Vector(local_pos))
        e = (sw_rot.to_euler().to_matrix() @ Euler([math.radians(a) for a in local_rot], "XYZ").to_matrix()).to_euler()
        return m.to_translation(), tuple(math.degrees(a) for a in e)

    # Wrapped ergonomic grip + faceted pommel
    pos, rot = sw_xform((0.0, 0.06, 0.0), (90, 0, 0))
    hilt.add_cylinder(pos, 0.08, 0.088, 0.58, "UndersuitFabric", rot_deg=rot, segments=8, bevel=0.008)
    pos, rot = sw_xform((0.0, 0.40, 0.0), (90, 0, 0))
    hilt.add_cylinder(pos, 0.13, 0.10, 0.18, "SteelMedium", rot_deg=rot, segments=8, bevel=0.014)
    pos, rot = sw_xform((0.0, 0.51, 0.0))
    hilt.add_box(pos, (0.12, 0.12, 0.12), "ArmorCrimson", rot_deg=(8, 45, -6), bevel=0.016)

    # Tactical swept crossguard
    pos, rot = sw_xform((0.0, -0.25, 0.0))
    hilt.add_box(pos, (0.22, 0.22, 0.54), "ArmorDarkCrimson", rot_deg=rot, bevel=0.024)
    pos, rot = sw_xform((0.0, -0.33, 0.34), (-28, 0, 0))
    hilt.add_box(pos, (0.14, 0.18, 0.34), "SteelLight", rot_deg=rot, bevel=0.016, taper_top=(0.7, 0.7))
    pos, rot = sw_xform((0.0, -0.33, -0.34), (28, 0, 0))
    hilt.add_box(pos, (0.14, 0.18, 0.36), "SteelLight", rot_deg=rot, bevel=0.016, taper_bot=(0.7, 0.7))
    pos, rot = sw_xform((0.0, -0.43, 0.08))
    hilt.add_box(pos, (0.18, 0.22, 0.18), "ChassisGunmetal", rot_deg=rot, bevel=0.016)

    # `BladeBody`: dark gunmetal spine + machined vent notches + brushed steel blade body
    spine_pts = [
        (-0.36, 0.18),
        (-2.46, 0.14),
        (-2.40, 0.02),
        (-0.36, 0.03),
    ]
    pos, rot = sw_xform((0.0, 0.0, 0.0))
    blade_body.add_polygon_extrude(spine_pts, thickness=0.13, plane="YZ", center=pos, mat_name="ChassisGunmetal", rot_deg=rot, bevel=0.012)

    for vy in (-0.80, -1.22, -1.64, -2.06):
        p_v, r_v = sw_xform((0.0, vy, 0.16))
        blade_body.add_box(p_v, (0.155, 0.15, 0.055), "SteelMedium", rot_deg=r_v, bevel=0.006)

    body_pts = [
        (-0.36, 0.06),
        (-2.48, 0.04),
        (-2.56, -0.17),
        (-0.36, -0.20),
    ]
    pos, rot = sw_xform((0.0, 0.0, 0.0))
    blade_body.add_polygon_extrude(body_pts, thickness=0.09, plane="YZ", center=pos, mat_name="SteelLight", rot_deg=rot, bevel=0.014)

    # `BladeTip`: sharp angled tanto cyber-point
    tip_pts = [
        (-2.44, 0.14),
        (-2.72, 0.08),
        (-3.12, -0.14),
        (-2.54, -0.17),
    ]
    pos, rot = sw_xform((0.0, 0.0, 0.0))
    blade_tip.add_polygon_extrude(tip_pts, thickness=0.08, plane="YZ", center=pos, mat_name="SteelLight", rot_deg=rot, bevel=0.012)

    # `BladeEdge`: flush razor-sharp glowing plasma edge terminating cleanly at the steel point
    edge_pts = [
        (-0.36, -0.18),
        (-2.56, -0.15),
        (-3.11, -0.145),
        (-2.59, -0.25),
        (-0.36, -0.28),
    ]
    pos, rot = sw_xform((0.0, 0.0, 0.0))
    blade_edge.add_polygon_extrude(edge_pts, thickness=0.054, plane="YZ", center=pos, mat_name="EmissiveBlade", rot_deg=rot, bevel=0.01)

    return [
        arm.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        hilt.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        blade_body.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        blade_tip.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        blade_edge.build_object(PIVOT_RIGHT_ARM, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# Assemble Model Hierarchy
# ---------------------------------------------------------------------------
def build_sentinel():
    scene = bpy.context.scene
    root_col = bpy.data.collections.new("EnemyMelee")
    scene.collection.children.link(root_col)

    def make_empty(name, loc, parent=None, group_attr=None):
        emp = bpy.data.objects.new(name, None)
        emp.empty_display_type = "ARROWS"
        emp.empty_display_size = 0.22
        root_col.objects.link(emp)
        if parent is not None:
            emp.parent = parent
            emp.location = loc - parent.matrix_world.translation
        else:
            emp.location = loc
        if group_attr:
            emp["Group"] = group_attr
        return emp

    body = make_empty("Body", PIVOT_BODY)
    bpy.context.view_layer.update()

    g_torso = make_empty("Group_torso", PIVOT_TORSO, body, "torso")
    g_head = make_empty("Group_head", PIVOT_HEAD, body, "head")
    g_lleg = make_empty("Group_leftLeg", PIVOT_LEFT_LEG, body, "leftLeg")
    g_rleg = make_empty("Group_rightLeg", PIVOT_RIGHT_LEG, body, "rightLeg")
    g_larm = make_empty("Group_leftArm", PIVOT_LEFT_ARM, body, "leftArm")
    g_rarm = make_empty("Group_rightArm", PIVOT_RIGHT_ARM, body, "rightArm")
    bpy.context.view_layer.update()

    all_meshes = []
    all_meshes += build_head(g_head, root_col)
    all_meshes += build_torso(g_torso, root_col)
    all_meshes += build_leg("LeftLeg", +1, PIVOT_LEFT_LEG, g_lleg, root_col)
    all_meshes += build_leg("RightLeg", -1, PIVOT_RIGHT_LEG, g_rleg, root_col)
    all_meshes += build_left_arm(g_larm, root_col)
    all_meshes += build_right_arm(g_rarm, root_col)

    bpy.context.view_layer.update()

    total_tris = 0
    min_co = Vector((1e9, 1e9, 1e9))
    max_co = Vector((-1e9, -1e9, -1e9))
    for obj in all_meshes:
        eval_obj = obj.evaluated_get(bpy.context.evaluated_depsgraph_get())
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
        print(f"  mesh {obj.name:20s} -> {tris:5d} tris (parent={obj.parent.name})")

    dims = max_co - min_co
    print(f"TOTAL TRIS: {total_tris}")
    print(f"BOUNDS X:[{min_co.x:.3f}, {max_co.x:.3f}] Y:[{min_co.y:.3f}, {max_co.y:.3f}] Z:[{min_co.z:.3f}, {max_co.z:.3f}]")
    print(f"DIMENSIONS: W={dims.x:.3f} x D={dims.y:.3f} x H={dims.z:.3f} studs")
    return body, all_meshes, total_tris, dims


# ---------------------------------------------------------------------------
# Studio Lighting & Multi-Angle Preview Renders
# ---------------------------------------------------------------------------
def setup_render_studio():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1024
    scene.render.resolution_y = 1024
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

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=9.0, depth=0.1, location=(0, 0, -0.05))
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
        ld.energy = energy
        ld.size = size
        ld.color = color
        lo = bpy.data.objects.new(name, ld)
        studio_col.objects.link(lo)
        lo.location = Vector(loc)
        direction = Vector(target) - Vector(loc)
        lo.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        return lo

    add_area_light("KeyLight", (-4.8, -5.8, 7.2), (0, 0, 2.5), 540, 4.0, (1.0, 0.96, 0.92))
    add_area_light("FillLight", (5.5, -3.5, 4.4), (0, 0, 2.5), 220, 5.0, (0.72, 0.86, 1.0))
    add_area_light("RimLight", (2.5, 6.2, 6.2), (0, 0, 2.6), 460, 3.5, (0.85, 0.92, 1.0))

    cam_data = bpy.data.cameras.new("RenderCam")
    cam_data.lens = 52
    cam_obj = bpy.data.objects.new("RenderCam", cam_data)
    studio_col.objects.link(cam_obj)
    scene.camera = cam_obj

    return studio_col, cam_obj


def render_views(cam_obj):
    scene = bpy.context.scene
    views = [
        ("01_front_34", (-4.5, -7.4, 3.7), (0.0, -0.25, 2.45), 50),
        ("02_isometric_game", (6.0, -6.8, 7.8), (0.0, -0.35, 2.30), 54),
        ("03_front", (0.0, -8.6, 2.65), (0.0, -0.2, 2.50), 54),
        ("04_back_34", (4.8, 6.8, 4.1), (0.0, 0.1, 2.50), 50),
    ]
    for name, loc, target, lens in views:
        cam_obj.data.lens = lens
        cam_obj.location = Vector(loc)
        direction = Vector(target) - Vector(loc)
        cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        out_path = os.path.join(RENDER_DIR, f"EnemyMelee_{name}.png")
        scene.render.filepath = out_path
        bpy.ops.render.render(write_still=True)
        print(f"Rendered: {out_path}")


def export_clean_assets(studio_col):
    for obj in list(studio_col.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(studio_col)

    bpy.ops.object.select_all(action="DESELECT")
    enemy_col = bpy.data.collections["EnemyMelee"]
    for obj in enemy_col.all_objects:
        obj.select_set(True)

    bpy.ops.export_scene.fbx(
        filepath=FBX_OUT,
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
    print(f"Exported FBX: {FBX_OUT}")

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"Saved BLEND: {BLEND_OUT}")


def main():
    clear_scene()
    create_materials()
    build_sentinel()
    studio_col, cam_obj = setup_render_studio()
    render_views(cam_obj)
    export_clean_assets(studio_col)


if __name__ == "__main__":
    main()
