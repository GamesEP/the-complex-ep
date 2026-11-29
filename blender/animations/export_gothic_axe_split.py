"""
Re-exports the Gothic Executioner (`EnemyGothicAxe_Detailed.blend`) as a Roblox GLB with the axe
split into its own skinned mesh (`AxeWeapon`, still weighted 100% to the `Axe` bone).

Why: the axe enemy throws its axe, and a single skinned mesh cannot hide one weapon while it is in
flight. As a sibling MeshPart named `Axe*`, `EnemyAnimator` hides it the same way it hides the old
tactical model's axe parts while `AxeThrown` is set.

Run via:
    blender --background blender/animations/EnemyGothicAxe_Detailed.blend \
        --python blender/animations/export_gothic_axe_split.py
"""

import os
import sys

import bmesh
import bpy

SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
if SCRIPT_DIR not in sys.path:
    sys.path.insert(0, SCRIPT_DIR)

from gothic_rig_lib import PALETTE_SPECS, TEX_DIR, _make_palette_png  # noqa: E402

BASE = "EnemyGothicAxe"
GLB_OUT = os.path.join(SCRIPT_DIR, f"{BASE}_Roblox_Split.glb")


def main():
    scene = bpy.context.scene
    arm = next(o for o in scene.objects if o.type == "ARMATURE")
    body = next(o for o in scene.objects if o.type == "MESH" and o.parent == arm)

    # Rest pose, no action: the GLB carries geometry and skin only; the game drives the bones.
    arm.animation_data.action = None
    for t in arm.animation_data.nla_tracks:
        t.mute = True
    for pb in arm.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()

    # One palette material, identical to gothic_rig_lib.export_all_formats.
    name_to_idx = {spec[0]: idx for idx, spec in enumerate(PALETTE_SPECS)}
    grid = 4
    imgs = {
        "Base Color": _make_palette_png(f"{BASE}_Color", os.path.join(TEX_DIR, f"{BASE}_Color.png"),
                                        lambda s: (s[1][0] / 255.0, s[1][1] / 255.0, s[1][2] / 255.0, 1.0), colorspace="sRGB"),
        "Metallic": _make_palette_png(f"{BASE}_Metallic", os.path.join(TEX_DIR, f"{BASE}_Metallic.png"),
                                      lambda s: (s[2], s[2], s[2], 1.0), colorspace="Non-Color"),
        "Roughness": _make_palette_png(f"{BASE}_Roughness", os.path.join(TEX_DIR, f"{BASE}_Roughness.png"),
                                       lambda s: (s[3], s[3], s[3], 1.0), colorspace="Non-Color"),
        "Emission Color": _make_palette_png(f"{BASE}_Emissive", os.path.join(TEX_DIR, f"{BASE}_Emissive.png"),
                                            lambda s: (s[4][0] / 255.0, s[4][1] / 255.0, s[4][2] / 255.0, 1.0), colorspace="sRGB"),
    }
    mesh = body.data
    slot_names = [m.name if m else "ForgedIron" for m in mesh.materials]
    uv_layer = mesh.uv_layers.active or mesh.uv_layers.new(name="UVMap")
    for poly in mesh.polygons:
        mname = slot_names[poly.material_index] if poly.material_index < len(slot_names) else "ForgedIron"
        idx = name_to_idx.get(mname, 2)
        u, v = ((idx % grid) + 0.5) / grid, ((idx // grid) + 0.5) / grid
        for li in poly.loop_indices:
            uv_layer.data[li].uv = (u, v)

    mat = bpy.data.materials.new(name=f"{BASE}Mat")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out_node = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Emission Strength"].default_value = 3.0
    nt.links.new(bsdf.outputs["BSDF"], out_node.inputs["Surface"])
    for inp, img in imgs.items():
        tn = nt.nodes.new("ShaderNodeTexImage")
        tn.image = img
        tn.interpolation = "Closest"
        nt.links.new(tn.outputs["Color"], bsdf.inputs[inp])
    mesh.materials.clear()
    mesh.materials.append(mat)
    for poly in mesh.polygons:
        poly.material_index = 0

    # Split every face whose vertices all belong to the Axe bone into `AxeWeapon`.
    axe_group = body.vertex_groups["Axe"].index
    weapon = body.copy()
    weapon.data = body.data.copy()
    weapon.name = "AxeWeapon"
    weapon.data.name = "AxeWeapon"
    scene.collection.objects.link(weapon)

    def is_axe(v):
        return any(g.group == axe_group and g.weight > 0.5 for g in v.groups)

    for obj, keep_axe in ((body, False), (weapon, True)):
        me = obj.data
        axe_verts = {v.index for v in me.vertices if is_axe(v)}
        bm = bmesh.new()
        bm.from_mesh(me)
        bm.faces.ensure_lookup_table()
        doomed = [f for f in bm.faces if all(v.index in axe_verts for v in f.verts) != keep_axe]
        bmesh.ops.delete(bm, geom=doomed, context="FACES")
        loose = [v for v in bm.verts if not v.link_faces]
        bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(me)
        bm.free()
        me.update()
        me.calc_loop_triangles()
        print(f"SPLIT {obj.name}: {len(me.vertices)} verts, {len(me.loop_triangles)} tris")

    bpy.ops.object.select_all(action="DESELECT")
    for o in (arm, body, weapon):
        o.select_set(True)
    bpy.context.view_layer.objects.active = arm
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
        export_animations=False,
    )
    print(f"WROTE {GLB_OUT} ({os.path.getsize(GLB_OUT)} bytes)")


if __name__ == "__main__":
    main()
