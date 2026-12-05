r"""
Generate greyscale + alpha Medieval Gothic VFX textures under `assets/`.

Every texture is authored in pure white RGB (255, 255, 255) with the sculpted
pattern in the alpha channel (plus luminance modulation where crisp inner
highlights help additive bloom), so tinting via `Color`/`Color3` in Roblox
never introduces muddy dark fringes.

Run:
    python scripts/generate-vfx-textures.py

Then upload via `make sync-assets` (or `.\make.ps1 sync-assets`) so Roblox
records their asset IDs in `src/shared/core/Assets/AssetIds.json`.
"""

from __future__ import annotations

import math
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_DIR = Path(__file__).resolve().parent.parent / "assets"


def save_white_alpha(path: Path, alpha_f: np.ndarray, brightness_f: np.ndarray | None = None) -> None:
    """Save an RGBA PNG with clean white/luminance RGB and sculpted alpha in [0, 1]."""
    a = np.clip(alpha_f, 0.0, 1.0)
    h, w = a.shape
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    if brightness_f is None:
        lum = np.full((h, w), 255, dtype=np.uint8)
    else:
        lum = np.clip(brightness_f * 255.0, 0, 255).astype(np.uint8)
    rgba[..., 0] = lum
    rgba[..., 1] = lum
    rgba[..., 2] = lum
    rgba[..., 3] = np.clip(a * 255.0, 0, 255).astype(np.uint8)
    Image.fromarray(rgba, mode="RGBA").save(path, optimize=True)
    print(f"wrote {path.relative_to(OUT_DIR.parent)} ({w}x{h}, {path.stat().st_size} bytes)")


def periodic_value_noise(size: int, grid: int, rng: np.random.Generator) -> np.ndarray:
    """Seamlessly tileable smooth value noise on [0, 1]."""
    base = rng.random((grid, grid), dtype=np.float32)
    ys = np.linspace(0, grid, size, endpoint=False, dtype=np.float32)
    xs = np.linspace(0, grid, size, endpoint=False, dtype=np.float32)
    x0 = np.floor(xs).astype(np.int32) % grid
    y0 = np.floor(ys).astype(np.int32) % grid
    x1 = (x0 + 1) % grid
    y1 = (y0 + 1) % grid
    fx = xs - np.floor(xs)
    fy = ys - np.floor(ys)
    # Quintic smoothstep for artifact-free tiling
    ux = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    uy = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    v00 = base[np.ix_(y0, x0)]
    v10 = base[np.ix_(y0, x1)]
    v01 = base[np.ix_(y1, x0)]
    v11 = base[np.ix_(y1, x1)]
    top = v00 * (1 - ux[None, :]) + v10 * ux[None, :]
    bot = v01 * (1 - ux[None, :]) + v11 * ux[None, :]
    return top * (1 - uy[:, None]) + bot * uy[:, None]


def periodic_fbm(size: int, octaves: list[tuple[int, float]], seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    weight_sum = 0.0
    for grid, weight in octaves:
        acc += periodic_value_noise(size, grid, rng) * weight
        weight_sum += weight
    return acc / max(weight_sum, 1e-6)


def make_soft_glow(size: int = 512) -> None:
    """Smooth radial under-glow disc with hot inner core and zero border clip."""
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    falloff = np.clip(1.0 - r, 0.0, 1.0)
    halo = falloff ** 2.35
    core = np.exp(-(r * r) * 8.5) * 0.65
    alpha = np.clip(halo * 0.85 + core, 0.0, 1.0) * np.clip((1.0 - r) / 0.12, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-soft-glow.png", alpha)


def make_shock_ring(size: int = 512) -> None:
    """Razor-sharp expanding shockwave ring with painterly inner streak trail."""
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    theta = np.arctan2(yy, xx)

    # Angular streak modulation for hand-crafted turbulent energy edge
    ang_noise = (
        0.50
        + 0.20 * np.sin(theta * 9.0 + 0.7)
        + 0.15 * np.sin(theta * 17.0 - 1.3)
        + 0.10 * np.cos(theta * 29.0 + 2.1)
        + 0.05 * np.sin(theta * 43.0)
    )
    turb = periodic_fbm(size, [(8, 0.55), (16, 0.30), (32, 0.15)], seed=42)

    # Outer leading razor edge around r = 0.87
    outer_edge = np.exp(-((r - 0.875) / 0.032) ** 2)
    # Feathered inner trail fading inward from 0.87 down to 0.52
    inward = np.clip((r - 0.50) / 0.37, 0.0, 1.0) * (r <= 0.89)
    inner_trail = (inward ** 2.4) * (0.45 + 0.55 * ang_noise) * (0.65 + 0.55 * turb)
    # Crisp outer cutoff so quad borders stay clean
    edge_clip = np.clip((0.97 - r) / 0.06, 0.0, 1.0)

    alpha = np.clip(outer_edge * 0.96 + inner_trail * 0.72, 0.0, 1.0) * edge_clip
    save_white_alpha(OUT_DIR / "vfx-shock-ring.png", alpha)


def make_caustic_noise(size: int = 512) -> None:
    """Seamlessly tileable boiling alchemy caustic / Voronoi vein pattern."""
    rng = np.random.default_rng(1337)
    n_pts = 44
    pts_x = rng.random(n_pts, dtype=np.float32)
    pts_y = rng.random(n_pts, dtype=np.float32)

    grid = np.linspace(0.0, 1.0, size, endpoint=False, dtype=np.float32)
    xx, yy = np.meshgrid(grid, grid)

    # Warp coordinates subtly with periodic fBM for organic churning fluid look
    warp_x = periodic_fbm(size, [(4, 0.6), (8, 0.4)], seed=101) - 0.5
    warp_y = periodic_fbm(size, [(4, 0.6), (8, 0.4)], seed=202) - 0.5
    wx = (xx + warp_x * 0.08) % 1.0
    wy = (yy + warp_y * 0.08) % 1.0

    # Periodic Voronoi F1 and F2 distances
    f1 = np.full((size, size), 10.0, dtype=np.float32)
    f2 = np.full((size, size), 10.0, dtype=np.float32)
    for px, py in zip(pts_x, pts_y):
        dx = np.abs(wx - px)
        dx = np.minimum(dx, 1.0 - dx)
        dy = np.abs(wy - py)
        dy = np.minimum(dy, 1.0 - dy)
        d = np.sqrt(dx * dx + dy * dy)
        closer = d < f1
        second = (~closer) & (d < f2)
        f2 = np.where(closer, f1, np.where(second, d, f2))
        f1 = np.where(closer, d, f1)

    edge_dist = f2 - f1
    # Bright glowing caustic filaments along Voronoi cell ridges
    veins = np.exp(-((edge_dist / 0.026) ** 1.65))
    # Secondary soft churning cloud layer underneath
    clouds = periodic_fbm(size, [(4, 0.45), (8, 0.30), (16, 0.17), (32, 0.08)], seed=77)
    clouds = np.clip((clouds - 0.32) / 0.55, 0.0, 1.0) ** 1.35

    alpha = np.clip(veins * 0.88 + clouds * 0.42, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-caustic-noise.png", alpha)


def make_splat_mask(size: int = 512) -> None:
    """Organic irregular alchemy puddle mask with subtle radial droplets."""
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    theta = np.arctan2(yy, xx)

    fbm = periodic_fbm(size, [(4, 0.45), (8, 0.32), (16, 0.23)], seed=303)
    # Multi-lobed organic boundary around r ~ 0.78
    lobe = (
        0.76
        + 0.075 * np.sin(theta * 5.0 + 0.4)
        + 0.055 * np.cos(theta * 8.0 - 1.1)
        + 0.035 * np.sin(theta * 13.0 + 2.3)
        + (fbm - 0.5) * 0.14
    )
    body = np.clip((lobe - r) / 0.085, 0.0, 1.0)
    # Bright corrosive rim right inside the puddle border
    rim = np.exp(-((r - (lobe - 0.03)) / 0.035) ** 2) * 0.45
    # Scattered small splatter droplets just outside the main pool
    rng = np.random.default_rng(909)
    droplets = np.zeros((size, size), dtype=np.float32)
    for _ in range(28):
        ang = rng.uniform(0, 2 * math.pi)
        dist = rng.uniform(0.76, 0.91)
        rad = rng.uniform(0.015, 0.038)
        cx, cy = math.cos(ang) * dist, math.sin(ang) * dist
        dd = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
        droplets = np.maximum(droplets, np.clip((rad - dd) / (rad * 0.45), 0.0, 1.0))

    # Soft inner depth variation so pool feels liquid, not flat paint
    liquid = 0.72 + 0.28 * fbm
    alpha = np.clip(body * liquid + rim + droplets * 0.85, 0.0, 1.0)
    alpha *= np.clip((0.975 - r) / 0.04, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-splat-mask.png", alpha)


def make_rune_circle(size: int = 1024) -> None:
    """Medieval Gothic alchemical rune circle with cathedral notches & glyphs."""
    img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(img)
    cx = cy = size * 0.5
    R = size * 0.45

    def ring(radius: float, width: int, fill: int = 235) -> None:
        bbox = [cx - radius, cy - radius, cx + radius, cy + radius]
        draw.ellipse(bbox, outline=fill, width=width)

    # Outer & inner forged cathedral seal rings
    ring(R * 0.97, 8, 245)
    ring(R * 0.92, 3, 185)
    ring(R * 0.77, 6, 235)
    ring(R * 0.73, 2, 155)
    ring(R * 0.48, 4, 175)

    # 12 pointed Gothic arch / diamond crests along the perimeter
    for i in range(12):
        ang = i * (2 * math.pi / 12)
        ca, sa = math.cos(ang), math.sin(ang)
        tx, ty = -sa, ca
        r_out = R * 0.97
        r_mid = R * 0.845
        r_in = R * 0.77
        span = R * (0.042 if i % 3 == 0 else 0.026)
        diamond = [
            (cx + ca * (r_out + (R * 0.045 if i % 3 == 0 else R * 0.015)),
             cy + sa * (r_out + (R * 0.045 if i % 3 == 0 else R * 0.015))),
            (cx + ca * r_mid + tx * span, cy + sa * r_mid + ty * span),
            (cx + ca * (r_in - (R * 0.075 if i % 3 == 0 else R * 0.025)),
             cy + sa * (r_in - (R * 0.075 if i % 3 == 0 else R * 0.025))),
            (cx + ca * r_mid - tx * span, cy + sa * r_mid - ty * span),
        ]
        draw.polygon(diamond, fill=245 if i % 3 == 0 else 195)

    # 4 cardinal cathedral spears pointing inward toward center
    for i in range(4):
        ang = i * (math.pi / 2)
        ca, sa = math.cos(ang), math.sin(ang)
        tx, ty = -sa, ca
        spear = [
            (cx + ca * (R * 0.72), cy + sa * (R * 0.72)),
            (cx + ca * (R * 0.58) + tx * (R * 0.028), cy + sa * (R * 0.58) + ty * (R * 0.028)),
            (cx + ca * (R * 0.41), cy + sa * (R * 0.41)),
            (cx + ca * (R * 0.58) - tx * (R * 0.028), cy + sa * (R * 0.58) - ty * (R * 0.028)),
        ]
        draw.polygon(spear, fill=230)

    # 24 angular medieval Gothic rune glyphs tucked between r = 0.79 and r = 0.90
    glyph_patterns = [
        [((-0.3, -1), (-0.3, 1)), ((-0.3, -0.5), (0.5, 0.1)), ((-0.3, 0.2), (0.4, 0.8))],
        [((0.0, -1), (0.0, 1)), ((-0.5, -0.4), (0.5, -0.4)), ((-0.4, 0.3), (0.4, -0.1))],
        [((-0.4, -1), (0.4, 1)), ((0.4, -1), (-0.4, 1)), ((-0.4, 0.0), (0.4, 0.0))],
        [((-0.4, -1), (-0.4, 1)), ((0.4, -1), (0.4, 1)), ((-0.4, -0.6), (0.4, 0.6))],
        [((0.0, -1), (0.0, 1)), ((0.0, -0.9), (0.5, -0.3)), ((0.5, -0.3), (0.0, 0.3))],
        [((-0.4, -0.8), (0.0, -1.0)), ((0.0, -1.0), (0.4, -0.8)), ((0.0, -1.0), (0.0, 1.0)), ((-0.4, 0.4), (0.4, 0.4))],
    ]
    for i in range(24):
        if i % 2 == 0:
            continue  # sit cleanly between the 12 diamond crests
        ang = i * (2 * math.pi / 24)
        ca, sa = math.cos(ang), math.sin(ang)
        tx, ty = -sa, ca
        base_r = R * 0.845
        gx_scale = R * 0.042
        gy_scale = R * 0.046
        strokes = glyph_patterns[(i // 2) % len(glyph_patterns)]
        for (u0, v0), (u1, v1) in strokes:
            p0 = (cx + ca * (base_r + v0 * gy_scale) + tx * (u0 * gx_scale),
                  cy + sa * (base_r + v0 * gy_scale) + ty * (u0 * gx_scale))
            p1 = (cx + ca * (base_r + v1 * gy_scale) + tx * (u1 * gx_scale),
                  cy + sa * (base_r + v1 * gy_scale) + ty * (u1 * gx_scale))
            draw.line([p0, p1], fill=235, width=5)

    # Dashed inner arcane ticks around r = 0.56
    for i in range(36):
        ang = i * (2 * math.pi / 36)
        ca, sa = math.cos(ang), math.sin(ang)
        r0 = R * 0.52
        r1 = R * (0.58 if i % 3 == 0 else 0.555)
        draw.line(
            [(cx + ca * r0, cy + sa * r0), (cx + ca * r1, cy + sa * r1)],
            fill=185 if i % 3 == 0 else 125,
            width=4 if i % 3 == 0 else 2,
        )

    # Subtle bloom halo behind the sharp carved lines + weathered organic brush break-up
    glow = img.filter(ImageFilter.GaussianBlur(radius=9))
    crisp = np.asarray(img, dtype=np.float32) / 255.0
    halo = np.asarray(glow, dtype=np.float32) / 255.0
    wear = periodic_fbm(size, [(8, 0.5), (16, 0.3), (32, 0.2)], seed=515)
    wear_mod = 0.72 + 0.38 * wear

    alpha = np.clip((crisp * 0.95 + halo * 0.58) * wear_mod, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-rune-circle.png", alpha)


def make_sanctuary_rose(size: int = 1024) -> None:
    """Gothic cathedral stained-glass rose window with central healing cross (Santuario)."""
    img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(img)
    cx = cy = size * 0.5
    R = size * 0.45

    def ring(radius: float, width: int, fill: int = 235) -> None:
        bbox = [cx - radius, cy - radius, cx + radius, cy + radius]
        draw.ellipse(bbox, outline=fill, width=width)

    # Delicate cathedral rose outer frame + inner medallion
    ring(R * 0.95, 7, 235)
    ring(R * 0.89, 3, 170)
    ring(R * 0.40, 5, 225)
    ring(R * 0.34, 2, 160)

    # 8 pointed Gothic stained-glass ogive petals radiating from inner medallion to rim
    petals = 8
    for i in range(petals):
        base_a = i * (2 * math.pi / petals) + math.pi / petals
        ca, sa = math.cos(base_a), math.sin(base_a)
        tx, ty = -sa, ca
        # Build pointed Gothic arch outline using two curved ribs meeting at outer apex
        left_pts = []
        right_pts = []
        steps = 18
        for s in range(steps + 1):
            t = s / steps
            rad = R * (0.40 + 0.51 * t)
            # Bulges smoothly in middle, pinches cleanly to a Gothic point at t = 1
            half_w = R * 0.145 * math.sin(t * math.pi) ** 0.78 * (1.0 - 0.18 * t)
            left_pts.append((cx + ca * rad + tx * half_w, cy + sa * rad + ty * half_w))
            right_pts.append((cx + ca * rad - tx * half_w, cy + sa * rad - ty * half_w))
        draw.line(left_pts, fill=235, width=6)
        draw.line(right_pts, fill=235, width=6)

        # Delicate inner stained-glass lancet rib + trefoil dot inside each petal
        inner_l = []
        inner_r = []
        for s in range(steps + 1):
            t = s / steps
            rad = R * (0.46 + 0.36 * t)
            half_w = R * 0.072 * math.sin(t * math.pi) ** 0.85
            inner_l.append((cx + ca * rad + tx * half_w, cy + sa * rad + ty * half_w))
            inner_r.append((cx + ca * rad - tx * half_w, cy + sa * rad - ty * half_w))
        draw.line(inner_l, fill=165, width=3)
        draw.line(inner_r, fill=165, width=3)

        # Small rosette circle near petal tip
        dot_r = R * 0.74
        dot_rad = R * 0.036
        dx, dy = cx + ca * dot_r, cy + sa * dot_r
        draw.ellipse([dx - dot_rad, dy - dot_rad, dx + dot_rad, dy + dot_rad], outline=210, width=3)

    # 8 subtle interstitial cathedral spokes separating petals
    for i in range(petals):
        ang = i * (2 * math.pi / petals)
        ca, sa = math.cos(ang), math.sin(ang)
        draw.line(
            [(cx + ca * R * 0.40, cy + sa * R * 0.40), (cx + ca * R * 0.90, cy + sa * R * 0.90)],
            fill=150,
            width=3,
        )

    # Central flared sacred healing cross (4 cardinal arms with tapered cathedral ends)
    for i in range(4):
        ang = i * (math.pi / 2)
        ca, sa = math.cos(ang), math.sin(ang)
        tx, ty = -sa, ca
        arm = [
            (cx + ca * (R * 0.05) + tx * (R * 0.032), cy + sa * (R * 0.05) + ty * (R * 0.032)),
            (cx + ca * (R * 0.25) + tx * (R * 0.068), cy + sa * (R * 0.25) + ty * (R * 0.068)),
            (cx + ca * (R * 0.31), cy + sa * (R * 0.31)),
            (cx + ca * (R * 0.25) - tx * (R * 0.068), cy + sa * (R * 0.25) - ty * (R * 0.068)),
            (cx + ca * (R * 0.05) - tx * (R * 0.032), cy + sa * (R * 0.05) - ty * (R * 0.032)),
        ]
        draw.polygon(arm, fill=248)
    # Bright core diamond at cross center
    core_r = R * 0.075
    draw.polygon(
        [(cx, cy - core_r), (cx + core_r, cy), (cx, cy + core_r), (cx - core_r, cy)],
        fill=255,
    )

    glow = img.filter(ImageFilter.GaussianBlur(radius=10))
    crisp = np.asarray(img, dtype=np.float32) / 255.0
    halo = np.asarray(glow, dtype=np.float32) / 255.0

    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    radial_fade = np.clip((0.97 - r) / 0.08, 0.0, 1.0)
    soft_core = np.exp(-(r * r) * 14.0) * 0.32

    alpha = np.clip(crisp * 0.96 + halo * 0.62 + soft_core, 0.0, 1.0) * radial_fade
    save_white_alpha(OUT_DIR / "vfx-sanctuary-rose.png", alpha)


def make_electric_ring(size: int = 1024) -> None:
    """High-voltage broken jagged lightning arc crown & branching radial sparks (Voltaico)."""
    img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(img)
    cx = cy = size * 0.5
    R = size * 0.45
    rng = np.random.default_rng(909)

    def draw_jagged_bolt(x0: float, y0: float, x1: float, y1: float, segs: int, jitter: float, width: int, fill: int) -> None:
        dx, dy = x1 - x0, y1 - y0
        length = math.hypot(dx, dy)
        if length < 1e-3:
            return
        nx, ny = -dy / length, dx / length
        pts = [(x0, y0)]
        for k in range(1, segs):
            t = k / segs
            env = math.sin(t * math.pi)
            off = float(rng.uniform(-jitter, jitter)) * env
            pts.append((x0 + dx * t + nx * off, y0 + dy * t + ny * off))
        pts.append((x1, y1))
        draw.line(pts, fill=fill, width=width)

    # Outer & inner cracked high-voltage polygonal arc bands with intentional gaps
    for band_r, arcs, segs_per_arc, jitter, width, fill in [
        (R * 0.90, 6, 10, R * 0.055, 7, 250),
        (R * 0.78, 5, 9, R * 0.048, 4, 215),
        (R * 0.54, 4, 8, R * 0.052, 4, 195),
    ]:
        for i in range(arcs):
            a0 = i * (2 * math.pi / arcs) + float(rng.uniform(0.08, 0.24))
            span = (2 * math.pi / arcs) * float(rng.uniform(0.62, 0.84))
            pts = []
            for k in range(segs_per_arc + 1):
                t = k / segs_per_arc
                ang = a0 + span * t
                rad = band_r + float(rng.uniform(-jitter, jitter))
                pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
            draw.line(pts, fill=fill, width=width)

    # 8 radial Tesla discharge bolts arcing inward and outward with sharp forks
    for i in range(8):
        ang = i * (2 * math.pi / 8) + float(rng.uniform(-0.16, 0.16))
        ca, sa = math.cos(ang), math.sin(ang)
        r_start = R * float(rng.uniform(0.28, 0.42))
        r_end = R * float(rng.uniform(0.86, 0.98))
        x0, y0 = cx + ca * r_start, cy + sa * r_start
        x1, y1 = cx + ca * r_end, cy + sa * r_end
        draw_jagged_bolt(x0, y0, x1, y1, segs=7, jitter=R * 0.075, width=6, fill=255)

        # Forked sub-bolt branching off mid-way
        mid_r = (r_start + r_end) * 0.55
        mx, my = cx + ca * mid_r, cy + sa * mid_r
        fork_a = ang + (0.48 if i % 2 == 0 else -0.48) + float(rng.uniform(-0.15, 0.15))
        fx = mx + math.cos(fork_a) * R * 0.24
        fy = my + math.sin(fork_a) * R * 0.24
        draw_jagged_bolt(mx, my, fx, fy, segs=4, jitter=R * 0.04, width=3, fill=220)

        # Crisp node spark diamond at outer discharge point
        nd = R * 0.028
        draw.polygon(
            [(x1, y1 - nd), (x1 + nd, y1), (x1, y1 + nd), (x1 - nd, y1)],
            fill=255,
        )

    # Stray crackling micro-sparks around the perimeter
    for _ in range(28):
        ang = float(rng.uniform(0, 2 * math.pi))
        rad = R * float(rng.uniform(0.45, 0.95))
        sx, sy = cx + math.cos(ang) * rad, cy + math.sin(ang) * rad
        la = ang + float(rng.uniform(-1.1, 1.1))
        ln = R * float(rng.uniform(0.03, 0.075))
        draw.line([(sx, sy), (sx + math.cos(la) * ln, sy + math.sin(la) * ln)], fill=235, width=3)

    glow = img.filter(ImageFilter.GaussianBlur(radius=9))
    crisp = np.asarray(img, dtype=np.float32) / 255.0
    halo = np.asarray(glow, dtype=np.float32) / 255.0

    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    radial_fade = np.clip((0.975 - r) / 0.06, 0.0, 1.0)

    alpha = np.clip(crisp * 0.98 + halo * 0.72, 0.0, 1.0) * radial_fade
    save_white_alpha(OUT_DIR / "vfx-electric-ring.png", alpha)


def make_shadow_vortex(size: int = 1024) -> None:
    """Asymmetric spiraling shadow-blade vortex with frayed dark-veil wisps (Inquisidor Sombrio)."""
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    theta = np.arctan2(yy, xx)

    # Domain-warped organic shadow turbulence
    n1 = periodic_fbm(size, [(6, 0.50), (12, 0.32), (24, 0.18)], seed=612)
    n2 = periodic_fbm(size, [(8, 0.45), (16, 0.35), (32, 0.20)], seed=613)

    # 5 sweeping curved sickle-blades spiraling inward
    arms = 5.0
    twist = 3.25 * (r ** 0.72) + (n1 - 0.5) * 0.55
    phase = (theta * arms + twist * arms) % (2.0 * math.pi)
    # Sharp leading cutting edge near phase = 0, jagged fading smoke wake behind
    leading = np.exp(-((phase - 0.22) / 0.18) ** 2)
    wake = np.exp(-phase * 0.85) * (0.45 + 0.75 * n2)
    blade_band = np.clip(leading * 1.15 + wake * 0.72, 0.0, 1.0)

    # Radial envelope: open dark eye in center, sweeping crescent tails fading cleanly before border
    inner_cut = np.clip((r - 0.16) / 0.14, 0.0, 1.0)
    outer_cut = np.clip((0.94 - r) / 0.22, 0.0, 1.0)
    radial_profile = inner_cut * (outer_cut ** 1.15) * (0.55 + 0.55 * np.sin(np.clip(r / 0.92, 0.0, 1.0) * math.pi))

    # Add 5 razor-sharp vector crescent slash streaks on top for crisp readability
    img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(img)
    cx = cy = size * 0.5
    R = size * 0.45
    for i in range(5):
        base_a = i * (2 * math.pi / 5)
        pts = []
        steps = 26
        for s in range(steps + 1):
            t = s / steps
            rad = R * (0.24 + 0.68 * t)
            ang = base_a - 2.4 * (t ** 0.82)
            pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
        for s in range(steps):
            t = s / steps
            w = max(2, int(round(13 * math.sin(t * math.pi) ** 0.7)))
            fill = int(245 * (0.55 + 0.45 * math.sin(t * math.pi)))
            draw.line([pts[s], pts[s + 1]], fill=fill, width=w)

    glow = img.filter(ImageFilter.GaussianBlur(radius=8))
    crisp = np.asarray(img, dtype=np.float32) / 255.0
    halo = np.asarray(glow, dtype=np.float32) / 255.0

    edge_guard = np.clip((0.96 - r) / 0.08, 0.0, 1.0)
    alpha = np.clip((blade_band * radial_profile * 0.82 + crisp * 0.92 + halo * 0.48), 0.0, 1.0) * edge_guard
    save_white_alpha(OUT_DIR / "vfx-shadow-vortex.png", alpha)


def make_necro_sigil(size: int = 1024) -> None:
    """Fractured angular necromantic summoning hexagram with bone-thorn spikes (Nigromante)."""
    img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(img)
    cx = cy = size * 0.5
    R = size * 0.45

    # Broken angular outer hex-frame (12-gon with weathered gaps instead of a smooth circle)
    for i in range(6):
        a0 = i * (math.pi / 3) + 0.06
        a1 = (i + 1) * (math.pi / 3) - 0.06
        am = (a0 + a1) * 0.5
        p0 = (cx + math.cos(a0) * R * 0.91, cy + math.sin(a0) * R * 0.91)
        pm = (cx + math.cos(am) * R * 0.96, cy + math.sin(am) * R * 0.96)
        p1 = (cx + math.cos(a1) * R * 0.91, cy + math.sin(a1) * R * 0.91)
        draw.line([p0, pm, p1], fill=230, width=7)

    # Interlocking sharp hexagram (two counter-pointed triangles, double-lined)
    for rot_offset, rad_scale, width, fill in [
        (0.0, 0.88, 8, 250),
        (math.pi / 3, 0.88, 8, 240),
        (0.0, 0.78, 3, 175),
        (math.pi / 3, 0.78, 3, 175),
    ]:
        tri = []
        for k in range(3):
            ang = rot_offset + k * (2 * math.pi / 3) - math.pi / 2
            tri.append((cx + math.cos(ang) * R * rad_scale, cy + math.sin(ang) * R * rad_scale))
        draw.polygon(tri, outline=fill, width=width)

    # 6 outward jagged bone-thorn spikes at the hexagram vertices
    for k in range(6):
        ang = k * (math.pi / 3) - math.pi / 2
        ca, sa = math.cos(ang), math.sin(ang)
        tx, ty = -sa, ca
        thorn = [
            (cx + ca * R * 0.99, cy + sa * R * 0.99),
            (cx + ca * R * 0.84 + tx * R * 0.042, cy + sa * R * 0.84 + ty * R * 0.042),
            (cx + ca * R * 0.74, cy + sa * R * 0.74),
            (cx + ca * R * 0.84 - tx * R * 0.042, cy + sa * R * 0.84 - ty * R * 0.042),
        ]
        draw.polygon(thorn, fill=248)

    # Inner cursed eye / vertical bone-rift diamond inside the hexagram core
    draw.polygon(
        [
            (cx, cy - R * 0.34),
            (cx + R * 0.16, cy),
            (cx, cy + R * 0.34),
            (cx - R * 0.16, cy),
        ],
        outline=235,
        width=6,
    )
    draw.polygon(
        [
            (cx, cy - R * 0.21),
            (cx + R * 0.06, cy),
            (cx, cy + R * 0.21),
            (cx - R * 0.06, cy),
        ],
        fill=245,
    )

    glow = img.filter(ImageFilter.GaussianBlur(radius=9))
    crisp = np.asarray(img, dtype=np.float32) / 255.0
    halo = np.asarray(glow, dtype=np.float32) / 255.0
    # Heavy ancient decay erosion so lines feel cracked and cursed
    decay = periodic_fbm(size, [(6, 0.45), (14, 0.35), (28, 0.20)], seed=666)
    decay_mod = np.clip(0.55 + 0.65 * decay, 0.25, 1.0)

    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    radial_fade = np.clip((0.975 - r) / 0.06, 0.0, 1.0)

    alpha = np.clip((crisp * 0.96 + halo * 0.60) * decay_mod, 0.0, 1.0) * radial_fade
    save_white_alpha(OUT_DIR / "vfx-necro-sigil.png", alpha)


def make_scorch_crater(size: int = 1024) -> None:
    """Charred gunpowder blast starburst & radial soot streaks (Portador de Polvora)."""
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    theta = np.arctan2(yy, xx)

    turb = periodic_fbm(size, [(6, 0.45), (12, 0.35), (24, 0.20)], seed=808)
    fine = periodic_fbm(size, [(16, 0.55), (32, 0.45)], seed=809)

    # Jagged radial gunpowder blast rays spraying out from detonation core
    ray_wave = (
        0.48
        + 0.24 * np.sin(theta * 11.0 + 0.4)
        + 0.18 * np.cos(theta * 19.0 - 1.1)
        + 0.14 * np.sin(theta * 31.0 + 2.3)
        + 0.10 * np.cos(theta * 47.0 - 0.7)
    )
    ray_reach = 0.52 + 0.38 * np.clip(ray_wave, 0.0, 1.0) * (0.65 + 0.55 * turb)
    rays = np.clip(1.0 - r / np.maximum(ray_reach, 0.12), 0.0, 1.0) ** 1.35

    # Hot dense blasted crater pit + ragged outer shock-scorch rim
    core_pit = np.exp(-((r / (0.28 + 0.07 * turb)) ** 2.6)) * 0.95
    outer_rim = np.exp(-((r - (0.68 + 0.10 * turb)) / 0.09) ** 2) * (0.35 + 0.65 * ray_wave) * 0.58

    # Scattered ember/soot blast flecks via PIL
    img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(img)
    cx = cy = size * 0.5
    R = size * 0.46
    rng = np.random.default_rng(810)
    for _ in range(42):
        ang = float(rng.uniform(0, 2 * math.pi))
        rad = R * float(rng.uniform(0.32, 0.90))
        length = R * float(rng.uniform(0.05, 0.16))
        x0 = cx + math.cos(ang) * rad
        y0 = cy + math.sin(ang) * rad
        x1 = cx + math.cos(ang) * (rad + length)
        y1 = cy + math.sin(ang) * (rad + length)
        draw.line([(x0, y0), (x1, y1)], fill=int(rng.integers(150, 245)), width=int(rng.integers(3, 8)))

    streaks = np.asarray(img.filter(ImageFilter.GaussianBlur(radius=3)), dtype=np.float32) / 255.0
    edge_guard = np.clip((0.96 - r) / 0.09, 0.0, 1.0)

    alpha = np.clip(core_pit + rays * (0.62 + 0.45 * fine) + outer_rim + streaks * 0.68, 0.0, 1.0) * edge_guard
    save_white_alpha(OUT_DIR / "vfx-scorch-crater.png", alpha)


def make_smoke_flipbook(atlas_size: int = 1024, grid_n: int = 4) -> None:
    """4x4 painterly stylized puff/vapor flipbook (16 frames, 256x256 each)."""
    cell = atlas_size // grid_n
    atlas = np.zeros((atlas_size, atlas_size), dtype=np.float32)
    lum_atlas = np.ones((atlas_size, atlas_size), dtype=np.float32)

    coords = np.linspace(-1.0, 1.0, cell, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    theta = np.arctan2(yy, xx)

    # Pre-build coherent multi-octave cloud fields so consecutive frames evolve smoothly
    n1 = periodic_fbm(cell, [(4, 0.5), (8, 0.32), (16, 0.18)], seed=701)
    n2 = periodic_fbm(cell, [(4, 0.45), (8, 0.35), (16, 0.20)], seed=702)

    # 7 lush overlapping cloud lobes that expand to fill ~82% of each flipbook tile
    puff_angles = np.array([0.1, 1.0, 1.9, 2.85, 3.75, 4.65, 5.55], dtype=np.float32)
    puff_radii_base = np.array([0.46, 0.50, 0.44, 0.48, 0.46, 0.49, 0.45], dtype=np.float32)

    total = grid_n * grid_n
    for idx in range(total):
        t = idx / (total - 1)  # 0.0 -> 1.0 life
        # Fast initial pop into a large billowing cloud, then steady outward drift
        expand = 0.34 + 0.58 * (1.0 - (1.0 - t) ** 2.6)
        swirl = t * 0.85
        # Soft radial hollowing late in life so puffs open into curling wispy rings
        hollow = np.clip((t - 0.32) / 0.68, 0.0, 1.0)
        fade = np.sin(min(t / 0.12, 1.0) * math.pi * 0.5) * ((1.0 - t) ** 0.95)
        if idx == total - 1:
            fade = 0.0

        # Sample shifted noise for continuous boiling curl
        shift_y = int(t * cell * 0.40)
        shift_x = int(t * cell * 0.22)
        cloud_a = np.roll(np.roll(n1, -shift_y, axis=0), shift_x, axis=1)
        cloud_b = np.roll(np.roll(n2, shift_y // 2, axis=0), -shift_x, axis=1)
        cloud = cloud_a * 0.60 + cloud_b * 0.40

        # Warp domain slightly for organic curling wisps
        wx = xx + (cloud_a - 0.5) * (0.14 + 0.16 * t)
        wy = yy + (cloud_b - 0.5) * (0.14 + 0.16 * t)
        wr = np.sqrt(wx * wx + wy * wy)

        # Combine soft core + 7 lush billowing lobes (smooth-max sum for painterly cohesion)
        field = np.clip(1.0 - wr / (expand * 0.88), 0.0, 1.0) ** 1.25 * (1.0 - 0.78 * hollow)
        for p_i in range(len(puff_angles)):
            ang = puff_angles[p_i] + swirl * (0.65 if p_i % 2 == 0 else -0.45)
            dist = expand * (0.34 + 0.18 * hollow + 0.08 * (p_i % 3 == 0))
            px = math.cos(ang) * dist
            py = math.sin(ang) * dist
            pr = puff_radii_base[p_i] * (0.58 + 0.56 * expand)
            dd = np.sqrt((wx - px) ** 2 + (wy - py) ** 2)
            lobe = np.clip(1.0 - dd / pr, 0.0, 1.0) ** 1.45
            field = np.maximum(field, lobe)

        # Carve stylized billowing wisps smoothly as the smoke dissipates
        erode_thresh = 0.10 + 0.46 * (hollow ** 1.15)
        sculpted = np.clip((field * (0.62 + 0.68 * cloud) - erode_thresh) / 0.48, 0.0, 1.0)
        sculpted = sculpted ** 0.85
        # Keep every frame strictly inside its tile so adjacent flipbook tiles never bleed
        tile_guard = np.clip((0.94 - np.maximum(np.abs(xx), np.abs(yy))) / 0.12, 0.0, 1.0)
        frame_alpha = np.clip(sculpted * (0.35 + 0.90 * fade), 0.0, 1.0) * tile_guard

        # Subtle painterly shading (brighter upper rim, velvety depth)
        rim_shade = 0.74 + 0.26 * np.clip(0.55 - 0.35 * xx - 0.35 * yy + (cloud - 0.5) * 0.45, 0.0, 1.0)

        row = idx // grid_n
        col = idx % grid_n
        y0, y1 = row * cell, (row + 1) * cell
        x0, x1 = col * cell, (col + 1) * cell
        atlas[y0:y1, x0:x1] = frame_alpha
        lum_atlas[y0:y1, x0:x1] = rim_shade

    save_white_alpha(OUT_DIR / "vfx-smoke-flipbook.png", atlas, lum_atlas)


def make_ground_cracks(size: int = 1024) -> None:
    """Radial Gothic seismic stone fissures + impact crater cracks for ground slams."""
    img = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(img)
    cx = cy = size * 0.5
    R = size * 0.46
    rng = np.random.default_rng(404)

    # Central fractured crater ring (irregular broken polygon)
    crater_pts = []
    for i in range(18):
        ang = i * (2 * math.pi / 18)
        rad = R * (0.14 + rng.uniform(-0.035, 0.04))
        crater_pts.append((cx + math.cos(ang) * rad, cy + math.sin(ang) * rad))
    draw.polygon(crater_pts, outline=245, width=7)

    # 12 primary jagged stone fissures radiating outward with sharp angular forks
    def draw_fissure(x0: float, y0: float, angle: float, length: float, width: float, depth: int) -> None:
        steps = max(4, int(length / (size * 0.045)))
        seg_len = length / steps
        x, y, a = x0, y0, angle
        for s in range(steps):
            t = s / max(steps - 1, 1)
            a += float(rng.uniform(-0.34, 0.34))
            nx = x + math.cos(a) * seg_len
            ny = y + math.sin(a) * seg_len
            w = max(2, int(round(width * (1.0 - 0.72 * t))))
            fill = int(245 - 55 * t)
            draw.line([(x, y), (nx, ny)], fill=fill, width=w)
            # Fork secondary jagged cracks along the way
            if depth > 0 and s >= 1 and s < steps - 1 and rng.random() < 0.52:
                fork_dir = 1.0 if rng.random() < 0.5 else -1.0
                fork_a = a + fork_dir * float(rng.uniform(0.38, 0.85))
                draw_fissure(nx, ny, fork_a, length * float(rng.uniform(0.30, 0.52)), max(2.0, w * 0.72), depth - 1)
            x, y = nx, ny

    for i in range(12):
        base_ang = i * (2 * math.pi / 12) + float(rng.uniform(-0.14, 0.14))
        start_r = R * float(rng.uniform(0.06, 0.14))
        f_len = R * float(rng.uniform(0.68, 0.86) if i % 2 == 0 else rng.uniform(0.50, 0.72))
        f_w = 10.0 if i % 2 == 0 else 7.0
        draw_fissure(
            cx + math.cos(base_ang) * start_r,
            cy + math.sin(base_ang) * start_r,
            base_ang,
            f_len,
            f_w,
            depth=2,
        )

    # Secondary fractured concentric shock cracks around r ~ 0.42
    for i in range(10):
        a0 = i * (2 * math.pi / 10) + float(rng.uniform(0.0, 0.25))
        span = float(rng.uniform(0.22, 0.44))
        rad = R * float(rng.uniform(0.34, 0.52))
        pts = []
        for k in range(5):
            ak = a0 + span * (k / 4)
            rk = rad + R * float(rng.uniform(-0.04, 0.04))
            pts.append((cx + math.cos(ak) * rk, cy + math.sin(ak) * rk))
        draw.line(pts, fill=190, width=4)

    # Soft magma/ember glow halo behind crisp fracture lines + clean radial border fade
    glow = img.filter(ImageFilter.GaussianBlur(radius=11))
    crisp = np.asarray(img, dtype=np.float32) / 255.0
    halo = np.asarray(glow, dtype=np.float32) / 255.0

    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    radial_fade = np.clip((0.97 - r) / 0.18, 0.0, 1.0)
    center_scorch = np.exp(-(r * r) * 16.0) * 0.48

    alpha = np.clip(crisp * 0.96 + halo * 0.62 + center_scorch, 0.0, 1.0) * radial_fade
    save_white_alpha(OUT_DIR / "vfx-ground-cracks.png", alpha)


def make_slash_textures(size: int = 1024) -> None:
    """
    Generate paired crescent sword-slash textures:
      - `vfx-slash-arc.png`: sweeping painterly blade wake (~170 deg arc, razor tips, energy streaks)
      - `vfx-slash-core.png`: white-hot leading razor cutting edge layered over the wake
    Oriented so the arc apex points toward -Y (top of image -> forward -Z on Roblox Top SurfaceGui).
    """
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    # Angle 0 at top (-Y), spanning -pi..+pi around the center
    ang = np.arctan2(xx, -yy)

    # Asymmetric forward slash envelope (~117 deg arc strictly in front of the player):
    # sharp leading head on the right (+ang) tapering into a clean swept tail (-ang).
    # Span -1.08 rad (-62 deg) to +0.96 rad (+55 deg) so it never reads as a 360-degree circle.
    span_u = (ang + 1.08) / (1.08 + 0.96)
    in_arc = (span_u >= 0.0) & (span_u <= 1.0)
    u_clamped = np.clip(span_u, 0.0, 1.0)
    # Tapered width profile: thin tail -> thick sweeping belly -> razor sharp leading tip
    sin_u = np.maximum(np.sin(u_clamped * math.pi), 0.0)
    taper = np.where(
        in_arc,
        (sin_u ** 0.72) * (0.45 + 0.55 * (u_clamped ** 0.55)),
        0.0,
    )

    # Multi-frequency angular brush streaks along the crescent motion
    fbm = periodic_fbm(size, [(6, 0.45), (12, 0.32), (24, 0.23)], seed=808)
    streak = (
        0.55
        + 0.24 * np.sin(r * 46.0 + ang * 4.0)
        + 0.14 * np.cos(r * 82.0 - ang * 7.0)
        + 0.22 * (fbm - 0.5)
    )
    streak = np.clip(streak, 0.15, 1.25)

    # Outer radius curves slightly inward at the tail so the crescent feels whipped forward
    r_outer = 0.895 - 0.045 * ((1.0 - u_clamped) ** 1.8)
    thickness = 0.34 * taper
    r_inner = r_outer - thickness

    # Smooth crescent body: razor-sharp outside edge, feathered streaked inside wake
    outer_cut = np.clip((r_outer + 0.014 - r) / 0.022, 0.0, 1.0)
    inner_fade = np.clip((r - r_inner) / np.maximum(thickness * 0.88, 0.02), 0.0, 1.0)
    wake = outer_cut * (inner_fade ** 1.45) * taper * streak
    # Bright crisp rim along the leading blade edge
    rim = np.exp(-((r - (r_outer - 0.015)) / np.maximum(0.024 * taper, 0.008)) ** 2) * taper
    # Soft glow cushion around the crescent
    halo = np.exp(-((r - (r_outer - thickness * 0.32)) / np.maximum(0.11 * taper, 0.02)) ** 2) * (taper ** 1.2) * 0.38

    arc_alpha = np.clip(wake * 0.88 + rim * 0.92 + halo, 0.0, 1.0) * np.clip((0.97 - r) / 0.05, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-slash-arc.png", arc_alpha)

    # Paired razor white-hot inner blade core right along the cutting edge
    core_taper = np.where(in_arc, (sin_u ** 1.15) * (0.35 + 0.65 * u_clamped), 0.0)
    core_band = np.exp(-((r - (r_outer - 0.012)) / np.maximum(0.022 * core_taper, 0.006)) ** 2) * core_taper
    core_tail = np.exp(-((r - (r_outer - 0.036)) / np.maximum(0.042 * core_taper, 0.01)) ** 2) * (core_taper ** 1.3) * 0.55 * streak
    core_alpha = np.clip(core_band * 1.0 + core_tail, 0.0, 1.0) * np.clip((0.97 - r) / 0.05, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-slash-core.png", core_alpha)


def make_whirlwind_swirl(size: int = 1024) -> None:
    """360-degree 3-blade spiral whirlwind cyclone texture for Torbellino spin."""
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)
    theta = np.arctan2(yy, xx)

    fbm = periodic_fbm(size, [(6, 0.5), (12, 0.3), (24, 0.2)], seed=919)

    # 3 spiral blade ribbons coiling cleanly outward
    spiral_phase = (3.0 * theta - r * 5.2) % (2.0 * math.pi)
    # Asymmetric sharp leading edge, soft trailing wind wake
    u = spiral_phase / (2.0 * math.pi)
    blade_wake = np.where(
        u < 0.78,
        np.maximum((0.78 - u) / 0.78, 0.0) ** 2.0,
        np.maximum((u - 0.78) / 0.22, 0.0) ** 0.55,
    )
    # Radial envelope: hollow eye in center (r < 0.24), intense cutting zone r = 0.45..0.90
    radial_env = np.clip((r - 0.20) / 0.26, 0.0, 1.0) * np.clip((0.94 - r) / 0.14, 0.0, 1.0)
    # Sharp outer wind-cutting arcs
    outer_rim = np.exp(-((r - 0.84) / 0.055) ** 2) * (0.45 + 0.55 * blade_wake)
    mid_arc = np.exp(-((r - 0.62) / 0.085) ** 2) * blade_wake * 0.75

    streaks = 0.62 + 0.38 * np.sin(r * 38.0 - theta * 3.0) + 0.28 * (fbm - 0.5)
    alpha = np.clip((blade_wake * radial_env * 0.72 + outer_rim * 0.92 + mid_arc * 0.68) * streaks, 0.0, 1.0)
    alpha *= np.clip((0.96 - r) / 0.06, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-whirlwind-swirl.png", alpha)


def make_impact_star(size: int = 512) -> None:
    """Crisp Gothic 4-point cathedral cross-flare + diagonal needles + bright core for parry/hitsparks."""
    coords = np.linspace(-1.0, 1.0, size, dtype=np.float32)
    xx, yy = np.meshgrid(coords, coords)
    r = np.sqrt(xx * xx + yy * yy)

    ax = np.abs(xx)
    ay = np.abs(yy)
    # Horizontal & vertical razor needles (wide horizontal, tall vertical Gothic cross)
    horiz = np.exp(-((ay / np.maximum(0.055 * (1.0 - ax * 0.85), 0.008)) ** 1.6)) * np.clip(1.0 - ax / 0.96, 0.0, 1.0) ** 1.15
    vert = np.exp(-((ax / np.maximum(0.050 * (1.0 - ay * 0.85), 0.008)) ** 1.6)) * np.clip(1.0 - ay / 0.94, 0.0, 1.0) ** 1.15

    # Secondary 45-degree diagonal diamond spikes
    d1 = np.abs(xx + yy) * 0.7071
    d2 = np.abs(xx - yy) * 0.7071
    diag_a = np.exp(-((d1 / 0.036) ** 1.7)) * np.clip(1.0 - d2 / 0.56, 0.0, 1.0) ** 1.4
    diag_b = np.exp(-((d2 / 0.036) ** 1.7)) * np.clip(1.0 - d1 / 0.56, 0.0, 1.0) ** 1.4

    # White-hot incandescent heart + delicate radial halo
    core = np.exp(-(r * r) * 24.0)
    halo = np.exp(-(r * r) * 5.2) * 0.45

    alpha = np.clip(core + halo + horiz * 0.96 + vert * 0.94 + (diag_a + diag_b) * 0.62, 0.0, 1.0)
    alpha *= np.clip((0.97 - r) / 0.06, 0.0, 1.0)
    save_white_alpha(OUT_DIR / "vfx-impact-star.png", alpha)


def make_beam_energy(width: int = 512, height: int = 128) -> None:
    """Horizontally seamless scrolling arcane energy / lightning Beam texture (512x128)."""
    xs = np.linspace(0.0, 1.0, width, endpoint=False, dtype=np.float32)
    ys = np.linspace(-1.0, 1.0, height, dtype=np.float32)
    xx, yy = np.meshgrid(xs, ys)

    # Periodic horizontal waves + fBM turbulence for high-speed scrolling Beam energy
    n_sq = periodic_fbm(width, [(4, 0.45), (8, 0.30), (16, 0.17), (32, 0.08)], seed=1201)
    turb = n_sq[:height, :]

    # Intense white-hot core spine along y = 0 with wavering plasma filaments
    wave1 = 0.22 * np.sin(xx * 2 * math.pi * 3.0) + 0.10 * np.cos(xx * 2 * math.pi * 7.0)
    wave2 = -0.26 * np.sin(xx * 2 * math.pi * 2.0 + 1.2) + 0.12 * np.sin(xx * 2 * math.pi * 5.0)
    core = np.exp(-((yy - wave1 * 0.25) / 0.19) ** 2)
    filament_a = np.exp(-((yy - wave1) / 0.095) ** 2) * (0.65 + 0.55 * turb)
    filament_b = np.exp(-((yy - wave2) / 0.085) ** 2) * (0.55 + 0.65 * (1.0 - turb))

    # Soft outer plasma sheath + clean top/bottom edge fade so Beam edges never clip
    sheath = np.exp(-(yy * yy) * 3.6) * (0.45 + 0.55 * turb)
    v_guard = np.clip((0.96 - np.abs(yy)) / 0.16, 0.0, 1.0)

    alpha = np.clip(core * 0.95 + filament_a * 0.78 + filament_b * 0.68 + sheath * 0.52, 0.0, 1.0) * v_guard
    save_white_alpha(OUT_DIR / "vfx-beam-energy.png", alpha)


def make_chain_links(width: int = 512, height: int = 128) -> None:
    """Horizontally seamless medieval forged iron chain-link Beam texture (512x128)."""
    img = Image.new("L", (width, height), 0)
    draw = ImageDraw.Draw(img)
    cy = height * 0.5

    # 4 repeating interlocking chain link pairs across 512px (128px per period, seamless wrap!)
    period = width / 4.0
    for k in range(-1, 5):
        cx = k * period + period * 0.5
        # Flat wide oval link (facing camera)
        rx = period * 0.42
        ry = height * 0.31
        draw.rounded_rectangle(
            [cx - rx, cy - ry, cx + rx, cy + ry],
            radius=ry * 0.92,
            outline=245,
            width=12,
        )
        # Inner bevel highlight on the link
        draw.rounded_rectangle(
            [cx - rx + 4, cy - ry + 4, cx + rx - 4, cy + ry - 4],
            radius=max(ry * 0.75, 4),
            outline=155,
            width=3,
        )
        # Edge-on interlocking bridge bar between consecutive oval links
        bx = k * period
        bw = period * 0.24
        bh = height * 0.11
        draw.rounded_rectangle(
            [bx - bw, cy - bh, bx + bw, cy + bh],
            radius=bh * 0.9,
            fill=240,
            outline=255,
            width=3,
        )

    glow = img.filter(ImageFilter.GaussianBlur(radius=6))
    crisp = np.asarray(img, dtype=np.float32) / 255.0
    halo = np.asarray(glow, dtype=np.float32) / 255.0

    ys = np.linspace(-1.0, 1.0, height, dtype=np.float32)[:, None]
    v_guard = np.clip((0.96 - np.abs(ys)) / 0.10, 0.0, 1.0)
    alpha = np.clip(crisp * 0.98 + halo * 0.55, 0.0, 1.0) * v_guard
    save_white_alpha(OUT_DIR / "vfx-chain-links.png", alpha)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    make_soft_glow()
    make_shock_ring()
    make_caustic_noise()
    make_splat_mask()
    make_rune_circle()
    make_sanctuary_rose()
    make_electric_ring()
    make_shadow_vortex()
    make_necro_sigil()
    make_scorch_crater()
    make_smoke_flipbook()
    make_ground_cracks()
    make_slash_textures()
    make_whirlwind_swirl()
    make_impact_star()
    make_beam_energy()
    make_chain_links()


if __name__ == "__main__":
    main()
