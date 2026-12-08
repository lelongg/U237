import math

from shapely.geometry import LineString, Point, Polygon, box
from shapely.affinity import rotate, translate
from shapely.ops import unary_union

TUNNEL_FLOOR = -3.0
TUNNEL_HEIGHT = 2.4
TUNNEL_WIDTH = 2.6
STAIR_WIDTH = 1.4
STAIR_RUN = 5.0
SHAFT_LENGTH = 1.4
PARAPET = 0.9
LINTEL_T = 0.25
SHAFT_INDOOR_TOP = -2.2
SHAFT_OVERLAP = 0.3
LANTERN_ALONG = 0.9
LANTERN_BASE = TUNNEL_FLOOR - 0.3
LANTERN_GLASS = (0.56, 2.28)
WALL_T = 0.4
GROUND_TOP = 0.0
GROUND_BOTTOM = -0.5
GROUND_RECT = (-46.0, -40.0, 32.0, 44.0)

STAIRS = {
    "rue_basse": ((-12.0, 3.31), (-0.916, 0.4)),
    "porte_muree": ((0.9, 27.1), (0.0, -1.0)),
    "quai": ((29.0, -4.0), (0.0, -1.0)),
    "mine": ((-10.3, -49.5), (1.0, 0.0)),
}
TUNNEL_LINES = [
    [(-13.6, -26.5), (-21.0, -14.0), (-21.0, 5.7), (-17.5, 5.7), "rue_basse"],
    [(-21.0, 5.7), (-21.0, 10.5), (0.9, 10.5), (8.0, 10.5), (25.0, -9.5), (29.0, -9.5), "quai"],
    ["mine", (-5.2, -49.5), (-5.2, -44.0), (-13.6, -26.5)],
    ["porte_muree", (0.9, 10.5)],
]
OUTLET = ((29.0, -9.5), (31.2, -9.5))
TUNNEL_LIGHTS = [(-21.0, -2.0), (-5.0, 10.5), (17.0, 0.0), (-17.5, -20.0), (-8.6, -37.4), (0.9, 16.5)]

MINE_PORTAL_WIDTH = 3.2
MINE_HEIGHT = 3.2
MINE_LINE = [(-13.0, -32.6), (-13.0, -41.0), (-10.0, -46.0)]
MINE_CHAMBER = ((-10.0, -48.5), 7.0, 6.0)
MINE_LIGHTS = [(-13.0, -34.0), (-13.0, -39.5), (-11.5, -44.0), (-10.0, -48.5)]


def _unit(v):
    n = math.hypot(*v)
    return (v[0] / n, v[1] / n)


def stair(name):
    (cx, cz), d = STAIRS[name]
    d = _unit(d)
    bottom = (cx + d[0] * STAIR_RUN / 2, cz + d[1] * STAIR_RUN / 2)
    top = (bottom[0] - d[0] * SHAFT_LENGTH, bottom[1] - d[1] * SHAFT_LENGTH)
    return top, bottom, d


def _rect(a, b, width):
    return LineString([a, b]).buffer(width / 2, cap_style="flat")


def stair_shaft(name):
    top, bottom, _ = stair(name)
    return _rect(top, bottom, STAIR_WIDTH)


def stair_reserve(name):
    (cx, cz), d = STAIRS[name]
    d = _unit(d)
    a = (cx - d[0] * STAIR_RUN / 2, cz - d[1] * STAIR_RUN / 2)
    b = (cx + d[0] * STAIR_RUN / 2, cz + d[1] * STAIR_RUN / 2)
    return _rect(a, b, STAIR_WIDTH)


def tunnel_lines():
    return [[stair(p)[1] if isinstance(p, str) else p for p in raw] for raw in TUNNEL_LINES]


def _bottoms():
    return [stair(n)[1] for n in STAIRS]


def _is_bottom(p):
    return any(math.hypot(p[0] - b[0], p[1] - b[1]) < 0.01 for b in _bottoms())


def _into_shaft(p, other):
    if not _is_bottom(p):
        return p
    length = math.hypot(p[0] - other[0], p[1] - other[1])
    return (p[0] + (p[0] - other[0]) / length * SHAFT_OVERLAP, p[1] + (p[1] - other[1]) / length * SHAFT_OVERLAP)


def joints():
    seen = []
    for pts in tunnel_lines():
        for p in pts:
            if not _is_bottom(p) and p not in seen:
                seen.append(p)
    return seen


def tunnel_floor_plan():
    parts = []
    for pts in tunnel_lines():
        for a, b in zip(pts, pts[1:]):
            parts.append(_rect(_into_shaft(a, b), _into_shaft(b, a), TUNNEL_WIDTH))
    for p in joints():
        parts.append(Point(p).buffer(TUNNEL_WIDTH / 2, cap_style="square"))
    parts.append(_rect(OUTLET[0], OUTLET[1], TUNNEL_WIDTH))
    corridor = unary_union(parts)
    shafts = unary_union([stair_shaft(n) for n in STAIRS])
    return corridor, shafts


def _edges(poly):
    rings = [poly.exterior] + list(poly.interiors)
    for ring in rings:
        c = list(ring.coords)
        for a, b in zip(c, c[1:]):
            if math.hypot(b[0] - a[0], b[1] - a[1]) > 0.05:
                yield a, b


def _wall(a, b, inside, y0, y1, t=WALL_T):
    length = math.hypot(b[0] - a[0], b[1] - a[1])
    ux, uz = (b[0] - a[0]) / length, (b[1] - a[1]) / length
    nx, nz = -uz, ux
    mx, mz = (a[0] + b[0]) / 2, (a[1] + b[1]) / 2
    if inside.contains(Point(mx + nx * 0.05, mz + nz * 0.05)):
        nx, nz = -nx, -nz
    ext = []
    for p, s in ((a, -1), (b, 1)):
        q = (p[0] + ux * s * t, p[1] + uz * s * t)
        cap = Polygon([p, q, (q[0] + nx * t, q[1] + nz * t), (p[0] + nx * t, p[1] + nz * t)])
        ext.append(0.0 if cap.intersection(inside).area > 1e-4 else t / 2)
    shift = (ext[1] - ext[0]) / 2
    cx, cz = mx + nx * t / 2 + ux * shift, mz + nz * t / 2 + uz * shift
    return [round(cx, 3), round((y0 + y1) / 2, 3), round(cz, 3), round(length + ext[0] + ext[1], 3), round(y1 - y0, 3), round(t, 3), round(math.atan2(-uz, ux), 4), 0.0]


def _flat(a, b, width, y0, y1):
    length = math.hypot(b[0] - a[0], b[1] - a[1])
    ux, uz = (b[0] - a[0]) / length, (b[1] - a[1]) / length
    return [round((a[0] + b[0]) / 2, 3), round((y0 + y1) / 2, 3), round((a[1] + b[1]) / 2, 3), round(length, 3), round(y1 - y0, 3), round(width, 3), round(math.atan2(-uz, ux), 4), 0.0]


def _square(p, size, y0, y1):
    return [round(p[0], 3), round((y0 + y1) / 2, 3), round(p[1], 3), size, round(y1 - y0, 3), size, 0.0, 0.0]


def tunnels():
    corridor, shafts = tunnel_floor_plan()
    plan = unary_union([corridor, shafts])
    ceiling = TUNNEL_FLOOR + TUNNEL_HEIGHT
    solids, floors, ceilings, rails, indoor = [], [], [], [], []
    for a, b in _edges(plan):
        mid = Point((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        on_shaft = shafts.boundary.distance(mid) < 0.02
        top_edge = any(Point(stair(n)[0]).distance(mid) < 0.05 for n in STAIRS)
        if top_edge:
            solids.append(_wall(a, b, plan, TUNNEL_FLOOR - 0.5, GROUND_TOP - 0.02))
        elif on_shaft:
            solids.append(_wall(a, b, plan, TUNNEL_FLOOR - 0.5, GROUND_TOP, 0.25))
        else:
            solids.append(_wall(a, b, plan, TUNNEL_FLOOR - 0.5, GROUND_BOTTOM))
    for pts in tunnel_lines():
        for a, b in zip(pts, pts[1:]):
            floors.append(_flat(a, b, TUNNEL_WIDTH + 0.2, TUNNEL_FLOOR - 0.5, TUNNEL_FLOOR))
            ceilings.append(_flat(a, b, TUNNEL_WIDTH + 0.2, ceiling, GROUND_BOTTOM))
            indoor.append(_flat(a, b, TUNNEL_WIDTH, TUNNEL_FLOOR, ceiling))
    for p in joints():
        floors.append(_square(p, TUNNEL_WIDTH + 0.2, TUNNEL_FLOOR - 0.5, TUNNEL_FLOOR))
        ceilings.append(_square(p, TUNNEL_WIDTH + 0.2, ceiling, GROUND_BOTTOM))
        indoor.append(_square(p, TUNNEL_WIDTH, TUNNEL_FLOOR, ceiling))
    floors.append(_flat(*OUTLET, TUNNEL_WIDTH + 0.2, TUNNEL_FLOOR - 0.5, TUNNEL_FLOOR))
    ceilings.append(_flat(*OUTLET, TUNNEL_WIDTH + 0.2, ceiling, GROUND_BOTTOM))
    ladders = {}
    lanterns, lantern_lights = [], []
    for n in STAIRS:
        top, bottom, d = stair(n)
        floors.append(_flat(top, bottom, STAIR_WIDTH + 0.2, TUNNEL_FLOOR - 0.5, TUNNEL_FLOOR))
        indoor.append(_flat(top, bottom, STAIR_WIDTH, TUNNEL_FLOOR, SHAFT_INDOOR_TOP))
        side = (-d[1] * (STAIR_WIDTH / 2 + LINTEL_T), d[0] * (STAIR_WIDTH / 2 + LINTEL_T))
        a = (bottom[0] + d[0] * LINTEL_T / 2 - side[0], bottom[1] + d[1] * LINTEL_T / 2 - side[1])
        b = (bottom[0] + d[0] * LINTEL_T / 2 + side[0], bottom[1] + d[1] * LINTEL_T / 2 + side[1])
        solids.append(_flat(a, b, LINTEL_T, TUNNEL_FLOOR + TUNNEL_HEIGHT, GROUND_TOP))
        rails.append(_flat(a, b, LINTEL_T, GROUND_TOP, GROUND_TOP + PARAPET))
        for sign in (-1, 1):
            off = (-d[1] * sign * (STAIR_WIDTH + LINTEL_T) / 2, d[0] * sign * (STAIR_WIDTH + LINTEL_T) / 2)
            rails.append(_flat((top[0] + off[0], top[1] + off[1]), (bottom[0] + off[0], bottom[1] + off[1]), LINTEL_T, GROUND_TOP, GROUND_TOP + PARAPET))
        lx, lz = -d[1], d[0]
        wall = (bottom[0] + d[0] * LANTERN_ALONG + lx * TUNNEL_WIDTH / 2, bottom[1] + d[1] * LANTERN_ALONG + lz * TUNNEL_WIDTH / 2)
        lanterns.append([round(wall[0], 3), round(LANTERN_BASE, 3), round(wall[1], 3), round(math.atan2(lx, lz), 4)])
        reach, height = LANTERN_GLASS
        lantern_lights.append([round(wall[0] - lx * reach, 3), round(LANTERN_BASE + height, 3), round(wall[1] - lz * reach, 3)])
        ladders[n] = {"edge": [round(top[0], 3), round(top[1], 3)], "dir": [round(d[0], 4), round(d[1], 4)], "width": STAIR_WIDTH, "depth": SHAFT_LENGTH}
    rubble = [OUTLET[1][0] - 0.8, TUNNEL_FLOOR + TUNNEL_HEIGHT / 2, OUTLET[1][1], 1.6, TUNNEL_HEIGHT, TUNNEL_WIDTH, 0.0, 0.0]
    return {
        "ground": ground_boxes(),
        "solids": solids + floors + ceilings + [rubble],
        "rails": rails,
        "lanterns": lanterns,
        "lantern_lights": lantern_lights,
        "floors": floors,
        "ceilings": ceilings,
        "indoor": indoor,
        "holes": [[[round(x, 3), round(z, 3)] for x, z in stair_shaft(n).exterior.coords[:4]] for n in STAIRS],
        "reserve": [[[round(x, 3), round(z, 3)] for x, z in stair_reserve(n).exterior.coords[:4]] for n in STAIRS],
        "lights": [[x, TUNNEL_FLOOR + 2.0, z] for x, z in TUNNEL_LIGHTS],
        "ladders": ladders,
        "lines": tunnel_lines(),
        "outlet": OUTLET,
    }


def mine():
    parts = [_rect(a, b, MINE_PORTAL_WIDTH) for a, b in zip(MINE_LINE, MINE_LINE[1:])]
    parts += [Point(p).buffer(MINE_PORTAL_WIDTH / 2, cap_style="square") for p in MINE_LINE[1:]]
    (cx, cz), w, d = MINE_CHAMBER
    parts.append(box(cx - w / 2, cz - d / 2, cx + w / 2, cz + d / 2))
    plan = unary_union(parts)
    mouth = MINE_LINE[0]
    solids, indoor = [], []
    for a, b in _edges(plan):
        mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        if abs(mid[1] - mouth[1]) < 0.05:
            continue
        solids.append(_wall(a, b, plan, -0.5, MINE_HEIGHT + 0.5, 0.6))
    for a, b in zip(MINE_LINE, MINE_LINE[1:]):
        solids.append(_flat(a, b, MINE_PORTAL_WIDTH + 0.4, -0.5, 0.0))
        solids.append(_flat(a, b, MINE_PORTAL_WIDTH + 0.4, MINE_HEIGHT, MINE_HEIGHT + 0.5))
        indoor.append(_flat(a, b, MINE_PORTAL_WIDTH, 0.0, MINE_HEIGHT))
    for p in MINE_LINE[1:]:
        solids.append(_square(p, MINE_PORTAL_WIDTH + 0.4, -0.5, 0.0))
        solids.append(_square(p, MINE_PORTAL_WIDTH + 0.4, MINE_HEIGHT, MINE_HEIGHT + 0.5))
    solids += _floor_around((cx - w / 2 - 0.2, cz - d / 2 - 0.2, cx + w / 2 + 0.2, cz + d / 2 + 0.2), stair_shaft("mine").bounds)
    solids.append([cx, MINE_HEIGHT + 0.25, cz, w + 0.4, 0.5, d + 0.4, 0.0, 0.0])
    indoor.append([cx, MINE_HEIGHT / 2, cz, w, MINE_HEIGHT, d, 0.0, 0.0])
    return {
        "solids": solids,
        "indoor": indoor,
        "plan": [list(plan.exterior.coords)],
        "line": MINE_LINE,
        "chamber": MINE_CHAMBER,
        "lights": [[x, 2.4, z] for x, z in MINE_LIGHTS],
        "cut": [mouth[0] - MINE_PORTAL_WIDTH / 2, mouth[0] + MINE_PORTAL_WIDTH / 2],
    }


def _floor_around(rect, hole):
    x0, z0, x1, z1 = rect
    hx0, hz0, hx1, hz1 = hole
    strips = [(x0, z0, hx0, z1), (hx1, z0, x1, z1), (hx0, z0, hx1, hz0), (hx0, hz1, hx1, z1)]
    return [
        [round((a + c) / 2, 3), -0.25, round((b + e) / 2, 3), round(c - a, 3), 0.5, round(e - b, 3), 0.0, 0.0]
        for a, b, c, e in strips
        if c - a > 0.01 and e - b > 0.01
    ]


def ground_boxes():
    x0, z0, x1, z1 = GROUND_RECT
    shafts = [stair_shaft(n) for n in STAIRS]
    holes = sorted(sh.bounds for sh in shafts)
    xs = sorted({x0, x1} | {h[0] for h in holes} | {h[2] for h in holes})
    boxes = []
    y = (GROUND_TOP + GROUND_BOTTOM) / 2
    hy = GROUND_TOP - GROUND_BOTTOM
    for a, b in zip(xs, xs[1:]):
        cuts = sorted((h[1], h[3]) for h in holes if h[0] < (a + b) / 2 < h[2])
        z = z0
        for c0, c1 in cuts + [(z1, z1)]:
            if c0 - z > 0.01:
                boxes.append([round((a + b) / 2, 3), y, round((z + c0) / 2, 3), round(b - a, 3), hy, round(c0 - z, 3), 0.0, 0.0])
            z = max(z, c1)
    for sh in shafts:
        c = list(sh.exterior.coords)
        for a, b in zip(c, c[1:]):
            length = math.hypot(b[0] - a[0], b[1] - a[1])
            boxes.append(_wall(a, b, sh, GROUND_BOTTOM, GROUND_TOP, length / 2 + 0.1))
    return boxes
