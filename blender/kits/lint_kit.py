"""Finds the geometry faults that make a kit asset look badly put together (docs/kits.md, "Lint"):

    blender -b blender/kits/<Kit>.blend --python blender/kits/lint_kit.py -- [--json out.json] [--strict]

Per asset, over its visible meshes (not effect hosts, not invisible hulls):

- **coplanar**: two faces facing the same way in the same plane (within 0.002) that overlap. The
  depth buffer cannot tell them apart, so they flicker: z-fighting. Always a fault.
- **stacked**: the same, 0.002 to 0.05 apart. Close enough to shimmer at arena distances.
- **touching**: two faces in one plane facing each other, i.e. where two solids touch. Never seen,
  only paid for, and the sign the solids were not glued.
- **tris**: triangles, to compare against the asset's size and copies.

Prints one line per asset with findings and exits 1 with --strict when any coplanar overlap is
found. Never saves the .blend.
"""

import json
import math
import sys

import bmesh
import bpy
from mathutils import Vector

COPLANAR = 0.002
STACKED = 0.05
MIN_AREA = 1e-3


def options():
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    out = argv[argv.index("--json") + 1] if "--json" in argv else None
    return out, "--strict" in argv


def visible_meshes(root):
    for obj in root.children_recursive:
        if obj.type != "MESH" or obj.get("rbx_box") or obj.get("rbx_transparency", 0) >= 1:
            continue
        yield obj


def triangles(obj, depsgraph):
    """World-space triangles of an object: (normal, vertices, area)."""
    evaluated = obj.evaluated_get(depsgraph)
    mesh = evaluated.to_mesh()
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bm.transform(obj.matrix_world)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    out = []
    for face in bm.faces:
        if face.calc_area() > 1e-6:
            out.append((face.normal.copy(), [v.co.copy() for v in face.verts], face.calc_area()))
    bm.free()
    evaluated.to_mesh_clear()
    return out


def basis(normal):
    reference = Vector((0, 0, 1)) if abs(normal.z) < 0.9 else Vector((1, 0, 0))
    t = normal.cross(reference).normalized()
    return t, normal.cross(t)


def clip(subject, edge_a, edge_b):
    """Sutherland-Hodgman against one edge of a counter-clockwise convex clip polygon."""

    def inside(p):
        return (edge_b[0] - edge_a[0]) * (p[1] - edge_a[1]) - (edge_b[1] - edge_a[1]) * (p[0] - edge_a[0]) >= -1e-9

    def cross_point(p, q):
        dx, dy = q[0] - p[0], q[1] - p[1]
        ex, ey = edge_b[0] - edge_a[0], edge_b[1] - edge_a[1]
        denom = dx * ey - dy * ex
        if abs(denom) < 1e-12:
            return p
        s = ((edge_a[0] - p[0]) * ey - (edge_a[1] - p[1]) * ex) / denom
        return (p[0] + s * dx, p[1] + s * dy)

    result = []
    for i, current in enumerate(subject):
        previous = subject[i - 1]
        if inside(current):
            if not inside(previous):
                result.append(cross_point(previous, current))
            result.append(current)
        elif inside(previous):
            result.append(cross_point(previous, current))
    return result


def area2d(poly):
    return abs(sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly)))) / 2


def ccw(poly):
    signed = sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly)))
    return poly if signed > 0 else list(reversed(poly))


def overlap(tri_a, tri_b, normal):
    t, b = basis(normal)
    a = ccw([(v.dot(t), v.dot(b)) for v in tri_a])
    poly = [(v.dot(t), v.dot(b)) for v in tri_b]
    for i in range(3):
        poly = clip(poly, a[i - 1], a[i])
        if len(poly) < 3:
            return 0.0
    return area2d(poly)


def lint_asset(root, depsgraph):
    tris = []
    for obj in visible_meshes(root):
        for normal, verts, _ in triangles(obj, depsgraph):
            lo = Vector((min(v[i] for v in verts) for i in range(3)))
            hi = Vector((max(v[i] for v in verts) for i in range(3)))
            tris.append((obj.name, normal, verts, lo, hi))
    found = {"coplanar": 0.0, "stacked": 0.0, "touching": 0.0}
    pairs = {"coplanar": [], "stacked": [], "touching": []}
    for i in range(len(tris)):
        name_a, n_a, v_a, lo_a, hi_a = tris[i]
        for j in range(i + 1, len(tris)):
            name_b, n_b, v_b, lo_b, hi_b = tris[j]
            d = n_a.dot(n_b)
            if abs(d) < 0.9999:
                continue
            if any(lo_a[k] > hi_b[k] + STACKED or lo_b[k] > hi_a[k] + STACKED for k in range(3)):
                continue
            gap = abs(n_a.dot(v_b[0] - v_a[0]))
            if gap > STACKED:
                continue
            if d < 0:
                kind = "touching" if gap <= COPLANAR else None
            else:
                kind = "coplanar" if gap <= COPLANAR else "stacked"
            if kind is None or (name_a == name_b and kind == "stacked"):
                continue
            area = overlap(v_a, v_b, n_a)
            if area > MIN_AREA:
                found[kind] += area
                pairs[kind].append((name_a, name_b, round(area, 4), round(gap, 4)))
    return {
        "tris": len(tris),
        "objects": len(list(visible_meshes(root))),
        **{k: round(v, 3) for k, v in found.items()},
        "worst": {k: sorted(v, key=lambda p: -p[2])[:3] for k, v in pairs.items() if v},
    }


def main():
    out, strict = options()
    depsgraph = bpy.context.evaluated_depsgraph_get()
    roots = sorted((o for o in bpy.context.scene.objects if o.parent is None and not o.name.startswith("_")), key=lambda o: o.name)
    report = {}
    faults = 0
    for root in roots:
        result = lint_asset(root, depsgraph)
        report[root.name] = result
        if result["coplanar"] or result["stacked"] or result["touching"]:
            print(
                f"{root.name}: coplanar {result['coplanar']} st2, stacked {result['stacked']} st2, "
                f"touching {result['touching']} st2, {result['tris']} tris  {result['worst']}"
            )
        faults += result["coplanar"] > 0
    total = sum(r["tris"] for r in report.values())
    print(f"lint_kit: {len(report)} asset(s), {total} tris, {faults} with coplanar overlaps")
    if out:
        with open(out, "w", encoding="utf-8") as handle:
            json.dump(report, handle, indent=1)
    if strict and faults:
        sys.exit(1)


main()
