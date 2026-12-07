import math
import random
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent / "textures" / "generated"
SIZE = 512
DIAMOND = 64
LEAD = 5
BULGE = 0.5


def leaded_glass(name, base, spread, seed, broken=0.0):
    rnd = random.Random(seed)
    img = Image.new("RGB", (SIZE, SIZE))
    px = img.load()
    shade = {}
    for y in range(SIZE):
        for x in range(SIZE):
            u, v = (x + y) / DIAMOND, (x - y) / DIAMOND
            cu, cv = math.floor(u), math.floor(v)
            cell = ((cu - cv) % 16, (cu + cv) % 16)
            if cell not in shade:
                k = 1.0 - rnd.random() * spread
                if rnd.random() < broken:
                    k = 0.12
                shade[cell] = k
            fu, fv = u - math.floor(u), v - math.floor(v)
            glow = 0.85 + 0.15 * (1.0 - abs(fu - 0.5) * 2) * (1.0 - abs(fv - 0.5) * 2)
            k = shade[cell] * glow
            px[x, y] = tuple(int(255 * min(1.0, c * k)) for c in base)
    draw = ImageDraw.Draw(img)
    lead = (24, 22, 20)
    for i in range(-SIZE, 2 * SIZE, DIAMOND // 2 * 2):
        draw.line([(i, 0), (i - SIZE, SIZE)], fill=lead, width=LEAD)
        draw.line([(i - SIZE, 0), (i, SIZE)], fill=lead, width=LEAD)
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    img.save(OUT / f"{name}.png")
    rough = Image.new("L", (SIZE, SIZE))
    normal = Image.new("RGB", (SIZE, SIZE))
    rpx, npx = rough.load(), normal.load()
    wave = {}
    for y in range(SIZE):
        for x in range(SIZE):
            u, v = (x + y) / DIAMOND, (x - y) / DIAMOND
            cell = (math.floor(u), math.floor(v))
            if cell not in wave:
                wave[cell] = rnd.uniform(0.04, 0.16)
            fu, fv = u - cell[0] - 0.5, v - cell[1] - 0.5
            rpx[x, y] = int(255 * wave[cell])
            gx, gy = -(fu + fv) * BULGE, (fu - fv) * BULGE
            length = math.sqrt(gx * gx + gy * gy + 1.0)
            npx[x, y] = (int(127.5 + 127.5 * gx / length), int(127.5 + 127.5 * gy / length), int(127.5 + 127.5 / length))
    rdraw = ImageDraw.Draw(rough)
    ndraw = ImageDraw.Draw(normal)
    for i in range(-SIZE, 2 * SIZE, DIAMOND // 2 * 2):
        for a, c in (((i, 0), (i - SIZE, SIZE)), ((i - SIZE, 0), (i, SIZE))):
            rdraw.line([a, c], fill=235, width=LEAD + 1)
            ndraw.line([a, c], fill=(128, 128, 255), width=LEAD + 1)
    rough.filter(ImageFilter.GaussianBlur(0.6)).save(OUT / f"{name}_rough.png")
    normal.filter(ImageFilter.GaussianBlur(0.8)).save(OUT / f"{name}_nor.png")
    print(f"{name}.png")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    leaded_glass("window_lit", (1.0, 0.62, 0.26), 0.5, 1, broken=0.015)
    leaded_glass("window_dark", (0.16, 0.19, 0.22), 0.5, 2, broken=0.04)


if __name__ == "__main__":
    main()
    sys.exit(0)
