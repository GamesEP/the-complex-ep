"""Clean-up passes over part-built props before build_from_parts.py meshes them (docs/kits.md,
"Converting part-built props"). Pure Python on the parts from assets.json, in Roblox space (Y up),
so it runs and tests without Blender: `python3 blender/kits/part_passes.py` runs the self test.

Parts built in Studio overlap, float and stack in ways that a Part hides and a merged mesh shows:
slabs stacked a few thousandths of a stud apart z-fight, a finial floating 0.025 above its post
shows a hairline of light, a band standing 0.025 proud of a shaft shimmers at distance. These
passes settle each case on the parts themselves; the mesh passes then carve and glue the solids.

Every pass edits `cframe` and `size` in place and adds three keys the builder reads:
`_rank` (who keeps an overlapping region: higher wins), `_shape` (which solid to build), and
`_params` (that solid's extra numbers).
"""

import math

# A detail closer than this to a surface reads as a mistake: flush it or stand it clear.
FLUSH_BELOW = 0.015
PROUD = 0.06
LIP_ZONE = 0.05
# "Flush" stands this far proud, so the carve under it always removes the body's face: exactly
# equal planes come out of different transforms a rounding error apart, either way round.
FLUSH_EPSILON = 0.0005
# Gaps up to this between parts meant to touch are closed, and the part sinks this far in.
GAP_ZONE = 0.06
SINK = 0.02
# A floor inlay: a slab at most this thick whose underside is on the asset's floor.
FLAT_THICKNESS = 0.15
FLOOR_TOLERANCE = 0.02
# Two parts whose transparency differs by less than this are the same glass.
TRANSPARENCY_MERGE = 0.03

# The art decisions that no rule can make. Component name fragments, matched with `in`.
SPIRES = ("Spire", "Pinnacle", "PostFinial")  # a box turned 45 degrees -> a pyramid
ROOFS = ("RoofBase",)  # -> a hipped frustum that the spire continues
BASKETS = ("Cage",)  # -> an open basket the flame sits in
RAISED_INLAYS = ("GrateBar",)  # inlay bars that stay proud of the flush floor
SPOKES = ("Spoke",)  # trimmed to the rose disc they cross
CHAMFERED = ("Cap", "Lid", "Coping", "Crown", "Corbel", "Sill", "TableSlab", "AltarSlab")  # top edges catch light
CHAMFER = 0.06
LANCET = {"ArchCrown", "Apex", "Glass", "LeadPane", "Mullion", "Recess"}  # -> a gabled window head
GABLES = ("GateArchGable",)  # two bars crossed at a peak -> one mitred gable
BRACKETS = (("Bracket", "Shaft"),)  # (arm, what it holds): the arm ends inside the thing it holds
CLOTHS = ("Cloth",)  # draped over the slab it crosses, never coming out of its sides
PLANTED = ("SwordBlade",)  # driven into whatever is under it
BELLS = ("Bell",)  # hung from the roof over them on a stem
# A post poking out of the cap, neck, band or step it runs into by up to this much is covered.
WRAP_ZONE = 0.13
# A pane in an opening grows across gaps up to this to the frame around it.
PANE_GAP = 0.6
DRAPE = 0.075


# --- vectors on plain tuples ------------------------------------------------------------------


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def add(a, b, scale=1.0):
    return (a[0] + b[0] * scale, a[1] + b[1] * scale, a[2] + b[2] * scale)


def position(part):
    return tuple(part["cframe"][0:3])


def axes(part):
    """The part's local X, Y and Z in Roblox space: the columns of its rotation."""
    r = part["cframe"][3:]
    return (r[0], r[3], r[6]), (r[1], r[4], r[7]), (r[2], r[5], r[8])


def set_position(part, p):
    part["cframe"] = [p[0], p[1], p[2]] + list(part["cframe"][3:])


def visible(part):
    return part["transparency"] < 1


def volume(part):
    sx, sy, sz = part["size"]
    return sx * sy * sz


def detail_order(part):
    """A detail is the thinner part (a band, a cap, a cross), whatever its volume: on a short
    pillar the iron band outweighs a corner shaft and is still the band. Ascending = more detail."""
    return (min(part["size"]), volume(part))


def opaque(part):
    return part["transparency"] == 0


def yaw_only(part):
    return abs(axes(part)[1][1]) > 0.9999


def extent(part, u):
    """Half the part's length along the world direction u (exact for a box)."""
    return sum(h / 2 * abs(dot(a, u)) for a, h in zip(axes(part), part["size"]))


def interval(part, u):
    c = dot(position(part), u)
    e = extent(part, u)
    return c - e, c + e


def local_axis(part, u):
    """Which of the part's axes is parallel to u, or None."""
    for i, a in enumerate(axes(part)):
        if abs(abs(dot(a, u)) - 1) < 1e-4:
            return i
    return None


def shared_axes(a, b):
    return [u for u in axes(a) if local_axis(b, u) is not None]


def overlap_across(a, b, u, margin=0.05):
    """Do a and b overlap, by more than `margin`, seen along u? u is a local axis of both, so
    each projects to a rectangle and four separating directions settle it."""
    for w in [x for x in axes(a) + axes(b) if abs(dot(x, u)) < 1e-4]:
        lo_a, hi_a = interval(a, w)
        lo_b, hi_b = interval(b, w)
        if min(hi_a, hi_b) - max(lo_a, lo_b) <= margin:
            return False
    return True


def resize_along(part, u, lo, hi):
    """Give the part the interval [lo, hi] along u, a local axis of the part."""
    i = local_axis(part, u)
    c = dot(position(part), u)
    size = list(part["size"])
    size[i] = hi - lo
    part["size"] = size
    set_position(part, add(position(part), u, (lo + hi) / 2 - c))


# --- passes -----------------------------------------------------------------------------------


def merge_transparency(parts):
    """Two panes of one colour whose transparency differs by 0.02 cost a MeshPart each and blend
    twice where they overlap (the lancet's Glass and Apex). They become one glass."""
    keys = ("material", "color", "reflectance", "collide", "query", "touch", "shadow")
    groups = {}
    for part in parts:
        if visible(part) and part["transparency"] > 0:
            groups.setdefault(tuple(part[k] for k in keys), []).append(part)
    for group in groups.values():
        group.sort(key=volume, reverse=True)
        for part in group:
            lead = next(p for p in group if abs(p["transparency"] - part["transparency"]) < TRANSPARENCY_MERGE)
            part["transparency"] = lead["transparency"]


def flatten_floor(parts):
    """Floor inlays were slabs stacked 0.002 to 0.04 apart, so their tops fought (the daises, the
    quad inlay, the crypt grate). They become one flush surface: every slab runs from the floor
    to the highest top, and where they overlap the one that stood highest keeps the surface."""
    flat = [
        p
        for p in parts
        if visible(p)
        and p["shape"] == "Block"
        and yaw_only(p)
        and p["size"][local_axis(p, (0, 1, 0))] <= FLAT_THICKNESS
        and interval(p, (0, 1, 0))[0] <= FLOOR_TOLERANCE
    ]
    if len(flat) < 2:
        return
    floor = min(interval(p, (0, 1, 0))[0] for p in flat)
    top = max(interval(p, (0, 1, 0))[1] for p in flat)
    for part in flat:
        part["_rank"] = (1, round(interval(part, (0, 1, 0))[1], 4), -volume(part))
        raised = any(name in part["component"] for name in RAISED_INLAYS)
        resize_along(part, (0, 1, 0), floor, top + (PROUD if raised else 0))
        part["_flat"] = True
    surround = max(flat, key=lambda p: p["size"][0] * p["size"][2])
    for part in flat:
        if part is not surround:
            clip_to_footprint(part, surround)


def footprint_polygon(part):
    """The part's outline seen from above, as (x, z) corners in order."""
    x_axis, _, z_axis = axes(part)
    c = position(part)
    hx, hz = part["size"][0] / 2, part["size"][2] / 2
    return [
        (c[0] + x_axis[0] * sx * hx + z_axis[0] * sz * hz, c[2] + x_axis[2] * sx * hx + z_axis[2] * sz * hz)
        for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))
    ]


def clip_to_footprint(part, surround):
    """An inlay ends at the edge of the slab it is inlaid in. A diamond laid on a square dais
    stuck its points out past the edge (the daises' Octagon and brass corners, QuadStoneInlay):
    Roblox cannot cut one part by another, a mesh can. It stands FLUSH_EPSILON past the edge so
    the carve takes the surround's side face rather than leaving two in one plane."""
    lo_x, hi_x = interval(surround, (1, 0, 0))
    lo_z, hi_z = interval(surround, (0, 0, 1))
    e = FLUSH_EPSILON
    outline = footprint_polygon(part)
    polygon = outline
    for normal, limit in (((1, 0), hi_x + e), ((-1, 0), -(lo_x - e)), ((0, 1), hi_z + e), ((0, -1), -(lo_z - e))):
        polygon = clip_polygon(polygon, normal, limit)
    if len(polygon) == len(outline) and all(math.dist(a, b) < 1e-6 for a, b in zip(polygon, outline)):
        return
    lo, hi = interval(part, (0, 1, 0))
    flat_prism(part, polygon, lo, hi)


def close_gaps(parts):
    """A part floating a hairline off the one it stands on (a finial 0.025 above its post, a
    banner 0.03 below its rod) shows a sliver of light. The detail grows across the gap and SINK
    into the body. Grows, not moves: moving it would open a gap at its other end."""
    blocks = [p for p in parts if visible(p) and p["shape"] == "Block" and not p.get("_flat")]
    for small in sorted(blocks, key=detail_order):
        for big in blocks:
            if big is small or detail_order(big) < detail_order(small):
                continue
            for u in shared_axes(small, big):
                lo_s, hi_s = interval(small, u)
                lo_b, hi_b = interval(big, u)
                if not overlap_across(small, big, u):
                    continue
                if 0.0005 < lo_s - hi_b < GAP_ZONE:
                    resize_along(small, u, hi_b - SINK, hi_s)
                elif 0.0005 < lo_b - hi_s < GAP_ZONE:
                    resize_along(small, u, lo_s, lo_b + SINK)


def parallel(a, b):
    return all(local_axis(b, u) is not None for u in axes(a))


def overlapping(a, b):
    return all(min(interval(a, u)[1], interval(b, u)[1]) - max(interval(a, u)[0], interval(b, u)[0]) > 1e-3 for u in axes(a))


def contained(a, b):
    return all(interval(b, u)[0] <= interval(a, u)[0] and interval(a, u)[1] <= interval(b, u)[1] for u in axes(b))


def settle(face, body, outward):
    """Where a detail's face should go, given the body's face on the same side. `outward` is +1
    on the high side and -1 on the low. Closer than FLUSH_BELOW, in front or behind, goes flush,
    so the two are one plane. A thin lip in front stands PROUD clear. A detail set back behind the
    body's face is left: once the solids are glued that is a clean step, and pushing it forward
    thickened banners and changed designs."""
    beyond = (face - body) * outward
    if beyond != 0 and abs(beyond) < FLUSH_BELOW:
        return body + outward * FLUSH_EPSILON
    if FLUSH_BELOW <= beyond < LIP_ZONE:
        return body + outward * PROUD
    return face


def settle_lips(parts):
    """A detail through a body (a band on a torch cage, a coping on a pilaster) whose face stands
    a hairline in front of the body's reads as sloppy and shimmers at distance. Opaque parts only:
    a mullion through translucent glass is meant to pass through it. Never below the floor."""
    blocks = [p for p in parts if opaque(p) and p["shape"] == "Block" and not p.get("_flat")]
    floor = min((interval(p, (0, 1, 0))[0] for p in parts if visible(p)), default=0)
    for small in sorted(blocks, key=detail_order):
        for big in blocks:
            if big is small or detail_order(big) < detail_order(small):
                continue
            if not parallel(small, big) or not overlapping(small, big) or contained(small, big):
                continue
            for u in axes(big):
                lo_s, hi_s = interval(small, u)
                lo_b, hi_b = interval(big, u)
                lo, hi = settle(lo_s, lo_b, -1), settle(hi_s, hi_b, 1)
                if abs(u[1]) > 0.9999 and min(lo * u[1], hi * u[1]) < floor - 1e-6:
                    continue
                if (lo, hi) != (lo_s, hi_s):
                    resize_along(small, u, lo, hi)


def trim_spokes(parts):
    """Rose spokes were 0.3 longer than the disc they cross, so their ends stood past the rim."""
    discs = [p for p in parts if p["shape"] == "Cylinder" and visible(p)]
    for part in parts:
        if part["shape"] != "Block" or not any(name in part["component"] for name in SPOKES) or not discs:
            continue
        # the rose disc, not the hub boss on the same centre: the widest disc the spoke centre is on
        def diameter_of(d):
            return min(d["size"][1], d["size"][2])

        near = [d for d in discs if math.dist(position(d), position(part)) < diameter_of(d) / 2]
        if not near:
            continue
        diameter = diameter_of(max(near, key=diameter_of))
        i = max(range(3), key=lambda k: part["size"][k])
        if part["size"][i] > diameter:
            size = list(part["size"])
            size[i] = diameter - 0.1
            part["size"] = size


def covered(post, cap):
    """How much of the post's footprint the cap's covers. A collar covers nearly all of it; a
    rail ending in a post covers much less, and must not grow round it."""
    share = 1.0
    for u in ((1, 0, 0), (0, 0, 1)):
        lo_p, hi_p = interval(post, u)
        lo_c, hi_c = interval(cap, u)
        share *= max(0.0, min(hi_p, hi_c) - max(lo_p, lo_c)) / (hi_p - lo_p)
    return share


def wrap_posts(parts):
    """A post that runs into a cap, a neck, a band or a step narrower than itself pokes its
    corner out of that part's side: the pillars' cluster shafts stood 0.125 out of the capital
    neck and 0.025 out of the iron bands, the bunker's pilasters 0.1 out of the coping. The part
    it runs into grows to cover it and stand PROUD, as a cap does. Only the part across the post
    (shorter along it, covering most of its footprint) grows, and never past WRAP_ZONE: a clasp standing in
    front of a lid is meant to."""
    up = (0, 1, 0)
    blocks = [p for p in parts if opaque(p) and p["shape"] == "Block" and not p.get("_flat") and yaw_only(p)]
    for post in blocks:
        for cap in blocks:
            if cap is post or not parallel(post, cap) or not overlapping(post, cap):
                continue
            lo_p, hi_p = interval(post, up)
            lo_c, hi_c = interval(cap, up)
            if hi_c - lo_c >= hi_p - lo_p or post["material"] == "Fabric" or covered(post, cap) < 0.8:
                continue
            # a collar is wider than the post both ways; a cap need only take the post's end
            ends_in = lo_c < hi_p <= hi_c or lo_c <= lo_p < hi_c
            if not ends_in and any(interval(cap, u)[1] - interval(cap, u)[0] < interval(post, u)[1] - interval(post, u)[0] for u in ((1, 0, 0), (0, 0, 1))):
                continue
            for u in (axes(cap)[0], axes(cap)[2]):
                lo_s, hi_s = interval(post, u)
                lo_b, hi_b = interval(cap, u)
                lo, hi = lo_b, hi_b
                if 1e-3 < hi_s - hi_b <= WRAP_ZONE:
                    hi = hi_s + PROUD
                if 1e-3 < lo_b - lo_s <= WRAP_ZONE:
                    lo = lo_s - PROUD
                if (lo, hi) != (lo_b, hi_b):
                    resize_along(cap, u, lo, hi)


def seat_panes(parts):
    """A glass pane set in an opening stopped short of the columns, sill and lintel around it,
    so its edge showed in a slot of air (the apse lancets, 0.3 to 0.45 clear). It grows into the
    frame by SINK wherever the frame is within PANE_GAP, so its edge is buried as a glazed
    pane's is."""
    panes = [p for p in parts if visible(p) and p["transparency"] > 0 and p["shape"] == "Block"]
    frame = [p for p in parts if opaque(p) and p["shape"] == "Block"]
    for pane in panes:
        depth = min(range(3), key=lambda i: pane["size"][i])
        for i, u in enumerate(axes(pane)):
            if i == depth:
                continue
            across = [w for k, w in enumerate(axes(pane)) if k != i]
            lo_p, hi_p = interval(pane, u)
            lo, hi = lo_p, hi_p
            for wall in frame:
                if local_axis(wall, u) is None or not overlap_across(pane, wall, u, margin=0.0):
                    continue
                if any(min(interval(pane, w)[1], interval(wall, w)[1]) - max(interval(pane, w)[0], interval(wall, w)[0]) <= 0 for w in across):
                    continue
                lo_w, hi_w = interval(wall, u)
                if -1e-4 <= lo_w - hi_p < PANE_GAP:
                    hi = max(hi, lo_w + SINK) if hi == hi_p else min(hi, lo_w + SINK)
                if -1e-4 <= lo_p - hi_w < PANE_GAP:
                    lo = min(lo, hi_w - SINK) if lo == lo_p else max(lo, hi_w - SINK)
            if (lo, hi) != (lo_p, hi_p):
                resize_along(pane, u, lo, hi)


def end_brackets(parts):
    """A wall torch's bracket ran through the shaft it holds and out of its front. It ends on
    the shaft's centre line, inside it. The shaft is tilted, so the centre line is found at the
    bracket's height."""
    for arm_name, held_name in BRACKETS:
        arms = [p for p in parts if arm_name in p["component"]]
        held = [p for p in parts if held_name in p["component"]]
        if len(arms) != 1 or len(held) != 1:
            continue
        arm, shaft = arms[0], held[0]
        u = max(axes(arm), key=lambda a: abs(dot(a, (0, 0, 1))))
        along = axes(shaft)[1]
        if local_axis(arm, (0, 0, 1)) is None or abs(along[1]) < 0.5:
            continue
        t = (position(arm)[1] - position(shaft)[1]) / along[1]
        centre = dot(add(position(shaft), along, t), u)
        lo, hi = interval(arm, u)
        if lo < centre < hi:
            resize_along(arm, u, lo, centre) if dot(position(arm), u) < centre else resize_along(arm, u, centre, hi)


def drape_cloths(parts):
    """An altar cloth crossing a table slab came out of the slab's sides with its top a hair
    under the slab's (CandleAltarHub), so it read as two red blocks stuck into the stone. It lies
    DRAPE thick over the slab and falls DRAPE clear of each edge it hangs over."""
    up = (0, 1, 0)
    for cloth in [p for p in parts if any(n in p["component"] for n in CLOTHS) and p["material"] == "Fabric"]:
        for slab in parts:
            if slab is cloth or "Slab" not in slab["component"] or not opaque(slab) or not overlapping(cloth, slab):
                continue
            lo_s, hi_s = interval(slab, up)
            lo_c, hi_c = interval(cloth, up)
            if not lo_s < hi_c <= hi_s + 2 * DRAPE or lo_c >= lo_s:
                continue
            resize_along(cloth, up, lo_c, hi_s + DRAPE)
            for u in (axes(slab)[0], axes(slab)[2]):
                if local_axis(cloth, u) is None:
                    continue
                lo_b, hi_b = interval(slab, u)
                lo, hi = interval(cloth, u)
                if 0 < hi - hi_b < 0.2:
                    hi = hi_b + DRAPE
                if 0 < lo_b - lo < 0.2:
                    lo = lo_b - DRAPE
                resize_along(cloth, u, lo, hi)


def plant(parts):
    """The shrine's memorial sword hung 0.3 over its plinth, touching nothing. It is driven in."""
    up = (0, 1, 0)
    for blade in [p for p in parts if any(n in p["component"] for n in PLANTED) and yaw_only(p)]:
        lo, hi = interval(blade, up)
        under = [
            p for p in parts
            if p is not blade and opaque(p) and overlap_across(blade, p, up, margin=0.0) and 0 < lo - interval(p, up)[1] < 0.5
        ]
        if under:
            resize_along(blade, up, max(interval(p, up)[1] for p in under) - SINK, hi)


def choose_shapes(parts):
    """Which solid each part becomes. A Ball keeps its authored size now: Roblox drew a 2.4-wide
    fire core as a 0.72 sphere, but a mesh can be the shape that was meant."""
    names = {p["component"] for p in parts}
    brazier = {"Bowl", "Rim", "FireCore"} <= names
    for part in parts:
        name, shape = part["component"], part["shape"]
        part.setdefault("_shape", shape.lower())
        if not visible(part):
            continue
        if shape == "Ball" and part["material"] == "Neon" and "Flame" in name:
            part["_shape"] = "teardrop"
        elif shape == "Block" and yaw_only(part) and any(s in name for s in SPIRES):
            part["_shape"] = "pyramid"
        elif shape == "Block" and any(s in name for s in ROOFS):
            part["_shape"] = "frustum"
            part["_params"] = {"top": 0.5}
        elif shape == "Block" and any(s in name for s in BASKETS):
            part["_shape"] = "basket"
            part["_params"] = {"wall": 0.07}
        elif shape == "Block" and yaw_only(part) and any(s in name for s in CHAMFERED):
            # never more than a quarter of the slab, or a thin cap turns into a wedge
            part["_params"] = {"chamfer": min(CHAMFER, min(part["size"]) / 4)}
    if brazier:
        shape_brazier(parts)
    if LANCET <= names:
        shape_lancet(parts)
    gables = [p for p in parts if any(g in p["component"] for g in GABLES)]
    if len(gables) == 2:
        crowns = sorted(gables, key=lambda p: position(p)[0])
        bar = axes(crowns[0])[0]
        mitre(parts, crowns, abs(position(crowns[0])[0]) + crowns[0]["size"][0] / 2 * abs(bar[0]))
    shape_roses(parts)
    square_roofs(parts)
    hang_bells(parts)


def shape_brazier(parts):
    """The brazier was a brass-topped table with a fire marble half sunk in it: a solid rim on a
    solid bowl. Now the rim is a ring, the bowl has a cavity under it, and the fire is a mound of
    embers in the cavity, as wide as it was authored."""
    by = {p["component"]: p for p in parts}
    bowl, rim, fire = by["Bowl"], by["Rim"], by["FireCore"]
    up = (0, 1, 0)
    hole = min(fire["size"][0] + 0.5, bowl["size"][0] - 0.6)
    bowl_lo, bowl_hi = interval(bowl, up)
    floor = bowl_lo + 0.35
    rim["_shape"] = "ring"
    rim["_params"] = {"hole": hole}
    bowl["_shape"] = "cup"
    bowl["_params"] = {"hole": hole, "depth": bowl_hi - floor}
    fire_top = interval(fire, up)[1]
    width = hole - 0.15
    fire["_shape"] = "dome"
    # sunk SINK into the cavity floor, so the union glues them instead of leaving two faces a
    # rounding error apart
    base = floor - SINK
    fire["size"] = [width, fire_top - base, width]
    set_position(fire, (position(fire)[0], (base + fire_top) / 2, position(fire)[2]))


def clip_polygon(points, normal, limit):
    """The part of a convex polygon where normal . p <= limit (one Sutherland-Hodgman step)."""
    out = []
    for i, p in enumerate(points):
        q = points[(i + 1) % len(points)]
        dp = normal[0] * p[0] + normal[1] * p[1] - limit
        dq = normal[0] * q[0] + normal[1] * q[1] - limit
        if dp <= 0:
            out.append(p)
        if (dp < 0 < dq) or (dq < 0 < dp):
            t = dp / (dp - dq)
            out.append((p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t))
    return out


def prism(part, polygon):
    """Makes an upright part the extrusion of `polygon` (x, y in the asset's frame) along Z,
    keeping its depth: build_from_parts builds it as a `prism` solid."""
    xs, ys = [p[0] for p in polygon], [p[1] for p in polygon]
    cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
    part["cframe"] = [cx, cy, position(part)[2], 1, 0, 0, 0, 1, 0, 0, 0, 1]
    part["size"] = [max(xs) - min(xs), max(ys) - min(ys), part["size"][2]]
    part["_shape"] = "prism"
    part["_params"] = {**part.get("_params", {}), "polygon": [(x - cx, y - cy) for x, y in polygon]}


def under_gable(part, ridge, slope, top=None):
    """Cuts an unrotated box off at the roof line y = ridge - slope * |x|; `top` first stretches
    it up to that height, so a pane fills the gable instead of stopping square under it."""
    x, y, _ = position(part)
    sx, sy, _ = part["size"]
    hi = y + sy / 2 if top is None else top
    rect = [(x - sx / 2, y - sy / 2), (x + sx / 2, y - sy / 2), (x + sx / 2, hi), (x - sx / 2, hi)]
    polygon = clip_polygon(clip_polygon(rect, (slope, 1), ridge), (-slope, 1), ridge)
    if top is not None or len(polygon) != 4 or any(not close(a[1], b[1], 1e-6) for a, b in zip(polygon, rect)):
        prism(part, polygon)


def mitre(parts, crowns, reach):
    """Two bars crossed at a peak, mirrored about x = 0 (a lancet's crown, the gate's gable),
    become one chevron: a single mitred peak, ending square at +-reach. Crossed, each bar's end
    stood out past the other's top edge and the pair read as an X. Returns the roof line."""
    left, right = crowns
    bar = axes(left)[0]
    slope = abs(bar[1] / bar[0])
    ridge = position(left)[1] + abs(position(left)[0]) * slope  # the centre line at x = 0
    half = left["size"][1] / 2 * math.hypot(1, slope)  # half the thickness, measured upright

    def roof(x, offset):
        return ridge + offset - slope * abs(x)

    prism(
        left,
        [
            (-reach, roof(reach, -half)),
            (0, ridge - half),
            (reach, roof(reach, -half)),
            (reach, roof(reach, half)),
            (0, ridge + half),
            (-reach, roof(reach, half)),
        ],
    )
    left["_params"]["chamfer"] = min(CHAMFER, left["size"][2] / 4)
    # the crown wins every overlap, so what runs into it is cut there
    left["_rank"] = (2, 0, 0)
    parts.remove(right)
    return slope, ridge, half


def shape_lancet(parts):
    """The lancet's head was two slate bars crossed over a glass diamond: the diamond's tip stood
    above the bars, the bars ran past the jambs and the jambs ran up through the bars. Now it is
    one mitred crown ending flush on the outer jambs, and everything behind it (the pane, the
    lead, the recess) is cut to the gable it frames, so nothing shows above the roof line."""
    crowns = sorted((p for p in parts if p["component"] == "ArchCrown"), key=lambda p: position(p)[0])
    mullions = [p for p in parts if p["component"] == "Mullion"]
    if len(crowns) != 2 or not all(axes(p)[0] == (1, 0, 0) and axes(p)[1] == (0, 1, 0) for p in mullions):
        return
    jamb = max(mullions, key=lambda p: abs(position(p)[0]))
    # the jambs' outer faces
    slope, ridge, half = mitre(parts, crowns, abs(position(jamb)[0]) + jamb["size"][0] / 2)
    for apex in [p for p in parts if p["component"] == "Apex"]:
        parts.remove(apex)

    for part in parts:
        name = part["component"]
        if name == "Glass":
            # stops at the crown's centre line: the edge is buried in the crown, never above it
            under_gable(part, ridge, slope, top=ridge)
        elif name == "LeadPane":
            # buried too, but not on the glass's cut: two panes ending in one plane fight there
            under_gable(part, ridge - half / 2, slope, top=ridge - half / 2)
        elif name == "Recess":
            under_gable(part, ridge + half, slope, top=ridge + half)
        elif name == "Mullion":
            under_gable(part, ridge, slope)
        elif name == "Transom":
            # into the jambs and no further: the bars poked out past their outer faces
            lo, hi = interval(part, (1, 0, 0))
            inner = abs(position(jamb)[0])
            resize_along(part, (1, 0, 0), max(lo, -inner), min(hi, inner))


def flat_prism(part, polygon, lo, hi):
    """Makes a floor part the extrusion of `polygon` ((x, z) seen from above) from lo up to hi.
    The prism is built along local Z, so local Z is turned to world up: local Y is world -Z."""
    xs, zs = [p[0] for p in polygon], [p[1] for p in polygon]
    cx, cz = (min(xs) + max(xs)) / 2, (min(zs) + max(zs)) / 2
    part["cframe"] = [cx, (lo + hi) / 2, cz, 1, 0, 0, 0, 0, 1, 0, -1, 0]
    part["size"] = [max(xs) - min(xs), max(zs) - min(zs), hi - lo]
    part["_shape"] = "prism"
    part["_params"] = {"polygon": [(x - cx, -(z - cz)) for x, z in polygon]}


def shape_roses(parts):
    """A rose window's spokes stood proud of the glass and ended in the air at its rim, and the
    disc's edge showed all round. A stone rim of the spokes' look now runs round the disc: the
    spokes end in it and the glass edge is buried in it."""
    discs = [p for p in parts if p["shape"] == "Cylinder" and visible(p) and p["transparency"] > 0]
    for disc in discs:
        spokes = [p for p in parts if any(n in p["component"] for n in SPOKES) and math.dist(position(p)[1:], position(disc)[1:]) < 1e-3]
        if not spokes:
            continue
        axis = axes(disc)[0]
        radius = min(disc["size"][1], disc["size"][2]) / 2
        reach = max(max(s["size"]) for s in spokes) / 2
        # 0.1 behind the glass, not a hair: a pane face a hair from the rim's reads as stacked
        lo = min(interval(disc, axis)[0], *(interval(s, axis)[0] for s in spokes)) - 0.1
        hi = max(interval(disc, axis)[1], *(interval(s, axis)[1] for s in spokes))
        rim = dict(spokes[0])
        centre = dot(position(disc), axis)
        rim["component"] = disc["component"] + "Rim"
        rim["shape"] = "Cylinder"
        rim["cframe"] = list(add(position(disc), axis, (lo + hi) / 2 - centre)) + list(disc["cframe"][3:])
        rim["size"] = [hi - lo, 2 * (radius + 0.1), 2 * (radius + 0.1)]
        rim["_shape"] = "annulus"
        rim["_params"] = {"hole": 2 * (reach - 0.45)}
        rim.pop("_rank", None)
        parts.append(rim)
        # the glass ends 0.1 inside the rim rather than lying across its whole width
        hole = rim["_params"]["hole"]
        disc["size"] = [disc["size"][0], hole + 0.2, hole + 0.2]


def square_roofs(parts):
    """A roof or spire turned 45 degrees over four square-set posts left the posts' corners
    standing out from under its eaves (the belfries), and a spire set between posts with nothing
    over them floated above the bell with the posts' bare tops round it (HubColumn). The roof is
    turned square to the posts; a spire with no roof under it widens to cover them and stands on
    their tops."""
    up = (0, 1, 0)
    tops = [p for p in parts if p.get("_shape") in ("frustum", "pyramid") and visible(p)]
    for roof in tops:
        lo, hi = interval(roof, up)
        c = position(roof)
        posts = [
            p for p in parts
            if opaque(p) and p["shape"] == "Block" and p.get("_shape") == "block" and yaw_only(p)
            and lo - 1.0 < interval(p, up)[1] < lo + 1.0 and interval(p, up)[0] < lo
            and max(abs(position(p)[0] - c[0]), abs(position(p)[2] - c[2])) > 1e-3
            and math.dist((position(p)[0], position(p)[2]), (c[0], c[2])) < max(roof["size"][0], roof["size"][2]) * 1.2
        ]
        if len(posts) < 4:
            continue
        reach = max(max(abs(interval(p, u)[k] - dot(c, u)) for p in posts for k in (0, 1)) for u in ((1, 0, 0), (0, 0, 1)))
        square = [c[0], c[1], c[2], 1, 0, 0, 0, 1, 0, 0, 0, 1]
        above = [p for p in tops if p is not roof and interval(p, up)[0] >= lo and math.dist((position(p)[0], position(p)[2]), (c[0], c[2])) < 1e-3]
        roof["cframe"] = square
        for spire in above:
            spire["cframe"] = [*position(spire), 1, 0, 0, 0, 1, 0, 0, 0, 1]
        if roof["size"][0] / 2 < reach:
            # a spire straight on the posts: as wide as they are plus an eave, standing on them
            post_top = max(interval(p, up)[1] for p in posts)
            side = 2 * (reach + PROUD)
            roof["size"] = [side, hi - (post_top - SINK), side]
            set_position(roof, (c[0], (hi + post_top - SINK) / 2, c[2]))


def hang_bells(parts):
    """The belfry bells hung in the air, 0.6 under their roofs with nothing holding them. Each
    gets a stem of its own look up into the roof or spire over it."""
    up = (0, 1, 0)
    for bell in [p for p in parts if any(n in p["component"] for n in BELLS) and opaque(p) and yaw_only(p)]:
        top = interval(bell, up)[1]
        over = [
            p for p in parts
            if p is not bell and opaque(p) and overlap_across(bell, p, up, margin=0.0) and interval(p, up)[0] >= top - 1e-6
        ]
        if not over:
            continue
        roof = min(interval(p, up)[0] for p in over)
        if roof - top > 2.0:
            continue
        stem = dict(bell)
        stem["component"] = bell["component"] + "Stem"
        width = min(0.35, min(bell["size"][0], bell["size"][2]) / 4)
        stem["size"] = [width, roof - top + 2 * SINK, width]
        stem["cframe"] = [position(bell)[0], (top + roof) / 2, position(bell)[2], 1, 0, 0, 0, 1, 0, 0, 0, 1]
        stem["_shape"] = "block"
        stem.pop("_params", None)
        stem.pop("_rank", None)
        parts.append(stem)


def rank(parts):
    """Where two solids overlap, the higher rank keeps the region: the detail, because a band, a
    cross or a coping lies on a body, never the other way round."""
    for part in parts:
        part.setdefault("_rank", (0, -min(part["size"]), -volume(part)))


def refine(parts):
    merge_transparency(parts)
    flatten_floor(parts)
    trim_spokes(parts)
    close_gaps(parts)
    settle_lips(parts)
    drape_cloths(parts)
    wrap_posts(parts)
    seat_panes(parts)
    end_brackets(parts)
    plant(parts)
    choose_shapes(parts)
    rank(parts)
    return parts


# --- self test --------------------------------------------------------------------------------


def block(component, pos, size, yaw=0.0, **look):
    c, s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))
    part = {
        "component": component,
        "shape": "Block",
        "cframe": [*pos, c, 0, s, 0, 1, 0, -s, 0, c],
        "size": list(size),
        "material": "Slate",
        "color": "000000",
        "transparency": 0.0,
        "reflectance": 0.0,
        "collide": False,
        "query": False,
        "touch": False,
        "shadow": True,
    }
    part.update(look)
    return part


def close(a, b, tolerance=1e-6):
    return abs(a - b) < tolerance


def bar(component, pos, size, degrees, **look):
    """A block turned in the window's plane (about Z), as the lancet's crown bars are."""
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    part = block(component, pos, size, **look)
    part["cframe"] = [*pos, c, -s, 0, s, c, 0, 0, 0, 1]
    return part


def lancet_test():
    """LancetWindow_2's numbers: the crown is cut to one mitred piece ending on the jambs, and
    nothing behind it reaches above its centre line."""
    jambs = [block("Mullion", (x, 7.6, 0.155), (0.85, 14.9, 1.15)) for x in (-3.744, 3.744)]
    inner = block("Mullion", (1.296, 7.6, 0.155), (0.36, 14.9, 1.15), material="CorrodedMetal")
    glass = block("Glass", (0, 7.25, -0.225), (7.2, 12.5, 0.32), material="Neon", transparency=0.42)
    apex = bar("Apex", (0, 13.5, -0.205), (5.04, 5.04, 0.38), 45, material="Neon", transparency=0.40)
    recess = block("Recess", (0, 7.25, -0.675), (9.2, 14.5, 0.9), material="Basalt")
    lead = block("LeadPane", (0, 7.25, -0.005), (7.3, 12.6, 0.18), material="Glass", transparency=0.58)
    transom = block("Transom", (0, 11.25, 0.155), (8.6, 0.42, 1.05), material="CorrodedMetal")
    crowns = [bar("ArchCrown", (x, 14.375, 0.275), (5.904, 1.05, 1.55), d) for x, d in ((-2.016, 42), (2.016, -42))]
    parts = [*jambs, inner, glass, apex, recess, lead, transom, *crowns]
    refine(parts)
    names = [p["component"] for p in parts]
    assert names.count("ArchCrown") == 1 and "Apex" not in names, names
    crown = parts[names.index("ArchCrown")]
    xs = [x for x, _ in crown["_params"]["polygon"]]
    assert close(max(xs), 3.744 + 0.425, 1e-6) and close(min(xs), -max(xs), 1e-6), "flush on the jambs"
    ridge = 14.375 + 2.016 * math.tan(math.radians(42))
    for part in (glass, lead, *jambs, inner):
        cx, cy = position(part)[:2]
        for x, y in part["_params"]["polygon"]:
            assert y + cy <= ridge - math.tan(math.radians(42)) * abs(x + cx) + 1e-6, part["component"]
    assert interval(glass, (0, 1, 0))[1] > 15.5, "the pane fills the gable"
    assert close(interval(transom, (1, 0, 0))[1], 3.744), "the transom ends inside the jamb"
    assert crown["_rank"] > max(p["_rank"] for p in parts if p is not crown)


def integration_test():
    """The lancet's faults elsewhere: a gable of crossed bars, a dais inlay past its edge, a post
    out of its capital, a pane short of its frame, a roof turned off its posts, a bracket through
    its shaft, a cloth inside its slab, a sword over its plinth, a rose without a rim."""
    gables = [bar("GateArchGable", (x, 20.4, 0), (14, 2.2, 4.2), d) for x, d in ((-5.2, 33.99), (5.2, -33.99))]
    parts = gables[:]
    refine(parts)
    assert len(parts) == 1 and parts[0]["_shape"] == "prism", "one mitred gable"
    xs = [x for x, _ in parts[0]["_params"]["polygon"]]
    assert close(max(xs), 5.2 + 7 * math.cos(math.radians(33.99)), 1e-3), "ends where the bars did"

    outer = block("Outer", (0, 0.035, 0), (28.4, 0.07, 28.4))
    corner = block("Corner", (13, 0.055, 13), (3, 0.11, 3), yaw=45, material="Metal")
    refine([outer, corner])
    xs = [x for x, _ in corner["_params"]["polygon"]]
    zs = [-y for _, y in corner["_params"]["polygon"]]
    assert max(xs) + position(corner)[0] <= 14.2 + 2 * FLUSH_EPSILON, "inside the dais"
    assert max(zs) + position(corner)[2] <= 14.2 + 2 * FLUSH_EPSILON
    assert close(interval(corner, (0, 1, 0))[1], 0.11, 1e-6), "still the inlay's top"

    shaft = block("ClusterShaft", (3.65, 9.35, 3.65), (1.75, 16.1, 1.75))
    neck = block("CapitalNeck", (0, 17.2, 0), (8.8, 1.1, 8.8), material="Cobblestone")
    rail = block("Rail", (2.5, 9, 3.65), (5, 0.38, 1.6))  # ends in the shaft: never wraps it
    refine([shaft, neck, rail])
    assert close(interval(neck, (1, 0, 0))[1], 4.525 + PROUD), interval(neck, (1, 0, 0))
    assert close(interval(rail, (0, 0, 1))[1], 3.65 + 0.8), "a rail is not a collar"

    pane = block("Lancet", (0, 12.5, 0), (0.38, 10, 5.4), material="Neon", transparency=0.44)
    sill = block("Sill", (0, 6.2, 0), (3.4, 2, 26))
    lintel = block("Lintel", (0, 18.8, 0), (3.6, 2, 27))
    columns = [block("Column", (0, 12.5, z), (2.8, 12.6, 1.7)) for z in (-3.55, 3.55)]
    refine([pane, sill, lintel, *columns])
    assert close(interval(pane, (0, 1, 0))[0], 7.2 - SINK) and close(interval(pane, (0, 1, 0))[1], 17.8 + SINK)
    assert close(interval(pane, (0, 0, 1))[1], 2.7 + SINK), interval(pane, (0, 0, 1))

    posts = [block("BelfryPost", (x, 36, z), (1.5, 4.6, 1.5)) for x in (-3.2, 3.2) for z in (-3.2, 3.2)]
    roof = block("BelfryRoofBase", (0, 39.3, 0), (8.2, 2.2, 8.2), yaw=45)
    spire = block("BelfrySpire", (0, 44.3, 0), (4.2, 9.5, 4.2), yaw=45)
    refine([*posts, roof, spire])
    assert yaw_only(roof) and close(axes(roof)[0][0], 1) and close(axes(spire)[0][0], 1), "square to the posts"
    bell = block("BelfryBell", (0, 36.1, 0), (2.8, 3, 2.8), material="Metal")
    parts = [*posts, block("BelfryRoofBase", (0, 39.3, 0), (8.2, 2.2, 8.2), yaw=45), bell]
    refine(parts)
    stem = parts[-1]
    assert stem["component"] == "BelfryBellStem" and stem["material"] == "Metal"
    assert interval(stem, (0, 1, 0))[0] < 37.6 and interval(stem, (0, 1, 0))[1] > 38.2, "from the bell into the roof"

    plate = block("Plate", (0, 1.3, -0.973), (0.95, 2.6, 0.35))
    bracket = block("Bracket", (0, 1.25, -0.343), (0.32, 0.32, 1.45))
    held = block("Shaft", (0, 1.95, 0.227), (0.36, 2.6, 0.36), material="Wood")
    c, s = math.cos(math.radians(16)), math.sin(math.radians(16))
    held["cframe"] = [0, 1.95, 0.227, 1, 0, 0, 0, c, -s, 0, s, c]
    refine([plate, bracket, held])
    centre = 0.227 + (1.25 - 1.95) / c * s
    assert close(interval(bracket, (0, 0, 1))[1], centre, 1e-6), "ends on the shaft's centre line"

    slab = block("CandleAltarSlab", (-0.05, 4.05, 0), (4.3, 0.52, 7.8))
    cloth = block("CandleAltarCloth", (0, 2.75, 0), (4.45, 3.1, 3), material="Fabric")
    refine([slab, cloth])
    assert close(interval(cloth, (0, 1, 0))[1], interval(slab, (0, 1, 0))[1] + DRAPE), "lies over the slab"
    assert close(interval(cloth, (1, 0, 0))[1], 2.1 + DRAPE) and close(interval(cloth, (1, 0, 0))[0], -2.2 - DRAPE)

    plinth = block("Plinth", (0, 0.75, 0), (9.2, 1.5, 5.2))
    blade = block("MemorialSwordBlade", (0, 5.6, 0), (0.85, 7.6, 0.42), material="Metal")
    refine([plinth, blade])
    assert close(interval(blade, (0, 1, 0))[0], 1.5 - SINK)

    disc = block("RoseWindowCore", (-0.413, 6.4, 0), (0.45, 12.2, 12.2), material="Neon", transparency=0.42)
    disc["shape"] = "Cylinder"
    spoke = block("RoseSpoke", (0.087, 6.4, 0), (0.72, 12.8, 0.45))
    parts = [disc, spoke]
    refine(parts)
    rim = parts[-1]
    assert rim["_shape"] == "annulus" and rim["material"] == "Slate"
    assert rim["size"][1] > 12.2 and rim["_params"]["hole"] < 12.1, "covers the spoke ends"
    assert rim["_params"]["hole"] < disc["size"][1] < rim["size"][1], "the glass edge is buried in the rim"


def self_test():
    # a finial floating 0.025 over its post lands on it and sinks SINK in
    post = block("Pier", (0, 2.05, 0), (2.2, 4.1, 2.2))
    finial = block("PostFinial", (0, 4.7, 0), (0.75, 1.15, 0.75), yaw=45)
    refine([post, finial])
    assert close(interval(finial, (0, 1, 0))[0], 4.1 - SINK), interval(finial, (0, 1, 0))
    assert close(interval(finial, (0, 1, 0))[1], 4.7 + 1.15 / 2), "the finial's top stays put"
    assert finial["_shape"] == "pyramid"

    # a band 0.025 proud of a shaft stands PROUD clear; one 0.005 proud goes flush
    shaft = block("Shaft", (0, 5, 0), (8.0, 10, 8.0))
    band = block("Band", (0, 5, 0), (8.05, 0.45, 8.05))
    trim = block("Trim", (0, 7, 0), (8.01, 0.3, 8.01))
    refine([shaft, band, trim])
    assert close(interval(band, (1, 0, 0))[1], 4.0 + PROUD), interval(band, (1, 0, 0))
    assert close(interval(trim, (1, 0, 0))[1], 4.0 + FLUSH_EPSILON), interval(trim, (1, 0, 0))
    assert band["_rank"] > shaft["_rank"]

    # a band 0.025 proud of a short shaft it outweighs is still the detail: the band moves
    stub = block("Shaft", (4, 2, 0), (1.75, 2.0, 1.75))
    ring = block("Band", (0, 2, 0), (9.8, 0.45, 9.8))
    refine([stub, ring])
    assert close(interval(ring, (1, 0, 0))[1], 4.875 + PROUD), interval(ring, (1, 0, 0))
    assert stub["size"] == [1.75, 2.0, 1.75]

    # a detail set back 0.04 behind the body is left alone
    body = block("Body", (0, 2, 0), (4, 4, 4))
    inset = block("Inset", (0, 2, 2.0 - 0.04 - 0.1), (2, 2, 0.2))
    refine([body, inset])
    assert close(interval(inset, (0, 0, 1))[1], 1.96)

    # stacked floor slabs share one top, and the one that stood highest ranks first
    outer = block("Outer", (0, 0.035, 0), (20, 0.07, 20))
    inlay = block("Inlay", (0, 0.045, 0), (10, 0.09, 10), yaw=45)
    bar = block("GrateBar", (0, 0.04, 0), (8, 0.08, 0.5))
    refine([outer, inlay, bar])
    assert close(interval(outer, (0, 1, 0))[1], 0.09) and close(interval(inlay, (0, 1, 0))[1], 0.09)
    assert close(interval(bar, (0, 1, 0))[1], 0.09 + PROUD)
    assert inlay["_rank"] > outer["_rank"]

    # two panes 0.02 apart in transparency become one glass
    glass = block("Glass", (0, 0, 0), (6, 11, 0.3), material="Neon", transparency=0.42)
    apex = block("Apex", (0, 5, 0), (4, 4, 0.3), material="Neon", transparency=0.40)
    refine([glass, apex])
    assert glass["transparency"] == apex["transparency"] == 0.42

    lancet_test()
    integration_test()

    # a part far from everything is left alone
    lone = block("Lone", (50, 1, 0), (1, 2, 1))
    before = (list(lone["cframe"]), list(lone["size"]))
    refine([post, lone])
    assert (lone["cframe"], lone["size"]) == before
    print("part_passes: self test passed")


if __name__ == "__main__":
    self_test()
