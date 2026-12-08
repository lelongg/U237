"""Cadres de l'interface (panneaux et boutons) en 9-patch, style ferronnerie sombre.

python3 tools/textures/ui_frames.py

Écrit game/ui/frames/*.png, lus par les StyleBoxTexture de game/ui/u237_theme.tres.
"""

from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "game" / "ui" / "frames"
RNG = np.random.default_rng(237)

BRONZE = np.array([0.30, 0.20, 0.10])
BRONZE_LIT = np.array([0.58, 0.40, 0.19])
EMBER = np.array([0.90, 0.58, 0.24])


def smooth_noise(size: int, cells: int) -> np.ndarray:
    grid = RNG.random((cells + 1, cells + 1))
    t = np.linspace(0, cells, size, endpoint=False)
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a = grid[i][:, i] * (1 - f)[None, :] + grid[i][:, i + 1] * f[None, :]
    b = grid[i + 1][:, i] * (1 - f)[None, :] + grid[i + 1][:, i + 1] * f[None, :]
    return a * (1 - f)[:, None] + b * f[:, None]


def ring(size: int, inset: int, width: int) -> np.ndarray:
    y, x = np.mgrid[0:size, 0:size]
    d = np.minimum(np.minimum(x, y), np.minimum(size - 1 - x, size - 1 - y))
    return (d >= inset) & (d < inset + width)


def frame(size: int, fill_top, fill_bottom, fill_alpha, border, border_lit, studs: bool) -> Image.Image:
    rgb = np.zeros((size, size, 3))
    alpha = np.zeros((size, size))
    v = np.linspace(0, 1, size)[:, None, None]
    grain = (smooth_noise(size, 8) * 0.6 + smooth_noise(size, 32) * 0.4)[:, :, None]
    fill = np.array(fill_top) * (1 - v) + np.array(fill_bottom) * v
    rgb[:] = fill * (0.85 + 0.3 * grain)
    alpha[:] = fill_alpha
    edge = ring(size, 0, 2)
    rgb[edge] = 0.02
    alpha[edge] = 1.0
    metal = ring(size, 2, 3)
    shade = np.array(border_lit) * (1 - v) + np.array(border) * v
    rgb[metal] = (shade * (0.85 + 0.25 * grain))[metal]
    alpha[metal] = 1.0
    groove = ring(size, 5, 1)
    rgb[groove] = 0.03
    alpha[groove] = 1.0
    hair = ring(size, 8, 1)
    rgb[hair] = rgb[hair] * 0.6 + np.array(border) * 0.4
    if studs:
        y, x = np.mgrid[0:size, 0:size]
        for cx in (11, size - 12):
            for cy in (11, size - 12):
                r = np.hypot(x - cx, y - cy)
                stud = r < 3.2
                light = np.clip(1.2 - np.hypot(x - cx + 1, y - cy + 1) / 3.0, 0, 1)[:, :, None]
                rgb[stud] = (np.array(border) * 0.6 + np.array(border_lit) * light)[stud]
                alpha[stud] = 1.0
    y, x = np.mgrid[0:size, 0:size]
    corner = np.minimum(x, size - 1 - x) + np.minimum(y, size - 1 - y) < 3
    alpha[corner] = 0.0
    out = np.dstack([np.clip(rgb, 0, 1), alpha])
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def knob(size: int, rim, rim_lit, core) -> Image.Image:
    y, x = np.mgrid[0:size, 0:size] + 0.5
    c = size / 2
    r = np.hypot(x - c, y - c) / c
    light = np.clip(1.0 - np.hypot(x - c * 0.75, y - c * 0.7) / c, 0, 1)[:, :, None]
    rgb = np.array(rim) * (1 - light) + np.array(rim_lit) * light
    inner = (r < 0.55)[:, :, None]
    rgb = np.where(inner, np.array(core) * (0.7 + 0.5 * light), rgb)
    rgb[(r > 0.9) | ((r > 0.52) & (r < 0.6))] = 0.03
    alpha = np.clip((1.0 - r) * c, 0, 1)
    out = np.dstack([np.clip(rgb, 0, 1), alpha])
    return Image.fromarray((out * 255).astype(np.uint8), "RGBA")


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    frame(96, (0.075, 0.06, 0.05), (0.04, 0.032, 0.028), 0.93, BRONZE, BRONZE_LIT, True).save(
        OUT / "panel.png"
    )
    frame(48, (0.13, 0.10, 0.075), (0.06, 0.045, 0.035), 0.95, BRONZE, BRONZE_LIT, False).save(
        OUT / "button_normal.png"
    )
    frame(48, (0.19, 0.13, 0.08), (0.09, 0.06, 0.04), 0.97, BRONZE_LIT, EMBER, False).save(
        OUT / "button_hover.png"
    )
    frame(48, (0.50, 0.27, 0.08), (0.28, 0.13, 0.04), 1.0, BRONZE_LIT, EMBER, False).save(
        OUT / "button_pressed.png"
    )
    frame(48, (0.07, 0.065, 0.06), (0.05, 0.045, 0.045), 0.7, (0.22, 0.2, 0.18), (0.3, 0.27, 0.24), False).save(
        OUT / "button_disabled.png"
    )
    knob(40, BRONZE, BRONZE_LIT, EMBER).save(OUT / "slider_knob.png")
    knob(40, BRONZE_LIT, (0.85, 0.62, 0.32), (1.0, 0.75, 0.4)).save(OUT / "slider_knob_lit.png")


if __name__ == "__main__":
    main()
