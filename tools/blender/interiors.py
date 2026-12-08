import json
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import kit  # noqa: E402
import fetch_models  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402
from PIL import Image, ImageChops  # noqa: E402
from shapely.geometry import MultiPoint, Point, box as rect  # noqa: E402
from shapely.ops import unary_union  # noqa: E402

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")
ROOT = Path(__file__).resolve().parents[2]
LAYOUT_PATH = ROOT / "game" / "district" / "village_layout.json"
MODELS = json.loads((ROOT / "game" / "district" / "house_models.json").read_text())
MANIFEST = ROOT / "game" / "district" / "house_interiors.json"
ATLAS_DIR = Path(__file__).resolve().parent / "textures" / "generated"
LOCAL_TEXTURES = Path(__file__).resolve().parent / "textures" / "polyhaven"

GRID = 8
TILE = 256
PAD = 4
IRON_DARKEN = 0.6
ROUGHNESS = 215
WALL_T = 0.3
CLEARANCE = 0.35
DOOR_CLEAR = 1.7
DOOR_SWING = 0.72
INTERIOR_BUDGET = 8500
LOW_WALL_ITEM = 0.85
BLANKETS = ["linen_grey@0.42,0.36,0.3", "linen_grey@0.3,0.32,0.36", "linen_grey@0.34,0.36,0.28", "linen_grey@0.5,0.42,0.3"]
MATTRESS = "hessian_230@0.8,0.72,0.58"
BARK = "bark_brown_01"

LIB = {
    "bed_gothic": ("GothicBed_01", 1.45, 1100, "wall"),
    "cabinet_gothic": ("GothicCabinet_01", 1.95, 650, "wall"),
    "commode": ("GothicCommode_01", 0.95, 500, "wall"),
    "dresser": ("painted_wooden_cabinet_02", 1.85, 450, "wall"),
    "shelves": ("painted_wooden_shelves", 1.1, 260, "wall"),
    "bookshelf": ("wooden_bookshelf_worn", 1.85, 500, "wall"),
    "drawers": ("vintage_wooden_drawer_01", 0.95, 500, "wall"),
    "spinning_wheel": ("spinning_wheel_01", 1.0, 900, "wall"),
    "clock": ("vintage_grandfather_clock_01", 2.0, 500, "wall"),
    "sideboard": ("gallinera_table", 0.8, 500, "wall"),
    "bench": ("painted_wooden_bench", 0.85, 300, "wall"),
    "rocking_chair": ("Rockingchair_01", 1.0, 550, "wall"),
    "throne": ("WoodenChair_01", 1.35, 600, "wall"),
    "nightstand": ("painted_wooden_nightstand", 0.6, 200, "wall"),
    "chest": ("wooden_crate_01", 0.6, 450, "wall"),
    "coffer": ("wooden_military_crate", 0.5, 500, "wall"),
    "crate": ("wooden_crate_01", 0.55, 400, "wall"),
    "crate_long": ("wooden_crate_02", 0.6, 400, "wall"),
    "barrel": ("wine_barrel_01", 0.9, 700, "wall"),
    "workbench": ("WoodenTable_03", 0.85, 500, "wall"),
    "table_long": ("painted_wooden_table", 0.76, 300, "centre"),
    "table": ("wooden_table_02", 0.76, 300, "centre"),
    "table_round": ("round_wooden_table_02", 0.74, 500, "centre"),
    "table_dining": ("dining_table", 0.76, 400, "centre"),
    "table_low": ("small_wooden_table_01", 0.5, 300, "centre"),
    "chair": ("painted_wooden_chair_02", 0.95, 350, "seat"),
    "stool": ("painted_wooden_stool", 0.6, 250, "seat"),
    "stool_round": ("wooden_stool_01", 0.45, 300, "seat"),
    "bucket": ("wooden_bucket_01", None, 250, "floor"),
    "tub": ("wooden_bucket_02", None, 300, "floor"),
    "pot_floor": ("ceramic_pot", 0.45, 250, "floor"),
    "axe": ("wooden_axe_02", None, 250, "lean"),
    "hatchet": ("hatchet", None, 200, "lean"),
    "broom": ("wooden_broom", None, 300, "lean"),
    "pickaxe": ("picke_dirty_01", 0.95, 300, "lean"),
    "spade": ("rusted_spade_01", 1.0, 300, "lean"),
    "saber": ("wooden_handle_saber", None, 250, "hang"),
    "shield": ("kite_shield", 0.95, 500, "hang"),
    "war_hammer": ("ornate_war_hammer", None, 300, "lean"),
    "mirror": ("ornate_mirror_01", None, 400, "hang"),
    "saw": ("handsaw_wood", None, 200, "hang"),
    "brass_pot": ("brass_pot_01", None, 250, "small"),
    "brass_pot_small": ("brass_pot_02", None, 200, "small"),
    "pan": ("brass_pan_01", None, 200, "small"),
    "plate": ("carved_wooden_plate", None, 120, "small"),
    "bowl": ("wooden_bowl_02", None, 150, "small"),
    "bowl_wide": ("wooden_bowl_01", None, 200, "small"),
    "board": ("wooden_cutting_board", None, 120, "small"),
    "candle": ("wooden_candlestick", None, 120, "small"),
    "books": ("book_encyclopedia_set_01", 0.26, 300, "small"),
    "lens": ("magnifying_glass_01", None, 150, "small"),
    "plane": ("hand_plane_no4", None, 200, "small"),
    "hammer": ("wooden_hammer_01", None, 150, "small"),
    "onion": ("yellow_onion", None, 80, "small"),
    "jar": ("ceramic_pot", 0.22, 150, "small"),
    "lantern": ("wooden_lantern_01", 0.4, 220, "small"),
}
SEARCHABLE = {"chest", "coffer", "crate", "crate_long", "barrel", "cabinet_gothic", "commode", "dresser", "drawers", "sideboard", "bed_gothic", "pallet", "bookshelf", "nightstand"}
LEAN = 0.24

THEMES = {
    "hunter": {
        "label": "Chasseur",
        "wall": ["pallet", ("chest", "coffer"), "barrel", ("shelves", "nightstand")],
        "centre": ["table", ("stool", "stool_round")],
        "lean": ["axe", "hatchet", ("spade", "broom")],
        "hang": ["saber", "saw"],
        "floor": ["bucket", "tub"],
        "small": ["board", "bowl", "candle", "onion", "onion", "onion", "lantern"],
    },
    "apothecary": {
        "label": "Apothicaire",
        "wall": ["pallet", "drawers", "bookshelf", ("commode", "shelves")],
        "centre": [("table", "table_round"), "chair"],
        "lean": ["broom"],
        "hang": [],
        "floor": ["pot_floor", "pot_floor"],
        "small": ["brass_pot", "brass_pot_small", "jar", "jar", "jar", "bowl_wide", "lens", "candle", "books", "books", "candle"],
    },
    "miner": {
        "label": "Mineur",
        "wall": ["pallet", "crate_long", "crate", "barrel"],
        "centre": ["table_low", "stool_round"],
        "lean": ["pickaxe", "spade", "pickaxe"],
        "hang": [],
        "floor": ["bucket", "tub"],
        "small": ["lantern", "bowl", "plate", "candle", "onion", "onion"],
    },
    "guard": {
        "label": "Garde",
        "wall": ["pallet", "coffer", "bench", ("barrel", "crate")],
        "centre": ["table", "stool"],
        "lean": ["war_hammer", "axe"],
        "hang": ["shield", "saber"],
        "floor": ["bucket"],
        "small": ["lantern", "plate", "bowl", "candle", "board"],
    },
    "bellringer": {
        "label": "Sonneur",
        "wall": ["pallet", "clock", "rocking_chair", ("commode", "nightstand")],
        "centre": ["table_round", "chair"],
        "lean": ["broom"],
        "hang": ["mirror"],
        "floor": ["bucket"],
        "small": ["candle", "candle", "plate", "bowl", "books", "lantern"],
    },
    "seer": {
        "label": "Voyante",
        "wall": ["pallet", ("crate", "chest"), "shelves"],
        "centre": ["table_low", "stool_round"],
        "lean": ["broom"],
        "hang": ["mirror"],
        "floor": ["pot_floor", "tub"],
        "small": ["candle", "candle", "candle", "bowl_wide", "bowl", "jar", "jar", "lens", "onion"],
    },
    "little_girl": {
        "label": "Petite Fille",
        "wall": ["pallet", "crate", "crate_long", "chest"],
        "centre": ["stool_round"],
        "lean": ["broom"],
        "hang": [],
        "floor": ["bucket", "tub", "pot_floor"],
        "small": ["candle", "bowl", "onion", "onion", "onion", "lantern"],
    },
    "weaver": {
        "label": "Tisserande",
        "wall": ["pallet", "spinning_wheel", ("dresser", "commode"), "chest"],
        "centre": ["table", "chair", "stool"],
        "lean": ["broom"],
        "hang": ["mirror"],
        "floor": ["tub"],
        "small": ["candle", "bowl", "plate", "jar", "onion"],
    },
    "carpenter": {
        "label": "Menuisier",
        "wall": ["pallet", "workbench", "crate_long", ("shelves", "barrel")],
        "centre": ["stool"],
        "lean": ["axe", "hatchet", "broom"],
        "hang": ["saw"],
        "floor": ["bucket"],
        "small": ["plane", "hammer", "candle", "board", "bowl"],
    },
    "tavern": {
        "label": "Tavernier",
        "wall": ["pallet", "barrel", "barrel", ("sideboard", "commode"), "bench"],
        "centre": [("table_long", "table_dining"), "stool", "stool", "stool_round"],
        "lean": ["broom"],
        "hang": [],
        "floor": ["tub", "bucket"],
        "small": ["plate", "plate", "bowl", "bowl", "candle", "candle", "jar", "brass_pot", "board"],
    },
    "cook": {
        "label": "Boulangère",
        "wall": ["pallet", ("dresser", "shelves"), "barrel", "crate"],
        "centre": [("table", "table_long"), "stool"],
        "lean": ["broom"],
        "hang": ["pan"],
        "floor": ["tub", "pot_floor", "bucket"],
        "small": ["brass_pot", "brass_pot_small", "board", "bowl_wide", "bowl", "onion", "onion", "onion", "onion", "candle", "plate"],
    },
    "notable": {
        "label": "Échevin",
        "wall": ["bed_gothic", "cabinet_gothic", "commode", ("throne", "nightstand"), "chest"],
        "centre": ["table_dining", "chair", "chair"],
        "lean": [],
        "hang": ["mirror", "shield"],
        "floor": [],
        "small": ["candle", "candle", "books", "plate", "plate", "brass_pot_small", "lens"],
    },
    "scholar": {
        "label": "Notaire",
        "wall": ["pallet", "bookshelf", "bookshelf", ("commode", "sideboard")],
        "centre": [("table", "table_round"), ("throne", "chair")],
        "lean": [],
        "hang": ["mirror"],
        "floor": ["pot_floor"],
        "small": ["books", "books", "books", "lens", "candle", "candle", "plate"],
    },
    "merchant": {
        "label": "Marchand",
        "wall": ["pallet", "crate_long", "crate", "barrel", "chest", ("sideboard", "shelves")],
        "centre": ["table", "stool"],
        "lean": ["broom"],
        "hang": [],
        "floor": ["tub", "pot_floor"],
        "small": ["lantern", "jar", "jar", "brass_pot", "plate", "candle", "books"],
    },
    "widow": {
        "label": "Veuve",
        "wall": [("bed_gothic", "pallet"), "rocking_chair", "commode", "spinning_wheel"],
        "centre": ["table_round", "chair"],
        "lean": ["broom"],
        "hang": ["mirror"],
        "floor": ["bucket"],
        "small": ["candle", "candle", "plate", "bowl", "jar", "books"],
    },
    "family": {
        "label": "Famille de journaliers",
        "wall": ["pallet", "bench", ("crate", "barrel")],
        "centre": ["table_long", "stool", "stool_round"],
        "lean": ["broom", "spade"],
        "hang": ["pan"],
        "floor": ["tub", "bucket"],
        "small": ["bowl", "bowl", "bowl", "plate", "board", "candle", "onion", "onion"],
    },
    "fisher": {
        "label": "Batelier",
        "wall": ["pallet", "barrel", "crate_long", ("chest", "crate")],
        "centre": ["table_low", "stool_round"],
        "lean": ["broom", "hatchet"],
        "hang": ["saw"],
        "floor": ["tub", "bucket", "bucket"],
        "small": ["lantern", "bowl_wide", "board", "candle", "plate"],
    },
    "abandoned": {
        "label": "Maison abandonnée",
        "wall": ["pallet", ("crate", "barrel"), "shelves"],
        "centre": ["stool"],
        "lean": ["broom"],
        "hang": [],
        "floor": ["tub"],
        "small": ["bowl", "jar", "candle"],
        "toppled": True,
    },
}
ROLE_THEMES = ["hunter", "apothecary", "miner", "guard", "bellringer", "seer", "little_girl"]
ROLE_IDS = {"hunter": "hunter", "apothecary": "apothecary", "miner": "miner", "guard": "guard", "bellringer": "bellringer", "seer": "seer", "little_girl": "little_girl"}
TOWN_THEMES = ["weaver", "carpenter", "cook", "scholar", "merchant", "widow", "fisher"]
LARGE_THEMES = ["tavern", "notable", "family"]
SHOP_THEMES = ["merchant", "cook", "carpenter", "weaver"]
LARGE_ROOM = 16.0


def _apply(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def _join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def _decimate(obj, budget):
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris <= budget:
        return
    mod = obj.modifiers.new("decimate", "DECIMATE")
    mod.ratio = budget / tris
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def _ground(obj):
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    shift = Vector(((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, min(zs)))
    for v in obj.data.vertices:
        v.co -= shift


def _texture_stem(mat):
    if mat is None or not mat.use_nodes:
        return None
    for node in mat.node_tree.nodes:
        if node.type == "TEX_IMAGE" and node.image and "_diff" in node.image.name:
            return node.image.name.split("_diff")[0]
    return None


def _tile_uv(index):
    col, row = index % GRID, index // GRID
    size = GRID * TILE
    inner = (TILE - 2 * PAD) / size
    return (col * TILE + PAD) / size, 1.0 - (row * TILE + TILE - PAD) / size, inner


def _source(stem, kind):
    if "@" in stem:
        base, tint = stem.split("@")
        img = _source(base, kind)
        if kind != "diff" or img is None:
            return img
        rgb = [float(v) for v in tint.split(",")]
        return Image.merge("RGB", [c.point(lambda p, f=f: int(p * f)) for c, f in zip(img.split(), rgb)])
    local = LOCAL_TEXTURES / f"{stem}_diff.jpg"
    if local.exists():
        img = Image.open(LOCAL_TEXTURES / f"{stem}_{kind.removesuffix('_gl')}.jpg")
        return img.convert("L" if kind == "rough" else "RGB")
    folders = [p for p in fetch_models.DEST.glob("*/textures") if (p / f"{stem}_diff_1k.jpg").exists()]
    folder = folders[0]
    path = folder / f"{stem}_{kind}_1k.jpg"
    if kind == "rough" and not path.exists() and (folder / f"{stem}_arm_1k.jpg").exists():
        return Image.open(folder / f"{stem}_arm_1k.jpg").convert("RGB").split()[1]
    if not path.exists():
        return None
    return Image.open(path).convert("L" if kind == "rough" else "RGB")


def _metal(stem):
    for folder in fetch_models.DEST.glob("*/textures"):
        path = folder / f"{stem}_arm_1k.jpg"
        if path.exists():
            return Image.open(path).convert("RGB").split()[2]
    return None


def _padded(img):
    inner = TILE - 2 * PAD
    small = img.resize((inner, inner), Image.LANCZOS)
    out = small.resize((TILE, TILE), Image.NEAREST)
    out.paste(small, (PAD, PAD))
    return out


def build_atlas(stems):
    size = GRID * TILE
    maps = {"diff": ("RGB", (128, 128, 128))}
    for kind, (mode, fill) in maps.items():
        atlas = Image.new(mode, (size, size), fill)
        for index, stem in enumerate(stems):
            src = _source(stem, "nor_gl" if kind == "nor" else kind)
            if src is None:
                continue
            metal = _metal(stem) if kind == "diff" else None
            if metal is not None:
                dark = Image.eval(metal, lambda m: 255 - int(m * IRON_DARKEN))
                src = Image.merge("RGB", [ImageChops.multiply(c, dark.resize(c.size)) for c in src.split()])
            col, row = index % GRID, index // GRID
            atlas.paste(_padded(src), (col * TILE, row * TILE))
        suffix = "" if kind == "diff" else f"_{kind}"
        atlas.save(ATLAS_DIR / f"interior_atlas{suffix}.png", optimize=True)
    Image.new("L", (64, 64), ROUGHNESS).save(ATLAS_DIR / "interior_atlas_rough.png")
    (ATLAS_DIR / "interior_atlas_nor.png").unlink(missing_ok=True)


def _import(asset):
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
    return _join(meshes, asset)


def _upright_thin(obj, place):
    dims = obj.dimensions
    if place == "lean" and dims.z < max(dims.x, dims.y):
        axis = 0 if dims.x > dims.y else 1
        obj.rotation_euler = (0, math.pi / 2, 0) if axis == 0 else (math.pi / 2, 0, 0)
        _apply(obj)
    if obj.dimensions.x < obj.dimensions.y:
        obj.rotation_euler = (0, 0, math.pi / 2)
        _apply(obj)


def _lumpy_slab(rnd, size, tile_stem, tiles, segments=(8, 14)):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=segments[0], y_subdivisions=segments[1], size=1.0)
    top = bpy.context.active_object
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.extrude_region_move(TRANSFORM_OT_translate={"value": (0, 0, -1.0)})
    bpy.ops.object.mode_set(mode="OBJECT")
    phase = rnd.uniform(0, math.tau)
    for v in top.data.vertices:
        x, y = v.co.x, v.co.y
        edge = min(1.0, (0.5 - abs(x)) * 6, (0.5 - abs(y)) * 6)
        if v.co.z > -0.5:
            bump = 0.18 * math.sin(x * 9 + phase) * math.sin(y * 7 - phase) + rnd.uniform(-0.08, 0.08)
            v.co.z = max(0.25, edge) * (0.85 + bump)
        else:
            v.co.z = 0.0
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = top.data.uv_layers.get("UVMap") or top.data.uv_layers.new(name="UVMap")
    u0, v0, inner = _tile_uv(tiles.index(tile_stem))
    for poly_ in top.data.polygons:
        for li in poly_.loop_indices:
            co = top.data.vertices[top.data.loops[li].vertex_index].co
            uv.data[li].uv = (u0 + ((co.x * 0.9) % 1.0) * inner, v0 + ((co.y * 0.9 + co.z) % 1.0) * inner)
    bpy.ops.object.shade_smooth()
    return top


def _pallet(rnd, tiles):
    mattress = _lumpy_slab(rnd, (0.85, 1.9, 0.16), MATTRESS, tiles)
    blanket = _lumpy_slab(rnd, (0.9, 1.05, 0.05), rnd.choice(BLANKETS), tiles, segments=(8, 8))
    blanket.location = (rnd.uniform(-0.03, 0.03), -0.35, 0.13)
    blanket.rotation_euler = (0, 0, rnd.uniform(-0.08, 0.08))
    _apply(blanket)
    obj = _join([mattress, blanket], "pallet")
    _ground(obj)
    return obj


def _firewood(rnd, tiles):
    logs = []
    u0, v0, inner = _tile_uv(tiles.index(BARK))
    rows = [(4, 0), (3, 1), (2, 2), (1, 3)][: rnd.randint(2, 4)]
    for count, level in rows:
        for i in range(count):
            r = rnd.uniform(0.055, 0.075)
            x = (i - (count - 1) / 2) * 0.14 + rnd.uniform(-0.01, 0.01)
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=r, depth=rnd.uniform(0.45, 0.55), location=(x, rnd.uniform(-0.03, 0.03), r + level * 0.12), rotation=(math.pi / 2, rnd.uniform(0, 1), 0))
            log = bpy.context.active_object
            uv = log.data.uv_layers[0]
            for li in range(len(log.data.loops)):
                u, v = uv.data[li].uv
                uv.data[li].uv = (u0 + (u % 1.0) * inner, v0 + (v % 1.0) * inner)
            logs.append(log)
    obj = _join(logs, "firewood")
    _ground(obj)
    return obj


def place_by_hearth(room, name, obj):
    hx, hy, hhw, hhl = room.hearth
    for side in room.rnd.sample((-1, 1), 2):
        for yaw in (0.0, math.pi / 2):
            fx, fy = _footprint(obj, yaw)
            c = Vector((hx + side * (hhw + 0.08 + fx / 2), -room.hl + fy / 2 + 0.03))
            r = rect(c.x - fx / 2, c.y - fy / 2, c.x + fx / 2, c.y + fy / 2)
            if not room.area.contains(r) or any(r.intersects(i["rect"]) for i in room.items):
                continue
            if r.intersects(room.blocked.difference(room.hearth_rect.buffer(0.8))):
                continue
            return _add(room, name, obj, c, yaw, r, False, "floor")
    return None


def build_library():
    kit.reset()
    lib = {}
    stems = [MATTRESS, *BLANKETS, BARK]
    assets = {}
    for name, (asset, height, budget, place) in LIB.items():
        if asset not in assets:
            assets[asset] = _import(asset)
            assets[asset].hide_set(True)
        src = assets[asset]
        obj = src.copy()
        obj.data = src.data.copy()
        bpy.context.scene.collection.objects.link(obj)
        obj.hide_set(False)
        obj.rotation_mode = "XYZ"
        obj.name = name
        mats = [_texture_stem(m) for m in obj.data.materials]
        for s in mats:
            if s and s not in stems:
                stems.append(s)
        obj["stems"] = json.dumps(mats)
        _upright_thin(obj, place)
        if height:
            s = height / obj.dimensions.z
            obj.scale = (s, s, s)
            _apply(obj)
        if place == "lean":
            _ground(obj)
            obj.rotation_euler = (-LEAN, 0, 0)
            _apply(obj)
        _decimate(obj, budget)
        _ground(obj)
        lib[name] = obj
    for asset in assets.values():
        bpy.data.objects.remove(asset)
    assert len(stems) <= GRID * GRID, len(stems)
    build_atlas(stems)
    for name, obj in lib.items():
        mats = json.loads(obj["stems"])
        uv = obj.data.uv_layers[0]
        for poly_ in obj.data.polygons:
            stem = mats[poly_.material_index] if poly_.material_index < len(mats) else None
            u0, v0, inner = _tile_uv(stems.index(stem)) if stem in stems else _tile_uv(0)
            for li in poly_.loop_indices:
                u, v = uv.data[li].uv
                uv.data[li].uv = (u0 + min(1.0, max(0.0, u)) * inner, v0 + min(1.0, max(0.0, v)) * inner)
        while len(obj.data.uv_layers) > 1:
            obj.data.uv_layers.remove(obj.data.uv_layers[-1])
        obj.data.materials.clear()
        obj.hide_set(True)
    return lib, stems


class Room:
    def __init__(self, house, model, rnd):
        sx, sz = house.get("sx", 1.0), house.get("sz", 1.0)
        self.hw = (model["w"] - 2 * WALL_T) * sx / 2
        self.hl = (model["d"] - 2 * WALL_T) * sz / 2
        self.door_x = model["door"][0] * sx
        hearth = model["furniture"][0]
        self.hearth = (hearth[0] * sx, -hearth[2] * sz, hearth[3] * sx / 2, hearth[5] * sz / 2)
        self.back_door = model.get("back_door", False)
        self.rnd = rnd
        self.area = rect(-self.hw, -self.hl, self.hw, self.hl)
        hx, hy, hhw, hhl = self.hearth
        blocked = [
            rect(self.door_x - 0.5, self.hl - DOOR_CLEAR, self.door_x + 0.5, self.hl + 1),
            rect(self.door_x - DOOR_SWING, self.hl - DOOR_SWING, self.door_x + DOOR_SWING, self.hl + 1),
            rect(hx - hhw - 0.1, -self.hl - 1, hx + hhw + 0.1, hy + hhl + 0.5),
        ]
        if self.back_door:
            blocked.append(rect(self.door_x - 0.6, -self.hl - 1, self.door_x + 0.6, -self.hl + 1.0))
        self.blocked = unary_union(blocked)
        self.hearth_rect = rect(hx - hhw, hy - hhl, hx + hhw, hy + hhl)
        self.items = []
        self.door_point = Point(self.door_x, self.hl - 1.3)
        self.hearth_point = Point(hx, hy + hhl + 0.45)

    def occupied(self):
        return unary_union([self.hearth_rect] + [i["rect"] for i in self.items if i["solid"]])

    def walkable(self, extra=None):
        solids = [self.hearth_rect] + [i["rect"] for i in self.items if i["solid"]]
        if extra is not None:
            solids.append(extra)
        free = self.area.difference(unary_union(solids)).buffer(-CLEARANCE)
        if free.is_empty:
            return False
        parts = list(getattr(free, "geoms", [free]))
        home = [p for p in parts if p.distance(self.door_point) < 0.05]
        return bool(home) and home[0].distance(self.hearth_point) < 0.3 and home[0].area > 1.2

    def walls(self):
        hw, hl = self.hw, self.hl
        return [
            ("left", Vector((-hw, 0)), Vector((0, 1)), Vector((1, 0)), 2 * hl),
            ("right", Vector((hw, 0)), Vector((0, -1)), Vector((-1, 0)), 2 * hl),
            ("front", Vector((0, hl)), Vector((1, 0)), Vector((0, -1)), 2 * hw),
            ("back", Vector((0, -hl)), Vector((-1, 0)), Vector((0, 1)), 2 * hw),
        ]


def _footprint(obj, yaw):
    dx, dy = obj.dimensions.x, obj.dimensions.y
    c, s = abs(math.cos(yaw)), abs(math.sin(yaw))
    return dx * c + dy * s, dx * s + dy * c


def _yaw_facing(normal):
    return math.atan2(normal.x, -normal.y)


def place_wall(room, name, obj, solid=True, low_ok=True, gap=0.03):
    height = obj.dimensions.z
    options = []
    for wall, mid, along, normal, length in room.walls():
        if wall in ("front", "back") and height > LOW_WALL_ITEM and not low_ok:
            continue
        if wall in ("front", "back") and height > LOW_WALL_ITEM:
            continue
        yaw = _yaw_facing(normal)
        fw, fd = obj.dimensions.x, obj.dimensions.y
        if fw > length - 0.05:
            continue
        steps = int((length - fw) / 0.1) + 1
        for k in range(steps):
            t = -length / 2 + fw / 2 + k * 0.1
            c = mid + along * t + normal * (fd / 2 + gap)
            hx, hy = _footprint(obj, yaw)
            r = rect(c.x - hx / 2, c.y - hy / 2, c.x + hx / 2, c.y + hy / 2)
            corner = length / 2 - fw / 2 - abs(t)
            options.append((corner + room.rnd.uniform(0, 0.8), wall, c, yaw, r))
    options.sort(key=lambda o: o[0])
    for _, wall, c, yaw, r in options:
        if not room.area.buffer(1e-3).contains(r):
            continue
        if r.intersects(room.blocked) or r.intersects(room.occupied().buffer(0.02)):
            continue
        if any(r.intersects(i["rect"]) for i in room.items):
            continue
        if solid and not room.walkable(r):
            continue
        return _add(room, name, obj, c, yaw, r, solid, wall)
    return None


def _add(room, name, obj, c, yaw, r, solid, wall=None, z=0.0, tilt=None):
    item = {"name": name, "obj": obj, "pos": Vector((c.x, c.y, z)), "yaw": yaw, "rect": r, "solid": solid, "wall": wall, "tilt": tilt, "h": obj.dimensions.z}
    room.items.append(item)
    return item


def place_centre(room, name, obj):
    options = []
    for yaw in (0.0, math.pi / 2):
        hx, hy = _footprint(obj, yaw)
        for ix in range(-12, 13):
            for iy in range(-12, 13):
                c = Vector((ix * 0.1, iy * 0.1))
                r = rect(c.x - hx / 2, c.y - hy / 2, c.x + hx / 2, c.y + hy / 2)
                options.append((c.length + room.rnd.uniform(0, 0.6), c, yaw, r))
    options.sort(key=lambda o: o[0])
    for _, c, yaw, r in options:
        if not room.area.buffer(-0.3).contains(r):
            continue
        if r.intersects(room.blocked) or r.buffer(0.42).intersects(room.occupied()):
            continue
        if not room.walkable(r):
            continue
        return _add(room, name, obj, c, yaw + room.rnd.choice((0.0, math.pi)), r, True)
    return None


def place_seat(room, name, obj, table):
    tr = table["rect"]
    minx, miny, maxx, maxy = tr.bounds
    cx, cy = (minx + maxx) / 2, (miny + maxy) / 2
    spots = [
        (Vector((cx, miny - 0.3)), Vector((0, 1))),
        (Vector((cx, maxy + 0.3)), Vector((0, -1))),
        (Vector((minx - 0.3, cy)), Vector((1, 0))),
        (Vector((maxx + 0.3, cy)), Vector((-1, 0))),
    ]
    room.rnd.shuffle(spots)
    for c, facing in spots:
        c = c + Vector((facing.y, -facing.x)) * room.rnd.uniform(-0.25, 0.25)
        yaw = _yaw_facing(facing) + math.pi + room.rnd.uniform(-0.3, 0.3)
        hx, hy = _footprint(obj, yaw)
        r = rect(c.x - hx / 2, c.y - hy / 2, c.x + hx / 2, c.y + hy / 2)
        if not room.area.contains(r) or r.intersects(room.blocked):
            continue
        if any(r.intersects(i["rect"]) for i in room.items):
            continue
        return _add(room, name, obj, c, yaw, r, False)
    return None


def place_loose(room, name, obj, lean=False, hang=False):
    options = []
    for wall, mid, along, normal, length in room.walls():
        if hang and wall in ("front", "back"):
            continue
        yaw = _yaw_facing(normal)
        for k in range(int(length / 0.15)):
            t = -length / 2 + 0.3 + k * 0.15
            if abs(t) > length / 2 - 0.3:
                continue
            depth = obj.dimensions.y
            c = mid + along * t + normal * (depth / 2 + 0.01)
            options.append((wall, c, yaw))
    room.rnd.shuffle(options)
    for wall, c, yaw in options:
        hx, hy = _footprint(obj, yaw)
        r = rect(c.x - hx / 2, c.y - hy / 2, c.x + hx / 2, c.y + hy / 2)
        if hang:
            z = room.rnd.uniform(1.35, 1.65)
            tall = [i for i in room.items if i["rect"].intersects(r.buffer(0.1)) and i["h"] + i["pos"].z > z - obj.dimensions.z / 2 - 0.1]
            if tall or r.intersects(room.hearth_rect.buffer(0.3)) or r.intersects(room.blocked):
                continue
            if any(i["wall"] == "hang" and i["rect"].distance(r) < 0.25 for i in room.items):
                continue
            return _add(room, name, obj, c, yaw, r, False, "hang", z=z - obj.dimensions.z / 2)
        if not room.area.contains(r) or r.intersects(room.blocked):
            continue
        if any(r.intersects(i["rect"]) for i in room.items) or r.intersects(room.hearth_rect):
            continue
        return _add(room, name, obj, c, yaw, r, False, "lean" if lean else wall)
    return None


def place_floor(room, name, obj):
    hx, hy = obj.dimensions.x, obj.dimensions.y
    for _ in range(200):
        c = Vector((room.rnd.uniform(-room.hw + hx / 2, room.hw - hx / 2), room.rnd.uniform(-room.hl + hy / 2, room.hl - hy / 2)))
        near_wall = min(room.hw - abs(c.x), room.hl - abs(c.y))
        if near_wall > max(hx, hy) / 2 + 0.25:
            continue
        r = rect(c.x - hx / 2, c.y - hy / 2, c.x + hx / 2, c.y + hy / 2)
        if r.intersects(room.blocked) or r.intersects(room.hearth_rect.buffer(0.1)):
            continue
        if any(r.intersects(i["rect"]) for i in room.items):
            continue
        return _add(room, name, obj, c, room.rnd.uniform(0, math.tau), r, False, "floor")
    return None


def _placed_object(lib, item, pallet_cache):
    src = item["obj"]
    obj = src.copy()
    obj.data = src.data.copy()
    bpy.context.scene.collection.objects.link(obj)
    obj.hide_set(False)
    obj.rotation_mode = "XYZ"
    if item.get("tilt"):
        obj.rotation_euler = item["tilt"]
        _apply(obj)
        _ground(obj)
    obj.rotation_euler = (0, 0, item["yaw"])
    obj.location = item["pos"]
    _apply(obj)
    return obj


def _surface_bvh(objs):
    return [(o, BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())) for o in objs]


def place_small(room, name, obj, hosts, placed_small):
    size = max(obj.dimensions.x, obj.dimensions.y) / 2
    for _ in range(80):
        host, tree = room.rnd.choice(hosts)
        minx, miny, maxx, maxy = room.rnd.choice([i for i in room.items if i.get("placed") is host])["rect"].bounds
        x = room.rnd.uniform(minx + size + 0.04, maxx - size - 0.04) if maxx - minx > 2 * size + 0.08 else None
        y = room.rnd.uniform(miny + size + 0.04, maxy - size - 0.04) if maxy - miny > 2 * size + 0.08 else None
        if x is None or y is None:
            continue
        top = host.dimensions.z + 0.05
        start = room.rnd.uniform(0.3, top)
        hit = tree.ray_cast(Vector((x, y, start)), Vector((0, 0, -1)))
        if hit[0] is None or hit[0].z < 0.25:
            continue
        z = hit[0].z
        above = tree.ray_cast(Vector((x, y, z + 0.005)), Vector((0, 0, 1)))
        if above[0] is not None and above[0].z - z < obj.dimensions.z + 0.02:
            continue
        ring = all(tree.ray_cast(Vector((x + dx * size, y + dy * size, z + 0.02)), Vector((0, 0, -1)), 0.06)[0] is not None for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
        if not ring:
            continue
        p = Vector((x, y, z))
        if any((p - q).length < size + s2 + 0.02 for q, s2 in placed_small):
            continue
        placed_small.append((p, size))
        r = rect(x - size, y - size, x + size, y + size)
        return _add(room, name, obj, p, room.rnd.uniform(0, math.tau), r, False, "small", z=z)
    return None


def _windows(model, sx, sz):
    key = (model["model"], sx, sz)
    if key not in _window_cache:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(ROOT / "game" / "assets" / Path(model["model"]).name))
        boxes = []
        for o in set(bpy.data.objects) - before:
            if o.type == "MESH":
                mats = [m.name.split(".")[0] if m else "" for m in o.data.materials]
                for poly_ in o.data.polygons:
                    if mats and mats[poly_.material_index] in GLASS:
                        pts = [o.matrix_world @ o.data.vertices[v].co for v in poly_.vertices]
                        boxes.append((min(q.x for q in pts) * sx, max(q.x for q in pts) * sx, min(q.y for q in pts) * sz, max(q.y for q in pts) * sz, min(q.z for q in pts), max(q.z for q in pts)))
        for o in set(bpy.data.objects) - before:
            bpy.data.objects.remove(o)
        _window_cache[key] = boxes
    return _window_cache[key]


def _wall_gaps(room, wall, windows, z0, z1, margin):
    hw, hl = room.hw, room.hl
    gaps = []
    for x0, x1, y0, y1, w0, w1 in windows:
        if w1 < z0 or w0 > z1:
            continue
        if wall == "left" and x0 < -hw + 0.4:
            gaps.append((y0 - margin, y1 + margin))
        elif wall == "right" and x1 > hw - 0.4:
            gaps.append((-y1 - margin, -y0 + margin))
        elif wall == "front" and y1 > hl - 0.4:
            gaps.append((x0 - margin, x1 + margin))
        elif wall == "back" and y0 < -hl + 0.4:
            gaps.append((-x1 - margin, -x0 + margin))
    door = DRESS_DOOR_W / 2 + 0.16
    if wall == "front" and z0 < 2.45:
        gaps.append((room.door_x - door, room.door_x + door))
    if wall == "back" and room.back_door and z0 < 2.45:
        gaps.append((-room.door_x - door, -room.door_x + door))
    hx, hy, hhw, hhl = room.hearth
    if wall == "back":
        gaps.append((-hx - hhw - 0.05, -hx + hhw + 0.05))
    return gaps


def _runs(length, gaps):
    runs = [(-length / 2, length / 2)]
    for g0, g1 in gaps:
        nxt = []
        for a, b in runs:
            if g1 <= a or g0 >= b:
                nxt.append((a, b))
                continue
            if g0 > a:
                nxt.append((a, g0))
            if g1 < b:
                nxt.append((g1, b))
        runs = nxt
    return [(a, b) for a, b in runs if b - a > 0.08]


def _board(parts, room, wall, a, b, z, height, depth, mat):
    for name, mid, along, normal, length in room.walls():
        if name != wall:
            continue
        c = mid + along * ((a + b) / 2) + normal * (depth / 2)
        size = (abs(along.x) * (b - a) + abs(normal.x) * depth, abs(along.y) * (b - a) + abs(normal.y) * depth, height)
        parts.append(kit.box((c.x, c.y, z + height / 2), size, mat))


def _wall_dressing(room, index, model, house, lib, objs):
    rnd = random.Random(5000 + index)
    windows = _windows(model, house.get("sx", 1.0), house.get("sz", 1.0))
    parts = []
    for wall, mid, along, normal, length in room.walls():
        for a, b in _runs(length, _wall_gaps(room, wall, windows, 0.0, SKIRTING[0], 0.0)):
            _board(parts, room, wall, a, b, 0.04, SKIRTING[0], SKIRTING[1], "wood_dark")
        for a, b in _runs(length, _wall_gaps(room, wall, windows, DRESS_CEILING - PLATE[0], DRESS_CEILING, 0.0)):
            _board(parts, room, wall, a, b, DRESS_CEILING - PLATE[0], PLATE[0], PLATE[1], "timber")
        rail_gaps = _wall_gaps(room, wall, windows, RAIL[2], RAIL[2] + RAIL[0], 0.05)
        for a, b in _runs(length, rail_gaps):
            _board(parts, room, wall, a, b, RAIL[2], RAIL[0], RAIL[1], "timber")
        post_gaps = _wall_gaps(room, wall, windows, 0.0, DRESS_CEILING, 0.1)
        hangs = []
        for i in room.items:
            if i["wall"] == "hang":
                cx, cy = i["pos"].x, i["pos"].y
                t = (Vector((cx, cy)) - mid).dot(along)
                if abs((Vector((cx, cy)) - mid).dot(normal)) < 0.3:
                    hangs.append((t - 0.35, t + 0.35))
        count = max(1, round(length / POST_SPACING))
        for k in range(1, count):
            t = -length / 2 + k * length / count + rnd.uniform(-0.12, 0.12)
            if any(g0 - POST[0] / 2 < t < g1 + POST[0] / 2 for g0, g1 in post_gaps + hangs):
                continue
            _board(parts, room, wall, t - POST[0] / 2, t + POST[0] / 2, 0.04 + SKIRTING[0], DRESS_CEILING - PLATE[0] - 0.04 - SKIRTING[0], POST[1], "timber")
    shelf = _wall_shelf(room, rnd, windows, parts)
    for o in parts:
        kit.box_uv(o)
    dressing = _join(parts, "dressing") if parts else None
    if shelf is not None:
        c, along, normal = shelf
        top = SHELF[3]
        slots = [-0.3, 0.0, 0.3]
        for slot, name in zip(slots, rnd.sample(SHELF_ITEMS, 3)):
            obj = lib[name]
            size = max(obj.dimensions.x, obj.dimensions.y) / 2
            fit = min(1.0, SHELF_ITEM_RADIUS / size)
            p = c + along * (slot * SHELF[0]) + normal * 0.01
            r = rect(p.x - size * fit, p.y - size * fit, p.x + size * fit, p.y + size * fit)
            item = _add(room, name, obj, p, rnd.uniform(0, math.tau), r, False, "small", z=top)
            placed = _placed_object(lib, item, [])
            if fit < 1.0:
                base = Vector((p.x, p.y, top))
                for v in placed.data.vertices:
                    v.co = base + (v.co - base) * fit
            item["placed"] = placed
            objs.append(placed)
    return dressing


def _wall_shelf(room, rnd, windows, parts):
    length_s, depth, thick, z = SHELF
    options = []
    for wall, mid, along, normal, length in room.walls():
        gaps = _wall_gaps(room, wall, windows, z - 0.4, z + 0.5, 0.1)
        for a, b in _runs(length, gaps):
            for k in range(int((b - a - length_s) / 0.1) + 1):
                t = a + length_s / 2 + k * 0.1
                c = mid + along * t + normal * (depth / 2 + 0.01)
                hx = abs(along.x) * length_s + abs(normal.x) * depth
                hy = abs(along.y) * length_s + abs(normal.y) * depth
                r = rect(c.x - hx / 2, c.y - hy / 2, c.x + hx / 2, c.y + hy / 2)
                options.append((rnd.random(), wall, t, c, r, along, normal))
    options.sort(key=lambda o: o[0])
    for _, wall, t, c, r, along, normal in options:
        if r.intersects(room.hearth_rect.buffer(0.3)) or r.intersects(room.blocked):
            continue
        if any(i["rect"].intersects(r.buffer(0.15)) and (i["h"] + i["pos"].z > z - 0.45 or i["wall"] == "hang") for i in room.items):
            continue
        plank = kit.box((c.x, c.y, z - thick / 2), (r.bounds[2] - r.bounds[0], r.bounds[3] - r.bounds[1], thick), "wood_dark")
        parts.append(plank)
        for side in (-0.35, 0.35):
            p = c + along * (side * length_s) - normal * (depth / 2 - 0.08)
            bx = abs(along.x) * 0.04 + abs(normal.x) * 0.16
            by = abs(along.y) * 0.04 + abs(normal.y) * 0.16
            parts.append(kit.box((p.x, p.y, z - thick - 0.08), (bx, by, 0.16), "timber"))
        room.items.append({"name": "shelf", "obj": plank, "pos": Vector((c.x, c.y, z - thick)), "yaw": 0.0, "rect": r, "solid": False, "wall": "hang", "tilt": None, "h": thick})
        return c, along, normal
    return None


def _pick(rnd, entry):
    return rnd.choice(entry) if isinstance(entry, tuple) else entry


def furnish(index, house, theme_name, lib, tiles):
    model = MODELS[house["type"]][int(house["variant"]) % len(MODELS[house["type"]])]
    rnd = random.Random(1000 + index * 7919)
    room = Room(house, model, rnd)
    theme = THEMES[theme_name]
    pallets = []

    def wall_item(entry):
        name = _pick(rnd, entry)
        if name == "pallet":
            src = _pallet(rnd, tiles)
            src.hide_set(True)
            pallets.append(src)
        else:
            src = lib[name]
        if place_wall(room, name, src, solid=src.dimensions.z > 0.3 or name == "pallet") is None:
            print(f"house {index}: no room for {name}")

    wall_item(theme["wall"][0])
    wood = _firewood(rnd, tiles)
    wood.hide_set(True)
    pallets.append(wood)
    place_by_hearth(room, "firewood", wood)
    if len(theme["wall"]) > 1:
        wall_item(theme["wall"][1])
    table = None
    for k, entry in enumerate(theme["centre"]):
        name = _pick(rnd, entry)
        if k == 0 and LIB[name][3] == "centre":
            for candidate in (name, "table_low"):
                table = place_centre(room, candidate, lib[candidate]) or place_wall(room, candidate, lib[candidate])
                if table is not None:
                    break
            if table is None:
                print(f"house {index}: no room for {name}")
        elif table is not None:
            place_seat(room, name, lib[name], table)
        else:
            place_floor(room, name, lib[name])
    for entry in theme["wall"][2:]:
        wall_item(entry)
    for entry in theme["lean"]:
        name = _pick(rnd, entry)
        place_loose(room, name, lib[name], lean=True)
    for entry in theme["hang"]:
        name = _pick(rnd, entry)
        place_loose(room, name, lib[name], hang=True)
    for entry in theme["floor"]:
        name = _pick(rnd, entry)
        place_floor(room, name, lib[name])
    if theme.get("toppled"):
        for item in room.items:
            if LIB.get(item["name"], (0, 0, 0, ""))[3] == "seat":
                item["tilt"] = (math.pi / 2, 0, rnd.uniform(0, math.tau))
    objs = []
    for item in list(room.items):
        obj = _placed_object(lib, item, pallets)
        item["placed"] = obj
        objs.append(obj)
    host_names = {"table", "table_long", "table_round", "table_dining", "table_low", "commode", "dresser", "shelves", "bookshelf", "drawers", "sideboard", "nightstand", "workbench", "crate", "crate_long", "barrel", "chest", "coffer"}
    hosts = [(i["placed"], None) for i in room.items if i["name"] in host_names]
    hosts = [(o, BVHTree.FromObject(o, bpy.context.evaluated_depsgraph_get())) for o, _ in hosts]
    table_hosts = [h for h in hosts if any(i["placed"] is h[0] and i["name"].startswith("table") for i in room.items)]
    placed_small = []
    light = None
    if hosts:
        for k, entry in enumerate(theme["small"]):
            name = _pick(rnd, entry)
            pool = table_hosts if (name == "candle" and light is None and table_hosts) else hosts
            item = place_small(room, name, lib[name], pool, placed_small)
            if item is None:
                continue
            obj = _placed_object(lib, item, pallets)
            item["placed"] = obj
            objs.append(obj)
            if name in ("candle", "lantern") and light is None:
                light = item["pos"] + Vector((0, 0, obj.dimensions.z + 0.08))
    for p in pallets:
        bpy.data.objects.remove(p)
    room.dressing = _wall_dressing(room, index, model, house, lib, objs)
    overlaps(room, index)
    if PLOT:
        _plot(room, index)
    if light is None:
        hx, hy, hhw, hhl = room.hearth
        light = Vector((hx, hy + hhl + 0.4, 0.6))
    return room, objs, light


PLOT = "--plot" in sys.argv
SHADOW_MATERIAL = "contact_shadow"
SHADOW_PAD = 0.12
SHADOW_SPREAD = 0.15
SHADOW_LIFT = 0.046
DRESS_DOOR_W = 1.3
DRESS_CEILING = 2.76
SKIRTING = (0.14, 0.025)
POST = (0.16, 0.05)
POST_SPACING = 1.25
RAIL = (0.1, 0.04, 0.95)
PLATE = (0.16, 0.06)
SHELF = (0.9, 0.3, 0.035, 1.55)
SHELF_ITEM_RADIUS = 0.12
SHELF_ITEMS = ("jar", "bowl", "plate", "brass_pot_small", "books", "onion")
GLASS = ("glass", "window_lit")
_window_cache = {}


def _shape(obj):
    zs = [v.co.z for v in obj.data.vertices]
    hull = MultiPoint([(v.co.x, v.co.y) for v in obj.data.vertices]).convex_hull
    return hull, min(zs), max(zs)


def overlaps(room, index):
    found = []
    placed = [(i, *_shape(i["placed"])) for i in room.items if i.get("placed") and i["wall"] != "small"]
    walls = room.area.buffer(0.01)
    for k, (a, ha, za0, za1) in enumerate(placed):
        if a["wall"] != "hang" and ha.difference(walls).area > 0.004:
            found.append((a["name"], "wall", round(ha.difference(walls).area, 3)))
        if ha.intersection(room.hearth_rect).area > 0.004 and za0 < 1.0:
            found.append((a["name"], "hearth", round(ha.intersection(room.hearth_rect).area, 3)))
        for b, hb, zb0, zb1 in placed[k + 1:]:
            if min(za1, zb1) - max(za0, zb0) < 0.02:
                continue
            if "seat" in (LIB.get(a["name"], ("",) * 4)[3], LIB.get(b["name"], ("",) * 4)[3]):
                continue
            area = ha.intersection(hb).area
            if area > 0.004:
                found.append((a["name"], b["name"], round(area, 3)))
    for f in found:
        print(f"house {index}: overlap {f[0]} / {f[1]} {f[2]} m2")
    return found


def _plot(room, index):
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    fig, ax = plt.subplots(figsize=(4, 4))
    for geom, colour in ((room.area, "#ddd"), (room.blocked, "#f99"), (room.hearth_rect, "#555")):
        for g in getattr(geom, "geoms", [geom]):
            ax.fill(*g.exterior.xy, color=colour)
    for item in room.items:
        if item["wall"] != "small":
            ax.fill(*item["rect"].exterior.xy, color="#6a4" if item["solid"] else "#9cf", alpha=0.8)
            ax.text(item["pos"].x, item["pos"].y, item["name"], fontsize=6, ha="center")
    ax.plot(room.door_point.x, room.door_point.y, "r^")
    ax.set_aspect("equal")
    fig.savefig(f"/tmp/int/plan_{index}.png", dpi=90)
    plt.close(fig)


def _godot_point(v):
    return [round(v.x, 3), round(v.z, 3), round(-v.y, 3)]


def _contact_shadows(room, name):
    verts, faces, uvs = [], [], []
    for item in room.items:
        placed = item.get("placed")
        if placed is None or item["wall"] in ("small", "hang") or item["pos"].z > 0.05:
            continue
        hull, _, _ = _shape(placed)
        minx, miny, maxx, maxy = hull.bounds
        pad = SHADOW_PAD + SHADOW_SPREAD * max(maxx - minx, maxy - miny)
        area = rect(minx - pad, miny - pad, maxx + pad, maxy + pad).intersection(room.area)
        if area.is_empty:
            continue
        x0, y0, x1, y1 = rect(minx - pad, miny - pad, maxx + pad, maxy + pad).bounds
        ax0, ay0, ax1, ay1 = area.bounds
        base = len(verts)
        for x, y in ((ax0, ay0), (ax1, ay0), (ax1, ay1), (ax0, ay1)):
            verts.append((x, y, SHADOW_LIFT))
            uvs.append(((x - x0) / (x1 - x0), (y - y0) / (y1 - y0)))
        faces.append((base, base + 1, base + 2, base + 3))
    if not faces:
        return None
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    uv = mesh.uv_layers.new(name="UVMap")
    for poly_ in mesh.polygons:
        for li in poly_.loop_indices:
            uv.data[li].uv = uvs[mesh.loops[li].vertex_index]
    material = bpy.data.materials.get(SHADOW_MATERIAL) or bpy.data.materials.new(SHADOW_MATERIAL)
    mesh.materials.append(material)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _export(objs, name, shadows=None, dressing=None):
    obj = _join(objs, name)
    obj.data.materials.clear()
    obj.data.materials.append(kit._mats["interior"])
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    if shadows is not None:
        shadows.select_set(True)
    if dressing is not None:
        dressing.name = f"{name}_dressing"
        dressing.select_set(True)
        tris += sum(len(p.vertices) - 2 for p in dressing.data.polygons)
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / f"{name}.gltf"),
        export_format="GLTF_SEPARATE",
        export_texture_dir="textures",
        use_selection=True,
        export_apply=True,
        export_vertex_color="NONE",
        export_image_format="AUTO",
    )
    print(f"{name}.gltf: {tris} triangles{'' if tris <= INTERIOR_BUDGET else '  OVER BUDGET'}")
    bpy.data.objects.remove(obj)
    if shadows is not None:
        bpy.data.objects.remove(shadows)
    if dressing is not None:
        bpy.data.objects.remove(dressing)
    return tris


def assign_themes(houses):
    rnd = random.Random(237)
    order = list(range(len(houses)))
    model_of = lambda h: MODELS[h["type"]][int(h["variant"]) % len(MODELS[h["type"]])]
    ruined = [i for i in order if model_of(houses[i]).get("height", 99) and HOUSE_RUINED(houses[i])]
    themes = {i: "abandoned" for i in ruined}
    candidates = [i for i in order if i not in themes]
    roles = {}
    for role in ROLE_THEMES:
        best = max(candidates, key=lambda i: min([math.dist((houses[i]["x"], houses[i]["z"]), (houses[j]["x"], houses[j]["z"])) for j in roles.values()] or [rnd.random()]) + rnd.uniform(0, 4))
        roles[role] = best
        candidates.remove(best)
        themes[best] = role
    area = lambda i: (model_of(houses[i])["w"] - 2 * WALL_T) * houses[i].get("sx", 1.0) * (model_of(houses[i])["d"] - 2 * WALL_T) * houses[i].get("sz", 1.0)
    large = sorted((i for i in candidates if area(i) > LARGE_ROOM), key=area, reverse=True)
    for k, i in enumerate(large):
        themes[i] = LARGE_THEMES[k % len(LARGE_THEMES)]
    candidates = [i for i in candidates if i not in themes]
    shops = [i for i in candidates if model_of(houses[i]).get("shop")]
    pool = []
    for i in shops:
        themes[i] = SHOP_THEMES[(len(pool) + 1) % len(SHOP_THEMES)]
        pool.append(i)
    rest = [i for i in candidates if i not in themes]
    rnd.shuffle(rest)
    cycle = TOWN_THEMES[:]
    for k, i in enumerate(rest):
        if k % len(cycle) == 0:
            rnd.shuffle(cycle)
        themes[i] = cycle[k % len(cycle)]
    return themes, roles


def HOUSE_RUINED(house):
    return house["type"] == "s" and int(house["variant"]) % 3 == 2


def main(only=None):
    layout = json.loads(LAYOUT_PATH.read_text())
    houses = layout["houses"]
    themes, roles = assign_themes(houses)
    lib, tiles = build_library()
    kit.PALETTE["interior"] = ((1.0, 1.0, 1.0), 0.85, 0.0, "interior_atlas", 1.0)
    kit.materials()
    manifest = []
    for old in [*out_dir.glob("int_house_*.gltf"), *out_dir.glob("int_house_*.bin")]:
        if only is None:
            old.unlink()
    for index, house in enumerate(houses):
        theme = themes[index]
        if only is not None and index not in only:
            continue
        room, objs, light = furnish(index, house, theme, lib, tiles)
        name = f"int_house_{index}"
        tris = _export(objs, name, _contact_shadows(room, f"{name}_shadows"), room.dressing) if objs else 0
        furniture = []
        spots = []
        for item in room.items:
            if item["solid"]:
                minx, miny, maxx, maxy = item["rect"].bounds
                h = item["h"]
                furniture.append([round((minx + maxx) / 2, 3), round(h / 2, 3), round(-(miny + maxy) / 2, 3), round(maxx - minx, 3), round(h, 3), round(maxy - miny, 3)])
            if item["name"] in SEARCHABLE:
                spots.append({"kind": item["name"], "at": _godot_point(item["pos"] + Vector((0, 0, item["h"] / 2)))})
        manifest.append({
            "house": index,
            "theme": theme,
            "occupant": THEMES[theme]["label"],
            "role": next((ROLE_IDS[r] for r, i in roles.items() if i == index), ""),
            "model": f"res://assets/{name}.gltf" if objs else "",
            "triangles": tris,
            "furniture": furniture,
            "search_spots": spots,
            "light": _godot_point(light),
            "hearth": _godot_point(Vector((room.hearth[0], room.hearth[1] + room.hearth[3] + 0.25, 0.45))),
            "fire": _godot_point(Vector((room.hearth[0], room.hearth[1] - room.hearth[3] + 0.32, 0.14))),
            "items": sorted(i["name"] for i in room.items),
        })
    if only is None:
        MANIFEST.write_text(json.dumps(manifest, indent=1) + "\n")
        for index, house in enumerate(houses):
            role = next((ROLE_IDS[r] for r, i in roles.items() if i == index), None)
            if role:
                house["occupant"] = role
            else:
                house.pop("occupant", None)
        LAYOUT_PATH.write_text(json.dumps(layout, indent=1) + "\n")
    return manifest


if __name__ == "__main__":
    only = None
    if "--only" in sys.argv:
        only = {int(v) for v in sys.argv[sys.argv.index("--only") + 1].split(",")}
    main(only)
