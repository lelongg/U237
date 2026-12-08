import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

from shapely.geometry import LineString, Point, Polygon, box
from shapely.ops import unary_union

sys.path.insert(0, str(Path(__file__).resolve().parent))

import village  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
LAYOUT = ROOT / "game" / "district" / "village_layout.json"
MODELS = ROOT / "game" / "district" / "house_models.json"
TABLE = ROOT / "game" / "district" / "task_props.json"
NAVMESH_EXPORT = Path(__file__).resolve().with_name("navmesh_export.gd")
NAV_CHECK = Path(__file__).resolve().with_name("task_props_nav_check.gd")
GARDEN_WALL_T = 0.45
STALLS = [(-5, -5), (5, -5), (-5.5, 4.5)]
STALL_HALF = (1.3, 0.9)
WELL = ((-19.5, 12.5), 1.0)
BRAZIER_RADIUS = 0.3
DOOR_CLEAR = 0.9
STAND_CLEAR = 0.45
STAND_CLEARS = (0.9, 0.75, 0.6)
GAP = 0.08
BELFRY_HALF = 2.5
SIGNPOST_CLEAR = 0.5
SPAWN_RADIUS = 6.0
BELFRY_WALK = 0.9
SPAWN_CLEAR = 0.9
PLAYER_Z = 6.0
PLAYER_ROW = 5.0
AGENT = 1.0
REACH = 0.3
TARGET_REACH = 0.8
GROUND_BAND = 0.6
LOST_AREA = 3.0
BACK_STRIP = 0.3
CLIFF_MARGIN = 0.3
PORTAL_HALF = 2.0
PORTAL_APRON = 2.5


def stations():
    return {name.split(":")[1]: (x, z) for name, x, z in village.spots() if name.startswith("task:")}


def braziers():
    return [(x, z) for name, x, z in village.spots() if name == "braziers"]


def obstacles(layout, models):
    shapes = []
    doors = []
    for h in layout["houses"]:
        model = models[h["type"]][h["variant"] % len(models[h["type"]])]
        shapes.append(village.house_footprints(h, model)["ground"])
        dx, _, dz = model["door"]
        sx, sz = h.get("sx", 1.0), h.get("sz", 1.0)
        out = village._local_to_world(h, dx * sx, dz * sz - 0.5)
        doors.append(Point(out).buffer(DOOR_CLEAR))
    for w in layout["walls"]:
        shapes.append(LineString([(w[0], w[1]), (w[2], w[3])]).buffer(GARDEN_WALL_T / 2, cap_style="flat"))
    for p in layout["props"]:
        shapes.append(Point(p[1], p[2]).buffer(0.45 if p[0] == "barrel" else 0.65))
    sizes = json.loads(village.CLUTTER_SIZES.read_text())
    for kind, x, z, yaw in layout.get("clutter", []):
        shapes.append(village.clutter_shape(kind, x, z, yaw, sizes))
    for x, z in STALLS:
        shapes.append(box(x - STALL_HALF[0], z - STALL_HALF[1], x + STALL_HALF[0], z + STALL_HALF[1]))
    shapes.append(Point(WELL[0]).buffer(WELL[1]))
    shapes.extend(Point(p).buffer(BRAZIER_RADIUS) for p in braziers())
    shapes.extend(Polygon(h) for h in layout["tunnels"]["reserve"])
    shapes.append(Polygon(village.CLIFF + [(44, -60), (-44, -60)]).buffer(CLIFF_MARGIN))
    gx, gz = layout["mine_portal"]
    shapes.append(box(gx - PORTAL_HALF, gz - 1.0, gx + PORTAL_HALF, gz + PORTAL_APRON))
    shapes.append(box(-BELFRY_HALF, -BELFRY_HALF, BELFRY_HALF, BELFRY_HALF))
    doors.append(Point(0.0, -BELFRY_HALF - 0.5).buffer(DOOR_CLEAR))
    walk = BELFRY_HALF + BELFRY_WALK
    doors.append(box(-walk, -walk, walk, walk).difference(box(-BELFRY_HALF, -BELFRY_HALF, BELFRY_HALF, BELFRY_HALF)))
    doors.append(Point(0.0, 0.0).buffer(SPAWN_RADIUS + SPAWN_CLEAR).difference(Point(0.0, 0.0).buffer(SPAWN_RADIUS - SPAWN_CLEAR)))
    doors.append(box(-PLAYER_ROW, PLAYER_Z - SPAWN_CLEAR, PLAYER_ROW, PLAYER_Z + SPAWN_CLEAR))
    for x, z, _ in layout.get("signposts", []):
        shapes.append(Point(x, z).buffer(SIGNPOST_CLEAR))
    for lantern in layout.get("lanterns", []):
        shapes.append(Point(lantern[0], lantern[1]).buffer(0.3))
    return shapes, doors


def footprint(x, z, yaw, prop_box, depth=None, back=0.0):
    cx, _, cz, w, _, d = prop_box
    if depth is not None:
        cz, d = cz - d / 2 - back - depth / 2, depth
    ox = cx * math.cos(yaw) + cz * math.sin(yaw)
    oz = -cx * math.sin(yaw) + cz * math.cos(yaw)
    return village.house_polygon(x + ox, z + oz, -yaw, w, d)


def walkable_ground():
    with tempfile.TemporaryDirectory() as tmp:
        out = Path(tmp) / "navmesh.json"
        subprocess.run(
            ["godot", "--headless", "--path", str(ROOT / "game"), "-s", str(NAVMESH_EXPORT), "--", str(out)],
            check=True,
            capture_output=True,
        )
        mesh = json.loads(out.read_text())
    verts = mesh["vertices"]
    polys = []
    for poly in mesh["polygons"]:
        if all(-GROUND_BAND < verts[i][1] < 1.0 + GROUND_BAND for i in poly):
            polys.append(Polygon([(verts[i][0], verts[i][2]) for i in poly]).buffer(0.01))
    return unary_union(polys)


def free_part(sx, sz, ground, prop=None):
    free = ground if prop is None else ground.difference(prop.buffer(AGENT))
    stand = Point(sx, sz)
    for part in getattr(free, "geoms", [free]):
        if part.distance(stand) < REACH:
            return part
    return Point(sx, sz).buffer(0.01)


def links(part, targets):
    return sum(1 for t in targets if part.distance(t) < TARGET_REACH)


def best_spot(sx, sz, prop_box, solid, blocked, others, ground, targets):
    for clear in STAND_CLEARS:
        found = _best_spot(sx, sz, prop_box, solid, blocked, others, ground, targets, Point(sx, sz).buffer(clear))
        if found is not None:
            return found
    return None


def _best_spot(sx, sz, prop_box, solid, blocked, others, ground, targets, stand):
    region = free_part(sx, sz, ground)
    before = region.area
    reached = links(region, targets)
    best = None
    for step in range(36):
        phi = math.radians(step * 10)
        for turn in range(-4, 5):
            yaw = phi + math.pi + math.radians(turn * 10)
            for k in range(30):
                r = 0.5 + k * 0.05
                x, z = sx + math.sin(phi) * r, sz + math.cos(phi) * r
                shape = footprint(x, z, yaw, prop_box)
                if shape.intersects(stand) or shape.buffer(GAP).intersects(blocked) or shape.intersects(others):
                    continue
                after = free_part(sx, sz, ground, shape)
                if after.area < before - shape.buffer(AGENT).area - LOST_AREA or links(after, targets) < reached:
                    continue
                strip = footprint(x, z, yaw, prop_box, depth=BACK_STRIP, back=GAP)
                contact = strip.intersection(solid).area / strip.area
                score = (1.0 - contact) + 0.2 * r + 0.02 * abs(turn)
                if best is None or score < best[0]:
                    best = (score, x - sx, z - sz, yaw, shape)
                break
    return best


def main():
    layout = json.loads(LAYOUT.read_text())
    models = json.loads(MODELS.read_text())
    shapes, doors = obstacles(layout, models)
    solid = unary_union(shapes)
    blocked = unary_union(shapes + doors)
    table = json.loads(TABLE.read_text())
    spots = stations()
    ground = walkable_ground()
    targets = [d.centroid for d in doors[:-2]] + [Point(p) for p in spots.values()]
    placed = []
    for name, entry in table.items():
        sx, sz = spots[name]
        others = unary_union(placed + [Point(p).buffer(STAND_CLEAR) for n, p in spots.items() if n != name])
        found = best_spot(sx, sz, entry["box"], solid, blocked, others, ground, targets)
        if found is None:
            raise SystemExit(f"no room for the {name} task prop")
        _, dx, dz, yaw, shape = found
        entry["offset"] = [round(dx, 3), round(dz, 3)]
        entry["yaw"] = round(math.degrees(yaw) % 360, 1)
        placed.append(shape)
        print(f"{name}: offset {entry['offset']} yaw {entry['yaw']} back gap {shape.distance(solid):.2f}")
    TABLE.write_text(json.dumps(table, indent=1) + "\n")
    check = subprocess.run(["godot", "--headless", "--path", str(ROOT / "game"), "-s", str(NAV_CHECK)], capture_output=True, text=True)
    print("\n".join(line for line in check.stdout.splitlines() if line.startswith("task props")))
    if check.returncode:
        raise SystemExit("task props cut the navigation mesh")


if __name__ == "__main__":
    main()
