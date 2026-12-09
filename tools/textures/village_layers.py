import json
from pathlib import Path

import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
TEXTURES = ROOT / "game/assets/textures"
OUT = ROOT / "game/district"
NOISE = ROOT / "tools/blender/textures/generated/weathering_noise.png"
FINE = {
    "plaster": ("damaged_plaster_diff.jpg", "damaged_plaster_nor.jpg", "damaged_plaster_rough.png", 0.0),
    "slate": ("grey_roof_tiles_02_diff.jpg", "grey_roof_tiles_02_nor.jpg", "grey_roof_tiles_02_rough.png", 0.0),
    "tiles": ("ceramic_roof_01_diff.jpg", "ceramic_roof_01_nor.jpg", "ceramic_roof_01_rough.png", 0.0),
}
COARSE = {
    "iron": ("rusty_metal_02_diff.jpg", "rusty_metal_02_nor.jpg", "rusty_metal_02_rough.png", 0.7),
    "wood": ("weathered_planks_diff.jpg", "weathered_planks_nor.jpg", "weathered_planks_rough.png", 0.0),
    "wood_dark": ("dark_planks_diff.jpg", "dark_planks_nor.jpg", "dark_planks_rough.png", 0.0),
    "timber": ("rough_wood_diff.jpg", "rough_wood_nor.jpg", "rough_wood_rough.png", 0.0),
    "stone": ("castle_wall_slates_diff.jpg", "castle_wall_slates_nor.jpg", "castle_wall_slates_rough.png", 0.0),
    "soot": ("hearth_soot.png", "hearth_soot_nor.png", "hearth_soot_rough.png", 0.0),
}
VERTEX_WHITE = ["iron", "plaster"]
INCLUDE = """const int LAYER_COUNT = {count};
const int FINE_LAYERS = {fine};
const float NOISE_LAYER = {noise}.0;
"""
MATERIAL = """[gd_resource type="ShaderMaterial" load_steps=5 format=3]

[ext_resource type="Shader" path="res://district/village_layers.gdshader" id="1"]
[ext_resource type="CompressedTexture2DArray" path="res://district/village_layers_albedo.jpg" id="2"]
[ext_resource type="CompressedTexture2DArray" path="res://district/village_layers_detail_fine.png" id="3"]
[ext_resource type="CompressedTexture2DArray" path="res://district/village_layers_detail_coarse.png" id="4"]

[resource]
resource_name = "village_layers"
shader = ExtResource("1")
shader_parameter/albedo_layers = ExtResource("2")
shader_parameter/detail_fine = ExtResource("3")
shader_parameter/detail_coarse = ExtResource("4")
metadata/layers = PackedStringArray({layers})
"""
IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[params]

compress/mode=2
mipmaps/generate=true
slices/horizontal=1
slices/vertical={slices}
"""


def _load(name):
    return np.asarray(Image.open(TEXTURES / name).convert("RGB"))


def _write(slices, name, **options):
    path = OUT / name
    Image.fromarray(np.concatenate(slices, axis=0)).save(path, **options)
    imported = Path(f"{path}.import")
    if not imported.exists():
        imported.write_text(IMPORT.format(slices=len(slices)))


def _group(layers):
    albedo, detail = [], []
    for diff, nor, rough, metallic in layers.values():
        albedo.append(_load(diff))
        normal = _load(nor)
        packed = np.empty(normal.shape[:2] + (4,), dtype=np.uint8)
        packed[..., 0] = _load(rough)[..., 1]
        packed[..., 1] = normal[..., 1]
        packed[..., 2] = (_load(rough)[..., 2].astype(np.float32) * metallic).round().astype(np.uint8)
        packed[..., 3] = normal[..., 0]
        detail.append(packed)
    return albedo, detail


def _resize(images, size):
    return [np.asarray(Image.fromarray(i).resize((size, size), Image.LANCZOS)) for i in images]


def main():
    fine_albedo, fine_detail = _group(FINE)
    coarse_albedo, coarse_detail = _group(COARSE)
    _write([*fine_albedo, *_resize(coarse_albedo, fine_albedo[0].shape[0])], "village_layers_albedo.jpg", quality=95)
    _write(fine_detail, "village_layers_detail_fine.png")
    size = coarse_detail[0].shape[0]
    noise = np.asarray(Image.open(NOISE).convert("L").resize((size, size), Image.BICUBIC))
    _write([*coarse_detail, np.repeat(noise[..., None], 4, axis=2)], "village_layers_detail_coarse.png")
    names = [*FINE, *COARSE]
    (OUT / "village_layers.json").write_text(json.dumps({"layers": names, "vertex_white": VERTEX_WHITE}, indent=1) + "\n")
    (OUT / "village_layers.gdshaderinc").write_text(INCLUDE.format(count=len(names), fine=len(FINE), noise=len(COARSE)))
    quoted = ", ".join(f'"{n}"' for n in names)
    (OUT / "village_layers.tres").write_text(MATERIAL.format(layers=quoted))


if __name__ == "__main__":
    main()
