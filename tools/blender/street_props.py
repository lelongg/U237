import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import kit  # noqa: E402
import fetch_models  # noqa: E402
import prop_atlas  # noqa: E402
import json  # noqa: E402
import math  # noqa: E402
import random  # noqa: E402
from mathutils import Vector  # noqa: E402

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")
SIZES = Path(__file__).resolve().parents[2] / "game" / "district" / "street_props.json"

PROPS = {
    "barrel": ("wine_barrel_01", 700, 1.13, (0.85, 0.8, 0.75)),
    "crate_long": ("wooden_crate_02", 500, 1.0, (0.8, 0.76, 0.72)),
    "chest": ("wooden_crate_01", 500, 1.0, (0.8, 0.76, 0.72)),
    "bucket": ("wooden_bucket_01", 500, 1.0, (0.9, 0.86, 0.8)),
    "tub": ("wooden_bucket_02", 500, 1.0, (0.8, 0.76, 0.72)),
    "lantern": ("wooden_lantern_01", 800, 1.0, (1.0, 1.0, 1.0)),
    "ladder": ("wooden_ladder", 500, 1.35, (0.85, 0.82, 0.78)),
    "stool": ("wooden_stool_02", 500, 2.4, (0.9, 0.86, 0.8)),
    "pot": ("ceramic_pot", 450, 0.9, (0.85, 0.8, 0.72)),
    "table": ("WoodenTable_01", 450, 0.72, (0.7, 0.64, 0.58)),
}
LEANING = {
    "pickaxe": ("picke_dirty_01", 500, 0.95, (0.85, 0.82, 0.78), 0.32),
    "spade": ("rusted_spade_01", 500, 1.0, (0.85, 0.82, 0.78), 0.26),
}
GLASS = "_glass"
SACK_TILE = "hessian_230"
BARK_TILE = "bark_brown_01"
LANTERN_SCALE = 0.85
BRACKET_HEIGHT = 2.62
BRACKET_REACH = 0.62
HANG_AT = 0.5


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


def _apply(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def _ground(obj, scale):
    obj.scale = (scale, scale, scale)
    _apply(obj)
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


def _join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def _import(asset, glass_mat=None):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(fetch_models.fetch(asset)))
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in [o for o in new if o.type != "MESH"]:
        bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    obj = _join(meshes, asset)
    glass = [m.name.endswith(GLASS) for m in obj.data.materials]
    tiles = [prop_atlas.uv_transform(prop_atlas.TILES.index(asset + (GLASS if g else ""))) for g in glass]
    _remap(obj, tiles)
    keep_glass = glass_mat is not None and any(glass)
    index = [1 if keep_glass and glass[p.material_index] else 0 for p in obj.data.polygons]
    obj.data.materials.clear()
    obj.data.materials.append(kit._mats["props"])
    if keep_glass:
        obj.data.materials.append(kit._mats[glass_mat])
    for poly_, i in zip(obj.data.polygons, index):
        poly_.material_index = i
    return obj


def _tile_uv(obj, tile):
    u0, v0, inner = prop_atlas.uv_transform(prop_atlas.TILES.index(tile))
    uv = obj.data.uv_layers[0]
    for li in range(len(obj.data.loops)):
        u, v = uv.data[li].uv
        uv.data[li].uv = (u0 + (u % 1.0) * inner, v0 + (v % 1.0) * inner)
    obj.data.materials.clear()
    obj.data.materials.append(kit._mats["props"])


def _finish(obj, name, budget, scale, tint):
    obj.name = f"street_{name}"
    _decimate(obj, budget)
    _ground(obj, scale)
    _tint(obj, tint)
    obj["uv_done"] = True
    kit.export(out_dir, f"street_{name}.gltf", budget)
    dims = obj.dimensions
    return [round(dims.x, 3), round(dims.z, 3), round(dims.y, 3)]


def build(name):
    asset, budget, scale, tint = PROPS[name]
    kit.reset()
    return _finish(_import(asset), name, budget, scale, tint)


def _upright(obj):
    dims = obj.dimensions
    axis = max(range(3), key=lambda i: dims[i])
    if axis == 0:
        obj.rotation_euler = (0, math.pi / 2, 0)
    elif axis == 1:
        obj.rotation_euler = (math.pi / 2, 0, 0)
    _apply(obj)
    flat = min(range(2), key=lambda i: obj.dimensions[i])
    if flat == 1:
        obj.rotation_euler = (0, 0, math.pi / 2)
        _apply(obj)


def build_leaning(name):
    asset, budget, scale, tint, lean = LEANING[name]
    kit.reset()
    obj = _import(asset)
    _upright(obj)
    _ground(obj, 1.0)
    obj.rotation_euler = (lean, 0, 0)
    _apply(obj)
    return _finish(obj, name, budget, scale, tint)


SACK_PROFILE = [(0.0, 0.8), (0.08, 1.0), (0.3, 1.02), (0.55, 0.9), (0.75, 0.62), (0.86, 0.3), (0.9, 0.24), (0.95, 0.38), (1.0, 0.32)]


def _profile(t):
    for (t0, r0), (t1, r1) in zip(SACK_PROFILE, SACK_PROFILE[1:]):
        if t <= t1:
            return r0 + (r1 - r0) * (t - t0) / (t1 - t0)
    return SACK_PROFILE[-1][1]


def _sack_mesh(rnd, height, radius):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=10, radius=1.0)
    obj = bpy.context.active_object
    phase = rnd.uniform(0, math.tau)
    for v in obj.data.vertices:
        t = (v.co.z + 1.0) / 2.0
        a = math.atan2(v.co.y, v.co.x)
        belly = _profile(t)
        lump = 1.0 + 0.08 * math.sin(3 * a + phase) + 0.05 * math.sin(5 * a - 2 * phase) + rnd.uniform(-0.03, 0.03)
        r = radius * belly * lump if abs(v.co.z) < 0.999 else 0.0
        z = height * max(0.0, t - 0.08) / 0.92
        v.co = Vector((math.cos(a) * r, math.sin(a) * r * 0.82, z))
    bpy.ops.object.shade_smooth()
    tie = bpy.ops.mesh.primitive_torus_add
    tie(major_radius=radius * 0.2, minor_radius=0.018, major_segments=8, minor_segments=4, location=(0, 0, height * 0.86))
    knot = bpy.context.active_object
    tip = bpy.ops.mesh.primitive_cone_add
    tip(vertices=7, radius1=radius * 0.2, radius2=radius * 0.32, depth=height * 0.12, location=(0, 0, height * 0.95))
    top = bpy.context.active_object
    for o in (obj, knot, top):
        o.data.uv_layers.get("UVMap") or o.data.uv_layers.new(name="UVMap")
        _tile_uv(o, SACK_TILE)
    return _join([obj, knot, top], "sack")


def build_sacks():
    kit.reset()
    rnd = random.Random(31)
    parts = []
    for x, y, h, r, rot, tilt in ((-0.28, 0.0, 0.62, 0.26, 0.3, 0.0), (0.25, 0.04, 0.55, 0.24, -0.5, 0.0), (0.0, -0.32, 0.5, 0.25, 1.2, 1.35)):
        s = _sack_mesh(rnd, h, r)
        s.rotation_euler = (tilt, 0, rot)
        s.location = (x, y, 0.2 if tilt else 0.0)
        _apply(s)
        if tilt:
            low = min(v.co.z for v in s.data.vertices)
            for v in s.data.vertices:
                v.co.z -= low
        parts.append(s)
    return _finish(_join(parts, "sacks"), "sacks", 700, 1.0, (0.78, 0.72, 0.62))


def build_firewood():
    kit.reset()
    rnd = random.Random(53)
    logs = []
    rows = [(5, 0.0), (4, 1.0), (3, 2.0), (1, 3.0)]
    for count, level in rows:
        for i in range(count):
            r = rnd.uniform(0.065, 0.085)
            x = (i - (count - 1) / 2) * 0.165 + rnd.uniform(-0.01, 0.01)
            z = 0.075 + level * 0.14
            bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=r, depth=rnd.uniform(0.82, 0.95), location=(x, rnd.uniform(-0.04, 0.04), z), rotation=(math.pi / 2, rnd.uniform(0, 1), 0))
            log = bpy.context.active_object
            _tile_uv(log, BARK_TILE)
            logs.append(log)
    return _finish(_join(logs, "firewood"), "firewood", 700, 1.0, (0.62, 0.55, 0.48))


def build_crate_stack():
    kit.reset()
    low = _import("wooden_crate_02")
    _ground(low, 1.0)
    top = _import("wooden_crate_01")
    _ground(top, 1.0)
    height = low.dimensions.z
    top.rotation_euler = (0, 0, 0.35)
    top.location = (0.05, 0.08, height)
    _apply(top)
    return _finish(_join([low, top], "crate_stack"), "crate_stack", 700, 1.0, (0.8, 0.76, 0.72))


def _iron(p0, p1, r):
    return kit.segment(p0, p1, r, "iron", verts=4, smooth=False)


def build_wall_lantern():
    kit.reset()
    lamp = _import("wooden_lantern_01", glass_mat="glass_warm")
    _decimate(lamp, 320)
    _ground(lamp, LANTERN_SCALE)
    tall = lamp.dimensions.z
    hang = Vector((0, BRACKET_REACH - 0.06, BRACKET_HEIGHT - 0.12))
    lamp.location = hang - Vector((0, 0, tall))
    z = BRACKET_HEIGHT
    parts = [
        lamp,
        kit.box((0, 0.02, z - 0.2), (0.09, 0.04, 0.55), "iron"),
        _iron((0, 0.02, z), (0, BRACKET_REACH, z), 0.022),
        _iron((0, 0.02, z - 0.42), (0, BRACKET_REACH * 0.62, z), 0.016),
        _iron((0, BRACKET_REACH - 0.06, z), hang, 0.008),
    ]
    centre = Vector((0, BRACKET_REACH * 0.33, z - 0.13))
    ring = [centre + Vector((0, math.cos(a) * 0.09, math.sin(a) * 0.09)) for a in (math.tau * i / 8 for i in range(9))]
    parts.extend(_iron(ring[i], ring[i + 1], 0.009) for i in range(8))
    finial = kit.ball((0, BRACKET_REACH + 0.01, z), (0.035, 0.035, 0.035), "iron", segments=6, rings=4)
    parts.append(finial)
    for o in parts:
        if not o.get("uv_done") and o is not lamp:
            kit.box_uv(o)
    obj = _join(parts, "street_wall_lantern")
    _apply(obj)
    _tint(obj, (1.0, 1.0, 1.0))
    obj["uv_done"] = True
    kit.export(out_dir, "street_wall_lantern.gltf", 520)
    return [round(v, 3) for v in (BRACKET_HEIGHT, BRACKET_REACH, hang.z - tall)]


if __name__ == "__main__":
    prop_atlas.build()
    sizes = {prop: build(prop) for prop in PROPS}
    sizes.update({prop: build_leaning(prop) for prop in LEANING})
    sizes["sacks"] = build_sacks()
    sizes["firewood"] = build_firewood()
    sizes["crate_stack"] = build_crate_stack()
    build_wall_lantern()
    SIZES.write_text(json.dumps(sizes, indent=1) + "\n")
