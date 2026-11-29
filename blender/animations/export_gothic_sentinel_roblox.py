"""
Exports the 14-bone single-mesh Gothic Sentinel (`EnemyGothicSentinel_Anim_Detailed.blend`)
into a single Roblox-ready `.glb` (`EnemyGothicSentinel_Roblox.glb`) with embedded PBR palette
textures (Color, Metallic, Roughness, Emissive) so all 10 material colors survive Roblox's
3D importer intact on ONE Skinned MeshPart.

Run via:
    blender --background --python blender/animations/export_gothic_sentinel_roblox.py
"""

import os
import sys
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
ENEMIES_DIR = os.path.normpath(os.path.join(SCRIPT_DIR, "..", "enemies"))
if ENEMIES_DIR not in sys.path:
    sys.path.insert(0, ENEMIES_DIR)

BLEND_IN = os.path.join(SCRIPT_DIR, "EnemyGothicSentinel_Anim_Detailed.blend")
GLB_OUT = os.path.join(SCRIPT_DIR, "EnemyGothicSentinel_Roblox.glb")
TEX_DIR = os.path.join(SCRIPT_DIR, "textures")
os.makedirs(TEX_DIR, exist_ok=True)

# Exact sRGB palette values matching `build_gothic_sentinel_simple.py` MAT_SPECS.
PALETTE_SPECS = [
    ("GothicCrimson", (146, 24, 28), 0.72, 0.36, (0, 0, 0)),
    ("GothicBloodDark", (84, 14, 18), 0.68, 0.44, (0, 0, 0)),
    ("ForgedIron", (56, 52, 60), 0.86, 0.36, (0, 0, 0)),
    ("IronHighlight", (98, 92, 104), 0.90, 0.28, (0, 0, 0)),
    ("DarkUndersuit", (24, 22, 28), 0.22, 0.72, (0, 0, 0)),
    ("CloakBrown", (84, 66, 56), 0.04, 0.88, (0, 0, 0)),
    ("CloakDark", (52, 40, 35), 0.04, 0.90, (0, 0, 0)),
    ("CyberCable", (222, 160, 36), 0.25, 0.42, (0, 0, 0)),
    ("EmissiveRed", (255, 58, 32), 0.00, 0.12, (255, 48, 22)),
    ("EmissiveHotCore", (255, 136, 62), 0.00, 0.10, (255, 118, 44)),
]


def make_grid_image(name: str, filepath: str, cell_rgba_fn, colorspace: str = "sRGB", size: int = 256, grid: int = 4):
    """Creates a crisp `grid x grid` palette PNG with 64x64px solid cells (zero mip bleed)."""
    img = bpy.data.images.new(name=name, width=size, height=size, alpha=True)
    img.colorspace_settings.name = colorspace
    cell = size // grid
    pixels = [0.0] * (size * size * 4)

    for idx, spec in enumerate(PALETTE_SPECS):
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


def main():
    bpy.ops.wm.open_mainfile(filepath=BLEND_IN)

    arm_obj = next((o for o in bpy.data.objects if o.type == "ARMATURE"), None)
    mesh_obj = next((o for o in bpy.data.objects if o.type == "MESH" and o.name != "GothicFloor"), None)
    assert arm_obj and mesh_obj, f"Expected armature and mesh, found: {[(o.name, o.type) for o in bpy.data.objects]}"
    print(f"Found Armature={arm_obj.name}, Mesh={mesh_obj.name}")

    # Reset rig to clean rest pose before exporting so Roblox binds the exact neutral pose.
    if arm_obj.animation_data:
        arm_obj.animation_data.action = None
    for pb in arm_obj.pose.bones:
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    bpy.context.view_layer.update()

    # Build 4 crisp PBR palette maps on a 4x4 grid (64x64px cells).
    name_to_idx = {spec[0]: idx for idx, spec in enumerate(PALETTE_SPECS)}
    grid = 4

    def srgb_color_fn(spec):
        r, g, b = spec[1]
        return (r / 255.0, g / 255.0, b / 255.0, 1.0)

    def mr_fn(spec):
        # glTF MetallicRoughness map packs Roughness in Green, Metallic in Blue.
        metallic = spec[2]
        roughness = spec[3]
        return (0.0, roughness, metallic, 1.0)

    def metallic_fn(spec):
        m = spec[2]
        return (m, m, m, 1.0)

    def roughness_fn(spec):
        r = spec[3]
        return (r, r, r, 1.0)

    def emissive_fn(spec):
        r, g, b = spec[4]
        return (r / 255.0, g / 255.0, b / 255.0, 1.0)

    img_color = make_grid_image(
        "GothicSentinel_Color",
        os.path.join(TEX_DIR, "GothicSentinel_Color.png"),
        srgb_color_fn,
        colorspace="sRGB",
    )
    img_metal = make_grid_image(
        "GothicSentinel_Metallic",
        os.path.join(TEX_DIR, "GothicSentinel_Metallic.png"),
        metallic_fn,
        colorspace="Non-Color",
    )
    img_rough = make_grid_image(
        "GothicSentinel_Roughness",
        os.path.join(TEX_DIR, "GothicSentinel_Roughness.png"),
        roughness_fn,
        colorspace="Non-Color",
    )
    img_emissive = make_grid_image(
        "GothicSentinel_Emissive",
        os.path.join(TEX_DIR, "GothicSentinel_Emissive.png"),
        emissive_fn,
        colorspace="sRGB",
    )

    # Map each polygon's UV to the dead-center of its material's 64x64 palette cell.
    mesh = mesh_obj.data
    slot_names = [m.name if m else "ForgedIron" for m in mesh.materials]
    uv_layer = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        mname = slot_names[poly.material_index] if poly.material_index < len(slot_names) else "ForgedIron"
        idx = name_to_idx.get(mname, 2)
        gx = idx % grid
        gy = idx // grid
        u = (gx + 0.5) / grid
        v = (gy + 0.5) / grid
        for loop_idx in poly.loop_indices:
            uv_layer.data[loop_idx].uv = (u, v)

    # Replace the 10 multi-material slots with 1 unified PBR material (`GothicSentinelMat`).
    mat = bpy.data.materials.new(name="GothicSentinelMat")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()

    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    out_node.location = (400, 0)
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.location = (100, 0)
    bsdf.inputs["Emission Strength"].default_value = 3.0
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])

    def add_tex(img, y_pos, target_input):
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        tn.interpolation = "Closest"
        tn.location = (-300, y_pos)
        nt.links.new(tn.outputs["Color"], bsdf.inputs[target_input])
        return tn

    add_tex(img_color, 300, "Base Color")
    add_tex(img_metal, 60, "Metallic")
    add_tex(img_rough, -180, "Roughness")
    add_tex(img_emissive, -420, "Emission Color")

    mesh.materials.clear()
    mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.material_index = 0

    # Measure world extents & tri count for rbx-import-asset Step 2 verification.
    mesh.calc_loop_triangles()
    tri_count = len(mesh.loop_triangles)
    xs = [v.co.x for v in mesh.vertices]
    ys = [v.co.y for v in mesh.vertices]
    zs = [v.co.z for v in mesh.vertices]
    print(f"Mesh: {mesh_obj.name} | verts={len(mesh.vertices)} | tris={tri_count}")
    print(
        f"Extents (Blender units): X=[{min(xs):.3f}, {max(xs):.3f}], "
        f"Y=[{min(ys):.3f}, {max(ys):.3f}], Z=[{min(zs):.3f}, {max(zs):.3f}], H={max(zs)-min(zs):.3f}"
    )

    # Select ONLY SentinelRig and EnemyGothicSentinel (exclude cameras/lights if any).
    bpy.ops.object.select_all(action="DESELECT")
    arm_obj.select_set(True)
    mesh_obj.select_set(True)
    bpy.context.view_layer.objects.active = arm_obj

    bpy.ops.export_scene.gltf(
        filepath=GLB_OUT,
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
    print(f"Exported Roblox GLB: {GLB_OUT} ({os.path.getsize(GLB_OUT)} bytes)")


if __name__ == "__main__":
    main()
