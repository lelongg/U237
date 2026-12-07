import json
import math
import random
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon, box
from shapely.affinity import rotate, translate
from shapely.ops import unary_union

import belfry
import underground

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game" / "district" / "village_layout.json"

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
WALL_MIN = 1.0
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


def place_houses():
    rnd = random.Random(SEED)
    plazas = [Point(c).buffer(r) for c, r in PLAZAS.values()]
    open_space = unary_union(list(street_shapes().values()) + plazas + [square_polygon(), Point(BELFRY).buffer(1.0)])
    blocked = blocked_area()
    global BLOCKED
    BLOCKED = blocked
    region = box(-36, -36, 34, 36).difference(blocked).difference(open_space.buffer(0.3))
    lots = []
    for block in getattr(region, "geoms", [region]):
        _split(block, rnd, lots)
    houses, walls, taken = [], [], []
    edge = open_space.buffer(0.3)
    lots.sort(key=lambda lt: -lt.area)
    for lot in lots:
        _build_lot(lot, rnd, edge, open_space, houses, walls, taken)
    return houses, walls


def _split(poly, rnd, lots):
    if poly.area < 6.0:
        return
    rect = poly.minimum_rotated_rectangle
    pts = list(rect.exterior.coords)[:4]
    e0 = (pts[1][0] - pts[0][0], pts[1][1] - pts[0][1])
    e1 = (pts[2][0] - pts[1][0], pts[2][1] - pts[1][1])
    l0, l1 = math.hypot(*e0), math.hypot(*e1)
    long_v, long_l, short_l = (e0, l0, l1) if l0 >= l1 else (e1, l1, l0)
    if poly.area <= LOT_AREA and long_l <= LOT_LONG:
        lots.append(poly)
        return
    if short_l < 3.0 and long_l < 7.0:
        lots.append(poly)
        return
    ux, uz = long_v[0] / long_l, long_v[1] / long_l
    c = rect.centroid
    t = rnd.uniform(-0.12, 0.12) * long_l
    cx, cz = c.x + ux * t, c.y + uz * t
    big = 200.0
    half = Polygon([
        (cx - uz * big, cz + ux * big),
        (cx + uz * big, cz - ux * big),
        (cx + uz * big + ux * big, cz - ux * big + uz * big),
        (cx - uz * big + ux * big, cz + ux * big + uz * big),
    ])
    for part in (poly.intersection(half), poly.difference(half)):
        for g in getattr(part, "geoms", [part]):
            if g.geom_type == "Polygon":
                _split(g, rnd, lots)


def _build_lot(lot, rnd, edge, open_space, houses, walls, taken):
    coords = list(lot.exterior.coords)
    fronts = []
    for a, b in zip(coords, coords[1:]):
        seg = LineString([a, b])
        near = all(Point(q).distance(open_space) < 0.5 for q in (a, b, seg.centroid.coords[0]))
        if seg.length > 0.8 and near:
            fronts.append(seg)
    if not fronts:
        return
    front = max(fronts, key=lambda sg: sg.length)
    (x0, z0), (x1, z1) = front.coords[0], front.coords[-1]
    length = front.length
    tx, tz = (x1 - x0) / length, (z1 - z0) / length
    nx, nz = -tz, tx
    mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
    if not Point(mx + nx * 0.5, mz + nz * 0.5).within(lot.buffer(0.05)):
        nx, nz = -nx, -nz
    facing = math.atan2(nx, nz)
    inner = lot.buffer(0.02)
    blocked_zone = BLOCKED
    placed = None
    for w in (min(length - 0.2, 8.0), min(length - 0.8, 7.0), min(length - 1.6, 6.0), 4.5, 3.6):
        if w < 3.6 or placed:
            continue
        for shift in (0.0, -0.6, 0.6, -1.2, 1.2):
            if placed:
                break
            sx, sz = mx + tx * shift, mz + tz * shift
            for d in (8.0, 7.0, 6.0, 5.0, 4.2, 3.6):
                px, pz = sx + nx * (d / 2 + 0.05), sz + nz * (d / 2 + 0.05)
                poly = house_polygon(px, pz, -facing, w, d)
                if poly.intersection(inner).area < 0.8 * poly.area or poly.intersects(open_space) or poly.intersects(blocked_zone):
                    continue
                if any(poly.intersects(t) for t in taken):
                    continue
                taken.append(poly.buffer(0.15))
                placed = (px, pz, w, d, sx, sz)
                break
    if placed:
        px, pz, w, d, sx, sz = placed
        kind = min(HOUSE_TYPES, key=lambda t: abs(math.log(w / t[1])) + abs(math.log(d / t[2])))[0]
        houses.append({"x": round(px, 3), "z": round(pz, 3), "facing": round(facing, 4), "type": kind, "variant": rnd.randrange(2), "w": round(w, 3), "d": d})
        covered = LineString([(sx - tx * w / 2, sz - tz * w / 2), (sx + tx * w / 2, sz + tz * w / 2)]).buffer(0.3)
    else:
        covered = Point(0, 0).buffer(0.0)
    for seg in fronts:
        rest = seg.difference(covered)
        for part in getattr(rest, "geoms", [rest]):
            if part.is_empty or part.length < WALL_MIN:
                continue
            (a0, b0), (a1, b1) = part.coords[0], part.coords[-1]
            walls.append([round(a0, 3), round(b0, 3), round(a1, 3), round(b1, 3)])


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
        poly = house_polygon(h["x"], h["z"], -h["facing"], h["w"], h["d"])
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


def main():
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
    layout["props"] = street_props(layout["walls"])
    layout["tunnels"] = underground.tunnels()
    layout["belfry"] = belfry.belfry()
    layout["mine"] = underground.mine()
    OUT.write_text(json.dumps(layout, indent=1, ensure_ascii=False) + "\n")
    print(f"{len(layout['houses'])} houses, {len(layout['waypoints'])} waypoints -> {OUT}")
    if len(sys.argv) > 1:
        plan_png(layout, sys.argv[1])


if __name__ == "__main__":
    main()
