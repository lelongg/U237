"""Atlas des panneaux de direction (planches peintes, une case par destination).

python3 tools/textures/sign_atlas.py

Écrit tools/blender/textures/generated/signs_atlas{,_nor,_rough,_emit}.png : une colonne de cases CELL_W x CELL_H,
dans l'ordre de CELLS (tools/blender/signposts.py lit le même ordre). Bois CC0 Poly Haven (rough_wood),
lettres en Alegreya (police de l'UI), pictogrammes dessinés ici.
_emit : lettres un peu lumineuses, pour qu'elles se lisent dans la brume et sous terre.
"""

import io
import math
import random
from pathlib import Path

import numpy as np
from fontTools.ttLib import TTFont
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
WOOD = ROOT / "tools" / "blender" / "textures" / "polyhaven" / "rough_wood"
FONT = ROOT / "game" / "ui" / "fonts" / "Alegreya_Medium.woff2"
OUT = ROOT / "tools" / "blender" / "textures" / "generated"
CELL_W, CELL_H = 1024, 192
CELLS = [
    ("Beffroi", "bell"),
    ("Mine", "pick"),
    ("Quai", "anchor"),
    ("Souterrains", "ladder"),
    ("Rue basse", "up"),
    ("Porte murée", "up"),
    ("", None),
    ("", "iron"),
]
TEXT_ZONE = 0.66
PAINT = (248, 240, 216)
GLOW = 0.65
BORDER = 10
FRAME_PAD = 16
INK = 255
WOOD_TINT = (0.5, 0.4, 0.32)


def font(size):
    ttf = TTFont(FONT)
    ttf.flavor = None
    data = io.BytesIO()
    ttf.save(data)
    data.seek(0)
    return ImageFont.truetype(data, size)


def wood_strip(path, index):
    src = Image.open(path).convert("RGB")
    src = src.rotate(90, expand=True)
    w, h = src.size
    strip = Image.new("RGB", (CELL_W, CELL_H))
    top = (index * 97) % (h - CELL_H // 2)
    piece = src.crop((0, top, w, top + CELL_H // 2)).resize((CELL_W // 2, CELL_H))
    strip.paste(piece, (0, 0))
    strip.paste(piece.transpose(Image.Transpose.FLIP_LEFT_RIGHT), (CELL_W // 2, 0))
    return strip


def icon(draw, kind, cx, cy, s):
    w = max(6, int(s * 0.11))
    if kind == "bell":
        top, bottom = cy - s * 0.3, cy + s * 0.3
        r = s * 0.15
        draw.ellipse((cx - r, top - r, cx + r, top + r), fill=INK)
        pts = []
        for i in range(17):
            t = i / 16
            pts.append((cx - r - s * 0.2 * t**2.2, top + (bottom - top) * t))
        pts.append((cx - r - s * 0.24, bottom + s * 0.05))
        pts += [(2 * cx - x, y) for x, y in reversed(pts)]
        draw.polygon(pts, fill=INK)
        draw.ellipse((cx - s * 0.08, bottom + s * 0.02, cx + s * 0.08, bottom + s * 0.18), fill=INK)
        draw.line((cx, top - r - s * 0.12, cx, top), fill=INK, width=w)
    elif kind == "pick":
        draw.line((cx - s * 0.3, cy + s * 0.42, cx + s * 0.18, cy - s * 0.3), fill=INK, width=w)
        box = (cx - s * 0.36, cy - s * 0.62, cx + s * 0.62, cy + s * 0.12)
        draw.arc(box, 200, 330, fill=INK, width=int(w * 1.4))
    elif kind == "anchor":
        draw.ellipse((cx - s * 0.1, cy - s * 0.5, cx + s * 0.1, cy - s * 0.3), outline=INK, width=max(4, w // 2))
        draw.line((cx, cy - s * 0.3, cx, cy + s * 0.42), fill=INK, width=w)
        draw.line((cx - s * 0.22, cy - s * 0.16, cx + s * 0.22, cy - s * 0.16), fill=INK, width=w)
        draw.arc((cx - s * 0.4, cy - s * 0.1, cx + s * 0.4, cy + s * 0.46), 20, 160, fill=INK, width=w)
        for side in (-1, 1):
            tip = (cx + side * s * 0.38, cy + s * 0.12)
            draw.polygon([tip, (tip[0] - side * s * 0.02, tip[1] - s * 0.14), (tip[0] + side * s * 0.1, tip[1] + s * 0.02)], fill=INK)
    elif kind == "ladder":
        for side in (-1, 1):
            draw.line((cx + side * s * 0.2, cy - s * 0.48, cx + side * s * 0.2, cy + s * 0.48), fill=INK, width=w)
        for k in range(4):
            y = cy - s * 0.33 + k * s * 0.22
            draw.line((cx - s * 0.2, y, cx + s * 0.2, y), fill=INK, width=max(4, int(w * 0.8)))
    elif kind == "up":
        draw.polygon([(cx, cy - s * 0.5), (cx - s * 0.32, cy - s * 0.1), (cx - s * 0.1, cy - s * 0.1), (cx - s * 0.1, cy + s * 0.48), (cx + s * 0.1, cy + s * 0.48), (cx + s * 0.1, cy - s * 0.1), (cx + s * 0.32, cy - s * 0.1)], fill=INK)


def text_size(draw, reserved, zone):
    size = 150
    while size > 40:
        f = font(size)
        if all(draw.textbbox((0, 0), t, font=f)[2] + reserved <= zone for t, _ in CELLS) and size * 0.68 <= CELL_H * 0.52:
            return size
        size -= 2
    return size


def paint_cell(index, text, kind):
    albedo = wood_strip(WOOD.with_name(WOOD.name + "_diff.jpg"), index)
    albedo = Image.fromarray((np.asarray(albedo, np.float32) * np.array(WOOD_TINT, np.float32)).clip(0, 255).astype(np.uint8))
    if kind == "iron":
        iron = Image.open(WOOD.parent / "rusty_metal_02_diff.jpg").convert("RGB").resize((CELL_W // 2, CELL_H))
        iron = Image.fromarray((np.asarray(iron, np.float32) * 0.3).astype(np.uint8))
        albedo.paste(iron, (CELL_W // 2, 0))
        return albedo, Image.new("L", (CELL_W, CELL_H), 0)
    mask = Image.new("L", (CELL_W, CELL_H), 0)
    if text:
        draw = ImageDraw.Draw(mask)
        inset = BORDER * 2
        draw.rectangle((int(CELL_W * (1 - TEXT_ZONE) / 2) - FRAME_PAD, inset, int(CELL_W * (1 + TEXT_ZONE) / 2) + FRAME_PAD, CELL_H - inset), outline=255, width=BORDER // 2)
        zone = CELL_W * TEXT_ZONE
        icon_size = CELL_H * 0.62
        gap = 28
        f = font(text_size(draw, icon_size + gap, zone))
        box = draw.textbbox((0, 0), text, font=f)
        width = box[2] - box[0] + icon_size + gap
        x0 = (CELL_W - width) / 2
        icon(draw, kind, x0 + icon_size / 2, CELL_H / 2, icon_size)
        cap = draw.textbbox((0, 0), "M", font=f)
        y = CELL_H / 2 - (cap[1] + cap[3]) / 2
        draw.text((x0 + icon_size + gap - box[0], y), text, font=f, fill=255)
        rnd = random.Random(index)
        noise = Image.effect_noise((CELL_W, CELL_H), 60).point(lambda v: 255 if v > 70 + rnd.randint(-5, 5) else 0)
        mask = ImageChops.multiply(mask.filter(ImageFilter.GaussianBlur(0.8)), noise.filter(ImageFilter.GaussianBlur(1.2)))
    paint = Image.new("RGB", (CELL_W, CELL_H), PAINT)
    return Image.composite(paint, albedo, mask), mask


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    height = CELL_H * len(CELLS)
    albedo = Image.new("RGB", (CELL_W, height))
    normal = Image.new("RGB", (CELL_W, height))
    rough = Image.new("L", (CELL_W, height))
    emit = Image.new("RGB", (CELL_W, height))
    for i, (text, kind) in enumerate(CELLS):
        a, mask = paint_cell(i, text, kind)
        albedo.paste(a, (0, i * CELL_H))
        glow = Image.new("RGB", (CELL_W, CELL_H), tuple(int(c * GLOW) for c in PAINT))
        emit.paste(Image.composite(glow, Image.new("RGB", (CELL_W, CELL_H)), mask), (0, i * CELL_H))
        nor = wood_strip(WOOD.with_name(WOOD.name + "_nor.jpg"), i)
        flat = Image.new("RGB", (CELL_W, CELL_H), (128, 128, 255))
        normal.paste(Image.composite(flat, nor, mask), (0, i * CELL_H))
        r = wood_strip(WOOD.with_name(WOOD.name + "_rough.jpg"), i).convert("L")
        rough.paste(Image.composite(Image.new("L", (CELL_W, CELL_H), 200), r, mask), (0, i * CELL_H))
    albedo.save(OUT / "signs_atlas.png", optimize=True)
    normal.save(OUT / "signs_atlas_nor.png", optimize=True)
    rough.save(OUT / "signs_atlas_rough.png", optimize=True)
    emit.save(OUT / "signs_atlas_emit.png", optimize=True)
    print(OUT / "signs_atlas.png")


if __name__ == "__main__":
    main()
