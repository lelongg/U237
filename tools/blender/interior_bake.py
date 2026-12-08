import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import numpy as np  # noqa: E402
import bmesh  # noqa: E402
import kit  # noqa: E402
from mathutils import Vector  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
ASSETS = GAME / "assets"
LAYOUT = json.loads((GAME / "district" / "village_layout.json").read_text())
MODELS = json.loads((GAME / "district" / "house_models.json").read_text())
WALL_T = 0.3
SHELL_PUSH = 0.008
SAMPLES = 256
LIGHTMAP_SIZE = 512
BAKE_MARGIN = 4
UV_ANGLE = 1.15
UV_MARGIN = 0.004
BLUR_PASSES = 2
OPENINGS = ("glass", "window_lit")
INNER_PLASTER = "lime_plaster"
SKY = (0.85, 0.9, 1.0)
SKY_STRENGTH = 2.5
SKY_EXPOSURE = 25.0
FIRE_EXPOSURE = 3.0
CANDLE_COLOUR = (1.0, 0.62, 0.3)
CANDLE_POWER = 40.0
FIRE_COLOUR = (1.0, 0.45, 0.15)
FIRE_POWER = 120.0
AO_DISTANCE = 0.7
FLOOR_TOP = 0.04


def _clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def _import(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in new:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    return bpy.context.active_object


def _shell(house_obj, hw, hl, height):
    bm = bmesh.new()
    bm.from_mesh(house_obj.data)
    centre = Vector((0, 0, height / 2))
    names = [m.name for m in house_obj.data.materials]
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        inside = abs(c.x) < hw + 0.06 and abs(c.y) < hl + 0.06 and -0.01 < c.z < height + 0.06
        facing = f.normal.dot(centre - c) > 0.05
        opening = names[f.material_index].split(".")[0] in OPENINGS
        if not (inside and facing) or opening:
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    for f in bm.faces:
        for v in f.verts:
            v.co += f.normal * (SHELL_PUSH / 3)
    mesh = bpy.data.meshes.new("shell")
    bm.to_mesh(mesh)
    bm.free()
    for m in house_obj.data.materials:
        base = m.name.split(".")[0]
        mesh.materials.append(kit._mats[INNER_PLASTER] if base == "plaster" else m)
    obj = bpy.data.objects.new("shell", mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _occluder(house_obj):
    bm = bmesh.new()
    bm.from_mesh(house_obj.data)
    names = [m.name for m in house_obj.data.materials]
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if names[f.material_index].split(".")[0] in OPENINGS], context="FACES")
    bm.to_mesh(house_obj.data)
    bm.free()


def _world():
    world = bpy.data.worlds.new("sky")
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs[0].default_value = (*SKY, 1.0)
    bg.inputs[1].default_value = SKY_STRENGTH
    world.light_settings.distance = AO_DISTANCE
    bpy.context.scene.world = world


def _lightmap_uv(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    uv = obj.data.uv_layers.new(name="lightmap")
    obj.data.uv_layers.active = uv
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=UV_ANGLE, island_margin=UV_MARGIN, area_weight=1.0)
    bpy.ops.object.mode_set(mode="OBJECT")


def _target(obj, image):
    for m in obj.data.materials:
        nodes = m.node_tree.nodes
        node = nodes.get("lightmap") or nodes.new("ShaderNodeTexImage")
        node.name = "lightmap"
        node.image = image
        nodes.active = node


def _bake(obj, kind, lights):
    scene = bpy.context.scene
    for light in lights:
        light.hide_render = kind != "fire"
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = SKY_STRENGTH if kind == "sky" else 0.0
    image = bpy.data.images.new(kind, LIGHTMAP_SIZE, LIGHTMAP_SIZE, alpha=True, float_buffer=True)
    image.generated_color = (0.0, 0.0, 0.0, 0.0)
    _target(obj, image)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(
        type="DIFFUSE", pass_filter={"DIRECT", "INDIRECT"}, target="IMAGE_TEXTURES", margin=BAKE_MARGIN
    )
    pixels = np.empty(LIGHTMAP_SIZE * LIGHTMAP_SIZE * 4, dtype=np.float32)
    image.pixels.foreach_get(pixels)
    return pixels.reshape(LIGHTMAP_SIZE, LIGHTMAP_SIZE, 4)


def _blur(values, mask):
    for _ in range(BLUR_PASSES):
        total = np.zeros_like(values)
        weight = np.zeros_like(mask)
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                total += np.roll(values * mask[..., None], (dy, dx), (0, 1))
                weight += np.roll(mask, (dy, dx), (0, 1))
        values = np.where(mask[..., None] > 0, total / np.maximum(weight, 1e-6)[..., None], values)
    return values


def _store(index, sky, fire):
    mask = (sky[..., 3] > 0).astype(np.float32)
    fire_rgb = _blur(fire[..., :3], mask)
    sky_level = _blur(sky[..., :3], mask).mean(axis=2)
    out = np.zeros_like(sky)
    peak = np.maximum(fire_rgb.max(axis=2, keepdims=True), 1e-6)
    out[..., :3] = fire_rgb * (1.0 - np.exp(-peak * FIRE_EXPOSURE)) / peak
    out[..., 3] = 1.0 - np.exp(-sky_level * SKY_EXPOSURE)
    image = bpy.data.images.new("lightmap", LIGHTMAP_SIZE, LIGHTMAP_SIZE, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(out.ravel())
    image.filepath_raw = str(ASSETS / "textures" / f"int_light_{index}.png")
    image.file_format = "PNG"
    image.save()
    print(f"int_light_{index}: fire mean {out[..., :3][mask > 0].mean():.3f} sky mean {out[..., 3][mask > 0].mean():.3f}")


def _lights(index):
    entry = json.loads((GAME / "district" / "house_interiors.json").read_text())[index]
    lights = []
    for key, colour, power, radius in (("light", CANDLE_COLOUR, CANDLE_POWER, 0.05), ("fire", FIRE_COLOUR, FIRE_POWER, 0.25)):
        p = entry[key]
        data = bpy.data.lights.new(key, "POINT")
        data.color = colour
        data.energy = power
        data.shadow_soft_size = radius
        light = bpy.data.objects.new(key, data)
        light.location = (p[0], -p[2], p[1] + (0.12 if key == "fire" else 0.0))
        bpy.context.scene.collection.objects.link(light)
        lights.append(light)
    return lights


def bake(index):
    _clear()
    kit.PALETTE[INNER_PLASTER] = ((0.86, 0.78, 0.64), 0.95, 0.0, "grey_plaster_02", 2.4)
    kit.PALETTE["interior"] = ((1.0, 1.0, 1.0), 0.85, 0.0, "interior_atlas", 1.0)
    kit.materials()
    house = LAYOUT["houses"][index]
    variants = MODELS[house["type"]]
    model = variants[int(house["variant"]) % len(variants)]
    sx, sz = house.get("sx", 1.0), house.get("sz", 1.0)
    house_obj = _import(ASSETS / Path(model["model"]).name)
    house_obj.scale = (sx, sz, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(ASSETS / f"int_house_{index}.gltf"))
    imported = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    furniture = next(o for o in imported if not o.name.endswith(("_shadows", "_dressing")))
    dressing = next((o for o in imported if o.name.endswith("_dressing")), None)
    shadows = next((o for o in imported if o.name.endswith("_shadows")), None)
    if shadows is not None:
        bpy.data.objects.remove(shadows)
    furniture.data.materials.clear()
    furniture.data.materials.append(kit._mats["interior"])
    hw = (model["w"] - 2 * WALL_T) * sx / 2
    hl = (model["d"] - 2 * WALL_T) * sz / 2
    shell = _shell(house_obj, hw, hl, model["room"][4])
    _occluder(house_obj)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = SAMPLES
    scene.world = None
    _world()
    lights = _lights(index)
    bpy.ops.object.select_all(action="DESELECT")
    shell.select_set(True)
    furniture.select_set(True)
    if dressing is not None:
        dressing.select_set(True)
    bpy.context.view_layer.objects.active = furniture
    bpy.ops.object.join()
    room = bpy.context.active_object
    room.name = f"int_house_{index}"
    _lightmap_uv(room)
    sky = _bake(room, "sky", lights)
    fire = _bake(room, "fire", lights)
    _store(index, sky, fire)
    for light in lights:
        bpy.data.objects.remove(light)
    bpy.data.objects.remove(house_obj)
    for m in room.data.materials:
        m.node_tree.nodes.remove(m.node_tree.nodes["lightmap"])
    _export(room, index)


def _unlit(obj):
    keep = ("Base Color", "Emission Color")
    for m in obj.data.materials:
        tree = m.node_tree
        bsdf = next((n for n in tree.nodes if n.type == "BSDF_PRINCIPLED"), None)
        base = bsdf.inputs["Base Color"] if bsdf else None
        mix = base.links[0].from_node if base and base.is_linked and base.links[0].from_node.type == "MIX" else None
        texture = next((link.from_node for s in mix.inputs if mix for link in s.links if link.from_node.type == "TEX_IMAGE"), None) if mix else None
        if texture is not None:
            tree.links.new(texture.outputs["Color"], base)
        for node in list(tree.nodes):
            if node.type == "NORMAL_MAP":
                tree.nodes.remove(node)
        for node in list(tree.nodes):
            if node.type == "TEX_IMAGE" and not any(link.to_socket.name in keep for link in node.outputs["Color"].links):
                tree.nodes.remove(node)


def _export(room, index):
    _unlit(room)
    bpy.ops.object.select_all(action="DESELECT")
    room.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(ASSETS / f"int_house_{index}.gltf"),
        export_format="GLTF_SEPARATE",
        export_texture_dir="textures",
        use_selection=True,
        export_vertex_color="NONE",
        export_image_format="AUTO",
    )
    tris = sum(len(p.vertices) - 2 for p in room.data.polygons)
    print(f"int_house_{index}: {tris} triangles")


def reexport(index):
    _clear()
    bpy.ops.import_scene.gltf(filepath=str(ASSETS / f"int_house_{index}.gltf"))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    _export(bpy.context.active_object, index)


if __name__ == "__main__":
    only = [int(v) for v in sys.argv[sys.argv.index("--only") + 1].split(",")]
    for i in only:
        if "--reexport" in sys.argv:
            reexport(i)
            continue
        bake(i)
        print(f"baked house {i}")
