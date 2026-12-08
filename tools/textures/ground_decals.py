"""Atlas de la boue et des flaques posées au sol des rues.

python3 tools/textures/ground_decals.py [dossier_apercu]

Écrit game/assets/decals/ground_decals_{albedo,normal,rough}.png : 4 x 2 cases, ordre dans CELLS
(game/district/street_mud.gd lit le même ordre ; village.py tire les mêmes noms). Formes générées,
matière CC0 Poly Haven brown_mud_02 comme les indices (clue_decals.py).
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

import clue_decals as cd

OUT = cd.OUT
COLS, ROWS = 4, 2
CELLS = ["mud_a", "mud_b", "mud_c", "puddle_a", "puddle_b", "puddle_c", "wet_a", "wet_b"]
WATER = cd.srgb(30, 27, 22)


def blob(rng, lobes, spread, radius):
    field = np.zeros((cd.CELL, cd.CELL), np.float32)
    for _ in range(lobes):
        a, d = rng.uniform(0, 2 * np.pi), rng.uniform(0, spread)
        r = radius * rng.uniform(0.65, 1.0)
        field += cd.ball(0.5 + np.cos(a) * d, 0.5 + np.sin(a) * d, r, rng.uniform(1.0, 1.8), a)
    return field


def mud_look(rng, mask):
    diff, nor, rough_tex = cd.mud_layers(rng)
    wet = cd.blur(mask, 18) * mask
    n = np.zeros_like(nor)
    n[..., 2] = 1.0
    n[..., :2] = nor[..., :2] * 0.6 * mask[..., None]
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    albedo = diff * (0.75 - 0.2 * wet[..., None]) * np.array([1.05, 0.92, 0.78], np.float32)
    rough = np.clip(rough_tex * 0.5 + 0.35 - 0.5 * wet, 0.08, 1.0)
    return albedo, n, rough


def mud(seed):
    rng = np.random.default_rng(seed)
    field = blob(rng, 10, 0.2, 0.13)
    field += cd.splash_ring(rng, 0.5, 0.5, 5, 0.32, 0.44, 0.015, 0.03, 2.2)
    mask = cd.keep_inside(cd.edge_mask(field, rng, wobble=0.5, level=0.45, soft=0.22, base=4), 0.12)
    albedo, n, rough = mud_look(rng, mask)
    return albedo, mask * 0.55, n, rough


def puddle(seed):
    rng = np.random.default_rng(seed)
    field = blob(rng, 9, 0.17, 0.14)
    mask = cd.keep_inside(cd.edge_mask(field, rng, wobble=0.45, level=0.4, soft=0.2, base=4), 0.12)
    water = cd.smoothstep(0.5, 0.8, cd.edge_mask(field, rng, wobble=0.25, level=0.8, soft=0.08, base=6) * mask)
    albedo, n, rough = mud_look(rng, mask)
    w = water[..., None]
    flat = cd.normal_from_height(cd.fbm(rng, 24, 2), 0.004)
    albedo = albedo * (1 - w) + WATER * w
    n = n * (1 - w) + flat * w
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    rough = rough * (1 - water) + 0.03 * water
    return albedo, mask * 0.3 * (1 - water) + water * 0.35, n, rough


def wet(seed):
    rng = np.random.default_rng(seed)
    field = blob(rng, 9, 0.2, 0.15)
    mask = cd.keep_inside(cd.edge_mask(field, rng, wobble=0.4, level=0.4, soft=0.2, base=4))
    albedo = np.broadcast_to(cd.srgb(20, 17, 14), (cd.CELL, cd.CELL, 3)).copy()
    n = np.zeros((cd.CELL, cd.CELL, 3), np.float32)
    n[..., 2] = 1.0
    return albedo, mask * 0.45, n, np.full((cd.CELL, cd.CELL), 0.12, np.float32)


BUILDERS = {
    "mud_a": lambda: mud(201),
    "mud_b": lambda: mud(211),
    "mud_c": lambda: mud(223),
    "puddle_a": lambda: puddle(227),
    "puddle_b": lambda: puddle(229),
    "puddle_c": lambda: puddle(233),
    "wet_a": lambda: wet(239),
    "wet_b": lambda: wet(241),
}


def main():
    w, h = cd.CELL * COLS, cd.CELL * ROWS
    albedo = np.zeros((h, w, 4), np.float32)
    normal = np.zeros((h, w, 3), np.float32)
    rough = np.ones((h, w), np.float32)
    for i, name in enumerate(CELLS):
        col, row = i % COLS, i // COLS
        win = (slice(row * cd.CELL, (row + 1) * cd.CELL), slice(col * cd.CELL, (col + 1) * cd.CELL))
        a, alpha, n, r = BUILDERS[name]()
        alpha = np.clip(alpha, 0, 1)
        albedo[win] = np.dstack([np.clip(a, 0, 1) * alpha[..., None], alpha])
        normal[win] = n * 0.5 + 0.5
        cover = np.clip(alpha * 10, 0, 1)
        rough[win] = np.clip(r * cover + (1 - cover), 0, 1)
        print(name)
    OUT.mkdir(parents=True, exist_ok=True)
    Image.fromarray((albedo * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / "ground_decals_albedo.png")
    Image.fromarray((normal * 255 + 0.5).astype(np.uint8), "RGB").save(OUT / "ground_decals_normal.png")
    Image.fromarray((rough * 255 + 0.5).astype(np.uint8), "L").save(OUT / "ground_decals_rough.png")
    if len(sys.argv) > 1:
        preview = Path(sys.argv[1])
        preview.mkdir(parents=True, exist_ok=True)
        cobble = np.asarray(Image.open(cd.ROOT / "tools/blender/textures/polyhaven/cobblestone_floor_001_diff.jpg").convert("RGB").resize((w, h)), np.float32) / 255
        rgb = albedo[..., :3] + cobble * 0.6 * (1 - albedo[..., 3:])
        Image.fromarray((rgb * 255).astype(np.uint8)).save(preview / "ground_preview.png")


if __name__ == "__main__":
    main()
