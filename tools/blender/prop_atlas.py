import sys
from pathlib import Path

from PIL import Image, ImageChops

import fetch_models

OUT = Path(__file__).resolve().parent / "textures" / "generated"
GRID = 4
TILE = 512
PAD = 8
IRON_DARKEN = 0.6
TILES = [
    "wine_barrel_01",
    "wooden_crate_02",
    "wooden_bucket_01",
    "wooden_lantern_01",
    "wooden_lantern_01_glass",
    "wooden_ladder",
    "wooden_stool_02",
    "ceramic_pot",
    "wooden_bucket_02",
    "wooden_crate_01",
    "picke_dirty_01",
    "rusted_spade_01",
    "WoodenTable_01",
    "hessian_230",
    "bark_brown_01",
]
LOCAL = Path(__file__).resolve().parent / "textures" / "polyhaven"
REPEAT = {"hessian_230": 3, "bark_brown_01": 2}


def tile_rect(index):
    col, row = index % GRID, index // GRID
    return col * TILE, row * TILE


def uv_transform(index):
    x, y = tile_rect(index)
    size = GRID * TILE
    inner = (TILE - 2 * PAD) / size
    return (x + PAD) / size, 1.0 - (y + TILE - PAD) / size, inner


def _source(name, kind):
    if (LOCAL / f"{name}_diff.jpg").exists():
        img = Image.open(LOCAL / f"{name}_{kind.removesuffix('_gl')}.jpg")
        return img.convert("L" if kind == "rough" else "RGB")
    asset = name.removesuffix("_glass")
    folder = fetch_models.DEST / asset / "textures"
    path = folder / f"{name}_{kind}_1k.jpg"
    if kind == "rough" and not path.exists():
        return Image.open(folder / f"{name}_arm_1k.jpg").convert("RGB").split()[1]
    if kind == "rough":
        return Image.open(path).convert("L")
    return Image.open(path).convert("RGB")


def _metal(name):
    asset = name.removesuffix("_glass")
    path = fetch_models.DEST / asset / "textures" / f"{name}_arm_1k.jpg"
    if not path.exists():
        return None
    return Image.open(path).convert("RGB").split()[2]


def _iron(diff, metal):
    dark = Image.eval(metal, lambda m: 255 - int(m * IRON_DARKEN))
    return Image.merge("RGB", [ImageChops.multiply(c, dark) for c in diff.split()])


def _padded(img, repeat=1):
    inner = TILE - 2 * PAD
    if repeat > 1:
        cell = img.resize((inner // repeat + 1, inner // repeat + 1), Image.LANCZOS)
        img = Image.new(img.mode, (inner, inner))
        for i in range(repeat):
            for j in range(repeat):
                img.paste(cell, (i * (inner // repeat), j * (inner // repeat)))
    small = img.resize((inner, inner), Image.LANCZOS)
    out = small.resize((TILE, TILE), Image.NEAREST)
    out.paste(small, (PAD, PAD))
    return out


def build():
    for asset in fetch_models.MODELS:
        fetch_models.fetch(asset)
    size = GRID * TILE
    maps = {"diff": ("RGB", (128, 128, 128)), "nor": ("RGB", (128, 128, 255)), "rough": ("L", 230)}
    for kind, (mode, fill) in maps.items():
        atlas = Image.new(mode, (size, size), fill)
        for index, name in enumerate(TILES):
            src = _source(name, "nor_gl" if kind == "nor" else kind)
            metal = _metal(name)
            if kind == "diff" and metal is not None:
                src = _iron(src, metal)
            atlas.paste(_padded(src, REPEAT.get(name, 1)), tile_rect(index))
        suffix = "" if kind == "diff" else f"_{kind}"
        atlas.save(OUT / f"props_atlas{suffix}.png", optimize=True)
        print(OUT / f"props_atlas{suffix}.png")


if __name__ == "__main__":
    build()
    sys.exit(0)
