"""Table d'étalonnage clair-obscur (LUT 3D) de l'image finale.

python3 tools/textures/color_grade.py

Écrit game/cycle/color_grade.png : 32 tranches de 32 x 32 côte à côte, importées en Texture3D et posées
dans adjustment_color_correction de world_environment.tres. Ombres froides gris-bleu, hautes lumières
chaudes ambrées, demi-teintes désaturées sauf les tons chauds (feux, fenêtres), légère courbe en S.
Style A des concept arts (concept-art/livraison_01/1_style/1_01_rue_sobre_reference.png).
"""

from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "cycle" / "color_grade.png"
SIZE = 32
SHADOW_TINT = np.array([-0.025, 0.0, 0.03])
HIGHLIGHT_TINT = np.array([0.045, 0.012, -0.05])
BLACK_LIFT = np.array([0.006, 0.009, 0.016])
SATURATION = 0.85
WARM_SATURATION = 1.05
CONTRAST = 0.18


def grade(rgb: np.ndarray) -> np.ndarray:
    curved = rgb + CONTRAST * (rgb * rgb * (3.0 - 2.0 * rgb) - rgb)
    warmth = np.clip((rgb[..., 0:1] - rgb[..., 2:3]) * 2.5, 0.0, 1.0)
    saturation = SATURATION + (WARM_SATURATION - SATURATION) * warmth
    luma = (curved @ np.array([0.2126, 0.7152, 0.0722]))[..., None]
    graded = luma + (curved - luma) * saturation
    shadow = (1.0 - luma) ** 2
    highlight = luma ** 2
    graded = graded + shadow * SHADOW_TINT + highlight * HIGHLIGHT_TINT
    graded = BLACK_LIFT + graded * (1.0 - BLACK_LIFT)
    return np.clip(graded, 0.0, 1.0)


def main() -> None:
    steps = np.linspace(0.0, 1.0, SIZE)
    b, g, r = np.meshgrid(steps, steps, steps, indexing="ij")
    cube = grade(np.stack([r, g, b], axis=-1))
    strip = np.concatenate(list(cube), axis=1)
    Image.fromarray((strip * 255.0 + 0.5).astype(np.uint8)).save(OUT)
    print(f"{OUT.relative_to(ROOT)} {strip.shape[1]}x{strip.shape[0]}")


if __name__ == "__main__":
    main()
