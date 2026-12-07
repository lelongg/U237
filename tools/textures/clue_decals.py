"""Atlas des décalques d'indices (sang, boue, Lueur, bile, griffures).

python3 tools/textures/clue_decals.py [dossier_apercu]

Écrit game/assets/decals/clue_decals_{albedo,normal,rough}.png : 4 x 4 cases, ordre dans CELLS
(game/clues/clue_decals.gd lit le même ordre). Les formes sont générées ; la boue prend la matière
CC0 Poly Haven brown_mud_02 (tools/blender/fetch_textures.py).
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
MUD = ROOT / "tools" / "blender" / "textures" / "polyhaven" / "brown_mud_02"
OUT = ROOT / "game" / "assets" / "decals"
CELL = 512
GRID = 4
CELLS = [
    "blood_pool_a", "blood_pool_b", "blood_pool_c", "blood_splat",
    "blood_drag", "blood_wall_a", "blood_wall_b", "blood_drops",
    "paw_front", "paw_hind", "mud_smear_a", "mud_smear_b",
    "glow_dust_a", "glow_dust_b", "bile_pool", "claw_scratches",
]

Y, X = np.mgrid[0:CELL, 0:CELL].astype(np.float32) / CELL


def srgb(r, g, b):
    return np.array([r, g, b], np.float32) / 255.0


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def blur(a, radius):
    radius = int(radius)
    if radius < 1:
        return a
    out = a.astype(np.float32)
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0), (0, 0)]
            pad[axis] = (radius + 1, radius)
            c = np.cumsum(np.pad(out, pad, mode="edge"), axis=axis)
            hi = np.take(c, range(2 * radius + 1, c.shape[axis]), axis=axis)
            lo = np.take(c, range(0, c.shape[axis] - 2 * radius - 1), axis=axis)
            out = (hi - lo) / (2 * radius + 1)
    return out


def value_noise(rng, cells_x, cells_y=None):
    cells_y = cells_y or cells_x
    grid = rng.random((cells_y + 1, cells_x + 1)).astype(np.float32)
    img = Image.fromarray(grid, mode="F").resize((CELL, CELL), Image.BICUBIC)
    return np.asarray(img, np.float32)


def fbm(rng, base, octaves=4, stretch=1.0):
    total = np.zeros((CELL, CELL), np.float32)
    amp, norm = 1.0, 0.0
    for o in range(octaves):
        n = base * 2**o
        total += amp * value_noise(rng, max(1, int(n * stretch)), n)
        norm += amp
        amp *= 0.5
    return total / norm


def ball(cx, cy, r, aspect=1.0, angle=0.0):
    dx, dy = X - cx, Y - cy
    c, s = np.cos(angle), np.sin(angle)
    u = (dx * c + dy * s) / aspect
    v = -dx * s + dy * c
    return np.exp(-(u * u + v * v) / (r * r))


def capsule(x0, y0, x1, y1, r0, r1):
    vx, vy = x1 - x0, y1 - y0
    length2 = vx * vx + vy * vy + 1e-9
    t = np.clip(((X - x0) * vx + (Y - y0) * vy) / length2, 0.0, 1.0)
    px, py = x0 + t * vx, y0 + t * vy
    r = r0 + (r1 - r0) * t
    d2 = (X - px) ** 2 + (Y - py) ** 2
    return np.exp(-d2 / (r * r)), t


def edge_mask(field, rng, wobble=0.18, level=0.5, soft=0.03, base=6):
    n = fbm(rng, base, 4) - 0.5
    return smoothstep(level - soft, level + soft, field + wobble * n)


def keep_inside(mask, margin=0.05):
    fade = smoothstep(0.0, margin, X) * smoothstep(0.0, margin, 1 - X)
    fade *= smoothstep(0.0, margin, Y) * smoothstep(0.0, margin, 1 - Y)
    return mask * fade


def normal_from_height(h, strength):
    gy, gx = np.gradient(h * strength * CELL)
    n = np.stack([-gx, gy, np.ones_like(h)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def mud_layers(rng):
    diff = np.asarray(Image.open(f"{MUD}_diff.jpg").convert("RGB"), np.float32) / 255
    nor = np.asarray(Image.open(f"{MUD}_nor.jpg").convert("RGB"), np.float32) / 255
    rough = np.asarray(Image.open(f"{MUD}_rough.jpg").convert("L"), np.float32) / 255
    ox, oy = rng.integers(0, diff.shape[1] - CELL), rng.integers(0, diff.shape[0] - CELL)
    win = (slice(oy, oy + CELL), slice(ox, ox + CELL))
    return diff[win], nor[win] * 2 - 1, rough[win]


def splash_ring(rng, cx, cy, count, d0, d1, r0, r1, elong=2.5):
    field = np.zeros((CELL, CELL), np.float32)
    for _ in range(count):
        a = rng.uniform(0, 2 * np.pi)
        d = d0 + (d1 - d0) * rng.random() ** 0.7
        r = r0 + (r1 - r0) * (1 - (d - d0) / (d1 - d0)) * rng.uniform(0.5, 1.0)
        x, y = cx + np.cos(a) * d, cy + np.sin(a) * d
        field += ball(x, y, r, rng.uniform(1.2, elong), a)
    return field


def pool_field(rng, lobes, spread, radius, tendrils, drops):
    field = np.zeros((CELL, CELL), np.float32)
    cx, cy = 0.5 + rng.uniform(-0.03, 0.03), 0.5 + rng.uniform(-0.03, 0.03)
    for _ in range(lobes):
        a, d = rng.uniform(0, 2 * np.pi), rng.uniform(0, spread)
        r = radius * rng.uniform(0.6, 1.0)
        field += ball(cx + np.cos(a) * d, cy + np.sin(a) * d, r, rng.uniform(1.0, 1.6), a)
    for _ in range(tendrils):
        a = rng.uniform(0, 2 * np.pi)
        d0 = spread + radius * 0.6
        length = rng.uniform(0.08, 0.2)
        x0, y0 = cx + np.cos(a) * d0 * 0.7, cy + np.sin(a) * d0 * 0.7
        a += rng.uniform(-0.4, 0.4)
        x1, y1 = x0 + np.cos(a) * length, y0 + np.sin(a) * length
        f, _ = capsule(x0, y0, x1, y1, radius * 0.45, radius * 0.12)
        field += f
        field += ball(x1, y1, radius * rng.uniform(0.15, 0.3))
    field += splash_ring(rng, cx, cy, drops, spread + radius, 0.44, 0.012, 0.03, 1.8)
    return field


def blood_look(rng, mask, thickness=1.0):
    height = blur(mask, 7) * thickness
    inner = blur(mask, 14)
    rim = np.clip(mask - inner, 0, 1) * 2.2
    low = fbm(rng, 3, 3)
    fresh = srgb(150, 16, 12)
    deep = srgb(98, 9, 8)
    dried = srgb(84, 24, 13)
    t = np.clip(inner * 1.1 * (0.6 + 0.6 * low), 0, 1)[..., None]
    albedo = fresh * (1 - t) + deep * t
    rim3 = np.clip(rim, 0, 1)[..., None]
    albedo = albedo * (1 - rim3 * 0.7) + dried * rim3 * 0.7
    rough = 0.1 + 0.45 * np.clip(rim, 0, 1) + 0.08 * fbm(rng, 24, 2)
    alpha = np.clip(mask * (0.82 + 0.18 * smoothstep(0.0, 0.25, height)), 0, 1)
    return albedo, alpha, normal_from_height(height, 0.05), rough


def blood_pool(seed, lobes, spread, radius, tendrils, drops):
    rng = np.random.default_rng(seed)
    field = pool_field(rng, lobes, spread, radius, tendrils, drops)
    mask = keep_inside(edge_mask(field, rng, 0.22, 0.5, 0.02))
    return blood_look(rng, mask)


def blood_splat(seed):
    rng = np.random.default_rng(seed)
    field = ball(0.5, 0.5, 0.09) + ball(0.53, 0.47, 0.06)
    field += splash_ring(rng, 0.5, 0.5, 70, 0.08, 0.45, 0.006, 0.028, 3.2)
    for _ in range(9):
        a = rng.uniform(0, 2 * np.pi)
        f, _ = capsule(
            0.5, 0.5, 0.5 + np.cos(a) * rng.uniform(0.15, 0.3), 0.5 + np.sin(a) * rng.uniform(0.15, 0.3),
            0.03, 0.006,
        )
        field += f
    mask = keep_inside(edge_mask(field, rng, 0.15, 0.5, 0.02, 10))
    return blood_look(rng, mask, 0.7)


def blood_drag(seed):
    rng = np.random.default_rng(seed)
    field = np.zeros((CELL, CELL), np.float32)
    path_y = 0.5 + 0.06 * np.sin(np.linspace(0, 3, 40) + rng.uniform(0, 6))
    xs = np.linspace(0.24, 0.88, 40)
    for i, (x, y) in enumerate(zip(xs, path_y)):
        field += ball(x, y, 0.1 * (1.0 - 0.55 * i / 40) * rng.uniform(0.8, 1.1), 1.6) * 0.5
    field += ball(0.24, 0.5, 0.12) * 1.2
    streaks = fbm(rng, 3, 3, stretch=0.08)
    fade = 1.0 - 0.55 * smoothstep(0.3, 0.92, X)
    field = field * (0.55 + 0.9 * streaks) * fade
    field += splash_ring(rng, 0.24, 0.5, 18, 0.12, 0.22, 0.008, 0.02, 1.5)
    mask = keep_inside(edge_mask(field, rng, 0.12, 0.5, 0.03, 8))
    albedo, alpha, normal, rough = blood_look(rng, mask, 0.6)
    alpha *= 0.75 + 0.25 * (1 - smoothstep(0.4, 0.95, X))
    return albedo, alpha, normal, rough


def blood_wall(seed, drops):
    rng = np.random.default_rng(seed)
    field = ball(0.5, 0.35, 0.07, 1.4, rng.uniform(0, 3))
    field += splash_ring(rng, 0.5, 0.35, drops, 0.06, 0.32, 0.006, 0.024, 2.6)
    for _ in range(rng.integers(5, 9)):
        x = 0.5 + rng.uniform(-0.16, 0.16)
        y = 0.35 + rng.uniform(-0.04, 0.1)
        end_y = min(y + rng.uniform(0.08, 0.5), 0.93)
        w = rng.uniform(0.004, 0.009)
        steps = 8
        for i in range(steps):
            ya = y + (end_y - y) * i / steps
            yb = y + (end_y - y) * (i + 1) / steps
            xa = x + 0.004 * np.sin(ya * 40 + x * 9)
            xb = x + 0.004 * np.sin(yb * 40 + x * 9)
            wa = w * (1.5 - 0.6 * i / steps)
            field += capsule(xa, ya, xb, yb, wa, wa * 0.92)[0] * 0.8
        field += ball(x + 0.004 * np.sin(end_y * 40 + x * 9), end_y, w * 1.8)
    mask = keep_inside(edge_mask(field, rng, 0.12, 0.5, 0.02, 10))
    return blood_look(rng, mask, 0.5)


def blood_drops(seed):
    rng = np.random.default_rng(seed)
    field = np.zeros((CELL, CELL), np.float32)
    for _ in range(36):
        x, y = rng.uniform(0.1, 0.9), rng.uniform(0.1, 0.9)
        r = 0.008 + 0.03 * rng.random() ** 3
        field += ball(x, y, r, rng.uniform(1.0, 1.4), rng.uniform(0, 3))
        if rng.random() < 0.4:
            field += splash_ring(rng, x, y, 6, r, r * 3.5, 0.003, 0.007, 2.0)
    mask = keep_inside(edge_mask(field, rng, 0.12, 0.5, 0.02, 14))
    return blood_look(rng, mask, 0.6)


def mud_look(rng, mask, height_extra=None):
    diff, nor, rough_tex = mud_layers(rng)
    height = blur(mask, 4) * (0.6 + 0.4 * fbm(rng, 16, 3))
    if height_extra is not None:
        height = height + height_extra
    shape_n = normal_from_height(height, 0.06)
    n = shape_n.copy()
    n[..., :2] += nor[..., :2] * 0.8 * mask[..., None]
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    wet = blur(mask, 10)
    rim = np.clip((mask - wet) * 2.5, 0, 1)[..., None]
    dark = diff * 0.62 * np.array([1.1, 0.85, 0.6], np.float32)
    dry = diff * 1.35 * np.array([1.15, 0.95, 0.7], np.float32)
    albedo = dark * (1 - rim) + dry * rim
    rough = np.clip(rough_tex * 0.45 - 0.3 * wet + 0.12 + 0.5 * rim[..., 0], 0.06, 1.0)
    return albedo, mask, n, rough


def paw(seed, toes, sole_len, toe_spread):
    rng = np.random.default_rng(seed)
    cx, cy = 0.5, 0.56
    pads = [ball(cx, cy, 0.075, 1.15) * 1.3]
    if sole_len:
        pads.append(capsule(cx, cy + 0.03, cx + 0.01, cy + sole_len, 0.06, 0.045)[0] * 1.3)
    for k in range(3):
        a = np.pi * (-0.78 + 0.28 * k)
        pads.append(ball(cx + np.cos(a) * 0.075, cy - 0.02 + np.sin(a) * 0.06, 0.036) * 1.2)
    claws = []
    for k in range(toes):
        t = (k - (toes - 1) / 2) / max(1, (toes - 1) / 2)
        a = -np.pi / 2 + t * toe_spread + rng.uniform(-0.06, 0.06)
        d = 0.2 - 0.035 * abs(t) ** 2
        tx, ty = cx + np.cos(a) * d, cy - 0.02 + np.sin(a) * d
        pads.append(ball(tx, ty, 0.03, 1.35, a) * 1.25)
        claws.append(
            capsule(tx + np.cos(a) * 0.045, ty + np.sin(a) * 0.045,
                    tx + np.cos(a) * 0.085, ty + np.sin(a) * 0.085, 0.007, 0.002)[0]
        )
    pad_field = np.maximum.reduce(pads)
    gaps = fbm(rng, 14, 3)
    mask = edge_mask(pad_field * (0.75 + 0.5 * gaps), rng, 0.16, 0.5, 0.03, 16)
    mask = np.maximum(mask, smoothstep(0.45, 0.6, np.maximum.reduce(claws)) * 0.85)
    mask = np.maximum(mask, edge_mask(splash_ring(rng, cx, cy, 8, 0.22, 0.38, 0.005, 0.012, 1.5), rng, 0.1))
    mask = keep_inside(mask)
    imprint = -0.25 * blur(edge_mask(pad_field, rng, 0.05, 0.75, 0.05), 3)
    return mud_look(rng, mask, imprint)


def mud_smear(seed, length):
    rng = np.random.default_rng(seed)
    field = np.zeros((CELL, CELL), np.float32)
    for i in range(30):
        t = i / 29
        x = 0.5 - length / 2 + length * t
        y = 0.5 + 0.05 * np.sin(t * 4 + seed)
        field += ball(x, y, 0.085 * (1.1 - 0.5 * t) * rng.uniform(0.7, 1.1), 1.8) * 0.35
    field += splash_ring(rng, 0.5 - length / 2, 0.5, 30, 0.1, 0.42, 0.008, 0.03, 2.2)
    streaks = fbm(rng, 4, 3, stretch=0.15)
    mask = keep_inside(edge_mask(field * (0.5 + streaks), rng, 0.22, 0.5, 0.04, 9))
    return mud_look(rng, mask)


def glow_dust(seed, ring):
    rng = np.random.default_rng(seed)
    specks = np.zeros((CELL, CELL), np.float32)
    count = 900
    if ring:
        a = rng.uniform(0, 2 * np.pi, count)
        d = np.abs(rng.normal(0.25, 0.08, count))
        xs, ys = 0.5 + np.cos(a) * d, 0.5 + np.sin(a) * d
    else:
        xs, ys = rng.normal(0.5, 0.13, count), rng.normal(0.5, 0.13, count)
    sizes = 1 + (rng.random(count) ** 4 * 3).astype(int)
    for x, y, s in zip(xs, ys, sizes):
        px, py = int(x * CELL), int(y * CELL)
        if s <= px < CELL - s and s <= py < CELL - s:
            specks[py - s : py + s, px - s : px + s] = np.maximum(
                specks[py - s : py + s, px - s : px + s], rng.uniform(0.5, 1.0)
            )
    specks = np.clip(blur(specks, 1) * 1.6, 0, 1)
    haze = blur(specks, 22) * 6.0
    haze = np.clip(haze * (0.5 + fbm(rng, 6, 3)), 0, 0.55)
    alpha = keep_inside(np.clip(np.maximum(specks, haze), 0, 1))
    pale = srgb(150, 220, 255)
    bright = srgb(235, 252, 255)
    albedo = pale * (1 - specks[..., None]) + bright * specks[..., None]
    normal = normal_from_height(specks * 0.2, 0.02)
    rough = 0.3 + 0 * specks
    return albedo, alpha, normal, rough


def bile_pool(seed):
    rng = np.random.default_rng(seed)
    field = pool_field(rng, 5, 0.12, 0.13, 3, 25)
    mask = keep_inside(edge_mask(field, rng, 0.2, 0.5, 0.02))
    froth = np.zeros_like(mask)
    for _ in range(60):
        x, y = rng.normal(0.5, 0.1), rng.normal(0.5, 0.1)
        r = 0.003 + 0.007 * rng.random() ** 2
        d = np.sqrt((X - x) ** 2 + (Y - y) ** 2)
        froth = np.maximum(froth, smoothstep(r * 0.6, r, d) * (1 - smoothstep(r, r * 1.25, d)))
    froth *= mask
    inner = blur(mask, 14)
    low = fbm(rng, 4, 3)[..., None]
    sick = srgb(156, 170, 40) * (1 - low * 0.4) + srgb(70, 92, 20) * low * 0.4
    albedo = sick * (1 - inner[..., None] * 0.35)
    albedo = albedo * (1 - froth[..., None] * 0.45) + srgb(178, 182, 96) * froth[..., None] * 0.45
    height = blur(mask, 7) * 0.8 + froth * 0.3
    rough = 0.12 + 0.3 * froth + 0.3 * np.clip(mask - inner, 0, 1)
    alpha = np.clip(mask * 0.92, 0, 1)
    return albedo, alpha, normal_from_height(height, 0.05), rough


def claw_scratches(seed):
    rng = np.random.default_rng(seed)
    gouge = np.zeros((CELL, CELL), np.float32)
    lip = np.zeros_like(gouge)
    for k in range(4):
        x0 = 0.28 + 0.12 * k + rng.uniform(-0.02, 0.02)
        pts = [(x0 + 0.04 * np.sin(t * 2.2 + k), 0.12 + 0.76 * t) for t in np.linspace(0, 1, 12)]
        for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
            mid = (ya + yb) / 2
            w = 0.012 * np.sin(np.pi * (mid - 0.12) / 0.76) + 0.002
            f, _ = capsule(xa, ya, xb, yb, w, w)
            gouge = np.maximum(gouge, f)
            f2, _ = capsule(xa, ya, xb, yb, w * 2.4, w * 2.4)
            lip = np.maximum(lip, f2)
    gouge = smoothstep(0.35, 0.6, gouge)
    lip = np.clip(smoothstep(0.2, 0.5, lip) - gouge, 0, 1)
    filings = (rng.random((CELL, CELL)) > 0.9965).astype(np.float32)
    filings = blur(filings, 1) * 4 * smoothstep(0.45, 0.2, np.abs(X - 0.5)) * smoothstep(0.5, 0.25, np.abs(Y - 0.5))
    filings = np.clip(filings, 0, 1)
    dust = blur(gouge, 18) * 1.5 * fbm(rng, 10, 3)
    alpha = keep_inside(np.clip(np.maximum.reduce([gouge, lip * 0.9, filings, dust * 0.5]), 0, 1))
    albedo = (
        srgb(206, 196, 176) * lip[..., None]
        + srgb(30, 26, 24) * gouge[..., None]
        + srgb(120, 64, 30) * filings[..., None]
    )
    albedo += srgb(150, 140, 125) * (1 - np.clip(lip + gouge + filings, 0, 1))[..., None]
    height = -gouge * 0.6 + lip * 0.15 + filings * 0.2
    rough = 0.85 - 0.3 * filings
    return albedo, alpha, normal_from_height(blur(height, 1), 0.08), rough


BUILDERS = {
    "blood_pool_a": lambda: blood_pool(11, 6, 0.1, 0.17, 4, 30),
    "blood_pool_b": lambda: blood_pool(23, 4, 0.14, 0.14, 6, 40),
    "blood_pool_c": lambda: blood_pool(37, 8, 0.16, 0.12, 3, 22),
    "blood_splat": lambda: blood_splat(41),
    "blood_drag": lambda: blood_drag(53),
    "blood_wall_a": lambda: blood_wall(61, 40),
    "blood_wall_b": lambda: blood_wall(67, 60),
    "blood_drops": lambda: blood_drops(71),
    "paw_front": lambda: paw(83, 4, 0.0, 0.75),
    "paw_hind": lambda: paw(89, 5, 0.22, 0.95),
    "mud_smear_a": lambda: mud_smear(97, 0.45),
    "mud_smear_b": lambda: mud_smear(101, 0.58),
    "glow_dust_a": lambda: glow_dust(103, False),
    "glow_dust_b": lambda: glow_dust(107, True),
    "bile_pool": lambda: bile_pool(109),
    "claw_scratches": lambda: claw_scratches(113),
}


def main():
    size = CELL * GRID
    albedo = np.zeros((size, size, 4), np.float32)
    normal = np.zeros((size, size, 3), np.float32)
    rough = np.zeros((size, size), np.float32)
    for i, name in enumerate(CELLS):
        col, row = i % GRID, i // GRID
        win = (slice(row * CELL, (row + 1) * CELL), slice(col * CELL, (col + 1) * CELL))
        a, alpha, n, r = BUILDERS[name]()
        albedo[win] = np.dstack([np.clip(a, 0, 1), np.clip(alpha, 0, 1)])
        normal[win] = n * 0.5 + 0.5
        rough[win] = np.clip(r, 0, 1)
        print(name)
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((albedo * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / "clue_decals_albedo.png")
    Image.fromarray((normal * 255 + 0.5).astype(np.uint8), "RGB").save(OUT / "clue_decals_normal.png")
    Image.fromarray((rough * 255 + 0.5).astype(np.uint8), "L").save(OUT / "clue_decals_rough.png")
    if len(sys.argv) > 1:
        preview = Path(sys.argv[1])
        preview.mkdir(parents=True, exist_ok=True)
        bg = np.full((size, size, 3), 0.42, np.float32)
        checker = ((np.indices((size, size)).sum(0) // 64) % 2)[..., None] * 0.08
        bg = bg + checker
        rgb = albedo[..., :3] * albedo[..., 3:] + bg * (1 - albedo[..., 3:])
        Image.fromarray((rgb * 255).astype(np.uint8)).save(preview / "atlas_preview.png")


if __name__ == "__main__":
    main()
