"""Écran de démarrage du jeu (boot splash Godot et page web), style clair-obscur.

python3 tools/textures/boot_splash.py

Écrit game/ui/splash/boot_splash.png, lu par application/boot_splash/image de
game/project.godot ; l'export web le reprend comme image de chargement de game/web/shell.html.
Le fond se fond dans BACKGROUND, la couleur de boot_splash/bg_color et du fond de la salle d'attente.
"""

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "ui" / "splash" / "boot_splash.png"
TITLE_FONT = ROOT / "game" / "ui" / "fonts" / "PirataOne_Regular.woff2"
TEXT_FONT = ROOT / "game" / "ui" / "fonts" / "Alegreya_Medium.woff2"
RNG = np.random.default_rng(237)

WIDTH, HEIGHT = 1280, 720
BACKGROUND = np.array([8, 6, 6], dtype=float)
EMBER = np.array([245, 184, 97], dtype=float)
BRONZE = np.array([120, 80, 40], dtype=float)
TITLE = "U237"
SUBTITLE = "L’un d’eux porte la Mue"


def glow_field() -> np.ndarray:
    y, x = np.mgrid[0:HEIGHT, 0:WIDTH].astype(float)
    dx = (x - WIDTH * 0.5) / (WIDTH * 0.42)
    dy = (y - HEIGHT * 0.46) / (HEIGHT * 0.5)
    d = np.sqrt(dx * dx + dy * dy)
    return np.clip(1.0 - d, 0.0, 1.0) ** 2.2


def rooftops() -> np.ndarray:
    mask = Image.new("L", (WIDTH, HEIGHT), 0)
    draw = ImageDraw.Draw(mask)
    base = HEIGHT * 0.86
    x = -20.0
    while x < WIDTH + 20:
        w = RNG.uniform(55, 120)
        h = RNG.uniform(40, 95)
        roof = RNG.uniform(25, 55)
        draw.polygon(
            [
                (x, HEIGHT),
                (x, base - h),
                (x + w * 0.5, base - h - roof),
                (x + w, base - h),
                (x + w, HEIGHT),
            ],
            fill=255,
        )
        if RNG.random() < 0.35:
            cx = x + w * RNG.uniform(0.2, 0.7)
            draw.rectangle((cx, base - h - roof * 0.9, cx + 9, base - h - roof * 0.3), fill=255)
        x += w * RNG.uniform(0.75, 1.0)
    tower = WIDTH * 0.74
    draw.rectangle((tower - 26, base - 170, tower + 26, HEIGHT), fill=255)
    draw.rectangle((tower - 33, base - 176, tower + 33, base - 166), fill=255)
    draw.polygon([(tower - 35, base - 174), (tower, base - 250), (tower + 35, base - 174)], fill=255)
    draw.rectangle((tower - 1.5, base - 272, tower + 1.5, base - 248), fill=255)
    return np.asarray(mask, dtype=float) / 255.0


def windows(sky: np.ndarray) -> list[tuple[float, float]]:
    lit = []
    for _ in range(40):
        x = RNG.uniform(0.03, 0.97) * WIDTH
        y = RNG.uniform(0.83, 0.97) * HEIGHT
        clear = abs(x - WIDTH * 0.74) > 40 and abs(x - WIDTH * 0.5) > WIDTH * 0.24
        if sky[int(y), int(x)] > 0.99 and clear:
            lit.append((x, y))
    return lit[:9] + [(WIDTH * 0.74 - 3, HEIGHT * 0.86 - 150)]


def text_layer(text: str, font: ImageFont.FreeTypeFont, center_y: float) -> Image.Image:
    layer = Image.new("L", (WIDTH, HEIGHT), 0)
    draw = ImageDraw.Draw(layer)
    box = draw.textbbox((0, 0), text, font=font)
    w = box[2] - box[0]
    h = box[3] - box[1]
    draw.text(((WIDTH - w) * 0.5 - box[0], center_y - h * 0.5 - box[1]), text, font=font, fill=255)
    return layer


def blend(rgb: np.ndarray, color: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    return rgb * (1.0 - alpha[..., None]) + color * alpha[..., None]


def main() -> None:
    glow = glow_field()
    rgb = BACKGROUND + glow[..., None] * np.array([38, 22, 10], dtype=float)
    grain = RNG.normal(0.0, 1.4, (HEIGHT, WIDTH, 1))
    rgb = rgb + grain * (0.3 + glow[..., None])
    rows = np.linspace(0.0, 1.0, HEIGHT)[:, None]
    haze = np.exp(-(((rows - 0.74) / 0.09) ** 2)) * np.ones((1, WIDTH))
    rgb = rgb + haze[..., None] * np.array([34, 17, 7], dtype=float)

    town = rooftops()
    rgb = blend(rgb, np.array([4, 3, 3], dtype=float), town * 0.95)
    for x, y in windows(town):
        pane = Image.new("L", (WIDTH, HEIGHT), 0)
        ImageDraw.Draw(pane).rectangle((x, y, x + 5, y + 7), fill=255)
        halo = np.asarray(pane.filter(ImageFilter.GaussianBlur(9)), dtype=float) / 255.0
        rgb = blend(rgb, EMBER * 0.55, np.clip(halo * 2.5, 0, 0.6))
        rgb = blend(rgb, EMBER * 0.9, np.asarray(pane, dtype=float) / 255.0)

    title_font = ImageFont.truetype(str(TITLE_FONT), 220)
    title = text_layer(TITLE, title_font, HEIGHT * 0.36)
    halo = np.asarray(title.filter(ImageFilter.GaussianBlur(28)), dtype=float) / 255.0
    rgb = blend(rgb, EMBER * 0.6, np.clip(halo * 0.9, 0, 0.7))
    shadow = np.asarray(title.filter(ImageFilter.GaussianBlur(3)), dtype=float) / 255.0
    rgb = blend(rgb, np.zeros(3), shadow * 0.8)
    letters = np.asarray(title, dtype=float) / 255.0
    y = np.linspace(0.0, 1.0, HEIGHT)[:, None, None]
    shade = EMBER * (1.08 - 0.35 * np.clip((y - 0.22) / 0.24, 0, 1))
    rgb = rgb * (1.0 - letters[..., None]) + shade * letters[..., None]

    rule = Image.new("L", (WIDTH, HEIGHT), 0)
    draw = ImageDraw.Draw(rule)
    rule_y = HEIGHT * 0.555
    for side in (-1, 1):
        x0 = WIDTH * 0.5 + side * 150
        x1 = WIDTH * 0.5 + side * 330
        draw.line((x0, rule_y, x1, rule_y), fill=200, width=2)
        draw.regular_polygon((x1 + side * 8, rule_y, 6), 4, fill=230)
    draw.regular_polygon((WIDTH * 0.5, rule_y, 9), 4, fill=255)
    rgb = blend(rgb, BRONZE * 1.6, np.asarray(rule, dtype=float) / 255.0)

    subtitle = text_layer(SUBTITLE, ImageFont.truetype(str(TEXT_FONT), 34), HEIGHT * 0.61)
    rgb = blend(rgb, np.array([214, 196, 170], dtype=float), np.asarray(subtitle, dtype=float) / 255.0)

    edge = np.minimum.reduce(
        [
            np.mgrid[0:HEIGHT, 0:WIDTH][1] / 60.0,
            (WIDTH - 1 - np.mgrid[0:HEIGHT, 0:WIDTH][1]) / 60.0,
            np.mgrid[0:HEIGHT, 0:WIDTH][0] / 40.0,
        ]
    )
    rgb = blend(rgb, BACKGROUND, 1.0 - np.clip(edge, 0.0, 1.0))
    rgb[-1, :] = rgb[-2, :]

    OUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(OUT, optimize=True)
    print(OUT)


if __name__ == "__main__":
    main()
