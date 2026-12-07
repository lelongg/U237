import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import kit  # noqa: E402
import fetch_models  # noqa: E402
import prop_atlas  # noqa: E402
import json  # noqa: E402

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")
SIZES = Path(__file__).resolve().parents[2] / "game" / "district" / "street_props.json"

PROPS = {
    "barrel": ("wine_barrel_01", 1600, 1.13, (0.85, 0.8, 0.75)),
    "crate_long": ("wooden_crate_02", 700, 1.0, (0.8, 0.76, 0.72)),
    "chest": ("wooden_crate_01", 700, 1.0, (0.8, 0.76, 0.72)),
    "bucket": ("wooden_bucket_01", 750, 1.0, (0.9, 0.86, 0.8)),
    "tub": ("wooden_bucket_02", 700, 1.0, (0.8, 0.76, 0.72)),
    "lantern": ("wooden_lantern_01", 1600, 1.0, (1.0, 1.0, 1.0)),
    "ladder": ("wooden_ladder", 700, 1.35, (0.85, 0.82, 0.78)),
    "stool": ("wooden_stool_02", 700, 2.4, (0.9, 0.86, 0.8)),
    "pot": ("ceramic_pot", 600, 0.9, (0.85, 0.8, 0.72)),
}
GLASS = "_glass"


def _remap(obj, tiles):
    mesh = obj.data
    uv = mesh.uv_layers[0]
    for poly_ in mesh.polygons:
        u0, v0, inner = tiles[poly_.material_index]
        for li in poly_.loop_indices:
            u, v = uv.data[li].uv
            uv.data[li].uv = (u0 + min(1.0, max(0.0, u)) * inner, v0 + min(1.0, max(0.0, v)) * inner)


def _decimate(obj, budget):
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris <= budget:
        return
    mod = obj.modifiers.new("decimate", "DECIMATE")
    mod.ratio = budget / tris
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def _ground(obj, scale):
    obj.scale = (scale, scale, scale)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    shift = ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs))
    for v in obj.data.vertices:
        v.co.x -= shift[0]
        v.co.y -= shift[1]
        v.co.z -= shift[2]


def _tint(obj, rgb):
    mesh = obj.data
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    mesh.color_attributes.active_color = layer
    for li in range(len(mesh.loops)):
        layer.data[li].color = (*rgb, 1.0)


def build(name):
    asset, budget, scale, tint = PROPS[name]
    kit.reset()
    bpy.ops.import_scene.gltf(filepath=str(fetch_models.fetch(asset)))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in [o for o in bpy.context.scene.objects if o.type != "MESH"]:
        bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = f"street_{name}"
    tiles = [prop_atlas.uv_transform(prop_atlas.TILES.index(asset + (GLASS if m.name.endswith(GLASS) else ""))) for m in obj.data.materials]
    _remap(obj, tiles)
    obj.data.materials.clear()
    obj.data.materials.append(kit._mats["props"])
    _decimate(obj, budget)
    _ground(obj, scale)
    _tint(obj, tint)
    obj["uv_done"] = True
    kit.export(out_dir, f"street_{name}.gltf", budget)
    dims = obj.dimensions
    return [round(dims.x, 3), round(dims.z, 3), round(dims.y, 3)]


if __name__ == "__main__":
    prop_atlas.build()
    sizes = {prop: build(prop) for prop in PROPS}
    SIZES.write_text(json.dumps(sizes, indent=1) + "\n")
