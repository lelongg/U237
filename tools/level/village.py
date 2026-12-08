import json
import math
import random
import re
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon, box
from shapely.affinity import rotate, translate
from shapely.ops import unary_union

import belfry
import underground

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "district" / "village_layout.json"
MODELS = ROOT / "game" / "district" / "house_models.json"
SCALE_RANGE = (0.82, 1.18)
SPOT_RADIUS = 0.4
TWIN_DISTANCE = 9.0

SEED = 237
SQUARE_RADIUS = 10.5
BELFRY = (0.0, 0.0)

STREETS = {
    "grand_rue": ([(0, 9), (2.5, 16), (1.5, 23), (0, 30.5)], 5.0),
    "rue_de_la_mine": ([(-6, -8), (-9, -16), (-12.5, -24), (-13, -30)], 4.5),
    "rue_du_quai": ([(9, 2), (16, 4), (23, 2.5), (30, 2.5)], 4.5),
    "rue_basse": ([(-9, 2), (-17, 5.5), (-25, 4), (-32, 6)], 4.5),
    "ruelle_nord": ([(-9.5, -17), (-1, -20.5), (9, -18.5), (17, -13), (23, -6), (27.5, 1)], 3.0),
    "ruelle_sud_ouest": ([(-17, 5.5), (-19.5, 14), (-13, 21.5), (-5, 24.5), (1.5, 23)], 3.0),
    "ruelle_sud_est": ([(16, 4), (19.5, 12), (13.5, 20.5), (6, 23), (1.5, 23)], 3.0),
    "ruelle_ouest": ([(-25, 4), (-27, -6), (-21.5, -17), (-12.5, -24)], 3.0),
    "chemin_de_ronde": ([(-20, 30.5), (-10, 30), (0, 30.5), (12, 30), (24, 30)], 3.0),
    "quai": ([(28.5, -24), (29, -12), (29, 2.5), (28.5, 16), (28, 29)], 4.0),
}

CLIFF = [(-44, -26), (-34, -28), (-24, -31.5), (-15.5, -33), (-10.5, -33), (-2, -34.5), (10, -33), (20, -31), (30, -29.5), (44, -28)]
MINE_PORTAL = (-13.0, -32.6)
RIVER_X = 31.5
WALL_Z = 33.0
WALL_SPAN = (-22.0, RIVER_X)
GATE_X = 0.0
RUINS_X = -34.0
BRIDGE_Z = 2.5

HOUSE_TYPES = [
    ("s", 5.0, 6.0),
    ("m", 5.5, 7.0),
    ("l", 6.5, 8.0),
    ("n", 4.5, 6.5),
    ("t", 4.0, 5.0),
    ("w", 7.5, 6.0),
]
WALL_MIN = 0.5
FRONT_MIN = 3.6
LOT_AREA = 42.0
BLOCKED = None
LOT_LONG = 7.5
SETBACK = 0.3
PLAZAS = {
    "place_du_puits": ((-19.0, 12.0), 4.0),
    "carreau_de_la_mine": ((-12.5, -27.5), 4.5),
    "cour_du_quai": ((22.0, 12.0), 3.0),
}


def square_polygon():
    rnd = random.Random(SEED + 1)
    pts = []
    for i in range(12):
        a = math.tau * i / 12
        r = SQUARE_RADIUS * rnd.uniform(0.9, 1.12)
        pts.append((math.cos(a) * r, math.sin(a) * r))
    return Polygon(pts)


def street_shapes():
    return {name: LineString(pts).buffer(width / 2, cap_style="round", join_style="round") for name, (pts, width) in STREETS.items()}


def blocked_area():
    cliff = Polygon(CLIFF + [(44, -60), (-44, -60)]).buffer(1.5)
    river = box(RIVER_X - 1.0, -60, 80, 60)
    wall = box(-60, WALL_Z - 1.0, 80, 80)
    ruins = box(-80, -60, RUINS_X + 1.0, 60)
    portal = Point(MINE_PORTAL).buffer(4.0)
    return unary_union([cliff, river, wall, ruins, portal])


def house_polygon(x, z, rot, w, d):
    rect = box(-w / 2, -d / 2, w / 2, d / 2)
    return translate(rotate(rect, rot, use_radians=True, origin=(0, 0)), x, z)


def _bounds_polygon(x, z, rot, bounds, sx, sz):
    x0, x1, z0, z1 = bounds
    rect = box(x0 * sx, z0 * sz, x1 * sx, z1 * sz)
    return translate(rotate(rect, rot, use_radians=True, origin=(0, 0)), x, z)


def house_footprints(house, model):
    sx, sz = house.get("sx", 1.0), house.get("sz", 1.0)
    x, z, rot = house["x"], house["z"], -house["facing"]
    w, d = model["w"], model["d"]
    return {
        "ground": house_polygon(x, z, rot, w * sx, d * sz),
        "upper": _bounds_polygon(x, z, rot, model["upper"], sx, sz),
        "roof": _bounds_polygon(x, z, rot, model["roof"], sx, sz),
    }


def _pick_model(models, w, d, variant):
    best = None
    for kind, variants in models.items():
        model = variants[variant % len(variants)]
        sx, sz = w / model["w"], d / model["d"]
        if not (SCALE_RANGE[0] <= sx <= SCALE_RANGE[1] and SCALE_RANGE[0] <= sz <= SCALE_RANGE[1]):
            continue
        cost = abs(math.log(sx)) + abs(math.log(sz))
        if best is None or cost < best[0]:
            best = (cost, kind, model, sx, sz)
    return best


MODEL_DATA = json.loads(MODELS.read_text())


def spots():
    found = []
    board = (ROOT / "game" / "tasks" / "task_board.gd").read_text()
    for name, x, z in re.findall(r'"(\w+)": \[".*?", Vector3\(([-\d.]+), 0, ([-\d.]+)\)', board):
        found.append((f"task:{name}", float(x), float(z)))
    for script, const in (("district/district.gd", "BRAZIERS"), ("district/district.gd", "STALLS"), ("match/match.gd", "NIGHT_GATHER_POINTS")):
        text = (ROOT / "game" / script).read_text()
        block = re.search(const + r" := \[(.*?)\]\n", text, re.S).group(1)
        for x, z in re.findall(r"Vector3\(([-\d.]+), 0, ([-\d.]+)\)", block):
            found.append((const.lower(), float(x), float(z)))
    for path in sorted((ROOT / "game" / "scenarios").glob("*.json")):
        scenario = json.loads(path.read_text())
        if scenario.get("scene"):
            continue
        for step in scenario.get("steps", []):
            if step.get("method") == "teleport" and step["args"][1] > -1.0:
                found.append((f"{path.stem}@{step['at']}", step["args"][0], step["args"][2]))
    return found


def place_houses():
    rnd = random.Random(SEED)
    plazas = [Point(c).buffer(r) for c, r in PLAZAS.values()]
    open_space = unary_union(list(street_shapes().values()) + plazas + [square_polygon(), Point(BELFRY).buffer(1.0)])
    global BLOCKED
    holes = [Polygon(h).buffer(1.2) for h in underground.tunnels()["reserve"]]
    reserved = [Point(x, z).buffer(SPOT_RADIUS + 0.3) for _, x, z in spots()]
    BLOCKED = unary_union([blocked_area(), *holes, *reserved])
    region = box(-36, -36, 34, 36).difference(BLOCKED)
    fronts = open_space.boundary.intersection(region)
    houses, taken = [], []
    for line in sorted(getattr(fronts, "geoms", [fronts]), key=lambda ln: -ln.length):
        _line_houses(line, rnd, open_space, region, houses, taken)
    return houses, _garden_walls(open_space, region, taken)


def _line_houses(line, rnd, open_space, region, houses, taken):
    models = [(kind, v) for kind in MODEL_DATA for v in range(len(MODEL_DATA[kind]))]
    t = 0.0
    while t < line.length - 3.0:
        options = [(kind, v, sx, sz) for kind, v in models for sx in (1.0, 0.92, 0.85, 1.08) for sz in (1.0, 0.9, 0.82)]
        rnd.shuffle(options)
        options.sort(key=lambda o: abs(o[2] - 1.0) + abs(o[3] - 1.0) + rnd.uniform(0.0, 0.25))
        house = None
        for kind, variant, kx, kz in options:
            model = MODEL_DATA[kind][variant]
            w, d = model["w"] * kx, model["d"] * kz
            p0, p1 = line.interpolate(t), line.interpolate(t + w + 0.2)
            chord = math.hypot(p1.x - p0.x, p1.y - p0.y)
            if chord < w:
                continue
            ux, uz = (p1.x - p0.x) / chord, (p1.y - p0.y) / chord
            nx, nz = -uz, ux
            mx, mz = (p0.x + p1.x) / 2, (p0.y + p1.y) / 2
            if any(h["type"] == kind and h["variant"] == variant and math.hypot(h["x"] - mx, h["z"] - mz) < TWIN_DISTANCE for h in houses):
                continue
            if Point(mx + nx * 0.6, mz + nz * 0.6).intersects(open_space):
                nx, nz = -nx, -nz
            inset = 0.1
            while inset < 0.9:
                cand = {"x": round(mx + nx * (d / 2 + inset), 3), "z": round(mz + nz * (d / 2 + inset), 3), "facing": round(math.atan2(nx, nz), 4), "type": kind, "variant": variant, "w": round(w, 3), "d": round(d, 3), "sx": kx, "sz": kz}
                fp = house_footprints(cand, model)
                if fp["ground"].intersection(open_space).area < 0.01:
                    break
                inset += 0.2
            else:
                continue
            if fp["ground"].difference(region).area > 0.01 or fp["roof"].intersection(BLOCKED).area > 0.01:
                continue
            if any(fp["ground"].intersects(g) or fp["roof"].intersection(r).area > 0.005 for g, r in taken):
                continue
            house = cand
            taken.append((fp["ground"].buffer(0.05), fp["roof"]))
            break
        if house:
            houses.append(house)
            t += house["w"] + 0.4
        else:
            t += 0.3


def _garden_walls(open_space, region, taken):
    line = open_space.buffer(0.3).boundary.intersection(region.buffer(-0.3)).difference(BLOCKED.buffer(0.3))
    bodies = unary_union([g for g, _ in taken]).buffer(0.3)
    rest = line.difference(bodies)
    walls = []
    for part in getattr(rest, "geoms", [rest]):
        if part.is_empty or part.geom_type != "LineString":
            continue
        part = part.simplify(0.15)
        coords = list(part.coords)
        for a, c in zip(coords, coords[1:]):
            if math.hypot(c[0] - a[0], c[1] - a[1]) >= WALL_MIN:
                walls.append([round(a[0], 3), round(a[1], 3), round(c[0], 3), round(c[1], 3)])
    return walls


def street_props(walls):
    rnd = random.Random(SEED + 7)
    props = []
    for x0, z0, x1, z1 in walls:
        length = math.hypot(x1 - x0, z1 - z0)
        if length < 3.0 or rnd.random() > 0.35:
            continue
        dx, dz = (x1 - x0) / length, (z1 - z0) / length
        mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
        for side in (-1, 1):
            nx, nz = -dz * side, dx * side
            px, pz = mx + nx * 0.8, mz + nz * 0.8
            if any(Point(px, pz).within(sh) for sh in street_shapes().values()) or Point(px, pz).within(square_polygon()):
                break
        else:
            continue
        kind = rnd.choice(("barrel", "barrel", "crate", "crate_barrel"))
        if kind == "crate_barrel":
            props.append(["crate", round(px - dx * 0.5, 2), round(pz - dz * 0.5, 2), round(math.atan2(dx, dz), 3)])
            props.append(["barrel", round(px + dx * 0.6, 2), round(pz + dz * 0.6, 2), 0.0])
        else:
            props.append([kind, round(px, 2), round(pz, 2), round(math.atan2(dx, dz), 3)])
    return props


CLUTTER_SIZES = ROOT / "game" / "district" / "street_props.json"
CLUTTER_GROUPS = [
    ["barrel", "bucket"],
    ["crate_long"],
    ["chest", "pot"],
    ["tub", "bucket"],
    ["stool", "pot"],
    ["barrel", "barrel"],
    ["pot", "bucket"],
    ["ladder"],
    ["sacks"],
    ["sacks", "bucket"],
    ["firewood"],
    ["firewood", "spade"],
    ["crate_stack", "sacks"],
    ["pickaxe", "barrel"],
    ["crate_stack"],
    ["table", "stool"],
]
LEANING = ("pickaxe", "spade")
LEAN_GAP = 0.02
CLUTTER_SPACING = 0.1
CLUTTER_SHARE = 0.9
CLUTTER_TRIES = 6
CLUTTER_GAP = 0.12
DOOR_CLEAR = (1.8, 1.6)
PASSAGE = 2.2
SPOT_CLEAR = 1.0
SQUARE_CLEAR = 2.5


def clutter_shape(kind, x, z, yaw, sizes, grow=0.0):
    w, _, d = sizes[kind]
    return house_polygon(x, z, -yaw, w + grow, d + grow)


def _local_to_world(h, lx, lz):
    f = h["facing"]
    return h["x"] + lx * math.cos(f) + lz * math.sin(f), h["z"] - lx * math.sin(f) + lz * math.cos(f)


def _clutter_group(h, group, start, half_w, front, sizes, rnd):
    turns = [(math.pi / 2 if kind == "crate_long" else 0.0) + rnd.uniform(-0.25, 0.25) * (0.3 if kind in LEANING else 1.0) for kind in group]
    extents = []
    for kind, turn in zip(group, turns):
        w, _, d = sizes[kind]
        extents.append((w * abs(math.cos(turn)) + d * abs(math.sin(turn)), w * abs(math.sin(turn)) + d * abs(math.cos(turn))))
    span = sum(e[0] for e in extents) + CLUTTER_SPACING * (len(group) - 1)
    lx = half_w - 0.35 - span if start is None else start
    placed = []
    for kind, turn, (along, across) in zip(group, turns, extents):
        lz = front - (LEAN_GAP if kind in LEANING else CLUTTER_GAP) - across / 2
        x, z = _local_to_world(h, lx + along / 2, lz)
        placed.append([kind, round(x, 3), round(z, 3), round(h["facing"] + turn, 3)])
        lx += along + CLUTTER_SPACING
    return placed


def clutter(layout, bodies, blocked):
    if not CLUTTER_SIZES.exists():
        return []
    sizes = json.loads(CLUTTER_SIZES.read_text())
    rnd = random.Random(SEED + 11)
    grounds = []
    doors = []
    for h in layout["houses"]:
        model = MODEL_DATA[h["type"]][h["variant"] % len(MODEL_DATA[h["type"]])]
        grounds.append(house_footprints(h, model)["ground"])
        dx, dz = model["door"][0] * h.get("sx", 1.0), model["door"][2] * h.get("sz", 1.0)
        doors.append(house_polygon(*_local_to_world(h, dx, dz - DOOR_CLEAR[1] / 2), -h["facing"], DOOR_CLEAR[0], DOOR_CLEAR[1]))
    holes = unary_union([Polygon(p) for p in layout["tunnels"]["reserve"]]).buffer(0.6)
    walls = unary_union([LineString([(w[0], w[1]), (w[2], w[3])]).buffer(0.4) for w in layout["walls"]])
    spots_ = unary_union([Point(x, z).buffer(SPOT_CLEAR) for _, x, z in spots()] + [Point(p).buffer(0.9) for p in layout["waypoints"]])
    taken = [Point(p[1], p[2]).buffer(0.9) for p in layout["props"]] + [square_polygon().buffer(SQUARE_CLEAR)]
    items = []
    for i, h in enumerate(layout["houses"]):
        model = MODEL_DATA[h["type"]][h["variant"] % len(MODEL_DATA[h["type"]])]
        half_w = model["w"] * h.get("sx", 1.0) / 2
        front = -model["d"] * h.get("sz", 1.0) / 2
        others = unary_union([g for j, g in enumerate(grounds) if j != i] + [blocked])
        starts = [-half_w + 0.35, None]
        rnd.shuffle(starts)
        for start in starts:
            if rnd.random() > CLUTTER_SHARE:
                continue
            for group in rnd.sample(CLUTTER_GROUPS, CLUTTER_TRIES):
                placed = _clutter_group(h, group, start, half_w, front, sizes, rnd)
                shape = unary_union([clutter_shape(k, x, z, y, sizes) for k, x, z, y in placed])
                if any(shape.intersects(g) for g in grounds) or any(shape.intersects(d) for d in doors):
                    continue
                if shape.intersects(holes) or shape.intersects(walls) or shape.intersects(spots_) or any(shape.intersects(t) for t in taken):
                    continue
                if shape.distance(others) < PASSAGE or shape.intersects(blocked):
                    continue
                items.extend(placed)
                taken.append(shape.buffer(0.5))
                break
    return items


LANTERN_SPACING = 6.5
LANTERN_REACH = 0.7


def lanterns(layout):
    rnd = random.Random(SEED + 13)
    found = []
    order = list(layout["houses"])
    rnd.shuffle(order)
    for h in order:
        model = MODEL_DATA[h["type"]][h["variant"] % len(MODEL_DATA[h["type"]])]
        slot = model.get("lantern")
        if slot is None:
            continue
        x, z = _local_to_world(h, slot[0] * h.get("sx", 1.0), slot[2] * h.get("sz", 1.0))
        tip = _local_to_world(h, slot[0] * h.get("sx", 1.0), slot[2] * h.get("sz", 1.0) - LANTERN_REACH)
        if any(math.dist(tip, (q[0], q[1])) < LANTERN_SPACING for q in found):
            continue
        found.append([round(x, 3), round(z, 3), round(h["facing"], 3)])
    return found


MUD_COUNT = 100
MUD_KINDS = ("mud_a", "mud_b", "mud_c", "puddle_a", "puddle_b", "puddle_c")
MUD_SIZE = (1.4, 3.0)
MUD_CLEAR = 0.9


def mud(layout, bodies):
    rnd = random.Random(SEED + 17)
    lines = [(LineString(pts), width) for pts, width in STREETS.values()]
    lengths = [line.length for line, _ in lines]
    holes = unary_union([Polygon(p) for p in layout["tunnels"]["holes"]]).buffer(0.5)
    keep_out = unary_union([bodies.buffer(MUD_CLEAR - 0.7), holes, Point(-19.5, 12.5).buffer(1.6)] + [Point(p[1], p[2]).buffer(0.8) for p in layout["props"]])
    found = []
    tries = 0
    while len(found) < MUD_COUNT and tries < MUD_COUNT * 40:
        tries += 1
        line, width = rnd.choices(lines, weights=lengths)[0]
        p = line.interpolate(rnd.random(), normalized=True)
        q = line.interpolate(min(line.length, line.project(p) + 0.5))
        dx, dz = q.x - p.x, q.y - p.y
        n = math.hypot(dx, dz) or 1.0
        side = rnd.uniform(-0.45, 0.45) * width
        x, z = p.x - dz / n * side, p.y + dx / n * side
        size = rnd.uniform(*MUD_SIZE) * (0.8 if width < 4 else 1.0)
        kind = rnd.choice(MUD_KINDS)
        disc = Point(x, z).buffer(size * 0.42)
        if disc.intersects(keep_out) or any(math.dist((x, z), (m[1], m[2])) < (size + m[4]) * 0.45 for m in found):
            continue
        found.append([kind, round(x, 2), round(z, 2), round(rnd.uniform(0, math.tau), 3), round(size, 2)])
    return found


def waypoints():
    pts = []
    for name, (line_pts, width) in STREETS.items():
        line = LineString(line_pts)
        n = max(2, int(line.length / 7) + 1)
        for i in range(n):
            p = line.interpolate(i / (n - 1), normalized=True)
            pts.append([round(p.x, 2), round(p.y, 2)])
    for a in range(6):
        ang = math.tau * a / 6 + 0.3
        pts.append([round(math.cos(ang) * 6.5, 2), round(math.sin(ang) * 6.5, 2)])
    unique = []
    for p in pts:
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) > 3.0 for q in unique):
            unique.append(p)
    return unique


def plan_png(layout, path):
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from matplotlib.patches import Polygon as MPoly

    fig, ax = plt.subplots(figsize=(11, 11), dpi=110)
    ax.set_facecolor("#cfc8b8")
    cliff = Polygon(CLIFF + [(44, -54), (-44, -54)])
    ax.add_patch(MPoly(list(cliff.exterior.coords), color="#6d6458"))
    ax.add_patch(MPoly([(RIVER_X, -54), (44, -54), (44, 44), (RIVER_X, 44)], color="#5f7d8c"))
    ax.add_patch(MPoly([(-44, -54), (RUINS_X, -54), (RUINS_X, 44), (-44, 44)], color="#8a7f70", hatch="xx", fill=True))
    ax.plot([WALL_SPAN[0], WALL_SPAN[1]], [WALL_Z, WALL_Z], color="#3d3a36", lw=7)
    ax.plot([GATE_X - 2, GATE_X + 2], [WALL_Z, WALL_Z], color="#8a5a2b", lw=7)
    ax.plot([RIVER_X, RIVER_X + 6], [BRIDGE_Z, BRIDGE_Z], color="#8a5a2b", lw=9)
    for name, shape in street_shapes().items():
        ax.add_patch(MPoly(list(shape.exterior.coords), color="#e6dfcf"))
    ax.add_patch(MPoly(list(square_polygon().exterior.coords), color="#efe8d8"))
    for c, r in PLAZAS.values():
        ax.add_patch(MPoly(list(Point(c).buffer(r).exterior.coords), color="#efe8d8"))
    for h in layout["houses"]:
        poly = house_footprints(h, MODEL_DATA[h["type"]][h["variant"] % len(MODEL_DATA[h["type"]])])["ground"]
        ax.add_patch(MPoly(list(poly.exterior.coords), facecolor="#9b6b4a", edgecolor="#3d2a1e", lw=0.8))
        fx, fz = h["x"] - math.sin(h["facing"]) * h["d"] / 2, h["z"] - math.cos(h["facing"]) * h["d"] / 2
        ax.plot([fx], [fz], marker="o", color="#f2c14e", ms=3)
    ax.add_patch(MPoly([(-2, -2), (2, -2), (2, 2), (-2, 2)], color="#4b4b55"))
    ax.plot([MINE_PORTAL[0]], [MINE_PORTAL[1]], marker="^", color="#7fb3ff", ms=16, mec="black")
    for x0, z0, x1, z1 in layout["walls"]:
        ax.plot([x0, x1], [z0, z1], color="#3d3a36", lw=2.5)
    for kind, x, z, _ in layout["props"]:
        ax.plot([x], [z], marker="s" if kind == "crate" else "o", color="#4a3020", ms=4)
    for p in layout["waypoints"]:
        ax.plot([p[0]], [p[1]], marker=".", color="#c0392b", ms=4)
    corridor, shafts = underground.tunnel_floor_plan()
    for g in getattr(corridor, "geoms", [corridor]):
        ax.add_patch(MPoly(list(g.exterior.coords), facecolor="#2f6f5e40", edgecolor="#2f6f5e", lw=1.2, ls="--"))
    for g in getattr(shafts, "geoms", [shafts]):
        ax.add_patch(MPoly(list(g.exterior.coords), color="#b03a2e"))
    ax.add_patch(MPoly(layout["mine"]["plan"][0], facecolor="#7fb3ff80", edgecolor="#1f4e8c", lw=1.2))
    labels = {
        "Beffroi": (0, -3.5), "Mine de Lueur": (MINE_PORTAL[0], MINE_PORTAL[1] - 3), "Fleuve": (37, -10),
        "Pont effondré": (35, 5), "Mur de la peste": (12, WALL_Z + 2.5), "Porte murée": (0, WALL_Z + 2.5),
        "Quartier brûlé": (-39, 0), "Falaise": (5, -38), "Égouts (sous terre)": (-8, 12.8), "Galerie de Lueur": (-3, -47),
    }
    for text, (x, z) in labels.items():
        ax.text(x, z, text, ha="center", va="center", fontsize=10, weight="bold", color="#1d1b18")
    ax.set_xlim(-44, 44)
    ax.set_ylim(44, -54)
    ax.set_aspect("equal")
    ax.set_title("Vaudrecôte : plan du quartier (nord en haut, 1 case = 10 m)")
    ax.set_xticks(range(-40, 41, 10))
    ax.set_yticks(range(-40, 41, 10))
    ax.grid(color="#00000022")
    fig.tight_layout()
    fig.savefig(path)


def plan_layout():
    layout = {
        "seed": SEED,
        "square": [[round(x, 2), round(z, 2)] for x, z in square_polygon().exterior.coords[:-1]],
        "streets": {name: {"points": pts, "width": width} for name, (pts, width) in STREETS.items()},
        "cliff": CLIFF,
        "mine_portal": MINE_PORTAL,
        "river_x": RIVER_X,
        "bridge_z": BRIDGE_Z,
        "wall_z": WALL_Z,
        "wall_span": WALL_SPAN,
        "gate_x": GATE_X,
        "ruins_x": RUINS_X,
        "houses": None,
        "walls": None,
        "waypoints": waypoints(),
    }
    layout["houses"], layout["walls"] = place_houses()
    bodies = house_bodies(layout)
    layout["props"] = [p for p in street_props(layout["walls"]) if not Point(p[1], p[2]).intersects(bodies)]
    layout["tunnels"] = underground.tunnels()
    layout["belfry"] = belfry.belfry()
    layout["mine"] = underground.mine()
    return layout


def house_bodies(layout):
    return unary_union([house_footprints(h, MODEL_DATA[h["type"]][h["variant"] % len(MODEL_DATA[h["type"]])])["ground"] for h in layout["houses"]]).buffer(0.7)


def dress(layout):
    bodies = house_bodies(layout)
    layout["clutter"] = clutter(layout, bodies, blocked_area())
    layout["lanterns"] = lanterns(layout)
    layout["mud"] = mud(layout, bodies)
    layout["chimneys"] = chimneys(layout)
    import signposts

    layout["signposts"] = signposts.city(layout)
    layout["tunnels"]["signs"] = signposts.tunnels(layout)


def chimneys(layout):
    found = []
    for h in layout["houses"]:
        model = MODEL_DATA[h["type"]][h["variant"] % len(MODEL_DATA[h["type"]])]
        top = model.get("chimney")
        if top is not None:
            x, z = _local_to_world(h, top[0] * h.get("sx", 1.0), top[2] * h.get("sz", 1.0))
            found.append([round(x, 3), round(top[1], 3), round(z, 3)])
    return found


def main():
    args = [a for a in sys.argv[1:] if a != "--dress"]
    layout = json.loads(OUT.read_text()) if "--dress" in sys.argv else plan_layout()
    dress(layout)
    OUT.write_text(json.dumps(layout, indent=1, ensure_ascii=False) + "\n")
    print(f"{len(layout['houses'])} houses, {len(layout['clutter'])} clutter props, {len(layout['lanterns'])} lanterns, {len(layout['mud'])} mud patches, {len(layout['waypoints'])} waypoints -> {OUT}")
    if args:
        plan_png(layout, args[0])


if __name__ == "__main__":
    main()
