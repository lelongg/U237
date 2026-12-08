import sys
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "tools/blender/textures/polyhaven/castle_wall_slates"
OUT = ROOT / "tools/blender/textures/generated/hearth_soot"


def tileable_noise(size, cells, rng):
    grid = rng.random((cells, cells))
    t = np.arange(size) / size * cells
    i0 = np.floor(t).astype(int)
    f = t - i0
    f = f * f * (3 - 2 * f)
    i1 = (i0 + 1) % cells
    a = grid[np.ix_(i0, i0)] * (1 - f)[None, :] + grid[np.ix_(i0, i1)] * f[None, :]
    b = grid[np.ix_(i1, i0)] * (1 - f)[None, :] + grid[np.ix_(i1, i1)] * f[None, :]
    return a * (1 - f)[:, None] + b * f[:, None]


def main():
    rng = np.random.default_rng(int(sys.argv[1]) if len(sys.argv) > 1 else 237)
    diff = np.asarray(Image.open(f"{SOURCE}_diff.jpg").convert("RGB"), dtype=np.float32) / 255.0
    size = diff.shape[0]
    soot = 0.5 * tileable_noise(size, 4, rng) + 0.3 * tileable_noise(size, 9, rng) + 0.2 * tileable_noise(size, 23, rng)
    grey = diff.mean(axis=2, keepdims=True)
    tone = diff * 0.35 + grey * 0.65
    gain = 0.2 + 0.22 * soot[..., None]
    warm = np.array([1.0, 0.92, 0.84], dtype=np.float32)
    out = np.clip(tone * gain * warm, 0.0, 1.0)
    Image.fromarray((out * 255).astype(np.uint8)).save(f"{OUT}.png")
    Image.open(f"{SOURCE}_nor.jpg").convert("RGB").save(f"{OUT}_nor.png")
    rough = np.asarray(Image.open(f"{SOURCE}_rough.jpg").convert("L"), dtype=np.float32) / 255.0
    Image.fromarray((np.clip(rough * 0.3 + 0.68, 0, 1) * 255).astype(np.uint8)).save(f"{OUT}_rough.png")


if __name__ == "__main__":
    main()
