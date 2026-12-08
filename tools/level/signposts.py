"""Panneaux de direction : poteaux aux carrefours des rues, plaques murales aux bouches des tunnels.

python3 tools/level/signposts.py  (après village.py --dress, qui l'appelle aussi)

Chaque planche pointe le chemin le plus court vers sa destination sur le graphe des rues (ou des tunnels).\nSous terre, une plaque fléchée par destination sur chaque paroi de la bouche, à hauteur d'yeux : la caméra\nplonge, un panneau au plafond resterait hors champ.
"""

import heapq
import json
import math

from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

import village

CITY_DESTINATIONS = ("Beffroi", "Mine", "Quai", "Souterrains")
CITY_TARGETS = {"Beffroi": [(0.0, 0.0)], "Mine": [(-13.0, -30.0)], "Quai": [(29.0, 2.5)]}
STREET_SHAFTS = ("rue_basse", "porte_muree", "quai")
EXIT_NAMES = {"rue_basse": "Rue basse", "porte_muree": "Porte murée", "quai": "Quai", "mine": "Mine"}
NEAR = 12.0
POST_GAP = 5.5
POST_RADIUS = 0.35
BOARD_LENGTH = 1.5
AIM_AHEAD = 3.0
SNAP = 0.3
TUNNEL_MOUTH = 2.15
SHAFT_MOUTH = 0.9
WALL_OFFSET = 1.0
MOUTH_TURN = math.radians(35)
PLATE_TOP = -1.55
PLATE_STEP = 0.25


class Graph:
    def __init__(self):
        self.nodes = []
        self.edges = {}

    def node(self, p):
        for i, q in enumerate(self.nodes):
            if math.dist(p, q) < SNAP:
                return i
        self.nodes.append((float(p[0]), float(p[1])))
        self.edges[len(self.nodes) - 1] = set()
        return len(self.nodes) - 1

    def link(self, a, b):
        if a != b:
            self.edges[a].add(b)
            self.edges[b].add(a)

    def split(self, p, skip=None):
        best = None
        for a in list(self.edges):
            for b in self.edges[a]:
                if a < b and skip not in (a, b):
                    seg = LineString([self.nodes[a], self.nodes[b]])
                    d = seg.distance(Point(p))
                    if best is None or d < best[0]:
                        best = (d, a, b, seg)
        _, a, b, seg = best
        q = seg.interpolate(seg.project(Point(p)))
        n = self.node((q.x, q.y))
        if n not in (a, b):
            self.edges[a].discard(b)
            self.edges[b].discard(a)
            self.link(a, n)
            self.link(n, b)
        return n

    def paths(self, start):
        dist = {start: 0.0}
        prev = {}
        heap = [(0.0, start)]
        while heap:
            d, a = heapq.heappop(heap)
            if d > dist[a]:
                continue
            for b in self.edges[a]:
                nd = d + math.dist(self.nodes[a], self.nodes[b])
                if nd < dist.get(b, math.inf):
                    dist[b] = nd
                    prev[b] = a
                    heapq.heappush(heap, (nd, b))
        return dist, prev

    def route(self, start, goals):
        dist, prev = self.paths(start)
        goal = min(goals, key=lambda g: dist.get(g, math.inf))
        chain = [goal]
        while chain[-1] != start:
            chain.append(prev[chain[-1]])
        return dist[goal], [self.nodes[i] for i in reversed(chain)]


def _aim(points, ahead=AIM_AHEAD):
    line = LineString(points)
    p = line.interpolate(min(ahead, line.length))
    return math.atan2(p.y - points[0][1], p.x - points[0][0])


def street_graph(layout):
    g = Graph()
    streets = [s["points"] for s in layout["streets"].values()]
    widths = [s["width"] for s in layout["streets"].values()]
    for pts in streets:
        ids = [g.node(p) for p in pts]
        for a, b in zip(ids, ids[1:]):
            g.link(a, b)
    for k, pts in enumerate(streets):
        for p in pts:
            for j, other in enumerate(streets):
                if j != k and LineString(other).distance(Point(p)) < widths[j] / 2 and all(math.dist(p, q) >= SNAP for q in other):
                    n = g.node(p)
                    g.link(n, g.split(p, skip=n))
    square = village.square_polygon().buffer(1.0)
    hub = g.node((0.0, 0.0))
    for i, p in enumerate(g.nodes):
        if i != hub and square.contains(Point(p)):
            g.link(hub, i)
    return g


def _shaft_centre(layout, name):
    ladder = layout["tunnels"]["ladders"][name]
    edge, d, depth = ladder["edge"], ladder["dir"], ladder["depth"]
    return edge[0] + d[0] * depth / 2, edge[1] + d[1] * depth / 2


def city_targets(layout, g):
    targets = {name: [g.split(p) if name != "Beffroi" else g.node(p) for p in pts] for name, pts in CITY_TARGETS.items()}
    targets["Souterrains"] = [g.split(_shaft_centre(layout, s)) for s in STREET_SHAFTS]
    return targets


def _keep_out(layout):
    sizes = json.loads(village.CLUTTER_SIZES.read_text())
    shapes = [village.house_bodies(layout).buffer(-0.2)]
    shapes += [village.clutter_shape(k, x, z, y, sizes) for k, x, z, y in layout.get("clutter", [])]
    shapes += [Point(p[1], p[2]).buffer(0.6) for p in layout["props"]]
    shapes += [Polygon(p) for p in layout["tunnels"]["reserve"]]
    shapes += [LineString([(w[0], w[1]), (w[2], w[3])]).buffer(0.3) for w in layout["walls"]]
    shapes += [Point(x, z).buffer(village.SPOT_RADIUS + 0.4) for _, x, z in village.spots()]
    shapes += [Point(p).buffer(1.0) for p in layout["waypoints"]]
    shapes += [Point(-19.5, 12.5).buffer(1.2), Point(0, 0).buffer(4.0)]
    shapes += [Polygon([(layout["river_x"] - 1.0, -40), (60, -40), (60, 40), (layout["river_x"] - 1.0, 40)])]
    shapes += [Point(x, z).buffer(1.6) for x, z in ((-5, -5), (5, -5), (-5.5, 4.5))]
    return unary_union(shapes)


def _uppers(layout):
    found = []
    for h in layout["houses"]:
        model = village.MODEL_DATA[h["type"]][h["variant"] % len(village.MODEL_DATA[h["type"]])]
        fp = village.house_footprints(h, model)
        found.append(unary_union([fp["ground"], fp["upper"], fp["roof"]]))
    return unary_union(found)


def _gap_bisector(headings):
    hs = sorted(h % math.tau for h in headings)
    gaps = [((hs[(i + 1) % len(hs)] - hs[i]) % math.tau or math.tau, hs[i]) for i in range(len(hs))]
    size, start = max(gaps)
    return start + size / 2


def _place_post(node, headings, keep_out, uppers, walk):
    base = _gap_bisector(headings)
    for turn in (0.0, 0.35, -0.35, 0.7, -0.7, 1.1, -1.1):
        for r in (2.6, 2.2, 1.8, 1.4, 3.0, 1.0, 0.6):
            x = node[0] + math.cos(base + turn) * r
            z = node[1] + math.sin(base + turn) * r
            post = Point(x, z).buffer(POST_RADIUS)
            if post.intersects(keep_out) or not walk.contains(post):
                continue
            arms = unary_union([LineString([(x, z), (x + math.cos(h) * BOARD_LENGTH, z + math.sin(h) * BOARD_LENGTH)]).buffer(0.08) for h in headings])
            if arms.intersects(uppers):
                continue
            return x, z
    return None


def city(layout):
    g = street_graph(layout)
    targets = city_targets(layout, g)
    keep_out = _keep_out(layout)
    uppers = _uppers(layout)
    plazas = [Point(c).buffer(r) for c, r in village.PLAZAS.values()]
    walk = unary_union([village.square_polygon(), *village.street_shapes().values(), *plazas]).buffer(-0.2)
    hub = g.node((0.0, 0.0))
    spots = [i for i, e in g.edges.items() if i != hub and (len(e) >= 3 or hub in e)]
    posts = []
    for i in sorted(spots, key=lambda i: (hub in g.edges[i], math.dist(g.nodes[i], (0, 0)))):
        node = g.nodes[i]
        if any(math.dist(node, (p[0], p[1])) < POST_GAP for p in posts):
            continue
        boards = []
        for name in CITY_DESTINATIONS:
            length, path = g.route(i, targets[name])
            if length >= NEAR:
                boards.append([name, _aim(path)])
        if len(boards) < 2:
            continue
        spot = _place_post(node, [b[1] for b in boards] + [math.atan2(n[1] - node[1], n[0] - node[0]) for n in (g.nodes[j] for j in g.edges[i])], keep_out, uppers, walk)
        if spot is None:
            print("signposts: no room at", node)
            continue
        posts.append([round(spot[0], 3), round(spot[1], 3), [[name, round(h, 3)] for name, h in boards]])
    return posts


def tunnel_graph(layout):
    g = Graph()
    for line in layout["tunnels"]["lines"]:
        ids = [g.node(p) for p in line]
        for a, b in zip(ids, ids[1:]):
            g.link(a, b)
    return g


def _plates(group, base, heading, rows, turn=0.0):
    found = []
    side = (-math.sin(heading), math.cos(heading))
    for k in (-1, 1):
        x = base[0] + side[0] * k * WALL_OFFSET
        z = base[1] + side[1] * k * WALL_OFFSET
        normal = math.atan2(-side[1] * k, -side[0] * k)
        twist = -turn * k
        for row, (name, tip) in enumerate(rows):
            found.append([group, round(x, 3), round(PLATE_TOP - row * PLATE_STEP, 3), round(z, 3), round(normal + twist, 3), round(tip + twist, 3), name])
    return found


def tunnels(layout):
    g = tunnel_graph(layout)
    exits = {}
    for name in layout["tunnels"]["ladders"]:
        centre = _shaft_centre(layout, name)
        exits[name] = min(range(len(g.nodes)), key=lambda i: math.dist(g.nodes[i], centre))
    plates = []
    for i, links in g.edges.items():
        if len(links) < 3:
            continue
        node = g.nodes[i]
        for j in sorted(links):
            heading = math.atan2(g.nodes[j][1] - node[1], g.nodes[j][0] - node[0])
            names = [EXIT_NAMES[n] for n, goal in exits.items() if g.route(i, [goal])[1][1] == g.nodes[j]]
            base = (node[0] + math.cos(heading) * TUNNEL_MOUTH, node[1] + math.sin(heading) * TUNNEL_MOUTH)
            plates += _plates(len({p[0] for p in plates}), base, heading, [(n, heading) for n in names], MOUTH_TURN)
    for name, goal in exits.items():
        node = g.nodes[goal]
        nxt = g.nodes[next(iter(g.edges[goal]))]
        heading = math.atan2(nxt[1] - node[1], nxt[0] - node[0])
        base = (node[0] + math.cos(heading) * SHAFT_MOUTH, node[1] + math.sin(heading) * SHAFT_MOUTH)
        rows = [(EXIT_NAMES[name], heading + math.pi)] + [(EXIT_NAMES[n], heading) for n in exits if n != name]
        plates += _plates(len({p[0] for p in plates}), base, heading, rows)
    return plates


def main():
    layout = json.loads(village.OUT.read_text())
    layout["signposts"] = city(layout)
    layout["tunnels"]["signs"] = tunnels(layout)
    village.OUT.write_text(json.dumps(layout, indent=1, ensure_ascii=False) + "\n")
    print(f"{len(layout['signposts'])} poteaux en ville, {len(layout['tunnels']['signs'])} plaques sous terre -> {village.OUT}")


if __name__ == "__main__":
    main()
