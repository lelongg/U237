import json
import math
import sys
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon, box

sys.path.insert(0, str(Path(__file__).resolve().parent))

import place_task_props  # noqa: E402
import village  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
LAYOUT = ROOT / "game" / "district" / "village_layout.json"
MODELS = ROOT / "game" / "district" / "house_models.json"
TASK_PROPS = ROOT / "game" / "district" / "task_props.json"

EPS_AREA = 0.02
GARDEN_WALL_T = 0.45
BARREL_RADIUS = 0.4
CRATE_SIZE = 0.9
STALL_HALF = (1.3, 0.9)
BRAZIER_RADIUS = 0.3
WELL_RADIUS = 1.0
SIGNPOST_RADIUS = 0.2


def check(layout, models):
    issues = []
    houses = []
    for i, h in enumerate(layout["houses"]):
        variants = models[h["type"]]
        model = variants[h["variant"] % len(variants)]
        sx, sz = h.get("sx", 1.0), h.get("sz", 1.0)
        if not (village.SCALE_RANGE[0] - 1e-3 <= sx <= village.SCALE_RANGE[1] + 1e-3 and village.SCALE_RANGE[0] - 1e-3 <= sz <= village.SCALE_RANGE[1] + 1e-3):
            issues.append(("house_scale", i, (sx, sz)))
        houses.append((i, h, village.house_footprints(h, model)))
    for a in range(len(houses)):
        for b in range(a + 1, len(houses)):
            ia, _, fa = houses[a]
            ib, _, fb = houses[b]
            for band_a, band_b in (("ground", "ground"), ("upper", "upper"), ("roof", "roof")):
                area = fa[band_a].intersection(fb[band_b]).area
                if area > EPS_AREA:
                    issues.append((f"house_house_{band_a}", (ia, ib), round(area, 2)))
                    break
    open_space = village.street_shapes()
    plazas = [Point(c).buffer(r) for c, r in village.PLAZAS.values()]
    walk = [village.square_polygon(), *open_space.values(), *plazas]
    blocked = village.blocked_area().buffer(-1.0)
    for i, _, fp in houses:
        for zone in walk:
            area = fp["ground"].intersection(zone).area
            if area > EPS_AREA:
                issues.append(("house_in_street", i, round(area, 2)))
                break
        area = fp["roof"].intersection(blocked).area
        if area > EPS_AREA:
            issues.append(("house_in_blocked", i, round(area, 2)))
    holes = [Polygon(h) for h in layout["tunnels"]["reserve"]]
    for k, hole in enumerate(holes):
        for i, _, fp in houses:
            if fp["ground"].intersects(hole):
                issues.append(("house_on_stairs", (k, i), 0))
    walls = [LineString([(w[0], w[1]), (w[2], w[3])]).buffer(GARDEN_WALL_T / 2, cap_style="flat") for w in layout["walls"]]
    for k, wall in enumerate(walls):
        for i, _, fp in houses:
            area = wall.intersection(fp["ground"]).area
            if area > EPS_AREA:
                issues.append(("wall_in_house", (k, i), round(area, 2)))
        for j, hole in enumerate(holes):
            if wall.intersects(hole):
                issues.append(("wall_on_stairs", (k, j), 0))
    props = []
    for p in layout["props"]:
        if p[0] == "crate":
            props.append(("crate", village.house_polygon(p[1], p[2], -p[3], CRATE_SIZE, CRATE_SIZE)))
        else:
            props.append((p[0], Point(p[1], p[2]).buffer(BARREL_RADIUS)))
    for x, _, z in [(-5, 0, -5), (5, 0, -5), (-5.5, 0, 4.5)]:
        props.append(("stall", box(x - STALL_HALF[0], z - STALL_HALF[1], x + STALL_HALF[0], z + STALL_HALF[1])))
    props.append(("well", Point(-19.5, 12.5).buffer(WELL_RADIUS)))
    stations = {name.split(":")[1]: (x, z) for name, x, z in village.spots() if name.startswith("task:")}
    for station, prop in json.loads(TASK_PROPS.read_text()).items():
        x, z = stations[station]
        yaw = math.radians(prop["yaw"])
        props.append(("task_prop", place_task_props.footprint(x + prop["offset"][0], z + prop["offset"][1], yaw, prop["box"])))
    sizes = json.loads(village.CLUTTER_SIZES.read_text()) if layout.get("clutter") else {}
    clutter = [(kind, village.clutter_shape(kind, x, z, yaw, sizes)) for kind, x, z, yaw in layout.get("clutter", [])]
    for a in range(len(clutter)):
        for b in range(a + 1, len(clutter)):
            if clutter[a][1].intersects(clutter[b][1]):
                issues.append(("clutter_clutter", (a, b), 0))
        for k, (kind, shape) in enumerate(props):
            if clutter[a][1].intersects(shape):
                issues.append((f"clutter_{kind}", (a, k), 0))
    props.extend(clutter)
    for k, (kind, shape) in enumerate(props):
        for i, _, fp in houses:
            area = shape.intersection(fp["ground"]).area
            if area > EPS_AREA:
                issues.append((f"{kind}_in_house", (k, i), round(area, 2)))
        for j, hole in enumerate(holes):
            if shape.intersects(hole):
                issues.append((f"{kind}_on_stairs", (k, j), 0))
        for j, wall in enumerate(walls):
            area = shape.intersection(wall).area
            if area > EPS_AREA:
                issues.append((f"{kind}_in_wall", (k, j), round(area, 2)))
    for k, (x, z, _) in enumerate(layout.get("signposts", [])):
        post = Point(x, z).buffer(SIGNPOST_RADIUS)
        for i, _, fp in houses:
            if post.intersects(fp["ground"]):
                issues.append(("signpost_in_house", (k, i), 0))
        for j, (kind, shape) in enumerate(props):
            if post.intersects(shape):
                issues.append((f"signpost_{kind}", (k, j), 0))
        for j, hole in enumerate(holes):
            if post.intersects(hole):
                issues.append(("signpost_on_stairs", (k, j), 0))
        for j, wall in enumerate(walls):
            if post.intersects(wall):
                issues.append(("signpost_in_wall", (k, j), 0))
        for name, sx, sz in village.spots():
            if post.intersects(Point(sx, sz).buffer(village.SPOT_RADIUS)):
                issues.append(("spot_on_signpost", (name, k), 0))
    for name, x, z in village.spots():
        shape = Point(x, z).buffer(village.SPOT_RADIUS)
        for i, _, fp in houses:
            if shape.intersects(fp["ground"]):
                issues.append(("spot_in_house", (name, i), 0))
        for k, wall in enumerate(walls):
            if shape.intersects(wall):
                issues.append(("spot_in_wall", (name, k), 0))
        for k, (kind, cshape) in enumerate(clutter):
            if shape.intersects(cshape):
                issues.append((f"spot_in_{kind}", (name, k), 0))
    return issues


def main():
    layout = json.loads(LAYOUT.read_text())
    models = json.loads(MODELS.read_text())
    issues = check(layout, models)
    counts = {}
    for kind, *_ in issues:
        counts[kind] = counts.get(kind, 0) + 1
    for issue in issues:
        print(*issue)
    print(json.dumps(counts) if counts else f"village OK: {len(layout['houses'])} maisons, {len(layout['walls'])} murets, {len(layout['props'])} props, {len(layout.get('clutter', []))} objets de rue, {len(layout.get('signposts', []))} poteaux, 0 interpénétration")
    return 1 if issues else 0


if __name__ == "__main__":
    sys.exit(main())
