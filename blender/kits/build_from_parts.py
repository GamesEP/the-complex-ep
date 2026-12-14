"""Builds a kit .blend from props that were made of Roblox parts (docs/kits.md, "Converting
part-built props"). Run once per conversion, after `scripts/kitify-maps.luau`:

    blender -b --factory-startup --python blender/kits/build_from_parts.py -- \\
        temp/kitify/assets.json blender/kits/<Kit>.blend

Each asset in assets.json becomes one root empty (the pivot) with one mesh per look: every part
that shares a material, colour, transparency, reflectance and collision is joined into a single
mesh, because those are the only reasons a Roblox model needs more than one MeshPart.

The parts are not simply welded: part_passes.py first settles hairline gaps, lips and stacked
floor slabs and picks a better solid where a Part was a stand-in (a teardrop flame, a pyramid
spire, a hollow brazier bowl). Then, per asset:

1. each look's parts are built as closed solids and unioned, so nothing of one material is buried
   in or coplanar with itself;
2. where two looks overlap, the higher-ranked one (the detail) keeps the region and the other is
   carved, so two surfaces never share a plane and fight;
3. the opaque solids are glued with a union, which deletes every face where two of them touch:
   nothing is left inside another solid or a hairline behind its surface;
4. faces lying on the floor under a floor-standing prop are dropped, coplanar faces are merged,
   and UVs are projected per face at STUDS_PER_UV so materials tile as they did on Parts.

Invisible collision hulls and effect hosts are copied as they were. Parts that carried lights or
particles become effect hosts that build-kit.luau hangs the effects from. The result is an
ordinary kit: open it, edit it, `make kits KIT=<Kit>`.
"""

import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import part_passes  # noqa: E402  (needs the path above)

# Roblox (x, y, z) is Blender (-x, z, y): the inverse of export_kit.TO_ROBLOX, which is its own
# inverse. A rotation (determinant 1), so normals survive it.
C = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))

# MeshParts draw their material through the mesh's UVs, where a Part projects it per face in
# studs. Planar UVs at this scale make a converted prop's slate and planks the same size as
# before. Tuned by eye against the original parts in Studio; change it and every asset re-uploads.
STUDS_PER_UV = 8.0
# Facets of a curve no larger than this many studs; a 0.16 candle flame needs no 224 triangles.
FACET = 0.45
# A curve keeps smooth shading across facets up to this angle (an 8-sided finial turns 45 degrees
# a facet); a curve meeting a flat cap is always a hard edge.
SHARP_ANGLE = math.radians(70)

LOOK_KEYS = ("material", "color", "transparency", "reflectance", "collide", "query", "touch", "shadow")


def fail(message):
    print(f"build_from_parts: {message}", file=sys.stderr)
    sys.exit(1)


def args():
    argv = sys.argv
    if "--" not in argv or len(argv) < argv.index("--") + 3:
        fail("usage: blender -b --python build_from_parts.py -- <assets.json> <out.blend>")
    i = argv.index("--")
    return argv[i + 1], argv[i + 2]


def roblox_frame(cframe):
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = cframe
    return Vector((x, y, z)), Matrix(((r00, r01, r02), (r10, r11, r12), (r20, r21, r22)))


def segments(radius, low=8, high=32):
    return max(low, min(high, 4 * round(2 * math.pi * radius / FACET / 4)))


# --- solids, in the part's local frame (Roblox axes, centred, sized 1:1 in studs) -------------


def solid_box(bm, size, chamfer=0.0):
    verts = bmesh.ops.create_cube(bm, size=1.0)["verts"]
    bmesh.ops.scale(bm, vec=Vector(size), verts=verts)
    if chamfer > 0:
        # local Roblox axes here, before the transform: +Y is the top
        top = [e for e in bm.edges if all(v.co.y > size[1] / 2 - 1e-6 for v in e.verts)]
        bmesh.ops.bevel(bm, geom=top, offset=chamfer, segments=1, affect="EDGES", profile=0.5)


def solid_ellipsoid(bm, size):
    n = segments(max(size) / 2, high=16)
    verts = bmesh.ops.create_uvsphere(bm, u_segments=n, v_segments=max(4, n // 2), radius=0.5)["verts"]
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "X"), verts=verts)
    bmesh.ops.scale(bm, vec=Vector(size), verts=verts)


def solid_cylinder(bm, size):
    """A Roblox cylinder runs along its X axis; its diameter is the smaller of Y and Z."""
    diameter = min(size[1], size[2])
    verts = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segments(diameter / 2), radius1=0.5, radius2=0.5, depth=1.0
    )["verts"]
    bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "Y"), verts=verts)
    bmesh.ops.scale(bm, vec=Vector((size[0], diameter, diameter)), verts=verts)


def solid_lathe(bm, profile, size, n):
    """Turns a profile of (radius fraction, height) pairs, top to bottom, about the local Y axis.
    A radius of 0 is a pole. Radii scale by half the X and Z size; heights are in studs."""
    rings = []
    for r, y in profile:
        if r == 0:
            rings.append([bm.verts.new((0, y, 0))])
            continue
        ring = []
        for k in range(n):
            a = 2 * math.pi * k / n
            ring.append(bm.verts.new((math.cos(a) * r * size[0] / 2, y, math.sin(a) * r * size[2] / 2)))
        rings.append(ring)
    for upper, lower in zip(rings, rings[1:]):
        for k in range(n):
            quad = [upper[k % len(upper)], upper[(k + 1) % len(upper)], lower[(k + 1) % len(lower)], lower[k % len(lower)]]
            unique = list(dict.fromkeys(quad))
            if len(unique) >= 3:
                bm.faces.new(unique)
    for end in (rings[0], rings[-1]):
        if len(end) > 1:
            bm.faces.new(end)


def solid_teardrop(bm, size):
    """A flame: a rounded bottom drawn up into a point, at its authored size."""
    h = size[1]
    belly = -h / 2 + 0.42 * h
    profile = [
        (0, h / 2),
        (0.55, belly + 0.45 * (h / 2 - belly)),
        (1.0, belly),
        (0.87, belly - 0.42 * h * 0.5),
        (0.5, belly - 0.42 * h * 0.87),
        (0, -h / 2),
    ]
    solid_lathe(bm, profile, size, 8 if max(size[0], size[2]) > 0.4 else 6)


def solid_dome(bm, size):
    """A mound of embers: a quarter ellipse over a flat base."""
    h = size[1]
    profile = [(0, h / 2)]
    for k in range(1, 5):
        a = (math.pi / 2) * k / 4
        profile.append((math.sin(a), -h / 2 + h * math.cos(a)))
    profile.append((0, -h / 2))
    solid_lathe(bm, profile, size, segments(max(size) / 2, low=12, high=20))


def solid_frustum(bm, size, top=0.0):
    """A pyramid (top 0) or a hipped roof (top > 0) over the part's footprint."""
    sx, sy, sz = (s / 2 for s in size)
    base = [bm.verts.new((x * sx, -sy, z * sz)) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    if top <= 0:
        apex = bm.verts.new((0, sy, 0))
        for k in range(4):
            bm.faces.new((base[k], base[(k + 1) % 4], apex))
    else:
        cap = [bm.verts.new((x * sx * top, sy, z * sz * top)) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        for k in range(4):
            bm.faces.new((base[k], base[(k + 1) % 4], cap[(k + 1) % 4], cap[k]))
        bm.faces.new(cap)
    bm.faces.new(base)


def solid_hollow(bm, size, hole_x, hole_z, depth, through=False):
    """A box with a rectangular well in its top: an open basket, a bowl, or (through) a ring."""
    sx, sy, sz = (s / 2 for s in size)
    hx, hz = hole_x / 2, hole_z / 2
    bottom = sy - depth
    corners = ((-1, -1), (1, -1), (1, 1), (-1, 1))
    outer_top = [bm.verts.new((x * sx, sy, z * sz)) for x, z in corners]
    outer_bottom = [bm.verts.new((x * sx, -sy, z * sz)) for x, z in corners]
    inner_top = [bm.verts.new((x * hx, sy, z * hz)) for x, z in corners]
    inner_bottom = [bm.verts.new((x * hx, -sy if through else bottom, z * hz)) for x, z in corners]
    for k in range(4):
        j = (k + 1) % 4
        bm.faces.new((outer_top[k], outer_top[j], outer_bottom[j], outer_bottom[k]))
        bm.faces.new((outer_top[k], inner_top[k], inner_top[j], outer_top[j]))
        bm.faces.new((inner_top[k], inner_bottom[k], inner_bottom[j], inner_top[j]))
        if through:
            bm.faces.new((outer_bottom[k], outer_bottom[j], inner_bottom[j], inner_bottom[k]))
    if not through:
        bm.faces.new(inner_bottom)
        bm.faces.new(outer_bottom)


def solid_prism(bm, size, polygon, chamfer=0.0):
    """An outline in the local XY plane (a gable, a mitred crown), extruded through the part's
    depth along local Z. `chamfer` bevels the outline of the front (+Z) face."""
    h = size[2] / 2
    back = [bm.verts.new((x, y, -h)) for x, y in polygon]
    front = [bm.verts.new((x, y, h)) for x, y in polygon]
    for i in range(len(polygon)):
        j = (i + 1) % len(polygon)
        bm.faces.new((back[i], back[j], front[j], front[i]))
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    if chamfer > 0:
        edges = [e for e in bm.edges if all(v.co.z > h - 1e-6 for v in e.verts)]
        bmesh.ops.bevel(bm, geom=edges, offset=chamfer, segments=1, affect="EDGES", profile=0.5)


def solid_annulus(bm, size, hole):
    """A round rim along local X (a Roblox cylinder's axis): outer diameter the smaller of Y and
    Z, a round hole of diameter `hole` through it."""
    outer, inner, h = min(size[1], size[2]) / 2, hole / 2, size[0] / 2
    n = segments(outer)
    rings = [
        [bm.verts.new((x, r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n))) for k in range(n)]
        for x, r in ((h, outer), (-h, outer), (-h, inner), (h, inner))
    ]
    for a, b in zip(rings, rings[1:] + rings[:1]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))


def build_solid(part):
    """One part as a closed solid in its local frame, as its own bmesh."""
    bm = bmesh.new()
    size, shape, params = list(part["size"]), part["_shape"], part.get("_params", {})
    curved = shape in ("ball", "cylinder", "teardrop", "dome", "annulus")
    if shape == "ball":
        solid_ellipsoid(bm, size)
    elif shape == "cylinder":
        solid_cylinder(bm, size)
    elif shape == "teardrop":
        solid_teardrop(bm, size)
    elif shape == "dome":
        solid_dome(bm, size)
    elif shape == "pyramid":
        solid_frustum(bm, size)
    elif shape == "frustum":
        solid_frustum(bm, size, params["top"])
    elif shape == "basket":
        wall = params["wall"]
        solid_hollow(bm, size, size[0] - 2 * wall, size[2] - 2 * wall, size[1] - wall)
    elif shape == "cup":
        solid_hollow(bm, size, params["hole"], params["hole"], params["depth"])
    elif shape == "prism":
        solid_prism(bm, size, params["polygon"], params.get("chamfer", 0.0))
    elif shape == "annulus":
        solid_annulus(bm, size, params["hole"])
    elif shape == "ring":
        solid_hollow(bm, size, params["hole"], params["hole"], size[1], through=True)
    else:
        solid_box(bm, size, params.get("chamfer", 0.0))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for face in bm.faces:
        face.smooth = curved
    position, rotation = roblox_frame(part["cframe"])
    bmesh.ops.transform(bm, matrix=(Matrix.Translation(C @ position) @ (C @ rotation).to_4x4()), verts=bm.verts)
    return bm


# --- objects and booleans ---------------------------------------------------------------------


def material_for(part):
    name = f"Rbx_{part['material']}_{part['color']}"
    material = bpy.data.materials.get(name)
    if material is None:
        material = bpy.data.materials.new(name)
        if material.node_tree is None:
            material.use_nodes = True
        bsdf = next(n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
        rgb = [int(part["color"][i : i + 2], 16) / 255 for i in (0, 2, 4)]
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Alpha"].default_value = 1.0 - part["transparency"]
        material.diffuse_color = (*rgb, 1.0 - part["transparency"])
    return material


def new_object(name, bm, collection):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    obj = bpy.data.objects.new(name, mesh)
    collection.objects.link(obj)
    return obj


def replace_mesh(obj, mesh):
    old = obj.data
    obj.data = mesh
    bpy.data.meshes.remove(old)


def boolean(obj, operation, operands, use_self=False, transfer=False):
    """Applies an exact boolean to obj's mesh. The modifier is the only boolean that runs headless
    without an editor context; its evaluated mesh replaces the object's own."""
    modifier = obj.modifiers.new("refine", "BOOLEAN")
    modifier.solver = "EXACT"
    modifier.operation = operation
    modifier.use_self = use_self
    if transfer:
        modifier.material_mode = "TRANSFER"
    group = bpy.data.collections.new("_operands")
    for operand in operands:
        group.objects.link(operand)
    modifier.operand_type = "COLLECTION"
    modifier.collection = group
    depsgraph = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(depsgraph), preserve_all_data_layers=True, depsgraph=depsgraph)
    obj.modifiers.remove(modifier)
    bpy.data.collections.remove(group)
    replace_mesh(obj, mesh)


def bounds(obj):
    points = [v.co for v in obj.data.vertices]
    lo = Vector((min(p[i] for p in points) for i in range(3)))
    hi = Vector((max(p[i] for p in points) for i in range(3)))
    return lo, hi


def touching(a, b, margin=1e-3):
    if not a.data.vertices or not b.data.vertices:
        return False
    (lo_a, hi_a), (lo_b, hi_b) = bounds(a), bounds(b)
    return all(lo_a[i] <= hi_b[i] + margin and lo_b[i] <= hi_a[i] + margin for i in range(3))


class Look:
    """One mesh of an asset: the parts that share a look, and what the passes need to know."""

    def __init__(self, parts):
        self.parts = parts
        self.first = parts[0]
        self.opaque = self.first["transparency"] == 0
        self.invisible = self.first["transparency"] >= 1
        self.collide = self.first["collide"]
        self.rank = max(p["_rank"] for p in parts)
        self.obj = None


def build_look(look, name, collection, empty):
    bm = bmesh.new()
    scratch = bpy.data.meshes.new("_scratch")
    for part in look.parts:
        solid = build_solid(part)
        solid.to_mesh(scratch)
        solid.free()
        bm.from_mesh(scratch)
    bpy.data.meshes.remove(scratch)
    look.obj = new_object(name, bm, collection)
    bm.free()
    if len(look.parts) > 1 and not look.invisible:
        # One look's parts overlap one another (a banner's cloth and its tip, a lancet's pane and
        # its apex): a self-union leaves one shell and no face of it inside or on another.
        boolean(look.obj, "UNION", [empty], use_self=True)


def carve(looks):
    """Where two looks overlap, the higher rank keeps the region and the lower is cut. Opaque
    looks are never cut by translucent ones; translucent ones are cut by every opaque look. The
    winners each look is cut by are closed upwards, so the order looks are cut in does not matter."""
    def key(look):
        return (look.rank, look.obj.name)

    def beats(other, look):
        if other is look or other.invisible:
            return False
        # An opaque look and a translucent one never cut each other: the opaque one hides
        # whatever glass runs through it without a cut, and cutting slots for every bar through
        # a pane quadrupled the lancets' triangles.
        return other.opaque == look.opaque and key(other) > key(look)

    for look in looks:
        if look.invisible:
            continue
        winners = [other.obj for other in looks if beats(other, look) and touching(look.obj, other.obj)]
        if winners:
            boolean(look.obj, "DIFFERENCE", winners)


def glue(looks):
    """Unions the opaque, non-colliding looks with each look's faces tagged by a throwaway
    material, then hands each look back its own faces. The union deletes every face where two
    solids touch or one covers another, so nothing hides a hairline behind another's surface.
    Exact, where testing points against each solid missed the visible strip of a band between
    the shafts that covered both its ends. Colliding looks stay closed solids and are left out."""
    members = [look for look in looks if look.opaque and not look.collide and not look.invisible and len(look.obj.data.polygons)]
    if len(members) < 2:
        return
    tags = []
    for i, look in enumerate(members):
        tag = bpy.data.materials.new(f"_tag{i}")
        look.obj.data.materials.clear()
        look.obj.data.materials.append(tag)
        tags.append(tag)
    base = members[0].obj
    boolean(base, "UNION", [m.obj for m in members[1:]], transfer=True)
    glued = base.data.copy()
    slots = list(glued.materials)
    for look, tag in zip(members, tags):
        index = slots.index(tag) if tag in slots else -1
        bm = bmesh.new()
        bm.from_mesh(glued)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != index], context="FACES")
        for face in bm.faces:
            face.material_index = 0
        mesh = bpy.data.meshes.new(look.obj.data.name)
        bm.to_mesh(mesh)
        bm.free()
        replace_mesh(look.obj, mesh)
        look.obj.data.materials.clear()
    bpy.data.meshes.remove(glued)
    for tag in tags:
        bpy.data.materials.remove(tag)


def finish(look, floor_standing):
    """Drops faces under a floor-standing prop, merges coplanar faces, and gives the mesh planar
    UVs and hard edges."""
    bm = bmesh.new()
    bm.from_mesh(look.obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    if floor_standing and not look.collide and not look.invisible:
        under = [f for f in bm.faces if f.normal.z < -0.999 and all(v.co.z < 0.01 for v in f.verts)]
        bmesh.ops.delete(bm, geom=under, context="FACES")
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges)
    flat = [e for e in bm.edges if not (e.link_faces and e.link_faces[0].smooth)]
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(0.5), verts=bm.verts, edges=flat, delimit={"NORMAL"})
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    uv_layer = bm.loops.layers.uv.verify()
    for face in bm.faces:
        n = face.normal
        reference = Vector((0, 1, 0)) if abs(n.z) > 0.9 else Vector((0, 0, 1))
        t = reference.cross(n).normalized()
        b = n.cross(t)
        for loop in face.loops:
            loop[uv_layer].uv = (loop.vert.co.dot(t) / STUDS_PER_UV, loop.vert.co.dot(b) / STUDS_PER_UV)
    for edge in bm.edges:
        faces = edge.link_faces
        smooth = len(faces) == 2 and all(f.smooth for f in faces) and faces[0].normal.angle(faces[1].normal, 0) < SHARP_ANGLE
        edge.smooth = smooth
    bm.to_mesh(look.obj.data)
    bm.free()


def build_asset(asset, origin, collection, empty):
    parts = part_passes.refine(asset["parts"])
    root = bpy.data.objects.new(asset["name"], None)
    root.empty_display_type = "PLAIN_AXES"
    root.location = origin
    collection.objects.link(root)

    groups = {}
    for part in parts:
        if part["transparency"] >= 1 and part.get("socket"):
            continue
        key = tuple(round(part[k], 3) if isinstance(part[k], float) else part[k] for k in LOOK_KEYS)
        groups.setdefault(key, []).append(part)

    taken = set()
    looks = []
    for _, group in sorted(groups.items(), key=lambda item: -len(item[1])):
        components = {}
        for p in group:
            components[p["component"]] = components.get(p["component"], 0) + 1
        best = max(sorted(components), key=lambda c: components[c])
        name = unique(best, taken)
        look = Look(group)
        look.name = name
        build_look(look, f"{asset['name']}_{name}", collection, empty)
        looks.append(look)

    carve(looks)
    glue(looks)
    visible = [look for look in looks if not look.invisible and len(look.obj.data.polygons)]
    for look in looks:
        if not look.invisible and not len(look.obj.data.polygons):
            print(f"build_from_parts: {asset['name']}: {look.name} is wholly inside other parts; dropped")
    floor_standing = bool(visible) and min(bounds(look.obj)[0].z for look in visible) > -0.01 and min(
        bounds(look.obj)[0].z for look in visible
    ) < 0.01

    for look in looks:
        if not len(look.obj.data.polygons):
            # wholly inside other looks: nothing of it can be seen, so it is not a part at all
            bpy.data.objects.remove(look.obj)
            continue
        finish(look, floor_standing)
        stamp(look, root)

    for part in parts:
        if part.get("socket"):
            add_effect_host(asset, part, root, collection, taken)


def stamp(look, root):
    obj, first = look.obj, look.first
    obj.data.materials.clear()
    obj.data.materials.append(material_for(first))
    obj["rbx_name"] = look.name
    obj["rbx_material"] = first["material"]
    obj["rbx_color"] = "#" + first["color"]
    obj["rbx_transparency"] = round(first["transparency"], 3)
    obj["rbx_reflectance"] = round(first["reflectance"], 3)
    obj["rbx_collide"] = first["collide"]
    obj["rbx_query"] = first["query"]
    obj["rbx_touch"] = first["touch"]
    obj["rbx_shadow"] = first["shadow"]
    obj.parent = root


def unique(name, taken):
    candidate, n = name, 1
    while candidate in taken:
        n += 1
        candidate = f"{name}{n}"
    taken.add(candidate)
    return candidate


def add_effect_host(asset, part, root, collection, taken):
    """An invisible box the size of the part that carried lights or particles. Not an empty: a
    ParticleEmitter on a part fills the part's box, and on an Attachment it shrinks to a point, so
    a brazier's sparks became a thin column. `rbx_box` has build-kit.luau restore the box's real
    size and turn, which the importer flattens into an axis-aligned one. Built from the part as
    authored, before the passes reshaped it: the effect fills what it always filled."""
    name = part["socket"]
    if name in taken:
        fail(f"{asset['name']}: effect host {name} has the name of another part")
    taken.add(name)
    source = part.get("_authored", part)
    bm = bmesh.new()
    solid_box(bm, source["size"])
    host = new_object(f"{asset['name']}_{name}", bm, collection)
    bm.free()
    position, rotation = roblox_frame(source["cframe"])
    host.matrix_basis = Matrix.Translation(C @ position) @ (C @ rotation @ C).to_4x4()
    host["rbx_name"] = name
    host["rbx_box"] = True
    host["rbx_material"] = "SmoothPlastic"
    host["rbx_color"] = "#" + part["color"]
    host["rbx_transparency"] = 1.0
    host["rbx_collide"] = False
    host["rbx_query"] = False
    host["rbx_touch"] = False
    host["rbx_shadow"] = False
    host.display_type = "WIRE"
    host.parent = root


def footprint(asset):
    reach = 1.0
    for part in asset["parts"]:
        position, _ = roblox_frame(part["cframe"])
        reach = max(reach, abs(position.x) + max(part["size"]), abs(position.z) + max(part["size"]))
    return reach


def main():
    source, destination = args()
    with open(source, encoding="utf-8") as handle:
        assets = json.load(handle)["assets"]
    bpy.ops.wm.read_homefile(use_empty=True)
    collection = bpy.context.scene.collection
    # The operand of a self-union: a mesh with nothing in it.
    empty = bpy.data.objects.new("_empty", bpy.data.meshes.new("_empty"))
    collection.objects.link(empty)

    only = os.environ.get("KITIFY_ONLY")
    if only:
        assets = [a for a in assets if a["name"] in only.split(",")]

    for asset in assets:
        for part in asset["parts"]:
            if part.get("socket"):
                part["_authored"] = {"size": list(part["size"]), "cframe": list(part["cframe"])}

    # Laid out in rows so the file is browsable; where an asset stands in the .blend does not
    # matter to the game, only its parts relative to its root.
    x = y = row_depth = 0.0
    for asset in assets:
        reach = footprint(asset)
        if x > 200:
            x, y, row_depth = 0.0, y + row_depth + 8, 0.0
        build_asset(asset, Vector((x + reach, y + reach, 0)), collection, empty)
        x += 2 * reach + 8
        row_depth = max(row_depth, 2 * reach)

    bpy.data.objects.remove(empty)
    bpy.ops.wm.save_as_mainfile(filepath=destination)
    print(f"build_from_parts: {len(assets)} asset(s) -> {destination}")


main()
