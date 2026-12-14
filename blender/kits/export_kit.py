"""Exports every asset in a kit `.blend` for `make kits`. Never run by hand; `scripts/kits.py` runs it:

    blender -b blender/kits/<Kit>.blend --python blender/kits/export_kit.py -- <outDir>

One asset per root object (an object with no parent) whose name does not start with `_`. The
root's origin and rotation are the asset's pivot; its children are the asset's parts. For each
asset it writes `<outDir>/<Asset>.fbx` (meshes, relative to the pivot) and `<outDir>/<Asset>.json`
(what the FBX cannot carry: materials, collision, sockets, attributes, and a content hash).
The conventions are in docs/kits.md.
"""

import hashlib
import json
import os
import re
import sys

import bpy
from mathutils import Matrix

NAME_PATTERN = re.compile(r"^[A-Za-z][A-Za-z0-9_]*$")

# Blender is Z-up and faces -Y; Roblox is Y-up and faces -Z. Measured by uploading an FBX
# exported with the settings below: Blender (x, y, z) lands at Roblox (-x, z, y). A rotation,
# not a mirror, so a socket's rotation converts the same way.
TO_ROBLOX = Matrix(((-1, 0, 0), (0, 0, 1), (0, 1, 0)))

# Custom properties with this prefix configure the pipeline; everything else on a root object
# becomes an attribute on the asset's Model.
RESERVED_PREFIX = "rbx_"
PART_SETTINGS = (
    "rbx_collide",
    "rbx_touch",
    "rbx_query",
    "rbx_shadow",
    "rbx_material",
    "rbx_color",
    "rbx_transparency",
    "rbx_reflectance",
)


def fail(message):
    print(f"export_kit: {message}", file=sys.stderr)
    sys.exit(1)


def out_dir():
    argv = sys.argv
    if "--" not in argv or argv.index("--") + 1 >= len(argv):
        fail("usage: blender -b <kit>.blend --python export_kit.py -- <outDir>")
    return argv[argv.index("--") + 1]


def round_floats(values, digits=5):
    return [round(float(v), digits) + 0.0 for v in values]


def to_roblox_position(vector):
    return round_floats(TO_ROBLOX @ vector)


def to_roblox_rotation(matrix3):
    converted = TO_ROBLOX @ matrix3 @ TO_ROBLOX.transposed()
    return [round_floats(row) for row in converted]


def scalar_props(obj):
    """Custom properties that can become Roblox attributes, sorted for a stable output."""
    out = {}
    for key in sorted(obj.keys()):
        if key.startswith("_"):
            continue
        value = obj[key]
        if isinstance(value, (bool, int, float, str)):
            out[key] = value
    return out


def base_color(material):
    if material is None:
        return None
    if material.node_tree:
        for node in material.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                return round_floats(node.inputs["Base Color"].default_value[:3], 4)
    return round_floats(material.diffuse_color[:3], 4)


def part_name(obj):
    return str(obj.get("rbx_name", obj.name))


def box_frame(obj, pivot_inverse):
    """The object's own box relative to the pivot, for a part with `rbx_box`. Roblox's importer
    bakes an object's rotation into its vertices, so a turned box arrives axis-aligned and larger;
    an effect host needs its real box, because a ParticleEmitter fills its part's Size."""
    from mathutils import Vector

    corners = [Vector(c) for c in obj.bound_box]
    centre = sum(corners, Vector()) / 8
    relative = pivot_inverse @ obj.matrix_world
    dims = obj.dimensions
    return {
        "position": to_roblox_position(relative @ centre),
        "rotation": to_roblox_rotation(relative.to_3x3().normalized()),
        # Blender (x, y, z) is Roblox (-x, z, y): the sizes swap y and z.
        "size": round_floats((dims.x, dims.z, dims.y)),
    }


def part_settings(obj, root, pivot_inverse):
    """A part's own `rbx_*` setting wins, then the root's, then the pipeline default."""
    props = {}
    for key in PART_SETTINGS:
        if key in obj.keys():
            props[key] = obj[key]
        elif key in root.keys():
            props[key] = root[key]
    material = obj.active_material
    collide = bool(props.get("rbx_collide", True))
    settings = {
        # Blender names are unique per file, so two assets cannot both have a `Hull`: `rbx_name`
        # is the Roblox name, and `object` is what the importer calls the MeshPart.
        "name": part_name(obj),
        "object": obj.name,
        "material": material.name if material else None,
        "color": base_color(material),
        "collide": collide,
        "touch": bool(props.get("rbx_touch", collide)),
        "query": bool(props.get("rbx_query", True)),
        "shadow": bool(props.get("rbx_shadow", True)),
        "transparency": round(float(props.get("rbx_transparency", 0.0)), 4),
        "reflectance": round(float(props.get("rbx_reflectance", 0.0)), 4),
        "materialOverride": props.get("rbx_material"),
        "colorOverride": props.get("rbx_color"),
    }
    if obj.get("rbx_box"):
        settings["box"] = box_frame(obj, pivot_inverse)
    return settings


def texture_digest(digest, obj):
    """Image textures ride inside the FBX (`embed_textures`), so a repainted texture is a new upload
    even when no vertex moved."""
    for slot in obj.material_slots:
        material = slot.material
        if not material or not material.node_tree:
            continue
        for node in material.node_tree.nodes:
            image = getattr(node, "image", None)
            if node.type != "TEX_IMAGE" or image is None:
                continue
            digest.update(image.name.encode())
            if image.packed_file:
                digest.update(bytes(image.packed_file.data))
            else:
                path = bpy.path.abspath(image.filepath)
                if os.path.isfile(path):
                    with open(path, "rb") as handle:
                        digest.update(handle.read())


def geometry_digest(digest, obj, pivot_inverse, depsgraph):
    """Feeds what Roblox would see of a mesh into `digest`: evaluated vertices relative to the
    pivot, faces, UVs and textures. The FBX file itself is useless as a hash: it embeds the export
    time, so its bytes differ on every run and every save would re-upload everything."""
    texture_digest(digest, obj)
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    try:
        matrix = pivot_inverse @ obj.matrix_world
        digest.update(obj.name.encode())
        for vertex in mesh.vertices:
            digest.update(repr(round_floats(matrix @ vertex.co)).encode())
        for polygon in mesh.polygons:
            digest.update(repr(tuple(polygon.vertices)).encode())
        if mesh.uv_layers.active:
            for loop_uv in mesh.uv_layers.active.data:
                digest.update(repr(round_floats(loop_uv.uv)).encode())
    finally:
        evaluated.to_mesh_clear()


def describe(root, depsgraph):
    pivot = Matrix.Translation(root.matrix_world.to_translation()) @ root.matrix_world.to_quaternion().to_matrix().to_4x4()
    pivot_inverse = pivot.inverted()
    members = [root] + sorted(root.children_recursive, key=lambda o: o.name)
    members = [o for o in members if not o.name.startswith("_")]

    parts = [o for o in members if o.type == "MESH"]
    sockets = [o for o in members if o.type == "EMPTY" and o is not root]
    if not parts:
        fail(f"{root.name}: no mesh to export (an asset needs at least one mesh object)")
    names = set()
    for obj in parts + sockets:
        for name in (obj.name, part_name(obj)):
            if not NAME_PATTERN.match(name):
                fail(f"{root.name}: '{name}' is not a valid part name (letters, digits, _; no spaces or dots)")
        if part_name(obj) in names:
            fail(f"{root.name}: two parts or sockets are named '{part_name(obj)}'")
        names.add(part_name(obj))

    digest = hashlib.sha256()
    for obj in parts:
        geometry_digest(digest, obj, pivot_inverse, depsgraph)

    socket_list = []
    for socket in sockets:
        relative = pivot_inverse @ socket.matrix_world
        socket_list.append({
            "name": part_name(socket),
            "position": to_roblox_position(relative.to_translation()),
            "rotation": to_roblox_rotation(relative.to_3x3().normalized()),
        })

    description = {
        "name": root.name,
        "parts": [part_settings(o, root, pivot_inverse) for o in parts],
        "sockets": socket_list,
        "attributes": {k: v for k, v in scalar_props(root).items() if not k.startswith(RESERVED_PREFIX)},
    }
    # Two hashes: `geometry` decides whether to upload (only what the FBX carries), `hash` whether
    # the asset changed at all (a material or attribute tweak is reassembled, never re-uploaded).
    geometry = digest.hexdigest()
    digest.update(json.dumps(description, sort_keys=True).encode())
    description["hash"] = digest.hexdigest()
    description["geometry"] = geometry
    return description, parts, pivot


def export_fbx(path, root, parts, pivot):
    """Exports the parts with the pivot moved to the world origin. The scene is never saved, so
    moving the root here does not touch the artist's file."""
    scale = root.matrix_world.to_scale()
    root.matrix_world = Matrix.Diagonal((scale.x, scale.y, scale.z, 1.0))
    bpy.context.view_layer.update()
    bpy.ops.object.select_all(action="DESELECT")
    for obj in parts:
        obj.hide_set(False)
        obj.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.export_scene.fbx(
        filepath=path,
        use_selection=True,
        object_types={"MESH"},
        use_mesh_modifiers=True,
        apply_scale_options="FBX_SCALE_UNITS",
        axis_forward="-Z",
        axis_up="Y",
        use_triangles=True,
        add_leaf_bones=False,
        bake_anim=False,
        path_mode="COPY",
        embed_textures=True,
    )


def main():
    destination = out_dir()
    os.makedirs(destination, exist_ok=True)
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")

    roots = sorted(
        (o for o in bpy.context.scene.objects if o.parent is None and not o.name.startswith("_")),
        key=lambda o: o.name,
    )
    roots = [o for o in roots if o.type in ("MESH", "EMPTY")]
    if not roots:
        fail("no assets: every root object is hidden behind a '_' prefix or is not a mesh/empty")

    depsgraph = bpy.context.evaluated_depsgraph_get()
    described = []
    for root in roots:
        if not NAME_PATTERN.match(root.name):
            fail(f"'{root.name}' is not a valid asset name (letters, digits, _; it becomes a file name)")
        described.append((root,) + describe(root, depsgraph))

    # Every hash is taken before any root is moved for export.
    for root, description, parts, pivot in described:
        export_fbx(os.path.join(destination, f"{root.name}.fbx"), root, parts, pivot)
        with open(os.path.join(destination, f"{root.name}.json"), "w", encoding="utf-8") as handle:
            json.dump(description, handle, indent=2, sort_keys=True)
            handle.write("\n")
        print(f"export_kit: {root.name} ({len(parts)} part(s), {len(description['sockets'])} socket(s))")


main()
