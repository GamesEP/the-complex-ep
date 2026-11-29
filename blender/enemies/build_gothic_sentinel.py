"""
Builds the Gothic-Cyberpunk Faceted Low-Poly Sentinel (`EnemyGothicSentinel`) in Blender 5.3,
faithfully sculpted from the user's concept reference:
  - Hooded dark-iron skull-knight helmet with piercing crown spikes & glowing crimson V-eyes
  - Layered gothic ribcage crimson/iron cuirass with cyberpunk amber flank cables
  - Asymmetric tattered low-poly cloth cloak billowing over the left shoulder & tattered tabard
  - Aggressive spiked right pauldron & spiked vambrace wielding a serrated rune-core greatsword
  - Tall ribbed gothic kite shield with glowing T-rune emblem & spiked forged-iron rim
  - Spiked gothic thigh tassets, winged knee poleyns, fluted greaves & pointed sabatons

Technical & Roblox compatibility:
  - Total height: ~5.1 studs (soles flush at Z = 0.000, Body root at Z = 2.50).
  - Separated into the exact 6 `EnemyAnimator` Motor6D groups (`Group_head`, `Group_torso`,
    `Group_leftLeg`, `Group_rightLeg`, `Group_leftArm`, `Group_rightArm`), plus `BladeBody` /
    `BladeTip` / `BladeEdge` and separate emissive meshes for Roblox `Neon` material.
  - Crisp faceted flat-shaded low-poly style matching the reference artwork (< 10,000 tris).

Run via:
    blender --background --python blender/enemies/build_gothic_sentinel.py
"""

import math
import os
import bpy
import bmesh
from mathutils import Vector, Matrix, Euler


SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
BLEND_OUT = os.path.join(SCRIPT_DIR, "EnemyGothicSentinel.blend")
FBX_OUT = os.path.join(SCRIPT_DIR, "EnemyGothicSentinel.fbx")
RENDER_DIR = os.path.join(SCRIPT_DIR, "renders")
os.makedirs(RENDER_DIR, exist_ok=True)


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def rgb(r: int, g: int, b: int):
    return (srgb_to_linear(r / 255.0), srgb_to_linear(g / 255.0), srgb_to_linear(b / 255.0), 1.0)


MAT_SPECS = {
    "GothicCrimson": {"color": rgb(142, 24, 28), "metallic": 0.72, "roughness": 0.36},
    "GothicBloodDark": {"color": rgb(84, 14, 18), "metallic": 0.68, "roughness": 0.44},
    "ForgedIron": {"color": rgb(56, 52, 60), "metallic": 0.86, "roughness": 0.36},
    "IronHighlight": {"color": rgb(96, 90, 102), "metallic": 0.90, "roughness": 0.28},
    "DarkUndersuit": {"color": rgb(24, 22, 28), "metallic": 0.22, "roughness": 0.72},
    "CloakBrown": {"color": rgb(82, 64, 54), "metallic": 0.04, "roughness": 0.88},
    "CloakDark": {"color": rgb(52, 40, 35), "metallic": 0.04, "roughness": 0.90},
    "CyberCable": {"color": rgb(218, 156, 36), "metallic": 0.25, "roughness": 0.42},
    "EmissiveRed": {
        "color": rgb(255, 42, 24),
        "metallic": 0.0,
        "roughness": 0.10,
        "emission": rgb(255, 48, 22),
        "emission_strength": 11.0,
    },
    "EmissiveHotCore": {
        "color": rgb(255, 118, 52),
        "metallic": 0.0,
        "roughness": 0.10,
        "emission": rgb(255, 112, 42),
        "emission_strength": 13.0,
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


# ---------------------------------------------------------------------------
# Faceted Low-Poly BMesh Sculpting Builder
# ---------------------------------------------------------------------------
class FacetedBuilder:
    """Builds sharp, crisp, flat-shaded low-poly gothic hard-surface & tattered cloth geometry."""

    def __init__(self, name: str):
        self.name = name
        self.bm = bmesh.new()
        self.mat_list = []

    def _mat_idx(self, mat_name: str) -> int:
        mat = MATERIALS[mat_name]
        if mat not in self.mat_list:
            self.mat_list.append(mat)
        return self.mat_list.index(mat)

    def _merge(self, sub: bmesh.types.BMesh, mat_name: str, smooth: bool = False):
        bmesh.ops.recalc_face_normals(sub, faces=sub.faces)
        idx = self._mat_idx(mat_name)
        vmap = {v: self.bm.verts.new(v.co) for v in sub.verts}
        for f in sub.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
                nf.material_index = idx
                nf.smooth = smooth
            except ValueError:
                pass
        sub.free()

    def add_box(
        self,
        center,
        size,
        mat_name: str,
        rot_deg=(0.0, 0.0, 0.0),
        bevel: float = 0.014,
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
            bmesh.ops.bevel(sub, geom=list(sub.edges), offset=bevel, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)

        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(center)) @ rot, verts=sub.verts)
        self._merge(sub, mat_name, smooth=False)

    def add_spike(self, base_pos, direction, length: float, base_radius: float, mat_name: str, sides: int = 4, curve_z: float = 0.0):
        """Creates a razor-sharp faceted gothic armor spike oriented along `direction`."""
        sub = bmesh.new()
        d = Vector(direction).normalized()
        rot_q = Vector((0, 0, 1)).rotation_difference(d)

        # Base ring, mid-taper ring (optional slight upward/outward curve), sharp tip
        rings = []
        for frac, rad_scale, cz in [(0.0, 1.0, 0.0), (0.45, 0.54, curve_z * 0.35), (1.0, 0.0, curve_z)]:
            if rad_scale <= 1e-4:
                tip = sub.verts.new((0.0, cz, length))
                rings.append([tip])
            else:
                r = base_radius * rad_scale
                ring = []
                for i in range(sides):
                    ang = (i / sides) * math.tau + math.pi / sides
                    ring.append(sub.verts.new((math.cos(ang) * r, math.sin(ang) * r + cz, frac * length)))
                rings.append(ring)

        # Base cap
        sub.faces.new(list(reversed(rings[0])))
        # Mid segment
        for i in range(sides):
            ni = (i + 1) % sides
            sub.faces.new((rings[0][i], rings[0][ni], rings[1][ni], rings[1][i]))
        # Tip pyramid
        tip_v = rings[2][0]
        for i in range(sides):
            ni = (i + 1) % sides
            sub.faces.new((rings[1][i], rings[1][ni], tip_v))

        xform = Matrix.Translation(Vector(base_pos)) @ rot_q.to_matrix().to_4x4()
        bmesh.ops.transform(sub, matrix=xform, verts=sub.verts)
        self._merge(sub, mat_name, smooth=False)

    def add_loft(self, sections, mat_name: str, segments: int = 8, cap_ends: bool = True, squircle: float = 0.0):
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
                    p = 2.0 + squircle * 2.0
                    denom = (abs(ca) ** p + abs(sa) ** p) ** (1.0 / p)
                    ca /= max(denom, 1e-6)
                    sa /= max(denom, 1e-6)
                lx, ly, lz = ca * rx, sa * ry, 0.0
                if abs(tilt_x) > 1e-6:
                    ly, lz = ly * math.cos(tilt_x) - lz * math.sin(tilt_x), ly * math.sin(tilt_x) + lz * math.cos(tilt_x)
                ring.append(sub.verts.new((cx + lx, cy + ly, cz + lz)))
            rings.append(ring)

        for r_idx in range(len(rings) - 1):
            r0, r1 = rings[r_idx], rings[r_idx + 1]
            for i in range(segments):
                ni = (i + 1) % segments
                sub.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
        if cap_ends:
            sub.faces.new(list(reversed(rings[0])))
            sub.faces.new(rings[-1])
        self._merge(sub, mat_name, smooth=False)

    def add_tube_path(self, points, radius: float, mat_name: str, segments: int = 6):
        """Creates a faceted cyberpunk cable/rib following a 3D polyline."""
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
            r_cur = radius * (0.72 if idx in (0, len(pts) - 1) else 1.0)
            ring = []
            for i in range(segments):
                ang = (i / segments) * math.tau
                offset = (side1 * math.cos(ang) + side2 * math.sin(ang)) * r_cur
                ring.append(sub.verts.new(pt + offset))
            rings.append(ring)

        for r_idx in range(len(rings) - 1):
            r0, r1 = rings[r_idx], rings[r_idx + 1]
            for i in range(segments):
                ni = (i + 1) % segments
                sub.faces.new((r0[i], r0[ni], r1[ni], r1[i]))
        sub.faces.new(list(reversed(rings[0])))
        sub.faces.new(rings[-1])
        self._merge(sub, mat_name, smooth=False)

    def add_faceted_cloth_grid(self, grid_pts, thickness: float, mat_name: str, triangulate: bool = True):
        """
        Creates a dramatic, jagged, faceted low-poly cloth shell (cloak, hood, tattered tabard)
        from a 2D array of 3D surface points `grid_pts[row][col]`, solidified cleanly by `thickness`.
        """
        sub = bmesh.new()
        rows = len(grid_pts)
        cols = len(grid_pts[0])
        top_v = []
        bot_v = []

        # Compute approximate local normals per grid vertex
        for r in range(rows):
            t_row = []
            b_row = []
            for c in range(cols):
                p = Vector(grid_pts[r][c])
                pr = Vector(grid_pts[min(r + 1, rows - 1)][c]) - Vector(grid_pts[max(r - 1, 0)][c])
                pc = Vector(grid_pts[r][min(c + 1, cols - 1)]) - Vector(grid_pts[r][max(c - 1, 0)])
                n = pr.cross(pc)
                if n.length < 1e-6:
                    n = Vector((0, 0, 1))
                else:
                    n.normalize()
                t_row.append(sub.verts.new(p + n * (thickness * 0.5)))
                b_row.append(sub.verts.new(p - n * (thickness * 0.5)))
            top_v.append(t_row)
            bot_v.append(b_row)

        for r in range(rows - 1):
            for c in range(cols - 1):
                if triangulate:
                    # Alternating diagonal triangulation creates authentic crisp low-poly cloth facets!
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
                else:
                    sub.faces.new((top_v[r][c], top_v[r][c + 1], top_v[r + 1][c + 1], top_v[r + 1][c]))
                    sub.faces.new((bot_v[r][c + 1], bot_v[r][c], bot_v[r + 1][c], bot_v[r + 1][c + 1]))

        # Border rims
        for c in range(cols - 1):
            sub.faces.new((bot_v[0][c], bot_v[0][c + 1], top_v[0][c + 1], top_v[0][c]))
            sub.faces.new((top_v[rows - 1][c], top_v[rows - 1][c + 1], bot_v[rows - 1][c + 1], bot_v[rows - 1][c]))
        for r in range(rows - 1):
            sub.faces.new((bot_v[r][0], top_v[r][0], top_v[r + 1][0], bot_v[r + 1][0]))
            sub.faces.new((top_v[r][cols - 1], bot_v[r][cols - 1], bot_v[r + 1][cols - 1], top_v[r + 1][cols - 1]))

        self._merge(sub, mat_name, smooth=False)

    def add_polygon_extrude(self, points_2d, thickness: float, plane: str, center, mat_name: str, rot_deg=(0.0, 0.0, 0.0), bevel: float = 0.01):
        sub = bmesh.new()
        half = thickness * 0.5
        v_a, v_b = [], []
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
            bmesh.ops.bevel(sub, geom=list(sub.edges), offset=bevel, segments=1, profile=0.5, affect="EDGES", clamp_overlap=True)
        rot = Euler([math.radians(a) for a in rot_deg], "XYZ").to_matrix().to_4x4()
        bmesh.ops.transform(sub, matrix=Matrix.Translation(Vector(center)) @ rot, verts=sub.verts)
        self._merge(sub, mat_name, smooth=False)

    def add_diamond_blade_section(self, profile_pts, half_width_fn, center, rot_deg, mat_name: str):
        """Creates a razor-sharp diamond-cross-section sword blade along Y-Z (beveled to sharp edges!)."""
        # Simple extruded sharp-edge blade via 2D profile with pinched edge thickness
        sub = bmesh.new()
        # Use polygon extrude with aggressive bevel to get crisp gothic diamond edge
        self.add_polygon_extrude(profile_pts, half_width_fn, "YZ", center, mat_name, rot_deg=rot_deg, bevel=half_width_fn * 0.36)
        sub.free()

    def build_object(self, pivot_world: Vector, parent_obj, collection) -> bpy.types.Object:
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation(-pivot_world), verts=self.bm.verts)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        mesh = bpy.data.meshes.new(self.name)
        self.bm.to_mesh(mesh)
        self.bm.free()

        for mat in self.mat_list:
            mesh.materials.append(mat)

        obj = bpy.data.objects.new(self.name, mesh)
        collection.objects.link(obj)
        obj.parent = parent_obj
        obj.location = Vector((0.0, 0.0, 0.0))
        return obj


# ---------------------------------------------------------------------------
# Heroic Gothic Knight Pivots (~5.15 studs tall, feet flush at Z = 0.000)
# ---------------------------------------------------------------------------
PIVOT_BODY = Vector((0.0, 0.0, 2.50))
PIVOT_TORSO = Vector((0.0, 0.0, 2.40))
PIVOT_HEAD = Vector((0.0, -0.04, 3.92))
PIVOT_LEFT_LEG = Vector((0.38, 0.0, 2.28))   # Soldier's LEFT (+X -> Shield side)
PIVOT_RIGHT_LEG = Vector((-0.38, 0.0, 2.28)) # Soldier's RIGHT (-X -> Sword side)
PIVOT_LEFT_ARM = Vector((0.98, 0.0, 3.60))   # Shield arm (+X)
PIVOT_RIGHT_ARM = Vector((-0.98, 0.0, 3.60)) # Sword arm (-X)


# ---------------------------------------------------------------------------
# 1. HEAD — Hooded Spiked Gothic Skull-Knight Helmet & Glowing V-Eyes
# ---------------------------------------------------------------------------
def build_head(group_empty, col):
    pb = FacetedBuilder("Head_Helmet")
    em = FacetedBuilder("Head_Eyes")

    # Armored dark neck & gorget base
    pb.add_loft(
        [
            (0, 0.02, 3.76, 0.25, 0.25),
            (0, 0.00, 3.94, 0.22, 0.23),
            (0, -0.02, 4.10, 0.24, 0.26),
        ],
        "DarkUndersuit",
        segments=8,
    )

    # Recessed dark-iron skull-knight inner helm & tapered jaw faceplate (compact so hood clears cleanly)
    pb.add_loft(
        [
            (0, -0.08, 4.02, 0.16, 0.22),  # Pointed knight chin
            (0, -0.04, 4.24, 0.26, 0.34),  # Jaw / grille
            (0, -0.02, 4.46, 0.30, 0.36),  # Cheekbones / brow
            (0, 0.01, 4.68, 0.28, 0.33),   # Upper helm
            (0, 0.03, 4.80, 0.15, 0.18),   # Crown
        ],
        "DarkUndersuit",
        segments=8,
    )

    # Sculpted gothic crimson & iron faceplate mask (central ridge + vertical ventilator grille bars!)
    # Central sharp vertical nasal-brow blade
    nose_pts = [(-0.44, 4.58), (-0.49, 4.42), (-0.43, 4.04), (-0.34, 4.08), (-0.34, 4.56)]
    pb.add_polygon_extrude(nose_pts, 0.08, "YZ", (0, 0, 0), "ForgedIron", bevel=0.01)
    # Brow crest diamond crown on forehead
    pb.add_box((0, -0.42, 4.58), (0.34, 0.14, 0.16), "GothicCrimson", rot_deg=(-14, 0, 0), bevel=0.014, taper_top=(0.6, 0.7))

    # Slatted vertical gothic mask bars (3 per cheek curving around jaw like the reference!)
    for side in (-1, 1):
        # Upper angry cheekbone armor plate
        pb.add_box(
            center=(side * 0.22, -0.36, 4.34),
            size=(0.18, 0.14, 0.14),
            mat_name="GothicCrimson",
            rot_deg=(12, side * 14, side * -28),
            bevel=0.012,
        )
        # 3 vertical gothic jaw grille ribs per side
        for idx_bar, (bx, by, h_bar, yaw) in enumerate([
            (0.085, -0.41, 0.30, -10),
            (0.175, -0.37, 0.28, -26),
            (0.255, -0.30, 0.25, -44),
        ]):
            pb.add_box(
                center=(side * bx, by, 4.18),
                size=(0.055, 0.075, h_bar),
                mat_name="ForgedIron" if idx_bar % 2 == 0 else "GothicCrimson",
                rot_deg=(14, 0, side * yaw),
                bevel=0.008,
                taper_bot=(0.7, 0.7),
            )
        # Angry angular brow guard overhanging the glowing red eyes
        pb.add_box(
            center=(side * 0.16, -0.42, 4.52),
            size=(0.24, 0.12, 0.09),
            mat_name="ForgedIron",
            rot_deg=(-12, side * 18, side * -18),
            bevel=0.01,
        )

    # --- FIERCE GLOWING CRIMSON-RED V-EYES (unmistakable silhouette from the concept!) ---
    for side in (-1, 1):
        # Sharp triangular/slanted glowing eye slit pointing inward-down toward nose ridge
        em.add_box(
            center=(side * 0.14, -0.43, 4.44),
            size=(0.19, 0.06, 0.075),
            mat_name="EmissiveRed",
            rot_deg=(0, side * -22, side * -24),
            bevel=0.008,
            taper_top=(0.8, 1.0),
        )
        # Bright inner core hot-spot
        em.add_box(
            center=(side * 0.12, -0.45, 4.43),
            size=(0.10, 0.04, 0.042),
            mat_name="EmissiveHotCore",
            rot_deg=(0, side * -22, side * -24),
            bevel=0.005,
        )

    # --- FACETED POINTED GOTHIC HOOD DRAPING OVER THE HELMET (zero skull clipping, closed rear!) ---
    hood_grid = []
    depth_specs = [
        # (y_center, arch_rx, arch_z_base, arch_z_peak)
        (-0.44, 0.44, 4.00, 4.92),  # Front pointed gothic hood rim framing the face
        (-0.20, 0.50, 3.94, 5.02),  # Over temples (generous clearance!)
        (0.10, 0.52, 3.92, 4.98),   # Crown back
        (0.38, 0.46, 3.90, 4.82),   # Rear skull
        (0.56, 0.30, 3.84, 4.46),   # Tapered rear hood fold merging into cape collar
        (0.66, 0.12, 3.76, 4.02),   # Closed pointed rear hood tail!
    ]
    n_arc = 7
    for r_i, (y_c, rx, z_bot, z_peak) in enumerate(depth_specs):
        row = []
        for c in range(n_arc):
            u = (c / (n_arc - 1)) * 2.0 - 1.0  # -1 .. 0 .. +1
            ang = u * (math.pi * 0.64)
            x = math.sin(ang) * rx
            peak_blend = (1.0 - abs(u)) ** 1.32
            z = z_bot + (z_peak - z_bot) * peak_blend
            # Crisp faceted cloth folds along sides
            y = y_c + (abs(u) * 0.09) - (0.035 if (c + r_i) % 2 == 1 else 0.0)
            row.append((x, y, z))
        hood_grid.append(row)

    pb.add_faceted_cloth_grid(hood_grid, thickness=0.055, mat_name="CloakBrown", triangulate=True)

    # Dark inner hood lining just under front rim
    pb.add_box((0, -0.34, 4.74), (0.34, 0.16, 0.12), "CloakDark", rot_deg=(-12, 0, 0), bevel=0.01)

    # --- 5 IRON CROWN SPIKES PIERCING STRAIGHT THROUGH THE HOOD ---
    pb.add_spike((0.0, -0.36, 4.84), (0.0, -0.25, 1.0), 0.34, 0.055, "ForgedIron", sides=4)
    for side in (-1, 1):
        pb.add_spike((side * 0.25, -0.14, 4.86), (side * 0.26, -0.10, 1.0), 0.48, 0.068, "ForgedIron", sides=4)
        pb.add_spike((side * 0.41, -0.02, 4.62), (side * 0.62, -0.08, 0.85), 0.34, 0.055, "IronHighlight", sides=4)

    return [
        pb.build_object(PIVOT_HEAD, group_empty, col),
        em.build_object(PIVOT_HEAD, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# 2. TORSO — Ribbed Gothic Cuirass, Cyber Cables, Asymmetric Tattered Cloak & Tabard
# ---------------------------------------------------------------------------
def build_torso(group_empty, col):
    pb = FacetedBuilder("Torso_Armor")
    cloak = FacetedBuilder("Torso_Cloak")

    # Athletic dark armored torso core (broad gothic chest tapering into narrow waist)
    pb.add_loft(
        [
            (0, 0.02, 2.04, 0.48, 0.32),
            (0, 0.01, 2.34, 0.50, 0.35),
            (0, 0.01, 2.66, 0.46, 0.33),
            (0, -0.01, 3.06, 0.62, 0.41),
            (0, -0.02, 3.48, 0.76, 0.45),
            (0, 0.00, 3.76, 0.66, 0.40),
            (0, 0.01, 3.88, 0.34, 0.29),
        ],
        "DarkUndersuit",
        segments=8,
        squircle=0.22,
    )

    # Deep crimson armored base breastplate (recessed slightly so skeletal iron ribs pop in high relief!)
    for side in (-1, 1):
        pb.add_box(
            center=(side * 0.34, -0.30, 3.36),
            size=(0.60, 0.18, 0.62),
            mat_name="GothicCrimson",
            rot_deg=(-10, side * -8, side * 16),
            bevel=0.018,
            taper_bot=(0.80, 0.85),
        )
        pb.add_box(
            center=(side * 0.30, -0.28, 2.84),
            size=(0.48, 0.16, 0.48),
            mat_name="GothicBloodDark",
            rot_deg=(4, side * -6, side * 12),
            bevel=0.016,
            taper_bot=(0.76, 0.85),
        )
    # Armored backplate
    pb.add_box((0, 0.42, 3.34), (1.16, 0.24, 0.92), "GothicBloodDark", rot_deg=(6, 0, 0), bevel=0.025, taper_bot=(0.74, 0.82))

    # --- HIGH-RELIEF GOTHIC RIBCAGE & JAGGED STERNUM SPINE (bold sculpted iron over crimson!) ---
    spine_pts = [
        (-0.46, 3.74), (-0.58, 3.54), (-0.52, 3.36), (-0.59, 3.16),
        (-0.51, 2.94), (-0.56, 2.74), (-0.46, 2.52), (-0.34, 2.58), (-0.36, 3.70),
    ]
    pb.add_polygon_extrude(spine_pts, 0.15, "YZ", (0, 0, 0), "IronHighlight", bevel=0.016)

    # 4 bold chevron pairs of swept gothic skeletal ribs standing proud in front of the crimson cuirass!
    rib_specs = [
        (3.48, 0.74, 0.26, -0.52, 0.072),
        (3.20, 0.68, 0.22, -0.52, 0.068),
        (2.94, 0.58, 0.18, -0.49, 0.062),
        (2.68, 0.48, 0.14, -0.46, 0.056),
    ]
    for zc, wx, dz, yf, rad in rib_specs:
        for side in (-1, 1):
            pts = [
                (side * 0.04, yf, zc),
                (side * (wx * 0.48), yf + 0.04, zc + dz * 0.58),
                (side * wx, yf + 0.26, zc + dz),
                (side * (wx * 0.96), yf + 0.50, zc + dz * 0.50),
            ]
            pb.add_tube_path(pts, rad, "IronHighlight" if zc > 3.05 else "ForgedIron", segments=5)
            pb.add_spike((side * (wx * 0.54), yf + 0.05, zc + dz * 0.62), (side * 0.45, -0.65, 0.75), 0.18, 0.042, "IronHighlight", sides=4)

    # --- SUBTLE CYBERPUNK AMBER POWER CABLES UNDER THE RIBCAGE FLANKS ---
    for side in (-1, 1):
        cable_pts = [
            (side * 0.48, -0.30, 3.04),
            (side * 0.64, -0.18, 2.94),
            (side * 0.66, 0.02, 2.86),
            (side * 0.54, 0.26, 2.92),
        ]
        pb.add_tube_path(cable_pts, 0.036, "CyberCable", segments=6)

    # --- SPIKED GOTHIC WAIST BELT, SKULL-FANG BUCKLE & TATTERED LOINCLOTH TABARD ---
    pb.add_loft([(0, 0.01, 2.30, 0.54, 0.38), (0, 0.01, 2.50, 0.56, 0.39)], "ForgedIron", segments=8, squircle=0.4)
    # Angular gothic buckle + fang crest
    pb.add_box((0, -0.43, 2.40), (0.30, 0.14, 0.26), "IronHighlight", bevel=0.018, taper_bot=(0.65, 0.8))
    pb.add_spike((0, -0.48, 2.28), (0, -0.2, -1.0), 0.18, 0.05, "ForgedIron", sides=4)

    # Tattered jagged front loincloth / tabard hanging between the legs (faceted cloth!)
    tabard_grid = [
        [(-0.26, -0.39, 2.34), (-0.09, -0.42, 2.34), (0.09, -0.42, 2.34), (0.26, -0.39, 2.34)],
        [(-0.28, -0.42, 1.92), (-0.08, -0.45, 1.94), (0.10, -0.44, 1.90), (0.28, -0.40, 1.92)],
        [(-0.32, -0.44, 1.50), (-0.06, -0.48, 1.44), (0.12, -0.45, 1.56), (0.30, -0.41, 1.46)],
        [(-0.24, -0.45, 1.18), (-0.10, -0.49, 1.02), (0.14, -0.45, 1.24), (0.22, -0.42, 1.08)],
    ]
    cloak.add_faceted_cloth_grid(tabard_grid, thickness=0.04, mat_name="CloakBrown", triangulate=True)

    # --- ICONIC ASYMMETRIC TATTERED SHOULDER CLOAK & BILLOWING CAPE (sculpted folds, zero clipping!) ---
    # 1. Draped neck scarf + high-clearing left shoulder mantle billowing dramatically to +X, exposing chest ribs!
    mantle_grid = [
        # Row 0: Collar line tightly under chin/hood, sweeping smoothly OVER the left shoulder (Z=3.98) & out!
        [(-0.52, -0.30, 3.88), (-0.08, -0.38, 3.86), (0.40, -0.36, 3.92), (1.02, -0.18, 4.02), (1.60, 0.12, 3.92), (2.22, 0.50, 3.74)],
        # Row 1: Folded upper cloth ridge (proud Y=-0.52 over collar, billowing outward)
        [(-0.44, -0.44, 3.72), (0.04, -0.52, 3.68), (0.56, -0.50, 3.72), (1.22, -0.32, 3.82), (1.82, 0.06, 3.72), (2.46, 0.56, 3.58)],
        # Row 2: Sculpted fold valley + wind-swept mid cloak wing
        [(-0.28, -0.46, 3.62), (0.20, -0.50, 3.54), (0.72, -0.54, 3.50), (1.30, -0.26, 3.56), (1.86, 0.18, 3.52), (2.30, 0.64, 3.40)],
        # Row 3: Jagged tattered wind-torn cloth points!
        [(-0.14, -0.44, 3.56), (0.30, -0.51, 3.44), (0.76, -0.48, 3.26), (1.26, -0.12, 3.40), (1.68, 0.28, 3.26), (2.06, 0.72, 3.36)],
    ]
    cloak.add_faceted_cloth_grid(mantle_grid, thickness=0.05, mat_name="CloakBrown", triangulate=True)

    # 2. Dramatic pleated tattered back cape with deep sculpted vertical folds & jagged V-torn hem!
    cape_grid = [
        [(-0.60, 0.42, 3.86), (-0.28, 0.52, 3.90), (0.04, 0.46, 3.92), (0.42, 0.54, 3.94), (0.86, 0.46, 3.94), (1.36, 0.44, 3.82)],
        [(-0.68, 0.58, 3.22), (-0.30, 0.74, 3.24), (0.08, 0.60, 3.26), (0.48, 0.76, 3.24), (0.98, 0.62, 3.20), (1.58, 0.72, 3.22)],
        [(-0.74, 0.72, 2.48), (-0.32, 0.94, 2.46), (0.12, 0.74, 2.50), (0.56, 0.96, 2.44), (1.06, 0.76, 2.42), (1.68, 0.90, 2.54)],
        [(-0.66, 0.84, 1.72), (-0.26, 1.10, 1.62), (0.16, 0.86, 1.82), (0.60, 1.12, 1.56), (1.10, 0.90, 1.78), (1.56, 1.04, 1.74)],
        # Deep jagged V-notches along torn cape bottom!
        [(-0.56, 0.94, 1.16), (-0.24, 1.22, 0.88), (0.18, 0.94, 1.44), (0.62, 1.24, 0.84), (1.10, 0.98, 1.48), (1.46, 1.14, 1.12)],
    ]
    cloak.add_faceted_cloth_grid(cape_grid, thickness=0.048, mat_name="CloakDark", triangulate=True)

    return [
        pb.build_object(PIVOT_TORSO, group_empty, col),
        cloak.build_object(PIVOT_TORSO, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# 3 & 4. LEGS — Spiked Gothic Tassets, Winged Poleyns, Fluted Greaves & Sabatons
# ---------------------------------------------------------------------------
def build_leg(side_name: str, side: int, pivot: Vector, group_empty, col):
    pb = FacetedBuilder(f"{side_name}_Mesh")
    x_hip = side * 0.38
    x_knee = side * 0.42
    x_foot = side * 0.44

    # Dark athletic armored undersuit leg
    pb.add_loft(
        [
            (x_foot, 0.02, 0.34, 0.16, 0.18),
            (x_foot * 0.96, 0.06, 0.86, 0.22, 0.24),
            (x_knee, 0.00, 1.28, 0.21, 0.22),
            (x_knee * 0.96, -0.02, 1.78, 0.27, 0.29),
            (x_hip, 0.00, 2.28, 0.30, 0.30),
        ],
        "DarkUndersuit",
        segments=8,
    )

    # Overlapping jagged crimson gothic thigh tassets + outward iron spikes!
    pb.add_box((x_knee * 0.96, -0.26, 1.82), (0.44, 0.16, 0.62), "GothicCrimson", rot_deg=(-6, side * -6, side * -12), bevel=0.016, taper_bot=(0.76, 0.82))
    pb.add_box((x_knee * 0.96 + side * 0.22, -0.04, 1.84), (0.14, 0.42, 0.60), "ForgedIron", rot_deg=(0, side * -10, 0), bevel=0.016, taper_bot=(0.72, 0.78))
    # 3 wicked outward hip/thigh armor spikes (matching right thigh in reference!)
    for z_sp, len_sp in [(2.10, 0.28), (1.84, 0.24), (1.58, 0.20)]:
        pb.add_spike((x_knee * 0.96 + side * 0.28, -0.04, z_sp), (side * 1.0, -0.2, 0.35), len_sp, 0.055, "IronHighlight", sides=4)

    # Sharp winged gothic diamond knee poleyn!
    pb.add_box((x_knee, -0.28, 1.28), (0.34, 0.20, 0.38), "GothicCrimson", rot_deg=(8, 0, 0), bevel=0.02, taper_top=(0.55, 0.7), taper_bot=(0.55, 0.7))
    pb.add_box((x_knee, -0.34, 1.28), (0.16, 0.12, 0.42), "IronHighlight", rot_deg=(8, 0, 0), bevel=0.012, taper_top=(0.35, 0.5), taper_bot=(0.35, 0.5))
    pb.add_spike((x_knee + side * 0.18, -0.26, 1.32), (side * 0.85, -0.45, 0.35), 0.24, 0.052, "ForgedIron", sides=4)

    # Fluted armored gothic greave with sharp central shin ridge & side fins
    pb.add_box((x_foot * 0.97, -0.22, 0.76), (0.38, 0.20, 0.76), "GothicCrimson", rot_deg=(5, 0, 0), bevel=0.018, taper_bot=(0.74, 0.8))
    pb.add_box((x_foot * 0.97, -0.32, 0.76), (0.12, 0.12, 0.74), "ForgedIron", rot_deg=(5, 0, 0), bevel=0.012, taper_bot=(0.65, 0.7))
    pb.add_box((x_foot * 0.97, 0.22, 0.80), (0.34, 0.16, 0.60), "ForgedIron", rot_deg=(-8, 0, 0), bevel=0.016, taper_bot=(0.75, 0.8))
    pb.add_spike((x_foot * 0.97 + side * 0.18, -0.18, 0.94), (side * 0.9, -0.3, 0.25), 0.18, 0.042, "ForgedIron", sides=4)

    # Pointed armored gothic sabaton (boot) planted FLUSH at Z = 0.000!
    toe_yaw = side * -7.0
    pb.add_box((x_foot, -0.02, 0.26), (0.40, 0.46, 0.24), "ForgedIron", rot_deg=(0, 0, toe_yaw), bevel=0.018, taper_top=(0.82, 0.86))
    pb.add_box((x_foot + side * 0.03, -0.28, 0.18), (0.40, 0.54, 0.22), "GothicCrimson", rot_deg=(14, 0, toe_yaw), bevel=0.02, taper_front=(0.45, 0.50))
    # Pointed armored gothic toe spike!
    pb.add_box((x_foot + side * 0.05, -0.52, 0.11), (0.26, 0.26, 0.14), "IronHighlight", rot_deg=(8, 0, toe_yaw), bevel=0.014, taper_front=(0.22, 0.40))
    # Flat sole flush at EXACTLY Z = 0.000
    pb.add_box((x_foot + side * 0.03, -0.30, 0.045), (0.42, 0.52, 0.09), "DarkUndersuit", rot_deg=(0, 0, toe_yaw), bevel=0.008, taper_front=(0.62, 1.0))
    pb.add_box((x_foot - side * 0.01, 0.13, 0.05), (0.40, 0.32, 0.10), "DarkUndersuit", rot_deg=(0, 0, toe_yaw), bevel=0.008)
    pb.add_box((x_foot, -0.04, 0.065), (0.32, 0.18, 0.08), "ForgedIron", rot_deg=(0, 0, toe_yaw), bevel=0.008)

    return [pb.build_object(pivot, group_empty, col)]


# ---------------------------------------------------------------------------
# 5. RIGHT ARM (Sword Arm, -X) — Heavy Spiked Pauldron, Spiked Vambrace & Rune Sword
# ---------------------------------------------------------------------------
def build_right_arm(group_empty, col):
    arm = FacetedBuilder("RightArm_Mesh")
    hilt = FacetedBuilder("Sword_Hilt")
    blade_body = FacetedBuilder("BladeBody")
    blade_tip = FacetedBuilder("BladeTip")
    blade_edge = FacetedBuilder("BladeEdge")

    # Shoulder socket
    arm.add_box((-0.94, 0.0, 3.52), (0.44, 0.44, 0.44), "DarkUndersuit", bevel=0.06)

    # --- COLOSSAL TIERED SPIKED GOTHIC PAULDRON (iconic right shoulder in reference!) ---
    # 3 overlapping tiered dark-crimson & iron pauldrons cascading down the deltoid
    arm.add_box((-1.14, 0.0, 3.66), (0.64, 0.78, 0.34), "GothicCrimson", rot_deg=(0, 26, 0), bevel=0.022, taper_top=(0.82, 0.84))
    arm.add_box((-1.14, 0.0, 3.74), (0.58, 0.82, 0.10), "ForgedIron", rot_deg=(0, 26, 0), bevel=0.012)
    arm.add_box((-1.22, 0.0, 3.38), (0.46, 0.70, 0.24), "GothicBloodDark", rot_deg=(0, 18, 0), bevel=0.018, taper_bot=(0.88, 0.88))
    arm.add_box((-1.22, 0.0, 3.16), (0.38, 0.58, 0.18), "GothicCrimson", rot_deg=(0, 12, 0), bevel=0.016)

    # 6 fierce outward-radiating gothic shoulder spikes!
    shoulder_spikes = [
        ((-1.12, 0.00, 3.82), (-0.42, 0.00, 0.92), 0.56, 0.085),  # Tallest hero top spike!
        ((-1.26, -0.22, 3.72), (-0.75, -0.35, 0.65), 0.42, 0.072),
        ((-1.26, 0.22, 3.72), (-0.75, 0.35, 0.65), 0.42, 0.072),
        ((-1.36, 0.00, 3.54), (-0.95, 0.00, 0.38), 0.44, 0.070),
        ((-1.36, -0.18, 3.34), (-0.96, -0.25, 0.18), 0.32, 0.058),
        ((-1.36, 0.18, 3.34), (-0.96, 0.25, 0.18), 0.32, 0.058),
    ]
    for pos, d, ln, r in shoulder_spikes:
        arm.add_spike(pos, d, ln, r, "IronHighlight", sides=4)

    # Athletic armored upper arm -> elbow -> spiked gothic vambrace -> gauntlet
    arm.add_loft(
        [
            (-0.98, 0.00, 3.50, 0.22, 0.22),
            (-1.12, -0.04, 3.14, 0.20, 0.20),
            (-1.18, -0.14, 2.78, 0.18, 0.18),
        ],
        "DarkUndersuit",
        segments=8,
    )
    arm.add_box((-1.16, -0.04, 3.04), (0.28, 0.38, 0.34), "GothicCrimson", rot_deg=(12, -8, 0), bevel=0.018)
    # Sharp spiked elbow couter
    arm.add_box((-1.24, 0.00, 2.76), (0.28, 0.28, 0.28), "ForgedIron", rot_deg=(24, 0, 0), bevel=0.02)
    arm.add_spike((-1.34, 0.04, 2.78), (-0.85, 0.35, 0.25), 0.34, 0.062, "IronHighlight", sides=4)

    # Forearm angled slightly downward-forward holding the gothic rune sword dramatically
    arm.add_loft(
        [
            (-1.18, -0.16, 2.78, 0.18, 0.18, 66),
            (-1.24, -0.48, 2.62, 0.19, 0.19, 66),
            (-1.28, -0.80, 2.46, 0.15, 0.15, 66),
        ],
        "DarkUndersuit",
        segments=8,
    )
    arm.add_box((-1.25, -0.48, 2.62), (0.34, 0.56, 0.32), "GothicCrimson", rot_deg=(-22, 0, 6), bevel=0.02, taper_front=(0.82, 0.82))
    arm.add_box((-1.36, -0.46, 2.66), (0.12, 0.48, 0.18), "ForgedIron", rot_deg=(-22, 0, 6), bevel=0.012)
    # 2 forearm fin-spikes jutting off the vambrace (exact reference detail!)
    arm.add_spike((-1.38, -0.34, 2.70), (-0.92, 0.15, 0.45), 0.30, 0.055, "ForgedIron", sides=4)
    arm.add_spike((-1.38, -0.58, 2.58), (-0.92, -0.10, 0.30), 0.24, 0.048, "IronHighlight", sides=4)

    # Armored gothic gauntlet fist
    arm.add_box((-1.28, -0.86, 2.42), (0.26, 0.28, 0.26), "ForgedIron", rot_deg=(-18, 0, 0), bevel=0.022)

    # --- JAGGED GOTHIC-CYBER RUNE SWORD (extends forward along -Y for Roblox strike anims!) ---
    sw_orig = Vector((-1.30, -0.90, 2.40))
    sw_rot = (10, 0, -10)  # angled aggressively forward & slightly outward

    # Ribbed grip + hooked spiked pommel
    p, r = local_xform(sw_orig, sw_rot, (0, 0.12, 0), (90, 0, 0))
    hilt.add_box(p, (0.14, 0.14, 0.62), "DarkUndersuit", rot_deg=r, bevel=0.015)
    p, r = local_xform(sw_orig, sw_rot, (0, 0.48, 0))
    hilt.add_box(p, (0.18, 0.22, 0.22), "ForgedIron", rot_deg=r, bevel=0.018, taper_back=(0.5, 0.5))
    p, _ = local_xform(sw_orig, sw_rot, (0, 0.56, 0))
    hilt.add_spike(p, (0.15, 1.0, 0.15), 0.24, 0.055, "IronHighlight", sides=4)

    # Wicked hooked gothic crossguard with glowing fiery center gem!
    p, r = local_xform(sw_orig, sw_rot, (0, -0.24, 0))
    hilt.add_box(p, (0.22, 0.26, 0.44), "ForgedIron", rot_deg=r, bevel=0.02)
    # Upper & lower swept demon-horn guard wings
    for sz in (-1, 1):
        wing_pts = [(-0.14, sz * 0.14), (-0.34, sz * 0.20), (-0.54, sz * 0.56), (-0.28, sz * 0.42), (-0.12, sz * 0.28)]
        hilt.add_polygon_extrude(wing_pts, 0.11, "YZ", sw_orig, "GothicCrimson", rot_deg=sw_rot, bevel=0.01)
    # Glowing gem embedded in center of crossguard
    p, r = local_xform(sw_orig, sw_rot, (0, -0.24, 0))
    blade_edge.add_box(p, (0.26, 0.16, 0.16), "EmissiveHotCore", rot_deg=r, bevel=0.012)

    # `BladeBody`: serrated gothic dark-iron broadsword with jagged barb teeth!
    # Main jagged blade profile along local Y (-0.32 -> -2.42)
    body_pts = [
        (-0.32, 0.20),
        (-0.56, 0.29), (-0.70, 0.17),  # Upper barb tooth 1
        (-0.98, 0.27), (-1.12, 0.16),  # Upper barb tooth 2
        (-1.46, 0.24), (-1.62, 0.15),  # Upper barb tooth 3
        (-2.36, 0.14),
        (-2.36, -0.14),
        (-1.62, -0.15), (-1.46, -0.24),  # Lower barb tooth 3
        (-1.12, -0.16), (-0.98, -0.27),  # Lower barb tooth 2
        (-0.70, -0.17), (-0.56, -0.29),  # Lower barb tooth 1
        (-0.32, -0.20),
    ]
    blade_body.add_polygon_extrude(body_pts, 0.11, "YZ", sw_orig, "ForgedIron", rot_deg=sw_rot, bevel=0.022)
    # Recessed dark-crimson central fuller plate
    fuller_pts = [(-0.38, 0.12), (-2.30, 0.09), (-2.30, -0.09), (-0.38, -0.12)]
    blade_body.add_polygon_extrude(fuller_pts, 0.135, "YZ", sw_orig, "GothicBloodDark", rot_deg=sw_rot, bevel=0.01)

    # `BladeTip`: razor-sharp double-edged gothic spear point (-2.32 -> -3.14)
    tip_pts = [
        (-2.32, 0.15),
        (-2.64, 0.19),
        (-3.14, 0.00),
        (-2.64, -0.19),
        (-2.32, -0.15),
    ]
    blade_tip.add_polygon_extrude(tip_pts, 0.10, "YZ", sw_orig, "IronHighlight", rot_deg=sw_rot, bevel=0.02)

    # `BladeEdge`: blazing central glowing crimson-orange rune energy vein down the heart of the blade!
    vein_pts = [(-0.38, 0.048), (-2.42, 0.032), (-2.84, 0.00), (-2.42, -0.032), (-0.38, -0.048)]
    blade_edge.add_polygon_extrude(vein_pts, 0.155, "YZ", sw_orig, "EmissiveRed", rot_deg=sw_rot, bevel=0.008)
    # Bright inner hot core filament
    core_pts = [(-0.44, 0.022), (-2.26, 0.016), (-2.64, 0.00), (-2.26, -0.016), (-0.44, -0.022)]
    blade_edge.add_polygon_extrude(core_pts, 0.172, "YZ", sw_orig, "EmissiveHotCore", rot_deg=sw_rot, bevel=0.004)

    return [
        arm.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        hilt.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        blade_body.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        blade_tip.build_object(PIVOT_RIGHT_ARM, group_empty, col),
        blade_edge.build_object(PIVOT_RIGHT_ARM, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# 6. LEFT ARM (Shield Arm, +X) — Armored Arm + Tall Ribbed Gothic Kite Shield
# ---------------------------------------------------------------------------
def build_left_arm(group_empty, col):
    arm = FacetedBuilder("LeftArm_Mesh")
    shield = FacetedBuilder("LeftShield_Mesh")
    sh_em = FacetedBuilder("LeftShield_Emissive")

    # Left shoulder & arm tucked cleanly inside the draped tattered cloak (zero poke-through!)
    arm.add_box((0.92, 0.0, 3.48), (0.36, 0.36, 0.36), "DarkUndersuit", bevel=0.04)
    arm.add_box((1.00, 0.0, 3.44), (0.32, 0.48, 0.34), "GothicBloodDark", rot_deg=(0, -18, 0), bevel=0.02)

    arm.add_loft(
        [
            (0.98, 0.00, 3.48, 0.21, 0.21),
            (1.10, -0.06, 3.12, 0.19, 0.19),
            (1.16, -0.18, 2.78, 0.17, 0.17),
        ],
        "DarkUndersuit",
        segments=8,
    )
    arm.add_box((1.14, -0.05, 3.12), (0.26, 0.36, 0.36), "ForgedIron", rot_deg=(12, 8, 0), bevel=0.018)
    arm.add_box((1.20, -0.02, 2.74), (0.26, 0.24, 0.24), "GothicCrimson", rot_deg=(24, 0, 0), bevel=0.02)
    arm.add_loft(
        [
            (1.16, -0.20, 2.78, 0.18, 0.18, 72),
            (1.18, -0.52, 2.66, 0.19, 0.19, 72),
            (1.20, -0.82, 2.54, 0.15, 0.15, 72),
        ],
        "DarkUndersuit",
        segments=8,
    )
    arm.add_box((1.18, -0.52, 2.66), (0.32, 0.54, 0.30), "ForgedIron", rot_deg=(-18, 0, -4), bevel=0.02)
    arm.add_box((1.20, -0.86, 2.52), (0.24, 0.26, 0.24), "ForgedIron", rot_deg=(-16, 0, 0), bevel=0.02)

    # --- TALL RIBBED GOTHIC SPIKED KITE SHIELD (signature shield from the reference!) ---
    sh_orig = Vector((1.44, -0.78, 2.48))
    sh_rot = (-10, 8, -28)  # angled defensively outward & forward

    # Rear forearm grip bracket
    p, r = local_xform(sh_orig, sh_rot, (-0.12, 0.0, 0.04))
    shield.add_box(p, (0.14, 0.58, 0.42), "DarkUndersuit", rot_deg=r, bevel=0.015)

    # Main tall dark-forged-iron gothic kite frame (YZ plane: Y = width, Z = height, extruded along X)
    outer_pts = [
        (0.00, 1.06),   # Pointed gothic crown arch
        (0.58, 0.84),   # Top-back corner
        (0.66, 0.28),   # Upper-mid flare
        (0.50, -0.52),  # Lower taper
        (0.00, -1.24),  # Aggressive tall bottom kite point!
        (-0.50, -0.52),
        (-0.66, 0.28),
        (-0.58, 0.84),
    ]
    shield.add_polygon_extrude(outer_pts, 0.14, "YZ", sh_orig, "ForgedIron", rot_deg=sh_rot, bevel=0.022)

    # Recessed blood-crimson gothic armored face
    inner_pts = [
        (0.00, 0.90),
        (0.46, 0.72),
        (0.53, 0.24),
        (0.39, -0.44),
        (0.00, -1.04),
        (-0.39, -0.44),
        (-0.53, 0.24),
        (-0.46, 0.72),
    ]
    p, _ = local_xform(sh_orig, sh_rot, (0.06, 0.0, 0.0))
    shield.add_polygon_extrude(inner_pts, 0.07, "YZ", p, "GothicCrimson", rot_deg=sh_rot, bevel=0.012)

    # Radiating gothic skeletal iron rib-struts fanning out from central armored boss!
    # Vertical central spine rib
    p, r = local_xform(sh_orig, sh_rot, (0.10, 0.0, -0.06))
    shield.add_box(p, (0.09, 0.14, 1.98), "IronHighlight", rot_deg=r, bevel=0.012, taper_bot=(0.6, 0.6))
    # 8 radiating curved rib struts (4 front-side, 4 back-side)
    for ry_sign in (-1, 1):
        for ang_deg, rib_len, z_off in [(42, 0.56, 0.26), (14, 0.54, 0.08), (-16, 0.50, -0.14), (-46, 0.44, -0.38)]:
            p, r = local_xform(sh_orig, sh_rot, (0.10, ry_sign * 0.26, z_off), (ry_sign * ang_deg, 0, 0))
            shield.add_box(p, (0.085, rib_len, 0.075), "ForgedIron", rot_deg=r, bevel=0.01)

    # Rim spikes around upper & outer gothic edges!
    rim_spikes = [
        ((0.02, 0.00, 1.06), (0.1, 0.0, 1.0), 0.26),
        ((0.02, 0.58, 0.84), (0.2, 0.7, 0.7), 0.24),
        ((0.02, -0.58, 0.84), (0.2, -0.7, 0.7), 0.24),
        ((0.02, 0.66, 0.28), (0.2, 1.0, 0.15), 0.20),
        ((0.02, -0.66, 0.28), (0.2, -1.0, 0.15), 0.20),
        ((0.02, 0.00, -1.24), (0.1, 0.0, -1.0), 0.24),
    ]
    base_rot_m = Euler([math.radians(a) for a in sh_rot], "XYZ").to_matrix()
    for lp, ld, slen in rim_spikes:
        wp, _ = local_xform(sh_orig, sh_rot, lp)
        wd = (base_rot_m @ Vector(ld)).normalized()
        shield.add_spike(wp, wd, slen, 0.05, "IronHighlight", sides=4)

    # Central raised iron emblem boss housing
    p, r = local_xform(sh_orig, sh_rot, (0.13, 0.0, 0.04))
    shield.add_box(p, (0.10, 0.36, 0.52), "ForgedIron", rot_deg=r, bevel=0.018, taper_bot=(0.6, 0.7))

    # --- GLOWING FIERY T-SHAPED / CRUCIFORM RUNE EMBLEM AT SHIELD CENTER ---
    # Top arched T-bar
    p, r = local_xform(sh_orig, sh_rot, (0.185, 0.0, 0.15))
    sh_em.add_box(p, (0.055, 0.28, 0.075), "EmissiveRed", rot_deg=r, bevel=0.008)
    # Vertical glowing T-stem tapering to point
    p, r = local_xform(sh_orig, sh_rot, (0.185, 0.0, -0.02))
    sh_em.add_box(p, (0.055, 0.085, 0.32), "EmissiveRed", rot_deg=r, bevel=0.008, taper_bot=(0.35, 0.35))
    # Hot bright center node
    p, r = local_xform(sh_orig, sh_rot, (0.20, 0.0, 0.11))
    sh_em.add_box(p, (0.04, 0.11, 0.11), "EmissiveHotCore", rot_deg=r, bevel=0.006)

    return [
        arm.build_object(PIVOT_LEFT_ARM, group_empty, col),
        shield.build_object(PIVOT_LEFT_ARM, group_empty, col),
        sh_em.build_object(PIVOT_LEFT_ARM, group_empty, col),
    ]


# ---------------------------------------------------------------------------
# Assemble, Render Dramatic Gothic-Cyberpunk Previews & Export Clean Assets
# ---------------------------------------------------------------------------
def build_gothic_sentinel():
    scene = bpy.context.scene
    col = bpy.data.collections.new("EnemyGothicSentinel")
    scene.collection.children.link(col)

    def make_empty(name, loc, parent=None, group_attr=None):
        emp = bpy.data.objects.new(name, None)
        emp.empty_display_type = "ARROWS"
        emp.empty_display_size = 0.22
        col.objects.link(emp)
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

    meshes = []
    meshes += build_head(g_head, col)
    meshes += build_torso(g_torso, col)
    meshes += build_leg("LeftLeg", +1, PIVOT_LEFT_LEG, g_lleg, col)
    meshes += build_leg("RightLeg", -1, PIVOT_RIGHT_LEG, g_rleg, col)
    meshes += build_left_arm(g_larm, col)
    meshes += build_right_arm(g_rarm, col)

    bpy.context.view_layer.update()
    total_tris = 0
    min_co = Vector((1e9, 1e9, 1e9))
    max_co = Vector((-1e9, -1e9, -1e9))
    deps = bpy.context.evaluated_depsgraph_get()
    for obj in meshes:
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
        print(f"  mesh {obj.name:22s} -> {tris:5d} tris (parent={obj.parent.name})")

    dims = max_co - min_co
    print(f"[EnemyGothicSentinel] TOTAL TRIS={total_tris} | H={dims.z:.3f} (Z:[{min_co.z:.3f},{max_co.z:.3f}]) | W={dims.x:.3f} x D={dims.y:.3f}")
    return col, meshes


def render_and_export(enemy_col):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1024
    scene.render.resolution_y = 1024
    scene.view_settings.view_transform = "AgX"

    # Moody gothic-cyberpunk dark blue-violet atmosphere echoing the concept art
    world = bpy.data.worlds.new("GothicWorld")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.025, 0.032, 0.055, 1.0)
    bg.inputs["Strength"].default_value = 0.75

    studio_col = bpy.data.collections.new("RenderStudio")
    scene.collection.children.link(studio_col)

    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=10.0, depth=0.1, location=(0, 0, -0.05))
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

    # Dramatic gothic-cyberpunk lighting: crisp key + red gothic left bounce + neon cyan/violet rim!
    add_light("KeyLight", (-4.2, -6.4, 6.8), (0, 0, 2.6), 540, 3.6, (1.0, 0.92, 0.88))
    add_light("GothicRedBounce", (-5.5, -2.5, 2.2), (0, 0, 2.2), 260, 4.0, (1.0, 0.24, 0.20))
    add_light("CyberCyanRim", (5.2, 4.8, 5.8), (0, 0, 2.8), 520, 3.5, (0.45, 0.82, 1.0))
    add_light("VioletFill", (5.4, -3.5, 3.8), (0, 0, 2.5), 180, 4.5, (0.76, 0.56, 1.0))

    cam_data = bpy.data.cameras.new("RenderCam")
    cam_obj = bpy.data.objects.new("RenderCam", cam_data)
    studio_col.objects.link(cam_obj)
    scene.camera = cam_obj

    views = [
        ("01_front_hero", (0.0, -8.8, 2.60), (0.0, -0.15, 2.55), 52),
        ("02_front_34", (-4.8, -7.6, 3.60), (0.0, -0.25, 2.50), 48),
        ("03_isometric_game", (6.4, -7.0, 8.20), (0.0, -0.25, 2.40), 50),
        ("04_back_34", (5.2, 7.2, 4.20), (0.15, 0.25, 2.55), 48),
    ]
    for vname, loc, target, lens in views:
        cam_obj.data.lens = lens
        cam_obj.location = Vector(loc)
        cam_obj.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        out_png = os.path.join(RENDER_DIR, f"EnemyGothicSentinel_{vname}.png")
        scene.render.filepath = out_png
        bpy.ops.render.render(write_still=True)
        print(f"Rendered: {out_png}")

    # Clean studio and export FBX + BLEND
    for obj in list(studio_col.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.collections.remove(studio_col)

    bpy.ops.object.select_all(action="DESELECT")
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
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_OUT)
    print(f"Saved: {BLEND_OUT} & {FBX_OUT}")


def main():
    reset_scene()
    col, _ = build_gothic_sentinel()
    render_and_export(col)


if __name__ == "__main__":
    main()
