import json
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import shapely  # noqa: E402
import kit  # noqa: E402
from buildings import PITCH, Builder, Facade, X, Y, Z, finish_building, out_dir  # noqa: E402
from kit import export, grime, join_all, lathe, rock, segment  # noqa: E402
from mathutils import Vector, noise  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402
from shapely.geometry import LineString, Point, Polygon  # noqa: E402
from shapely.ops import unary_union  # noqa: E402

LAYOUT = json.loads((Path(__file__).resolve().parents[2] / "game" / "district" / "village_layout.json").read_text())
CLIFF_BUDGET = 14000
RIVER_BUDGET = 9000
RUINS_BUDGET = 8000
SKYLINE_BUDGET = 24000
GROUND_BUDGET = 16000
GARDEN_WALL_BUDGET = 600
CLIFF_TOP = 13.0
WATER_Y = -1.0
WALL_HEIGHT = 8.0
TERRAIN_BUDGET = 14000
FAR_BANK_X = 47.0
CHUNK = 20.0
TUNNEL_HALF = 1.3
MINE_HALF = 1.6
WALL_ROCK_DEPTH = 1.3 / 1.15
MINE_ROCK_DEPTH = 1.65 / 1.35
TUNNELS_BUDGET = 12500
MINE_BUDGET = 9000
GARDEN_WALL_MODULE = 2.0
GARDEN_WALL_PATTERN = [0, 0, 3, 0, 2, 0, 0, 1, 0, 4, 4, 0, 3]
GARDEN_WALL_VARIANTS = 5
MODELS = Path(__file__).resolve().parents[2] / "game" / "district" / "house_models.json"
AO_RAYS = 14
CONTACT_INSET = -0.04
CONTACT_WIDTH = 0.85
CONTACT_DARK = 0.2
CONTACT_LIFT = 0.02
CONTACT_GROUND = 0.97
STREET_PROPS = Path(__file__).resolve().parents[2] / "game" / "district" / "street_props.json"
AO_DISTANCE = 1.4
AO_STRENGTH = 0.6
CHUNKS = Path(__file__).resolve().parents[2] / "game" / "district" / "village_chunks.json"
LAYERS = json.loads((Path(__file__).resolve().parents[2] / "game" / "district" / "village_layers.json").read_text())
LAYERS_MATERIAL = "village_layers"


def g2b(x, z, y=0.0):
    return Vector((x, -z, y))


def _wall_caps(b, rnd, x0, x1, top, t):
    x = x0 - 0.02
    while x < x1 - 0.05:
        n = min(rnd.uniform(0.36, 0.62), x1 + 0.02 - x)
        h = rnd.uniform(0.1, 0.2)
        w = t + rnd.uniform(0.04, 0.14)
        y = rnd.uniform(-0.03, 0.03)
        b.box((x + n / 2, y, top + h / 2 - 0.03), (n - 0.015, w, h), "stone", jitter=0.03)
        x += n


def _wall_footing(b, rnd, x0, x1, t):
    x = x0
    while x < x1 - 0.05:
        n = min(rnd.uniform(0.6, 1.1), x1 - x)
        h = rnd.uniform(0.18, 0.38)
        for side in (-1, 1):
            d = rnd.uniform(0.03, 0.09)
            b.box((x + n / 2, side * (t / 2 + d / 2 - 0.04), h / 2 - 0.05), (n - 0.01, d + 0.08, h), "stone", jitter=0.025)
        x += n


def _wall_rubble(b, rnd, x0, x1, t, count):
    for _ in range(count):
        r = rnd.uniform(0.1, 0.22)
        side = rnd.choice((-1, 1))
        b.box((rnd.uniform(x0, x1), side * (t / 2 + rnd.uniform(0.1, 0.45)), r * 0.35), (r * 1.3, r, r * 0.8), "stone", jitter=0.04)


def garden_wall(variant):
    kit.reset(seed=300 + variant)
    rnd = random.Random(300 + variant)
    b = Builder(rnd)
    length, h, t = GARDEN_WALL_MODULE, 2.05, 0.45
    half = length / 2
    if variant == 3:
        dip = (-0.45, 0.35)
        low = h - rnd.uniform(0.45, 0.6)
        b.box(((-half + dip[0]) / 2, 0, h / 2), (dip[0] + half, t, h), "stone")
        b.box(((dip[1] + half) / 2, 0, h / 2), (half - dip[1], t, h), "stone")
        b.box(((dip[0] + dip[1]) / 2, 0, low / 2), (dip[1] - dip[0], t, low), "stone")
        _wall_caps(b, rnd, -half, dip[0], h, t)
        _wall_caps(b, rnd, dip[1], half, h, t)
        for k in range(5):
            x = dip[0] + (k + 0.5) * (dip[1] - dip[0]) / 5
            r = rnd.uniform(0.12, 0.2)
            b.box((x, rnd.uniform(-0.08, 0.08), low + r * 0.4), (r * 1.4, t * rnd.uniform(0.5, 0.9), r), "stone", jitter=0.05)
        _wall_rubble(b, rnd, dip[0] - 0.2, dip[1] + 0.2, t, 6)
    elif variant == 4:
        b.box((0, 0, (h + 0.3) / 2), (length, t, h + 0.3), "stone")
        coping = Builder(rnd)
        for side in (-1, 1):
            b.beam((-half - 0.03, side * 0.02, h + 0.32), (half + 0.03, side * 0.02, h + 0.32), Vector((0, side * 0.6, 0.8)), (t + 0.22) / 1.6, 0.06, "tiles", jitter=0.004)
        b.box((0, 0, h + 0.4), (length + 0.06, 0.1, 0.08), "tiles", jitter=0.004)
        del coping
    else:
        b.box((0, 0, h / 2), (length, t, h), "stone")
        _wall_caps(b, rnd, -half, half, h, t)
    _wall_footing(b, rnd, -half, half, t)
    if variant == 1:
        f = Facade((-half, t / 2, 0), X, Y)
        b.box(f.at(1.0, 0.95, 0.02), (1.0, 0.06, 1.9), "wood_dark", jitter=0.004)
        for s_ in (0.45, 1.55):
            b.box(f.at(s_, 1.0, 0.06), (0.14, 0.14, 2.0), "timber", jitter=0.006)
        b.box(f.at(1.0, 2.0, 0.06), (1.3, 0.16, 0.16), "timber", jitter=0.006)
        b.box(Vector((0, -t / 2 - 0.03, 0.95)), (1.0, 0.06, 1.9), "wood_dark", jitter=0.004)
    if variant == 2:
        for side in (-1, 1):
            b.box((rnd.uniform(-0.3, 0.3), side * (t / 2 + 0.17), 0.85), (0.5, 0.36, 1.7), "stone", jitter=0.02)
            b.box((0, side * (t / 2 + 0.1), 1.8), (0.56, 0.22, 0.5), "stone", jitter=0.03)
    b.build(f"env_garden_wall_{variant}")
    finish_building(f"env_garden_wall_{variant}", f"env_garden_wall_{variant}.gltf", GARDEN_WALL_BUDGET, height=1.2)


def well():
    kit.reset(seed=950)
    rnd = random.Random(950)
    b = Builder(rnd)
    ring = lathe("well_ring", [(0.0, 0.0), (0.95, 0.0), (0.95, 0.85), (0.98, 0.92), (0.7, 0.92), (0.7, 0.3), (0.0, 0.3)], "stone", segments=20, smooth=False)
    del ring["uv_done"]
    b.box((0, 0, 0.31), (1.3, 1.3, 0.02), "water")
    for sx in (-1, 1):
        b.beam((sx * 0.85, 0, 0.6), (sx * 0.8, 0, 2.7), Y, 0.16, 0.16, "timber", jitter=0.01)
    b.beam((-1.0, 0, 2.2), (1.0, 0, 2.2), Y, 0.12, 0.12, "timber", jitter=0.01)
    b.beam((-1.15, 0, 2.66), (1.15, 0, 2.66), Y, 0.1, 0.1, "timber", jitter=0.01)
    for sy in (-1, 1):
        b.obox((0, sy * 0.42, 2.45), X, Vector((0, sy * 0.7, -0.45)), Vector((0, sy * 0.45, 0.7)), (1.25, 0.5, 0.03), "wood_dark", jitter=0.01)
    segment((0, 0, 2.15), (0, 0, 1.55), 0.012, "rope", verts=4)
    bucket = bpy.data.objects.new("bucket", _load(out_dir / "street_bucket.gltf").copy())
    bpy.context.collection.objects.link(bucket)
    bucket.location = (0, 0, 1.0)
    bucket["uv_done"] = True
    b.build("prop_well")
    finish_building("prop_well", "prop_well.gltf", 2600, height=0.6)


def mine_portal(b, rnd, portal):
    c = g2b(portal.x, portal.y)
    w, h, depth = 3.2, 3.2, 4.0
    for k in range(3):
        y = 0.4 + k * 1.6
        for sx in (-1, 1):
            b.beam(c + Vector((sx * w / 2, y, 0)), c + Vector((sx * (w / 2 - 0.15), y, h + 0.1)), Y, 0.28, 0.28, "timber", jitter=0.02)
        b.beam(c + Vector((-w / 2 - 0.2, y, h + 0.15)), c + Vector((w / 2 + 0.2, y, h + 0.15)), Y, 0.32, 0.32, "timber", jitter=0.02)
    for sx in (-1, 1):
        b.beam(c + Vector((sx * (w / 2 + 1.0), 0.2, 0)), c + Vector((sx * w / 2, 0.4, h * 0.7)), Y, 0.22, 0.22, "timber", jitter=0.02)
    b.obox(c + Vector((0, 0.2, h + 0.7)), X, Z, Y, (1.1, 0.35, 0.04), "wood_dark", jitter=0.01)
    for sx in (-0.55, 0.55):
        b.beam(c + Vector((sx, 0.2, 0.05)), c + Vector((sx, -6.0, 0.05)), Z, 0.08, 0.08, "iron")
    for k in range(7):
        y = -0.1 - k * 0.85
        b.box(c + Vector((0, y, 0.02)), (1.6, 0.18, 0.08), "wood_dark", jitter=0.01)


def headframe(b, base):
    head = 14.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.beam(base + Vector((sx * 3.0, sy * 3.0, 0)), base + Vector((sx * 1.0, sy * 1.0, head)), Vector((sx, -sy, 0)), 0.4, 0.4, "timber")
    for z in (4, 8, 12):
        k = 1.0 + 2.0 * (1 - z / head)
        for sx, sy, ex, ey in ((-1, -1, 1, -1), (1, -1, 1, 1), (1, 1, -1, 1), (-1, 1, -1, -1)):
            b.beam(base + Vector((sx * k, sy * k, z)), base + Vector((ex * k, ey * k, z)), Z, 0.25, 0.25, "timber")
    b.beam(base + Vector((0, 7, 0)), base + Vector((0, 0.5, head - 1)), X, 0.35, 0.35, "timber")
    wheel = lathe("wheel", [(2.0, -0.12), (2.25, -0.12), (2.25, 0.12), (2.0, 0.12), (2.0, -0.12)], "iron", segments=16, smooth=False, caps=False)
    wheel.rotation_euler = (math.pi / 2, 0, 0)
    wheel.location = base + Vector((0, 0, head + 0.8))
    for i in range(4):
        a = math.tau * i / 8
        d = Vector((math.cos(a), 0, math.sin(a))) * 2.1
        segment(base + Vector((0, 0, head + 0.8)) - d, base + Vector((0, 0, head + 0.8)) + d, 0.06, "iron", verts=4)


def ruins():
    kit.reset(seed=600)
    rnd = random.Random(600)
    b = Builder(rnd)
    x0 = LAYOUT["ruins_x"]
    z = -32.0
    while z < 40.0:
        r = rnd.uniform(1.2, 2.2)
        rock(g2b(x0 - r * 0.6 + rnd.uniform(-0.3, 0.3), z, rnd.uniform(0.2, 0.8)), r, rnd.choice(("stone", "stone", "rock")), subdiv=1, squash=rnd.uniform(0.55, 0.85), jitter=0.3)
        if rnd.random() < 0.6:
            p0 = g2b(x0 - rnd.uniform(0.5, 2.0), z + rnd.uniform(-1, 1), rnd.uniform(0.6, 1.4))
            p1 = p0 + Vector((rnd.uniform(-2.5, -0.5), rnd.uniform(-1.5, 1.5), rnd.uniform(0.8, 2.2)))
            b.beam(p0, p1, Vector((0, 1, 0)), 0.2, 0.2, "charred", jitter=0.03)
        z += rnd.uniform(1.6, 2.6)
    for k in range(9):
        cx = x0 - rnd.uniform(5.0, 12.0)
        cz = -26.0 + k * 7.5 + rnd.uniform(-1.5, 1.5)
        shell(b, rnd, cx, cz)
    by = 6.0
    for k in range(5):
        p0 = g2b(x0 + 1.4, by - 2.2 + k * 1.1, 0.1)
        b.beam(p0, p0 + Vector((-0.8, rnd.uniform(-0.3, 0.3), 1.7)), Y, 0.18, 0.18, "timber", jitter=0.03)
    for z in (0.6, 1.3):
        b.beam(g2b(x0 + 1.2, by - 2.6, z), g2b(x0 + 1.2, by + 2.6, z + rnd.uniform(-0.1, 0.1)), X, 0.25, 0.06, "wood_dark", jitter=0.02)
    wheel_obj = lathe("wheel", [(0.48, -0.05), (0.55, -0.05), (0.55, 0.05), (0.48, 0.05), (0.48, -0.05)], "wood_dark", segments=12, smooth=False, caps=False)
    wheel_obj.rotation_euler = (0.3, math.pi / 2, 0.4)
    wheel_obj.location = g2b(x0 + 0.9, by + 1.8, 0.5)
    b.build("env_ruins")
    finish_building("env_ruins", "env_ruins.gltf", RUINS_BUDGET, ground_dark=0.6, height=3.0)


def shell(b, rnd, cx, cz):
    w, d = rnd.uniform(5, 7), rnd.uniform(6, 8)
    rot = rnd.uniform(-0.3, 0.3)
    c, s = math.cos(rot), math.sin(rot)
    u, v = Vector((c, s, 0)), Vector((-s, c, 0))
    base = g2b(cx, cz)
    for side, length, off, axis, n in ((1, w, d / 2, u, v), (-1, w, -d / 2, u, v), (1, d, w / 2, v, u), (-1, d, -w / 2, v, u)):
        segs = 3
        for k in range(segs):
            h = rnd.uniform(0.8, 5.0) if rnd.random() < 0.8 else 0.0
            if h <= 0:
                continue
            centre = base + n * off + axis * ((k + 0.5) / segs - 0.5) * length + Z * (h / 2)
            b.obox(centre, axis, Z, n, (length / segs / 2 + 0.02, h / 2, 0.22), "stone", jitter=0.06)
    for k in range(3):
        p0 = base + u * rnd.uniform(-w / 2, w / 2) + v * rnd.uniform(-d / 2, d / 2) + Z * 0.2
        b.beam(p0, p0 + Vector((rnd.uniform(-2, 2), rnd.uniform(-2, 2), rnd.uniform(1.0, 3.0))), Z.cross(u), 0.22, 0.22, "charred", jitter=0.04)


def _cliff_z(pts, x):
    for (xa, za), (xb, zb) in zip(pts, pts[1:]):
        if xa <= x <= xb:
            return za + (zb - za) * (x - xa) / (xb - xa)
    return pts[0][1] if x < pts[0][0] else pts[-1][1]


CLIFF_WEST = [(-270.0, 40.0), (-200.0, 18.0), (-140.0, 2.0), (-100.0, -12.0), (-66.0, -22.0)]
CLIFF_EAST = [(64.0, -27.0), (100.0, -34.0), (150.0, -46.0), (215.0, -58.0), (300.0, -72.0)]
CLIFF_FACE = [
    (0.0, -0.6), (0.25, 0.6), (0.45, 1.5), (0.8, 2.3), (0.7, 3.0), (1.1, 3.7), (1.2, 4.4), (1.6, 5.1), (1.5, 5.8),
    (2.0, 6.5), (2.1, 7.2), (2.6, 7.9), (2.5, 8.6), (3.1, 9.3), (3.4, 10.0), (3.9, 10.7), (4.4, 11.4), (5.1, 12.0),
    (6.0, 12.5), (6.9, 12.85), (7.6, CLIFF_TOP + 0.05),
]
CLIFF_PLATEAU = [(12.0, CLIFF_TOP + 0.15), (24.0, CLIFF_TOP + 0.4), (40.0, CLIFF_TOP + 0.7), (60.0, CLIFF_TOP + 1.0)]
CLIFF_STEP_NEAR = 1.1
CLIFF_STEP_FAR = 5.0
CLIFF_NEAR = (-56.0, 60.0)
CANAL_NORTH = -37.0
CANAL_SOUTH = 260.0
CULVERT_Z = -28.4
CULVERT_SPRING = 0.4
FAR_BANK_Y = 0.5
FAR_PLATE_X = 66.0
EAST_WALL_END = 112.0
HOUSE_RATIOS = {"bank": 0.18, "far": 0.07}


def _cliff_line():
    return CLIFF_WEST + [tuple(p) for p in LAYOUT["cliff"]] + CLIFF_EAST


def _cliff_points():
    line = LineString(_cliff_line())
    pts, s = [], 0.0
    while s < line.length:
        p = line.interpolate(s)
        pts.append(p)
        s += CLIFF_STEP_NEAR if CLIFF_NEAR[0] < p.x < CLIFF_NEAR[1] else CLIFF_STEP_FAR
    pts.append(line.interpolate(line.length))
    return pts


def _rock_offset(x, z, up):
    bulge = noise.fractal(Vector((x * 0.06, z * 0.06, up * 0.08)), 0.9, 2.0, 3) * 2.0
    grain = noise.noise(Vector((x * 0.35, z * 0.35, up * 0.35))) * 0.35
    band = (up * 0.42 + x * 0.06 + noise.noise(Vector((x * 0.04, 1.7, 3.1))) * 1.8) % 1.0
    fissure = max(0.0, 1.0 - abs(noise.noise(Vector((x * 0.2, up * 0.03, 5.0)))) * 7.0)
    off = bulge + grain + 1.1 * band - 1.2 * fissure - 1.3
    if up < 1.0:
        return max(-0.6, min(0.12, off * 0.3))
    if up < 3.0:
        return min(0.2, off)
    return min(0.25 + max(0.0, up - 8.0) * 0.1, off)


def _rock_top(x, up):
    if up < CLIFF_TOP - 1.5:
        return 0.0
    return noise.fractal(Vector((x * 0.08, 9.0, 0.0)), 0.8, 2.0, 3) * 1.6 * (up - CLIFF_TOP + 1.5) / 1.5


def cliff():
    kit.reset(seed=400)
    rnd = random.Random(400)
    b = Builder(rnd)
    pts = _cliff_points()
    rows = CLIFF_FACE + CLIFF_PLATEAU
    face_rows = len(CLIFF_FACE)
    portal = Vector(LAYOUT["mine_portal"])
    verts, shade = [], []
    for p in pts:
        near_portal = math.hypot(p.x - portal.x, p.y - portal.y)
        for j, (back, up) in enumerate(rows):
            if j < face_rows:
                off = _rock_offset(p.x, p.y, up)
                if near_portal < 6.0:
                    off = -0.6 if back < 3.0 else min(off, 0.0)
                y = up + (rnd.uniform(-0.2, 0.2) if 0 < up < CLIFF_TOP else 0.0) + _rock_top(p.x, up)
                z = p.y - back + off
                shade.append(max(0.35, min(1.05, 0.85 + 0.28 * off)))
            else:
                y, z = up, p.y - back
                shade.append(1.0)
            verts.append(g2b(p.x, z, y))
    m = len(rows)
    faces, mats = [], []
    cut = LAYOUT["mine"]["cut"]
    canal = (LAYOUT["river_x"] - 1.0, FAR_BANK_X + 1.0)
    for i in range(len(pts) - 1):
        for j in range(m - 1):
            a = i * m + j
            quad = (a, a + m, a + m + 1, a + 1)
            cx = sum(verts[q].x for q in quad) / 4
            cz = sum(verts[q].z for q in quad) / 4
            if cut[0] - 0.6 < cx < cut[1] + 0.6 and cz < 4.2:
                continue
            if canal[0] < cx < canal[1] and cz < CULVERT_SPRING + (FAR_BANK_X - LAYOUT["river_x"]) / 2 + 1.0:
                continue
            faces.append(quad)
            mats.append("cliff" if j < face_rows - 1 else "meadow")
    edges = [CLIFF_NEAR[0], -25.0, 5.0, 35.0, CLIFF_NEAR[1]]
    chunk_of = lambda x: next((k for k in range(len(edges) - 1) if edges[k] <= x < edges[k + 1]), None)
    portal_chunk = chunk_of(portal.x)
    builders = {k: (b if k == portal_chunk else Builder(rnd)) for k in [*range(len(edges) - 1), None]}
    for mat in ("cliff", "meadow"):
        for k, target in builders.items():
            target.poly(verts, [f for f, m in zip(faces, mats) if m == mat and chunk_of(verts[f[0]].x) == k], mat)
    lookup = {(round(v.x, 2), round(v.y, 2), round(v.z, 2)): s for v, s in zip(verts, shade)}
    rocks = {}
    for p in pts[::3]:
        if math.hypot(p.x - portal.x, p.y - portal.y) < 6.0 or canal[0] - 2 < p.x < canal[1] + 2:
            continue
        obj = rock(g2b(p.x + rnd.uniform(-0.6, 0.6), p.y + rnd.uniform(-0.6, 0.1), 0.1), rnd.uniform(0.5, 1.1), "cliff", subdiv=1, squash=0.6)
        rocks.setdefault(chunk_of(p.x), []).append(obj)
    mine_portal(b, rnd, portal)
    headframe(b, g2b(portal.x + 3.0, portal.y - 12.0, CLIFF_TOP))
    placed = {o for group in rocks.values() for o in group}
    rocks.setdefault(portal_chunk, []).extend(o for o in bpy.context.scene.objects if o.type == "MESH" and o not in placed)
    for k, target in builders.items():
        name = "env_cliff_far" if k is None else f"env_cliff_{k}"
        obj = join_all(name, [target.build(name), *rocks.get(k, [])])
        grime(obj, ground_dark=0.5, noise=0.12, height=6.0)
        layer = obj.data.color_attributes.active_color
        for poly_ in obj.data.polygons:
            for li in poly_.loop_indices:
                co = obj.data.vertices[obj.data.loops[li].vertex_index].co
                shade_k = lookup.get((round(co.x, 2), round(co.y, 2), round(co.z, 2)), 1.0)
                c = layer.data[li].color
                layer.data[li].color = (c[0] * shade_k, c[1] * shade_k, c[2] * shade_k, c[3])
    export(out_dir, "env_cliff.gltf", CLIFF_BUDGET)


def _facing_poly(b, pts, want, mat):
    n = (pts[1] - pts[0]).cross(pts[2] - pts[0])
    b.poly(pts if n.dot(want) >= 0 else list(reversed(pts)), [tuple(range(len(pts)))], mat)


def _arch_wall(b, x0, x1, z, y0, y1, centre, radius, spring, thickness, mat, vault=0.0):
    outline = Polygon([(x0, y0), (x1, y0), (x1, y1), (x0, y1)])
    opening = Point(centre, spring).buffer(radius, quad_segs=8).union(Polygon([(centre - radius, y0 - 1), (centre + radius, y0 - 1), (centre + radius, spring), (centre - radius, spring)]))
    face = outline.difference(opening)
    tris = [t for t in shapely.constrained_delaunay_triangles(face).geoms if t.representative_point().within(face.buffer(1e-6))]
    for side, zz in ((1, z + thickness / 2), (-1, z - thickness / 2)):
        for t in tris:
            _facing_poly(b, [g2b(px, zz, py) for px, py in list(t.exterior.coords)[:3]], Vector((0, -side, 0)), mat)
    steps = 12
    depth = thickness + vault
    for k in range(steps):
        a0, a1 = math.pi * k / steps, math.pi * (k + 1) / steps
        p0 = (centre + math.cos(a0) * radius, spring + math.sin(a0) * radius)
        p1 = (centre + math.cos(a1) * radius, spring + math.sin(a1) * radius)
        zf, zb = z + thickness / 2, z - thickness / 2 - vault
        inward = -Vector((math.cos((a0 + a1) / 2), 0, math.sin((a0 + a1) / 2)))
        _facing_poly(b, [g2b(p0[0], zf, p0[1]), g2b(p1[0], zf, p1[1]), g2b(p1[0], zb, p1[1]), g2b(p0[0], zb, p0[1])], inward, mat)
        mid = (a0 + a1) / 2
        c = g2b(centre + math.cos(mid) * (radius + 0.3), z + thickness / 2 + 0.12, spring + math.sin(mid) * (radius + 0.3))
        tangent = Vector((-math.sin(mid), 0, math.cos(mid)))
        b.obox(c, tangent, Vector((math.cos(mid), 0, math.sin(mid))), Y, (radius * math.pi / steps / 2 - 0.04, 0.34, 0.14), "stone", jitter=0.02)
    return depth


def _boat(b, rnd, x, z, yaw, length):
    u = Vector((math.sin(yaw), -math.cos(yaw), 0))
    v = Vector((math.cos(yaw), math.sin(yaw), 0))
    base = g2b(x, z, WATER_Y)
    sections = 7
    width = length * 0.17
    verts = []
    for k in range(sections + 1):
        t = k / sections
        w = width * max(0.04, math.sin(math.pi * t) ** 0.7)
        sheer = 0.55 + 0.25 * abs(2 * t - 1) ** 2
        along = (t - 0.5) * length
        for s, h in ((-1.0, sheer), (-0.75, 0.0), (0.0, -0.35), (0.75, 0.0), (1.0, sheer)):
            verts.append(base + u * along + v * (s * w) + Z * h)
    faces = []
    for k in range(sections):
        for s in range(4):
            a = k * 5 + s
            faces.append((a, a + 5, a + 6, a + 1))
    b.poly(verts, faces, "wood_dark")
    b.poly(verts, [tuple(reversed(f)) for f in faces], "wood_dark")
    for t in (0.3, 0.55, 0.78):
        c = base + u * ((t - 0.5) * length) + Z * 0.32
        b.obox(c, v, u, Z, (width * math.sin(math.pi * t) ** 0.7 * 0.95, 0.12, 0.03), "wood", jitter=0.01)
    b.obox(base + Z * 0.05, u, v, Z, (length * 0.36, width * 0.6, 0.02), "wood", jitter=0.01)


def river():
    kit.reset(seed=500)
    rnd = random.Random(500)
    b = Builder(rnd)
    rx, bz = LAYOUT["river_x"], LAYOUT["bridge_z"]
    wall_z = LAYOUT["wall_z"] + 0.5
    near_face = rx + 0.8
    z0, z1 = CULVERT_Z, CANAL_SOUTH
    mid = (z0 + z1) / 2
    b.poly([g2b(near_face, CANAL_NORTH, WATER_Y), g2b(FAR_BANK_X, CANAL_NORTH, WATER_Y), g2b(FAR_BANK_X, z1, WATER_Y), g2b(near_face, z1, WATER_Y)], [(3, 2, 1, 0)], "canal")
    b.box(g2b(rx + 0.4, mid, (WATER_Y - 1.4) / 2), (0.8, z1 - z0, 1.4 - WATER_Y), "stone")
    b.box(g2b(FAR_BANK_X + 0.4, mid, (WATER_Y - 1.4 + FAR_BANK_Y) / 2), (0.8, z1 - z0, FAR_BANK_Y + 1.4 - WATER_Y), "stone")
    z = z0 + 0.6
    while z < 60.0:
        for x, top in ((rx + 0.45, 0.0), (FAR_BANK_X + 0.45, FAR_BANK_Y)):
            length = rnd.uniform(0.9, 1.4)
            b.box(g2b(x, z + length / 2, top + 0.08), (0.95, length - 0.04, 0.16), "stone", jitter=0.015)
        z += length
    for x, top in ((rx + 0.45, 0.0), (FAR_BANK_X + 0.45, FAR_BANK_Y)):
        b.box(g2b(x, (60.0 + z1) / 2, top + 0.08), (0.95, z1 - 60.0, 0.16), "stone")
        zz = z0 + 4.0
        while zz < 40.0:
            if abs(zz - bz) > 3.5 and abs(zz - wall_z) > 2.0:
                sx = 0.3 if x < FAR_BANK_X else -0.3
                segment(g2b(x + sx, zz, top + 0.1), g2b(x + sx, zz, top + 0.75), 0.17, "stone", verts=8)
                ring = g2b(x + (0.42 if x < FAR_BANK_X else -0.42), zz, top - 0.45)
                b.obox(ring, Y, Z, X, (0.12, 0.12, 0.02), "iron")
            zz += rnd.uniform(6.0, 9.0)
    b.box(g2b((FAR_BANK_X + FAR_PLATE_X) / 2 + 0.4, (CULVERT_Z - 2.5 + wall_z + 0.6) / 2, FAR_BANK_Y / 2), (FAR_PLATE_X - FAR_BANK_X, wall_z + 0.6 - CULVERT_Z + 2.5, FAR_BANK_Y), "cobble")
    centre = (near_face + FAR_BANK_X) / 2
    radius = (FAR_BANK_X - near_face) / 2
    _arch_wall(b, rx - 1.5, FAR_BANK_X + 2.5, CULVERT_Z, WATER_Y - 0.5, CULVERT_SPRING + radius + 2.2, centre, radius, CULVERT_SPRING, 1.2, "stone", vault=7.0)
    back = CULVERT_Z - 0.6 - 7.0
    b.box(g2b(centre, back - 0.3, (WATER_Y + CULVERT_SPRING + radius) / 2), (radius * 2 + 0.2, 0.6, CULVERT_SPRING + radius - WATER_Y + 0.4), "coal")
    for sx in (-1, 1):
        b.box(g2b(centre + sx * (radius + 0.4), (CULVERT_Z + back) / 2, (WATER_Y - 0.5 + CULVERT_SPRING) / 2), (0.8, CULVERT_Z - back + 1.2, CULVERT_SPRING - WATER_Y + 0.5), "stone")
    _arch_wall(b, rx, FAR_BANK_X + 0.8, wall_z, WATER_Y - 0.5, WALL_HEIGHT, centre, radius - 1.2, CULVERT_SPRING + 1.4, 1.2, "stone")
    gate_r = radius - 1.2
    k = -gate_r + 0.5
    while k < gate_r:
        top = CULVERT_SPRING + 1.4 + math.sqrt(max(0.0, gate_r * gate_r - k * k))
        b.box(g2b(centre + k, wall_z, (WATER_Y - 0.3 + top) / 2 + 0.6), (0.09, 0.09, top - WATER_Y - 0.9), "iron")
        k += 0.55
    for y in (WATER_Y + 1.2, CULVERT_SPRING + 2.4, CULVERT_SPRING + 4.4):
        half = math.sqrt(max(0.0, gate_r * gate_r - max(0.0, y - CULVERT_SPRING - 1.4) ** 2))
        b.box(g2b(centre, wall_z, y), (half * 2, 0.08, 0.1), "iron")
    x = FAR_BANK_X + 0.8
    while x < EAST_WALL_END:
        seg = min(6.25, EAST_WALL_END - x)
        b.box(g2b(x + seg / 2, wall_z, (FAR_BANK_Y + WALL_HEIGHT) / 2), (seg, 1.0, WALL_HEIGHT - FAR_BANK_Y), "stone", jitter=0.03)
        b.box(g2b(x + 0.4, wall_z - 0.7, (FAR_BANK_Y + WALL_HEIGHT - 1.0) / 2), (0.9, 0.6, WALL_HEIGHT - 1.0 - FAR_BANK_Y), "stone", jitter=0.03)
        c = x + 0.6
        while c < x + seg - 0.4:
            b.box(g2b(c, wall_z, WALL_HEIGHT + 0.45), (0.8, 1.0, 0.9), "stone", jitter=0.03)
            c += 1.6
        x += seg
    deck_w = 4.4
    broken = rx + 7.0
    b.box(g2b((rx + broken) / 2, bz, -0.3), (broken - rx, deck_w, 0.6), "stone", jitter=0.0)
    for sx in (-1, 1):
        b.box(g2b((rx + broken - 1.0) / 2, bz + sx * (deck_w / 2 - 0.2), 0.45), (broken - rx - 1.0, 0.4, 0.9), "stone", jitter=0.02)
    for _ in range(6):
        rock(g2b(broken + rnd.uniform(-0.6, 1.0), bz + rnd.uniform(-2, 2), WATER_Y + rnd.uniform(-0.2, 0.3)), rnd.uniform(0.4, 0.8), "stone", subdiv=1)
    b.box(g2b(rx + 4.0, bz, (WATER_Y - 1.4) / 2 - 0.3), (1.6, deck_w - 0.4, 1.4 - WATER_Y), "stone")
    far0 = rx + 11.5
    b.box(g2b((far0 + FAR_BANK_X) / 2, bz, FAR_BANK_Y - 0.1), (FAR_BANK_X - far0, deck_w, 0.6), "stone")
    b.box(g2b(far0 + 1.6, bz, (WATER_Y + FAR_BANK_Y - 0.4) / 2 - 0.5), (1.6, deck_w - 0.4, FAR_BANK_Y - WATER_Y + 0.6), "stone")
    b.beam(g2b(broken - 0.2, bz - 1.0, 0.0), g2b(broken + 2.0, bz - 0.4, WATER_Y + 0.2), Z, 0.35, 0.3, "timber", jitter=0.03)
    b.beam(g2b(broken - 0.4, bz - 1.6, 0.05), g2b(broken - 0.4, bz + 1.6, 0.05), Z, 0.25, 0.2, "timber", jitter=0.03)
    for i in range(10):
        a = rnd.uniform(-1.6, 1.6)
        b.beam(g2b(broken - 0.4 - i * 0.12, bz + a, 0.25), g2b(broken - 0.4 - i * 0.12 + 0.05, bz + a + 0.1, 1.3), X, 0.08, 0.06, "wood_dark", jitter=0.02)
    for z, ln in ((-18.0, 4.0), (24.0, 3.0)):
        b.box(g2b(near_face + 1.2, z, WATER_Y + 0.35), (2.4, ln, 0.16), "wood_dark", jitter=0.02)
        for dz in (-ln / 2 + 0.2, ln / 2 - 0.2):
            segment(g2b(near_face + 2.3, z + dz, WATER_Y - 0.6), g2b(near_face + 2.3, z + dz, WATER_Y + 0.9), 0.1, "timber", verts=6)
        for k in range(3):
            b.box(g2b(near_face + 0.3, z + ln / 2 - 0.5, WATER_Y + 0.45 + k * 0.25), (0.6, 0.8, 0.08), "wood_dark", jitter=0.01)
    for x, z, yaw, ln in ((near_face + 1.1, -11.0, 0.05, 5.5), (near_face + 1.0, 20.0, -0.04, 4.6), (FAR_BANK_X - 1.1, -6.0, 3.1, 5.0), (FAR_BANK_X - 1.2, 14.0, 3.2, 6.0), (39.0, 70.0, 0.4, 5.0)):
        _boat(b, rnd, x, z, yaw, ln)
    b.build("env_river")
    finish_building("env_river", "env_river.gltf", RIVER_BUDGET, ground_dark=0.55, height=2.0)


def _plateau_y(x, z):
    back = _cliff_z(_cliff_line(), x) - z
    pts = CLIFF_PLATEAU
    if back <= pts[0][0]:
        return pts[0][1]
    for (b0, y0), (b1, y1) in zip(pts, pts[1:]):
        if back <= b1:
            return y0 + (y1 - y0) * (back - b0) / (b1 - b0)
    return pts[-1][1]


_decimated = {}


def _far_house(model, ratio):
    key = (model, ratio)
    if key not in _decimated:
        mesh = _load(out_dir / Path(model).name.replace(".gltf", "_far.gltf")).copy()
        obj = bpy.data.objects.new("decimate", mesh)
        bpy.context.scene.collection.objects.link(obj)
        mod = obj.modifiers.new("Decimate", "DECIMATE")
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        _decimated[key] = obj.data
        bpy.data.objects.remove(obj)
    return _decimated[key]


def _house_row(rnd, models, kinds, start, end, along, place, ratio, gap=(0.4, 1.6)):
    pieces = []
    s = start
    while True:
        kind = rnd.choice(kinds)
        index = rnd.randrange(len(models[kind]))
        model = models[kind][index]
        if s + model["w"] > end:
            break
        x, z, y, facing = place(s + model["w"] / 2, model["d"])
        piece = _place(_far_house(model["model"], ratio), x, z, facing)
        piece.data = piece.data.copy()
        piece.location.z = y
        _tint_house(piece, rnd)
        pieces.append(piece)
        s += model["w"] + rnd.uniform(*gap)
    return pieces


def _tower(b, rnd, x, z, base, h, w):
    c = g2b(x, z, base)
    b.box(c + Z * (h / 2), (w, w, h), "stone", jitter=0.04)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box(c + Vector((sx * w / 2, sy * w / 2, h * 0.3)), (1.0, 1.0, h * 0.6), "stone", jitter=0.04)
    b.box(c + Z * (h + 0.3), (w + 0.6, w + 0.6, 0.6), "stone")
    spire = [c + Vector((math.cos(a) * w * 0.55, math.sin(a) * w * 0.55, h + 0.6)) for a in (math.tau * k / 8 + math.pi / 8 for k in range(8))]
    tip = c + Z * (h + 0.6 + w * 2.4)
    b.poly([*spire, tip], [(k, (k + 1) % 8, 8) for k in range(8)], "slate")
    for sx, sy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        b.obox(c + Vector((sx * (w / 2 + 0.02), sy * (w / 2 + 0.02), h - 2.5)), Vector((sy, sx, 0)), Z, Vector((sx, sy, 0)), (0.35, 0.9, 0.02), "glass")


def skyline():
    kit.reset(seed=700)
    rnd = random.Random(700)
    models = json.loads(MODELS.read_text())
    wall_z = LAYOUT["wall_z"]
    bank = lambda s, d: (FAR_BANK_X + 9.5 + d / 2, s, FAR_BANK_Y, math.pi / 2)
    east = _house_row(rnd, models, ["s", "m", "l", "t", "n"], CULVERT_Z + 3.0, wall_z - 1.5, None, bank, HOUSE_RATIOS["bank"])
    b = Builder(rnd)
    _tower(b, rnd, 76.0, 4.0, FAR_BANK_Y - 0.3, 22.0, 5.0)
    east.append(b.build("east_towers"))
    north = []
    for z_back, kinds, ratio in ((14.0, ["s", "m", "l", "n"], HOUSE_RATIOS["far"]),):
        def upper(s, d, z_back=z_back):
            z = _cliff_z(_cliff_line(), s) - z_back - d / 2 - rnd.uniform(0, 2.5)
            return (s, z, _plateau_y(s, z) - 0.35, math.pi + rnd.uniform(-0.2, 0.2))
        for x0, x1 in ((-70.0, -16.0), (-4.0, 56.0)):
            north += _house_row(rnd, models, kinds, x0 + rnd.uniform(0, 4), x1, None, upper, ratio, gap=(1.5, 7.0))
    b = Builder(rnd)
    _tower(b, rnd, -28.0, -62.0, _plateau_y(-28.0, -62.0) - 0.3, 20.0, 5.0)
    _tower(b, rnd, 30.0, -70.0, _plateau_y(30.0, -70.0) - 0.3, 24.0, 5.5)
    north.append(b.build("north_towers"))
    for name, group in (("env_skyline_east", east), ("env_skyline_north", north)):
        for p in group:
            p["uv_done"] = True
            if p.data.color_attributes.active_color is None:
                grime(p, ground_dark=0.6, noise=0.12, height=8.0)
            p.data.color_attributes.active_color.name = "Col"
        join_all(name, group)
    export(out_dir, "env_skyline.gltf", SKYLINE_BUDGET)
    _templates.clear()
    _decimated.clear()


def _terrain_y(x, z, line):
    d = z - _cliff_z(line, x)
    hills = noise.fractal(Vector((x * 0.012, z * 0.012, 0.5)), 0.9, 2.0, 4)
    if d < -40.0:
        return CLIFF_TOP + 1.0 + max(0.0, -d - 60.0) * 0.09 + (hills + 0.4) * min(1.0, max(0.0, -d - 60.0) / 40.0) * 9.0
    if -46.0 <= x <= LAYOUT["river_x"] and z <= 44.0:
        return -0.25
    floor = 0.0
    if x >= FAR_BANK_X:
        floor = FAR_BANK_Y if x <= FAR_BANK_X + 1.0 else FAR_BANK_Y - 0.15
    dx = max(-46.0 - x, 0.0, x - 80.0)
    dz = max(0.0, z - LAYOUT["wall_z"] - 14.0)
    far = math.hypot(dx, dz)
    return floor + far ** 1.2 * 0.05 + (hills + 0.3) * min(1.0, far / 30.0) * 7.0


def terrain():
    kit.reset(seed=900)
    line = _cliff_line()
    rx = LAYOUT["river_x"]
    xs = sorted(set([float(x) for x in range(-230, -100, 8)] + [float(x) for x in range(-100, 120, 4)] + [float(x) for x in range(120, 290, 8)] + [-46.0, rx, FAR_BANK_X + 0.8]))
    xs = [x for x in xs if not rx < x < FAR_BANK_X + 0.8]
    south = [-1.5, 0.5, 2.5, 5, 8, 12, 17, 23, 30, 38, 47, 57, 68, 80, 95, 112, 132, 155, 180, 210, 245, 285, 330]
    north = [-330, -280, -235, -195, -160, -132, -110, -92, -78, -68, -62, -59.9]
    verts, faces, shades = [], [], []
    for rows in (north, south):
        base = len(verts)
        for d in rows:
            for x in xs:
                z = _cliff_z(line, x) + d
                verts.append(g2b(x, z, _terrain_y(x, z, line)))
                shades.append(0.8 + 0.2 * noise.noise(Vector((x * 0.05, z * 0.05, 2.0))))
        n = len(xs)
        for j in range(len(rows) - 1):
            for i in range(n - 1):
                if xs[i] == rx:
                    continue
                a = base + j * n + i
                quad = [a, a + n, a + n + 1, a + 1]
                inside = all(-46.0 <= verts[q].x <= rx and -verts[q].y <= 44.0 for q in quad)
                if inside:
                    continue
                faces.append(tuple(quad))
    obj = kit.poly("env_terrain", [tuple(v) for v in verts], faces, "meadow")
    for poly_ in obj.data.polygons:
        if poly_.normal.z < 0:
            poly_.flip()
    kit.box_uv(obj)
    mesh = obj.data
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    mesh.color_attributes.active_color = layer
    tint = kit._tints["meadow"]
    for poly_ in mesh.polygons:
        slope = 1.0 - min(1.0, (1.0 - poly_.normal.z) * 2.5)
        for li in poly_.loop_indices:
            k = shades[mesh.loops[li].vertex_index] * (0.75 + 0.25 * slope)
            layer.data[li].color = tuple(max(0.0, min(1.0, k * c)) for c in tint) + (1.0,)
    export(out_dir, "env_terrain.gltf", TERRAIN_BUDGET)


def _building_bases(props=False):
    shapes = []
    for h in LAYOUT["houses"]:
        c, sn = math.cos(h["facing"]), math.sin(h["facing"])
        hw, hd = h["w"] / 2, h["d"] / 2
        corners = [(h["x"] + u * c + v * sn, h["z"] - u * sn + v * c) for u, v in ((-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd))]
        shapes.append(Polygon(corners))
    for x0, z0, x1, z1 in LAYOUT["walls"]:
        shapes.append(LineString([(x0, z0), (x1, z1)]).buffer(0.25))
    if props:
        half = LAYOUT["belfry"]["size"] / 2 + 0.3
        shapes.append(Polygon([(-half, -half), (half, -half), (half, half), (-half, half)]))
        shapes.append(Point(-19.5, 12.5).buffer(1.0))
        for kind, x, z, _ in LAYOUT["props"]:
            shapes.append(Point(x, z).buffer(0.42 if kind == "barrel" else 0.5))
        sizes = json.loads(STREET_PROPS.read_text())
        for kind, x, z, _ in LAYOUT.get("clutter", []):
            w, _, d = sizes[kind]
            shapes.append(Point(x, z).buffer(min(w, d) / 2))
    return unary_union(shapes)


def _contact_shade(d):
    t = min(1.0, d / CONTACT_WIDTH)
    return CONTACT_DARK + (1.0 - CONTACT_DARK) * (1.0 - (1.0 - t) ** 2)


def contact_skirt(lines, holes):
    bases = _building_bases(props=True)
    inner = bases.buffer(CONTACT_INSET, join_style="mitre")
    band = bases.buffer(CONTACT_INSET + CONTACT_WIDTH, quad_segs=3).difference(inner).difference(holes)
    band = band.simplify(0.03)
    verts, faces, index = [], [], {}
    for tri in shapely.constrained_delaunay_triangles(band).geoms:
        if not tri.representative_point().within(band.buffer(1e-6)):
            continue
        ids = []
        for x, z in list(tri.exterior.coords)[:3]:
            key = (round(x, 4), round(z, 4))
            if key not in index:
                index[key] = len(verts)
                verts.append(key)
            ids.append(index[key])
        faces.append(tuple(reversed(ids)))
    obj = kit.poly("contact_skirt", [g2b(x, z, CONTACT_LIFT) for x, z in verts], faces, "cobble")
    for poly_ in obj.data.polygons:
        if poly_.normal.z < 0:
            poly_.flip()
    edge = inner.boundary
    obj["shade"] = [_contact_shade(edge.distance(Point(x, z))) for x, z in verts]
    return obj


def _skirt_lookup(lookup, co):
    return lookup.get((round(co.x, 3), round(co.y, 3)), 1.0)


def ground():
    kit.reset(seed=800)
    lines = unary_union([LineString(st["points"]).buffer(st["width"] / 2) for st in LAYOUT["streets"].values()])
    x0, x1 = -46.0, LAYOUT["river_x"]
    z0, z1 = -40.0, 44.0
    step = 1.5
    nx, nz = math.ceil((x1 - x0) / step - 1e-6), math.ceil((z1 - z0) / step - 1e-6)
    verts, faces = [], []
    for j in range(nz + 1):
        for i in range(nx + 1):
            verts.append(g2b(min(x0 + i * step, x1), min(z0 + j * step, z1), 0.0))
    for j in range(nz):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + nx + 1, a + nx + 2, a + 1))
    ground_obj = kit.poly("env_ground", [tuple(v) for v in verts], faces, "cobble")
    for hole in LAYOUT["tunnels"]["holes"]:
        cutter = kit.poly("cutter", [], [], "cobble")
        bm = bmesh.new()
        top = [bm.verts.new(g2b(x, z, 1.0)) for x, z in hole]
        bottom = [bm.verts.new(g2b(x, z, -1.0)) for x, z in hole]
        bm.faces.new(top)
        bm.faces.new(list(reversed(bottom)))
        for i in range(4):
            j = (i + 1) % 4
            bm.faces.new([bottom[i], bottom[j], top[j], top[i]])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(cutter.data)
        bm.free()
        mod = ground_obj.modifiers.new("hole", "BOOLEAN")
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.object = cutter
        bpy.context.view_layer.objects.active = ground_obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bpy.data.objects.remove(cutter)
    bm = bmesh.new()
    bm.from_mesh(ground_obj.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.01], context="VERTS")
    bm.to_mesh(ground_obj.data)
    bm.free()
    holes = unary_union([Polygon(h) for h in LAYOUT["tunnels"]["holes"]]).buffer(0.05)
    skirt = contact_skirt(lines, holes)
    skirt_lookup = {(round(v.co.x, 3), round(v.co.y, 3)): k for v, k in zip(skirt.data.vertices, skirt["shade"])}
    obj = join_all("env_ground")
    mesh = obj.data
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    mesh.color_attributes.active_color = layer
    tint = kit._tints["cobble"]
    shade = {}
    for poly_ in mesh.polygons:
        for li in poly_.loop_indices:
            vi = mesh.loops[li].vertex_index
            if vi not in shade:
                co = mesh.vertices[vi].co
                d = lines.distance(Point(co.x, -co.y))
                street = max(0.45, 1.0 - d * 0.12)
                if co.z > CONTACT_LIFT / 2:
                    shade[vi] = street * CONTACT_GROUND * _skirt_lookup(skirt_lookup, co)
                else:
                    shade[vi] = street * random.Random(vi).uniform(0.94, 1.02)
            layer.data[li].color = tuple(max(0.0, min(1.0, shade[vi] * c)) for c in tint) + (1.0,)
    export(out_dir, "env_ground.gltf", GROUND_BUDGET)


def _godot_box(b, box, mat, jitter=0.0, shrink=0.0):
    x, y, z, sx, sy, sz, yaw, pitch = box
    ex = Vector((math.cos(yaw), 0.0, -math.sin(yaw)))
    ey = Vector((math.sin(yaw) * math.sin(pitch), math.cos(pitch), math.cos(yaw) * math.sin(pitch)))
    ez = ex.cross(ey)
    to_b = lambda v: Vector((v.x, -v.z, v.y))
    b.obox(g2b(x, z, y), to_b(ex), to_b(ey), to_b(ez), (sx / 2 - shrink, sy / 2 - shrink, sz / 2 - shrink), mat, jitter)


def _along(a, b):
    length = math.hypot(b[0] - a[0], b[1] - a[1])
    return length, ((b[0] - a[0]) / length, (b[1] - a[1]) / length)


def _clear_of_corridors(x, z, lines, half):
    for line in lines:
        for a, c in zip(line, line[1:]):
            length, (ux, uz) = _along(a, c)
            t = max(0.0, min(length, (x - a[0]) * ux + (z - a[1]) * uz))
            if math.hypot(x - a[0] - ux * t, z - a[1] - uz * t) < half - 0.05:
                return False
    return True


def _plank_rail(b, box):
    x, _, z, length, _, thick, yaw, _ = box
    ux, uz = math.cos(yaw), -math.sin(yaw)
    rail_h = 0.95
    for t in (-1.0, 1.0):
        px, pz = x + ux * (length / 2 - 0.08) * t, z + uz * (length / 2 - 0.08) * t
        _godot_box(b, [px, rail_h / 2 + 0.03, pz, 0.13, rail_h + 0.06, 0.13, yaw, 0.0], "timber", jitter=0.01)
    _godot_box(b, [x, rail_h, z, length + 0.06, 0.08, 0.11, yaw, 0.0], "timber", jitter=0.008)
    _godot_box(b, [x, 0.5, z, length - 0.1, 0.06, 0.05, yaw + 0.012, 0.0], "timber", jitter=0.006)
    _godot_box(b, [x, 0.04, z, length + 0.05, 0.08, thick + 0.06, yaw, 0.0], "timber", jitter=0.008)


def _hatch(b, ladder, floor_y):
    (ex, ez), (dx, dz) = ladder["edge"], ladder["dir"]
    width, depth = ladder["width"], ladder["depth"]
    lx, lz = -dz, dx
    yaw = math.atan2(-dz, dx)
    side_yaw = yaw + math.pi / 2
    sill = 0.16
    cx, cz = ex + dx * depth / 2, ez + dz * depth / 2
    _godot_box(b, [ex - dx * sill / 2, 0.015, ez - dz * sill / 2, sill, 0.05, width + 2 * sill, yaw, 0.0], "timber", jitter=0.004)
    for side in (-1, 1):
        sx, sz = cx + lx * side * (width / 2 + sill / 2), cz + lz * side * (width / 2 + sill / 2)
        _godot_box(b, [sx, 0.015, sz, sill, 0.05, depth, side_yaw, 0.0], "timber", jitter=0.004)
    stile_x = 0.27
    hug = 0.1
    top = 0.95
    for side in (-1, 1):
        px, pz = ex + dx * hug + lx * side * stile_x, ez + dz * hug + lz * side * stile_x
        _godot_box(b, [px, (floor_y + top) / 2, pz, 0.07, top - floor_y, 0.09, yaw, 0.0], "timber", jitter=0.006)
    y = floor_y + 0.3
    while y < -0.05:
        _godot_box(b, [ex + dx * hug, y, ez + dz * hug, 0.05, 0.05, stile_x * 2 + 0.06, yaw, 0.0], "wood_dark", jitter=0.004)
        y += 0.3
    post_h = 2.5
    fx, fz = ex + dx * (depth + 0.12), ez + dz * (depth + 0.12)
    for side in (-1, 1):
        px, pz = fx + lx * side * (width / 2 + 0.12), fz + lz * side * (width / 2 + 0.12)
        _godot_box(b, [px, post_h / 2, pz, 0.18, post_h, 0.18, yaw, 0.0], "timber", jitter=0.01)
    beam_x, beam_z = ex + dx * depth * 0.78, ez + dz * depth * 0.78
    _godot_box(b, [fx, post_h - 0.08, fz, 0.2, 0.18, width + 0.6, yaw, 0.0], "timber", jitter=0.01)
    b.beam(g2b(fx, fz, post_h - 0.15), g2b(beam_x, beam_z, post_h - 0.15), Vector((0, 0, 1)), 0.14, 0.14, "timber", jitter=0.01)
    wheel = g2b(beam_x, beam_z, post_h - 0.35)
    axis = Vector((lx, -lz, 0.0)) * 0.05
    segment(wheel - axis, wheel + axis, 0.16, "wood_dark", verts=10)
    segment(wheel + Vector((0, 0, 0.18)), wheel, 0.02, "iron", verts=5)
    bucket = g2b(beam_x, beam_z, 1.85)
    segment(wheel, bucket + Vector((0, 0, 0.32)), 0.015, "wood_dark", verts=4, cap=False)
    segment(bucket, bucket + Vector((0, 0, 0.3)), 0.15, "wood_dark", r1=0.18, verts=10)


def tunnels():
    kit.reset(seed=900)
    rnd = random.Random(900)
    b = Builder(rnd)
    data = LAYOUT["tunnels"]
    floor_y = -3.0
    ceiling = floor_y + 2.4
    for box in data["ceilings"]:
        _godot_box(b, box, "rock", jitter=0.03)
    for box in data["floors"]:
        _godot_box(b, box, "rock", jitter=0.01)
    for box in data["solids"]:
        if box in data["floors"] or box in data["ceilings"]:
            continue
        _godot_box(b, box, "rock", jitter=0.04)
    for box in data["rails"]:
        _plank_rail(b, box)
    for ladder in data["ladders"].values():
        _hatch(b, ladder, floor_y)
    for x, y, z, facing in data["lanterns"]:
        _place(_load(out_dir / "street_wall_lantern.gltf").copy(), x, z, facing).location.z = y
    for line in data["lines"]:
        for a, c in zip(line, line[1:]):
            length, (ux, uz) = _along(a, c)
            yaw = math.atan2(-uz, ux)
            mx, mz = (a[0] + c[0]) / 2, (a[1] + c[1]) / 2
            for side in (-0.45, 0.45):
                ox, oz = -uz * side, ux * side
                _godot_box(b, [mx + ox, floor_y + 0.05, mz + oz, length + 0.4, 0.07, 0.07, yaw, 0.0], "iron")
            for k in range(int(length / 0.9)):
                t = (k + 0.5) / int(length / 0.9)
                _godot_box(b, [a[0] + (c[0] - a[0]) * t, floor_y + 0.015, a[1] + (c[1] - a[1]) * t, 0.16, 0.05, 1.3, yaw, 0.0], "wood_dark", jitter=0.01)
            n = int(length / 2.4)
            for k in range(1, n + 1):
                t = k / (n + 1)
                px, pz = a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t
                for side in (-1, 1):
                    ox, oz = -uz * side * 1.15, ux * side * 1.15
                    _godot_box(b, [px + ox, floor_y + 1.15, pz + oz, 0.22, 2.3, 0.22, yaw + rnd.uniform(-0.05, 0.05), 0.0], "timber", jitter=0.015)
                    if rnd.random() < 0.5:
                        rx = px + ox * WALL_ROCK_DEPTH + rnd.uniform(-0.6, 0.6) * ux
                        rz = pz + oz * WALL_ROCK_DEPTH + rnd.uniform(-0.6, 0.6) * uz
                        if _clear_of_corridors(rx, rz, data["lines"], TUNNEL_HALF):
                            rock(g2b(rx, rz, floor_y + rnd.uniform(0.2, 1.9)), rnd.uniform(0.25, 0.45), "rock", subdiv=1, squash=0.8)
                _godot_box(b, [px, ceiling - 0.13, pz, 0.26, 0.26, 2.6, yaw, 0.0], "timber", jitter=0.015)
                if rnd.random() < 0.3:
                    side = rnd.choice((-1, 1))
                    ox, oz = -uz * side * 1.25, ux * side * 1.25
                    for i in range(4):
                        p = g2b(px + ox + rnd.uniform(-0.6, 0.6), pz + oz, floor_y + 0.3 + rnd.uniform(0, 1.6))
                        segment(p, p + Vector((rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), rnd.uniform(0.1, 0.3))), 0.05, "lueur", r1=0.0, verts=5)
    (ox0, oz0), (ox1, oz1) = data["outlet"]
    for i in range(14):
        h = rnd.uniform(0.0, 1.0)
        rock(g2b(ox1 - 1.6 - (1.0 - h) * 0.4, oz1 + rnd.uniform(-1.2, 1.2), floor_y + 0.2 + h * 2.0), rnd.uniform(0.3, 0.55), "rock", subdiv=1, squash=0.7)
    for k in range(3):
        z = oz1 + rnd.uniform(-1.0, 1.0)
        b.beam(g2b(ox1 - 1.7, z, floor_y + rnd.uniform(1.2, 2.2)), g2b(ox1 - 2.1, z + rnd.uniform(-0.6, 0.6), floor_y + 0.1), Vector((0, 0, 1)), 0.2, 0.2, "timber", jitter=0.02)
    b.build("env_tunnels")
    finish_building("env_tunnels", "env_tunnels.gltf", TUNNELS_BUDGET, ground_dark=0.4, height=2.0)


def mine():
    kit.reset(seed=950)
    rnd = random.Random(950)
    b = Builder(rnd)
    data = LAYOUT["mine"]
    height = 3.2
    for box in data["solids"]:
        _godot_box(b, box, "rock", jitter=0.05)
    line = data["line"]
    for a, c in zip(line, line[1:]):
        length, (ux, uz) = _along(a, c)
        yaw = math.atan2(-uz, ux)
        n = int(length / 2.0)
        for k in range(n + 1):
            t = (k + 0.5) / (n + 1)
            px, pz = a[0] + (c[0] - a[0]) * t, a[1] + (c[1] - a[1]) * t
            for side in (-1, 1):
                ox, oz = -uz * side * 1.35, ux * side * 1.35
                _godot_box(b, [px + ox, height / 2, pz + oz, 0.26, height, 0.26, yaw + rnd.uniform(-0.05, 0.05), 0.0], "timber", jitter=0.02)
                for i in range(2):
                    rx = px + ox * MINE_ROCK_DEPTH + rnd.uniform(-0.5, 0.5) * ux
                    rz = pz + oz * MINE_ROCK_DEPTH + rnd.uniform(-0.5, 0.5) * uz
                    if _clear_of_corridors(rx, rz, [line], MINE_HALF):
                        rock(g2b(rx, rz, rnd.uniform(0.3, 2.6)), rnd.uniform(0.3, 0.5), "rock", subdiv=1, squash=0.8)
            _godot_box(b, [px, height - 0.16, pz, 0.3, 0.3, 3.0, yaw, 0.0], "timber", jitter=0.02)
        for side in (-0.55, 0.55):
            ox, oz = -uz * side, ux * side
            _godot_box(b, [(a[0] + c[0]) / 2 + ox, 0.05, (a[1] + c[1]) / 2 + oz, length + 0.4, 0.08, 0.08, yaw, 0.0], "iron")
        for k in range(int(length / 0.85)):
            t = (k + 0.5) / int(length / 0.85)
            _godot_box(b, [a[0] + (c[0] - a[0]) * t, 0.02, a[1] + (c[1] - a[1]) * t, 0.18, 0.06, 1.6, yaw, 0.0], "wood_dark", jitter=0.01)
    (cx, cz), w, d = data["chamber"]
    for i in range(26):
        side = rnd.randrange(3)
        if side == 0:
            x, z = cx + rnd.uniform(-w / 2 + 0.3, w / 2 - 0.3), cz - d / 2 + 0.1
        else:
            x, z = cx + (side * 2 - 3) * (w / 2 - 0.1), cz + rnd.uniform(-d / 2 + 0.3, d / 2 - 0.3)
        p = g2b(x, z, rnd.uniform(0.2, 2.8))
        tip = g2b(cx, cz, 1.4) - p
        tip.normalize()
        segment(p, p + tip * rnd.uniform(0.3, 0.7), rnd.uniform(0.08, 0.16), "lueur", r1=0.0, verts=5)
    for i in range(6):
        rock(g2b(cx + rnd.uniform(-2.5, -1.5), cz + rnd.uniform(-2.2, -0.5), 0.2), rnd.uniform(0.4, 0.8), "ore", subdiv=1, squash=0.6)
    for k in range(4):
        z = cz + d / 2 - 1.0 - k * 1.2
        _godot_box(b, [cx - w / 2 + 0.5, 0.35, z, 0.7, 0.7, 0.9, 0.0, 0.0], "wood_dark", jitter=0.01)
    b.build("env_mine")
    finish_building("env_mine", "env_mine.gltf", MINE_BUDGET, ground_dark=0.4, height=3.0)


_templates = {}


def _load(path):
    if path in _templates:
        try:
            _templates[path].name
        except ReferenceError:
            del _templates[path]
    if path not in _templates:
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=str(path))
        mesh_obj = next(o for o in set(bpy.data.objects) - before if o.type == "MESH")
        for slot in mesh_obj.material_slots:
            slot.material = kit._mats[slot.material.name.split(".")[0]]
        mesh_obj.data.color_attributes.active_color = mesh_obj.data.color_attributes[0]
        _templates[path] = mesh_obj.data
        for o in set(bpy.data.objects) - before:
            bpy.data.objects.remove(o)
    return _templates[path]


def _place(mesh, x, z, facing, scale=(1.0, 1.0, 1.0)):
    obj = bpy.data.objects.new("piece", mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.location = g2b(x, z)
    obj.rotation_euler = (0.0, 0.0, facing)
    obj.scale = scale
    return obj


HOUSE_TINTS = {
    "plaster": [(1.0, 0.97, 0.9), (0.93, 0.9, 0.86), (1.04, 0.98, 0.86), (0.9, 0.92, 0.94), (1.02, 0.93, 0.84)],
    "timber": [(1.0, 1.0, 1.0), (0.78, 0.74, 0.7), (0.62, 0.58, 0.55), (1.08, 1.0, 0.92)],
    "stone": [(1.0, 1.0, 1.0), (0.92, 0.9, 0.86), (1.04, 1.0, 0.94)],
}


def _tint_house(obj, rnd):
    mesh = obj.data
    layer = mesh.color_attributes.active_color
    tints = {mat: rnd.choice(choices) for mat, choices in HOUSE_TINTS.items()}
    for poly_ in mesh.polygons:
        tint = tints.get(obj.material_slots[poly_.material_index].material.name.split(".")[0])
        if tint is None:
            continue
        for li in poly_.loop_indices:
            c = layer.data[li].color
            layer.data[li].color = (min(1.0, c[0] * tint[0]), min(1.0, c[1] * tint[1]), min(1.0, c[2] * tint[2]), c[3])


def village():
    kit.reset(seed=400)
    models = json.loads(MODELS.read_text())
    chunks = {}
    far = {}
    for h in LAYOUT["houses"]:
        model = models[h["type"]][h["variant"] % len(models[h["type"]])]
        key = (math.floor(h["x"] / CHUNK), math.floor(h["z"] / CHUNK))
        seed = len(chunks.get(key, [])) * 7919 + int(h["x"] * 100) + int(h["z"] * 10)
        for suffix, target in (("", chunks), ("_far", far)):
            mesh = _load(out_dir / Path(model["model"]).name.replace(".gltf", f"{suffix}.gltf"))
            piece = _place(mesh, h["x"], h["z"], h["facing"], (h.get("sx", 1.0), h.get("sz", 1.0), 1.0))
            piece["tint"] = seed
            target.setdefault(key, []).append(piece)
    rnd = random.Random(401)
    walls = [_load(out_dir / f"env_garden_wall_{i}.gltf") for i in range(GARDEN_WALL_VARIANTS)]
    for x0, z0, x1, z1 in LAYOUT["walls"]:
        length = math.hypot(x1 - x0, z1 - z0)
        dx, dz = (x1 - x0) / length, (z1 - z0) / length
        facing = math.atan2(-dz, dx)
        count = max(1, round(length / GARDEN_WALL_MODULE))
        stretch = length / (count * GARDEN_WALL_MODULE)
        for i in range(count):
            t = GARDEN_WALL_MODULE * stretch * (i + 0.5)
            x, z = x0 + dx * t, z0 + dz * t
            key = (math.floor(x / CHUNK), math.floor(z / CHUNK))
            variant = rnd.choice(GARDEN_WALL_PATTERN)
            mesh = walls[variant if length >= 1.6 else 0]
            for target in (chunks, far):
                target.setdefault(key, []).append(_place(mesh, x, z, facing, (stretch, 1.0, 1.0)))
    for old in [*out_dir.glob("env_village_*.gltf"), *out_dir.glob("env_village_*.bin")]:
        old.unlink()
    for kind, x, z, yaw in LAYOUT.get("clutter", []):
        key = (math.floor(x / CHUNK), math.floor(z / CHUNK))
        chunks.setdefault(key, []).append(_place(_load(out_dir / f"street_{kind}.gltf"), x, z, yaw))
    for x, z, facing in LAYOUT.get("lanterns", []):
        key = (math.floor(x / CHUNK), math.floor(z / CHUNK))
        chunks.setdefault(key, []).append(_place(_load(out_dir / "street_wall_lantern.gltf"), x, z, facing))
    bpy.context.view_layer.update()
    tree = _occluders([o for objs in chunks.values() for o in objs])
    names = []
    for i, key in enumerate(sorted(chunks)):
        centre = ((key[0] + 0.5) * CHUNK, (key[1] + 0.5) * CHUNK)
        names.append({"near": _export_chunk(chunks[key], f"env_village_{i}", centre, tree), "far": _export_chunk(far[key], f"env_village_{i}_far", centre, tree) if key in far else None, "origin": list(centre)})
    CHUNKS.write_text(json.dumps(names, indent=1) + "\n")
    print(f"village: {len(names)} chunks")


def _occluders(objs):
    verts, polys = [], []
    for o in objs:
        base = len(verts)
        m = o.matrix_world
        verts.extend(m @ v.co for v in o.data.vertices)
        polys.extend([base + i for i in p.vertices] for p in o.data.polygons)
    return BVHTree.FromPolygons(verts, polys)


def _ao_directions():
    dirs = []
    golden = math.pi * (3 - math.sqrt(5))
    for i in range(AO_RAYS):
        u = (i + 0.5) / AO_RAYS
        r = math.sqrt(u)
        dirs.append(Vector((r * math.cos(i * golden), r * math.sin(i * golden), math.sqrt(1 - u))))
    return dirs


def _bake_ao(obj, tree):
    mesh = obj.data
    layer = mesh.color_attributes.active_color
    dirs = _ao_directions()
    cache = {}
    for poly_ in mesh.polygons:
        n = poly_.normal
        t = n.orthogonal().normalized()
        bt = n.cross(t)
        for li in poly_.loop_indices:
            vi = mesh.loops[li].vertex_index
            key = (vi, round(n.x, 2), round(n.y, 2), round(n.z, 2))
            if key not in cache:
                p = mesh.vertices[vi].co + n * 0.03
                occ = 0.0
                for d in dirs:
                    dw = t * d.x + bt * d.y + n * d.z
                    hit = tree.ray_cast(p, dw, AO_DISTANCE)
                    dist = hit[3] if hit[0] is not None else None
                    if dw.z < -1e-3 and p.z > 0.0:
                        tg = -p.z / dw.z
                        if tg < AO_DISTANCE and (dist is None or tg < dist):
                            dist = tg
                    if dist is not None:
                        occ += 1.0 - dist / AO_DISTANCE
                cache[key] = 1.0 - AO_STRENGTH * occ / len(dirs)
            k = cache[key]
            c = layer.data[li].color
            layer.data[li].color = (c[0] * k, c[1] * k, c[2] * k, c[3])


def _use_layers(obj):
    mesh = obj.data
    layers = {name: i for i, name in enumerate(LAYERS["layers"])}
    material = bpy.data.materials.get(LAYERS_MATERIAL) or bpy.data.materials.new(LAYERS_MATERIAL)
    mesh.materials.append(material)
    target = len(mesh.materials) - 1
    names = [m.name if m else "" for m in mesh.materials]
    uv = mesh.uv_layers.new(name="Layer")
    colors = mesh.color_attributes.active_color
    for poly_ in mesh.polygons:
        name = names[poly_.material_index]
        layer = layers.get(name)
        for li in poly_.loop_indices:
            uv.data[li].uv = (float(layer or 0), 0.0)
            if name in LAYERS["vertex_white"]:
                alpha = colors.data[li].color[3]
                colors.data[li].color = (1.0, 1.0, 1.0, alpha)
        if layer is not None:
            poly_.material_index = target


def _export_chunk(objs, name, centre, tree=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.data = o.data.copy()
        if "tint" in o:
            _tint_house(o, random.Random(o["tint"]))
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    chunk = bpy.context.active_object
    chunk.name = name
    if tree is not None:
        _bake_ao(chunk, tree)
    _use_layers(chunk)
    shift = Vector(g2b(*centre))
    for v in chunk.data.vertices:
        v.co -= shift
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / f"{name}.gltf"),
        export_format="GLTF_SEPARATE",
        export_texture_dir="textures",
        use_selection=True,
        export_apply=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_image_format="AUTO",
    )
    bpy.data.objects.remove(chunk)
    return f"res://assets/{name}.gltf"


if __name__ == "__main__":
    for build in (well, *[lambda v=v: garden_wall(v) for v in range(GARDEN_WALL_VARIANTS)], cliff, river, ruins, skyline, terrain, ground, tunnels, mine, village):
        build()
