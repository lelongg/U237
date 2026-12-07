import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import kit  # noqa: E402
from mathutils import Vector  # noqa: E402
from kit import export, grime, join_all, lathe, rock, segment  # noqa: E402

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")

HOUSE_BUDGET = 5000
LANDMARK_BUDGET = 8000
WALL_BUDGET = 1500
SKYLINE_BUDGET = 12000

HOUSE_WIDTH = 3.4
HOUSE_LENGTH = 10.0
GROUND_FLOOR = 2.8
UPPER_FLOOR = 2.5
PITCH = math.radians(55)
TIMBER = 0.16
PROUD = 0.05

WALL_SEGMENT = 6.25
WALL_HEIGHT = 8.0
WALL_THICKNESS = 1.0

X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))

CUBE_FACES = ((0, 4, 6, 2), (1, 3, 7, 5), (0, 1, 5, 4), (2, 6, 7, 3), (0, 2, 3, 1), (4, 5, 7, 6))


class Builder:
    def __init__(self, rnd):
        self.verts = []
        self.faces = []
        self.mats = []
        self.rnd = rnd

    def obox(self, center, e1, e2, e3, half, mat, jitter=0.0):
        e1, e2, e3 = Vector(e1).normalized(), Vector(e2).normalized(), Vector(e3).normalized()
        if e1.cross(e2).dot(e3) < 0:
            e3 = -e3
        c = Vector(center)
        base = len(self.verts)
        for i in range(8):
            sx = 1 if i & 1 else -1
            sy = 1 if i & 2 else -1
            sz = 1 if i & 4 else -1
            v = c + e1 * (sx * half[0]) + e2 * (sy * half[1]) + e3 * (sz * half[2])
            if jitter:
                v += Vector((self.rnd.uniform(-1, 1), self.rnd.uniform(-1, 1), self.rnd.uniform(-1, 1))) * jitter
            self.verts.append(v)
        for f in CUBE_FACES:
            self.faces.append(tuple(base + i for i in f))
            self.mats.append(mat)

    def box(self, center, size, mat, jitter=0.0):
        self.obox(center, X, Y, Z, (size[0] / 2, size[1] / 2, size[2] / 2), mat, jitter)

    def beam(self, a, b, normal, width, depth, mat, jitter=0.0):
        a, b, n = Vector(a), Vector(b), Vector(normal).normalized()
        axis = b - a
        side = n.cross(axis).normalized()
        self.obox((a + b) / 2, axis, side, n, (axis.length / 2, width / 2, depth / 2), mat, jitter)

    def poly(self, verts, faces, mat):
        base = len(self.verts)
        self.verts.extend(Vector(v) for v in verts)
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.mats.append(mat)

    def prism(self, outline, z0, z1, mat):
        n = len(outline)
        verts = [(x, y, z0) for x, y in outline] + [(x, y, z1) for x, y in outline]
        faces = [tuple(reversed(range(n))), tuple(range(n, 2 * n))]
        faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        self.poly(verts, faces, mat)

    def build(self, name):
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        order = []
        for m in self.mats:
            if m not in order:
                order.append(m)
        for m in order:
            mesh.materials.append(kit._mats[m])
        for poly_, m in zip(mesh.polygons, self.mats):
            poly_.material_index = order.index(m)
            poly_.use_smooth = False
        mesh.validate()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        return obj


class Facade:
    def __init__(self, origin, u, n):
        self.o, self.u, self.n = Vector(origin), Vector(u), Vector(n)

    def at(self, s, z, d=0.0):
        return self.o + self.u * s + Z * z + self.n * d


def frame_member(b, f, s0, z0, s1, z1, width=TIMBER, mat="timber"):
    b.beam(f.at(s0, z0, PROUD - 0.04), f.at(s1, z1, PROUD - 0.04), f.n, width, 0.08, mat, jitter=0.008)


def window(b, f, s, z, w, h, lit, shutters):
    b.box(f.at(s, z + h / 2, 0.0), _sized(f, w, h, 0.04), "window_lit" if lit else "glass")
    for ds in (-w / 2, w / 2):
        frame_member(b, f, s + ds, z - 0.05, s + ds, z + h + 0.05, 0.1)
    frame_member(b, f, s - w / 2 - 0.05, z, s + w / 2 + 0.05, z, 0.12)
    frame_member(b, f, s - w / 2 - 0.05, z + h, s + w / 2 + 0.05, z + h, 0.12)
    b.beam(f.at(s, z, 0.03), f.at(s, z + h, 0.03), f.n, 0.04, 0.03, "timber")
    b.beam(f.at(s - w / 2, z + h * 0.6, 0.03), f.at(s + w / 2, z + h * 0.6, 0.03), f.n, 0.04, 0.03, "timber")
    if shutters:
        b.beam(f.at(s - w / 2 - 0.1, z - 0.06, 0.09), f.at(s + w / 2 + 0.1, z - 0.06, 0.09), f.n, 0.06, 0.18, "wood_dark")
        for side in (-1, 1):
            c = s + side * (w / 2 + 0.12 + w / 4)
            b.obox(f.at(c, z + h / 2, 0.07), f.u, Z, f.n, (w / 4, h / 2, 0.025), "wood_dark", jitter=0.006)


def _sized(f, w, h, d):
    if abs(f.u.x) > 0.5:
        return (w, d, h)
    return (d, w, h)


def timber_floor(b, f, width, z0, h, rnd, windows, lit_chance, brace_chance=0.7, bay=1.15):
    bays = max(2, round(width / bay))
    bw = width / bays
    frame_member(b, f, -0.02, z0 + 0.1, width + 0.02, z0 + 0.1, 0.2)
    frame_member(b, f, -0.02, z0 + h - 0.1, width + 0.02, z0 + h - 0.1, 0.2)
    rail = z0 + 0.85
    frame_member(b, f, 0, rail, width, rail, 0.12)
    for i in range(bays + 1):
        frame_member(b, f, i * bw, z0 + 0.2, i * bw, z0 + h - 0.2, 0.18 if i in (0, bays) else TIMBER)
    for i in range(bays):
        s0, s1 = i * bw, (i + 1) * bw
        if i in windows:
            window(b, f, (s0 + s1) / 2, rail + 0.12, bw - 0.4, h - 1.35, rnd.random() < lit_chance, rnd.random() < 0.5)
            if rnd.random() < 0.6:
                frame_member(b, f, s0 + 0.05, z0 + 0.2, (s0 + s1) / 2, rail, 0.1)
                frame_member(b, f, s1 - 0.05, z0 + 0.2, (s0 + s1) / 2, rail, 0.1)
        elif rnd.random() < brace_chance:
            if rnd.random() < 0.5:
                frame_member(b, f, s0, z0 + 0.2, s1, z0 + h - 0.2, 0.14)
            else:
                frame_member(b, f, s0, z0 + 0.2, (s0 + s1) / 2, z0 + h - 0.2, 0.12)
                frame_member(b, f, s1, z0 + 0.2, (s0 + s1) / 2, z0 + h - 0.2, 0.12)
        else:
            frame_member(b, f, s0, rail, s1, z0 + h - 0.2, 0.12)
            frame_member(b, f, s1, rail, s0, z0 + h - 0.2, 0.12)


def quoins(b, x, y, z0, z1, sx, sy, rnd):
    z = z0
    k = 0
    while z < z1 - 0.2:
        h = rnd.uniform(0.28, 0.36)
        long_x = k % 2 == 0
        size = (0.5 if long_x else 0.28, 0.28 if long_x else 0.5, h - 0.03)
        b.box((x - sx * (size[0] / 2 - 0.03), y - sy * (size[1] / 2 - 0.03), z + h / 2), size, "stone", jitter=0.01)
        z += h
        k += 1


def ground_floor(b, w, length, h, rnd, door_s, door_front, shop, stone):
    sides = [Facade((sx * w / 2, -sx * length / 2, 0), sx * Y, sx * X) for sx in (-1, 1)]
    front = Facade((-w / 2, length / 2, 0), X, Y)
    back = Facade((w / 2, -length / 2, 0), -X, -Y)
    if stone:
        b.box((0, 0, h / 2), (w, length, h), "stone")
        b.box((0, 0, 0.15), (w + 0.12, length + 0.12, 0.3), "stone", jitter=0.01)
        for sx in (-1, 1):
            for sy in (-1, 1):
                quoins(b, sx * (w / 2 + 0.03), sy * (length / 2 + 0.03), 0.3, h, sx, sy, rnd)
    else:
        b.box((0, 0, h / 2), (w, length, h), "plaster")
        b.box((0, 0, 0.25), (w + 0.1, length + 0.1, 0.5), "stone", jitter=0.01)
        for f in sides:
            timber_floor(b, f, length, 0.45, h - 0.45, rnd, set(), 0.0, brace_chance=0.8, bay=1.4)
        for f in (front, back):
            frame_member(b, f, 0.0, h - 0.1, w, h - 0.1, 0.2)
            frame_member(b, f, 0.0, 0.55, w, 0.55, 0.16)
            for s in (0.0, w):
                frame_member(b, f, s, 0.5, s, h - 0.1, 0.2)
    for f, has_door in ((front, True), (back, door_front)):
        s = door_s if has_door else w - door_s
        if has_door:
            b.box(f.at(s, 1.05, 0.02), _sized(f, 0.95, 2.1, 0.06), "wood_dark", jitter=0.004)
            for ds in (-0.55, 0.55):
                b.box(f.at(s + ds, 1.1, 0.06), _sized(f, 0.16, 2.2, 0.14), "timber", jitter=0.006)
            b.box(f.at(s, 2.28, 0.08), _sized(f, 1.5, 0.22, 0.18), "stone", jitter=0.01)
            b.box(f.at(s, 0.04, 0.25), _sized(f, 1.3, 0.08, 0.5), "stone", jitter=0.01)
            for z in (0.6, 1.5):
                b.box(f.at(s - 0.1, z, 0.06), _sized(f, 0.5, 0.05, 0.02), "iron")
        ws = w - 0.75 if s < w / 2 else 0.75
        if shop and f is front:
            b.box(f.at(ws, 1.45, 0.02), _sized(f, 1.0, 1.1, 0.04), "glass")
            b.box(f.at(ws, 0.85, 0.25), _sized(f, 1.2, 0.08, 0.5), "wood_dark", jitter=0.005)
            b.box(f.at(ws, 2.05, 0.06), _sized(f, 1.3, 0.12, 0.14), "timber", jitter=0.005)
        else:
            b.box(f.at(ws, 1.55, 0.02), _sized(f, 0.55, 0.7, 0.04), "window_lit" if rnd.random() < 0.3 else "glass")
            b.box(f.at(ws, 1.95, 0.06), _sized(f, 0.8, 0.16, 0.12), "stone", jitter=0.01)
            for side in (-1, 1):
                b.box(f.at(ws + side * 0.42, 1.55, 0.05), _sized(f, 0.28, 0.75, 0.05), "wood_dark", jitter=0.005)
    for f in sides if stone else ():
        for k in range(2):
            s = length * (0.3 + 0.4 * k) + rnd.uniform(-0.6, 0.6)
            b.box(f.at(s, 1.7, 0.02), _sized(f, 0.4, 0.55, 0.04), "glass")
            b.box(f.at(s, 2.05, 0.06), _sized(f, 0.6, 0.14, 0.12), "stone", jitter=0.01)


def roof(b, w, length, eave_z, mat, rnd, ruined=False):
    ox, oy, t = 0.32, 0.35, 0.14
    rh = (w / 2) * math.tan(PITCH)
    ridge = eave_z + rh
    lr = length + 2 * oy
    slope_len = (w / 2 + ox) / math.cos(PITCH)
    for sx in (-1, 1):
        down = Vector((sx * math.cos(PITCH), 0, -math.sin(PITCH)))
        normal = Vector((sx * math.sin(PITCH), 0, math.cos(PITCH)))
        top = Vector((0, 0, ridge)) + normal * (t / 2)
        if ruined and sx > 0:
            for a, bb in ((0.0, 0.3), (0.82, 1.0)):
                c = top + down * (slope_len * (a + bb) / 2)
                b.obox(c, Y, down, normal, (lr / 2 - 0.4 * (a == 0), slope_len * (bb - a) / 2, t / 2), mat, jitter=0.04)
            c = top + down * (slope_len * 0.56) + Y * (lr * 0.3)
            b.obox(c, Y, down, normal, (lr * 0.2, slope_len * 0.26, t / 2), mat, jitter=0.05)
            for i in range(9):
                y = -lr / 2 + 0.6 + i * (lr - 1.2) / 8
                p0 = Vector((0, y, ridge - 0.08))
                p1 = p0 + down * (slope_len - 0.1)
                if i == 4:
                    p1 = p0 + down * (slope_len * 0.6) + Vector((0, 0.3, -0.4))
                b.beam(p0, p1, normal, 0.1, 0.12, "timber", jitter=0.02)
            for k in (0.45, 0.65):
                p = top + down * (slope_len * k) - normal * 0.12
                b.beam(p - Y * (lr / 2 - 0.5), p + Y * rnd.uniform(-1.0, 1.5), normal, 0.06, 0.04, "wood_dark", jitter=0.02)
        else:
            c = top + down * (slope_len / 2)
            b.obox(c, Y, down, normal, (lr / 2, slope_len / 2, t / 2), mat)
            for i in range(1, 6):
                p = top + down * (slope_len * i / 6) + normal * (t / 2)
                b.beam(p - Y * (lr / 2), p + Y * (lr / 2), down, 0.025, 0.08, mat, jitter=0.01)
        for sy in (-1, 1):
            p0 = Vector((0, sy * (lr / 2 + 0.03), ridge + 0.1))
            p1 = p0 + down * (slope_len + 0.05)
            b.beam(p0, p1, Y * sy, 0.22, 0.06, "timber", jitter=0.01)
    b.obox((0, 0, ridge + t * 0.9), Y, Vector((1, 0, 1)), Vector((-1, 0, 1)), (lr / 2 + 0.02, 0.12, 0.12), mat)
    for sy in (-1, 1):
        y = sy * length / 2
        b.poly([(-w / 2, y, eave_z), (w / 2, y, eave_z), (0, y, ridge)], [(0, 1, 2) if sy > 0 else (2, 1, 0)], "plaster")
        b.poly([(-w / 2, y - sy * 0.12, eave_z), (w / 2, y - sy * 0.12, eave_z), (0, y - sy * 0.12, ridge)], [(2, 1, 0) if sy > 0 else (0, 1, 2)], "plaster")
        f = Facade((-w / 2, y, 0), X, Y) if sy > 0 else Facade((w / 2, y, 0), -X, -Y)
        frame_member(b, f, 0, eave_z + 0.08, w, eave_z + 0.08, 0.18)
        frame_member(b, f, w / 2, eave_z + 0.15, w / 2, ridge - 0.25, 0.16)
        collar = eave_z + rh * 0.45
        half = (w / 2) * (1 - 0.45) - 0.1
        frame_member(b, f, w / 2 - half, collar, w / 2 + half, collar, 0.14)
        for side in (-1, 1):
            frame_member(b, f, w / 2 + side * (w / 2 - 0.15), eave_z + 0.15, w / 2 + side * 0.25, collar - 0.08, 0.12)
        if rnd.random() < 0.7:
            window(b, f, w / 2, collar + 0.12, 0.45, 0.55, rnd.random() < 0.35, False)
    return ridge


def chimney(b, x, y, z0, top, rnd):
    b.box((x, y, (z0 + top) / 2), (0.6, 0.8, top - z0), "stone", jitter=0.01)
    b.box((x, y, top + 0.06), (0.74, 0.94, 0.12), "stone", jitter=0.01)
    for dy in (-0.18, 0.18):
        segment((x, y + dy, top + 0.1), (x, y + dy, top + 0.4), 0.09, "iron", r1=0.07, verts=6)


def house(name, floors, roof_mat, seed, jetty=0.22, ruined=False, chimney_at=None, shop=False, sign=False, lean=0.015, stone=True):
    kit.reset(seed=seed)
    rnd = random.Random(seed)
    b = Builder(rnd)
    w, length = HOUSE_WIDTH, HOUSE_LENGTH
    ground_floor(b, w, length, GROUND_FLOOR, rnd, w * rnd.choice((0.3, 0.7)), rnd.random() < 0.5, shop, stone)
    z = GROUND_FLOOR
    lk = length
    for k in range(floors):
        lk = length + 2 * jetty * (k + 1)
        for sy in (-1, 1):
            for i in range(int(w / 0.6) + 1):
                x = -w / 2 + 0.12 + i * (w - 0.24) / int(w / 0.6)
                b.box((x, sy * (lk / 2 - jetty / 2 + 0.05), z - 0.06), (0.14, jetty + 0.25, 0.14), "timber", jitter=0.006)
        b.box((0, 0, z + UPPER_FLOOR / 2), (w, lk, UPPER_FLOOR), "plaster")
        front = Facade((-w / 2, lk / 2, 0), X, Y)
        back = Facade((w / 2, -lk / 2, 0), -X, -Y)
        for f in (front, back):
            bays = max(2, round(w / 1.15))
            wins = {rnd.randrange(bays)} if bays > 2 else {0, bays - 1}
            if rnd.random() < 0.5:
                wins = set(range(bays)) - {rnd.randrange(bays)}
            timber_floor(b, f, w, z, UPPER_FLOOR, rnd, wins, 0.3)
        for sx in (-1, 1):
            f = Facade((sx * w / 2, -sx * lk / 2, 0), sx * Y, sx * X)
            bays = max(2, round(lk / 1.4))
            wins = {i for i in range(bays) if rnd.random() < 0.25}
            timber_floor(b, f, lk, z, UPPER_FLOOR, rnd, wins, 0.2, bay=1.4)
        z += UPPER_FLOOR
    ridge = roof(b, w, lk, z, roof_mat, rnd, ruined)
    if chimney_at is not None:
        cx = w * 0.18
        chimney(b, cx, chimney_at * lk / 2, z - 0.5, ridge - (cx / (w / 2)) * (ridge - z) + 0.9, rnd)
    if sign:
        f = Facade((-w / 2, length / 2, 0), X, Y)
        s = w - 0.3
        b.beam(f.at(s, 2.55, 0.0), f.at(s, 2.55, 0.9), Z, 0.05, 0.05, "iron")
        b.beam(f.at(s, 2.2, 0.0), f.at(s, 2.55, 0.55), X, 0.03, 0.03, "iron")
        b.obox(f.at(s, 2.2, 0.6), f.n, Z, f.u, (0.3, 0.22, 0.03), "wood_dark", jitter=0.01)
    obj = b.build(name)
    eave = z
    for v in obj.data.vertices:
        if v.co.z > GROUND_FLOOR:
            v.co.x += (v.co.z - GROUND_FLOOR) * lean
        if v.co.z > eave + 0.05:
            t = min(1.0, (v.co.z - eave) / (ridge - eave))
            v.co.z -= 0.14 * t * (1 - (2 * v.co.y / (lk + 0.7)) ** 2)
    finish_building(name, f"{name}.gltf", HOUSE_BUDGET, height=2.5)
    return eave


def finish_building(name, file_name, budget, ground_dark=0.45, height=2.5):
    obj = join_all(name)
    grime(obj, ground_dark=ground_dark, noise=0.12, height=height)
    export(out_dir, file_name, budget)


def arch_window(b, f, s, z, w, h, mat="glass", depth=0.02, trim="stone"):
    b.box(f.at(s, z + h / 2, depth), _sized(f, w, h, 0.04), mat)
    r = w / 2 + 0.12
    steps = 7
    for i in range(steps):
        a0 = math.pi * i / steps
        a1 = math.pi * (i + 1) / steps
        p0 = f.at(s + math.cos(a0) * r, z + h + math.sin(a0) * r * 0.9, 0.08)
        p1 = f.at(s + math.cos(a1) * r, z + h + math.sin(a1) * r * 0.9, 0.08)
        b.beam(p0, p1, f.n, 0.22, 0.16, trim, jitter=0.008)
    for ds in (-r, r):
        b.beam(f.at(s + ds, z - 0.05, 0.08), f.at(s + ds, z + h, 0.08), f.n, 0.22, 0.16, trim, jitter=0.008)
    b.box(f.at(s, z - 0.08, 0.1), _sized(f, w + 0.5, 0.14, 0.2), trim, jitter=0.008)
    if w > 0.6:
        for i in range(steps):
            a = math.pi * (i + 0.5) / steps
            b.box(f.at(s + math.cos(a) * (w / 2) * 0.98, z + h + math.sin(a) * (w / 2) * 0.88, depth), _sized(f, w / steps * 1.4, 0.2, 0.04), mat)


def belfry():
    kit.reset(seed=11)
    rnd = random.Random(11)
    b = Builder(rnd)
    s = 4.0
    shaft_top = 10.4
    stage_top = 13.6
    b.box((0, 0, 0.35), (s + 0.5, s + 0.5, 0.7), "stone", jitter=0.01)
    b.box((0, 0, shaft_top / 2), (s, s, shaft_top), "stone")
    for sx in (-1, 1):
        for sy in (-1, 1):
            for k, (z0, z1, d) in enumerate(((0.7, 4.2, 0.55), (4.2, 7.6, 0.4), (7.6, 9.8, 0.25))):
                c = Vector((sx * (s / 2 + d / 2 - 0.25), sy * (s / 2 + d / 2 - 0.25), (z0 + z1) / 2))
                b.box(c, (d + 0.3, d + 0.3, z1 - z0), "stone", jitter=0.01)
                b.box(c + Vector((0, 0, (z1 - z0) / 2 + 0.06)), (d + 0.4, d + 0.4, 0.12), "stone", jitter=0.01)
    for z in (4.2, 7.6, shaft_top):
        b.box((0, 0, z), (s + 0.24, s + 0.24, 0.18), "stone", jitter=0.01)
    faces = [
        Facade((-s / 2, s / 2, 0), X, Y),
        Facade((s / 2, -s / 2, 0), -X, -Y),
        Facade((s / 2, s / 2, 0), -Y, X),
        Facade((-s / 2, -s / 2, 0), Y, -X),
    ]
    front = faces[0]
    b.box(front.at(s / 2, 1.25, 0.02), _sized(front, 1.3, 2.5, 0.06), "wood_dark", jitter=0.004)
    for z in (0.7, 1.6, 2.2):
        b.box(front.at(s / 2, z, 0.06), _sized(front, 1.2, 0.06, 0.03), "iron")
    arch_window(b, front, s / 2, 0.0, 1.3, 2.5, mat="wood_dark", depth=0.02)
    for i, f in enumerate(faces):
        arch_window(b, f, s / 2, 5.0, 0.35, 1.3, mat="window_lit" if i == 0 else "glass")
        if i > 0:
            arch_window(b, f, s / 2, 1.6, 0.3, 1.0)
    pier = 0.7
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * (s / 2 - pier / 2), sy * (s / 2 - pier / 2), (shaft_top + stage_top) / 2), (pier, pier, stage_top - shaft_top), "stone", jitter=0.01)
    b.box((0, 0, shaft_top + 0.15), (s - 0.2, s - 0.2, 0.3), "stone")
    for f in faces:
        open_w = s - 2 * pier
        for i in range(9):
            a0 = math.pi * i / 9
            a1 = math.pi * (i + 1) / 9
            r = open_w / 2
            p0 = f.at(s / 2 + math.cos(a0) * r, stage_top - 1.4 + math.sin(a0) * 1.0, -0.2)
            p1 = f.at(s / 2 + math.cos(a1) * r, stage_top - 1.4 + math.sin(a1) * 1.0, -0.2)
            b.beam(p0, p1, f.n, 0.3, 0.4, "stone", jitter=0.008)
        b.beam(f.at(pier, stage_top - 0.2, -0.2), f.at(s - pier, stage_top - 0.2, -0.2), f.n, 0.4, 0.4, "stone")
        for ds in (-1, 1):
            p = f.at(s / 2 + ds * open_w / 2 * 0.72, stage_top - 0.6, -0.2)
            b.box(p - Z * 0.2, (0.4, 0.4, 0.4), "stone", jitter=0.01)
        b.beam(f.at(pier, shaft_top + 1.0, -0.15), f.at(s - pier, shaft_top + 1.0, -0.15), f.n, 0.12, 0.12, "timber", jitter=0.01)
        for k in range(5):
            x = pier + (k + 0.5) * open_w / 5
            b.beam(f.at(x, shaft_top + 0.3, -0.15), f.at(x, shaft_top + 1.0, -0.15), f.n, 0.06, 0.06, "timber", jitter=0.01)
    b.box((0, 0, stage_top + 0.2), (s + 0.4, s + 0.4, 0.4), "stone", jitter=0.01)
    for f in faces:
        for k in range(8):
            b.box(f.at(0.25 + k * (s - 0.5) / 7 + 0.0, stage_top + 0.15, 0.25), _sized(f, 0.18, 0.22, 0.22), "stone", jitter=0.01)
    b.beam((-s / 2 + 0.4, 0, stage_top - 0.55), (s / 2 - 0.4, 0, stage_top - 0.55), Z, 0.24, 0.24, "timber", jitter=0.01)
    spire_base = stage_top + 0.4
    spire_top = spire_base + 6.8
    n = 8
    r0 = s / 2 + 0.25
    ring = [(math.cos(math.tau * (i + 0.5) / n) * r0 / math.cos(math.pi / n), math.sin(math.tau * (i + 0.5) / n) * r0 / math.cos(math.pi / n)) for i in range(n)]
    ring2 = [(x * 0.82, y * 0.82) for x, y in ring]
    verts = [(x, y, spire_base) for x, y in ring] + [(x, y, spire_base + 1.2) for x, y in ring2] + [(0, 0, spire_top)]
    faces_ = [tuple(reversed(range(n)))]
    faces_ += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    faces_ += [(n + i, n + (i + 1) % n, 2 * n) for i in range(n)]
    b.poly(verts, faces_, "slate")
    for i in range(n):
        x, y = ring2[i]
        b.beam((x, y, spire_base + 1.2), (0, 0, spire_top - 0.2), Vector((x, y, 1.5)), 0.12, 0.08, "slate", jitter=0.01)
    for i in range(4):
        a = math.tau * i / 4
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        c = d * 1.55 + Z * (spire_base + 1.9)
        b.obox(c, side, Z, d, (0.32, 0.4, 0.25), "timber", jitter=0.01)
        b.obox(c + d * 0.26, side, Z, d, (0.2, 0.28, 0.02), "window_lit" if i == 0 else "glass")
        for sgn in (-1, 1):
            b.beam(c + Z * 0.85 - d * 0.25, c + Z * 0.35 + side * sgn * 0.45 + d * 0.3, side * sgn + Z, 0.9, 0.06, "slate", jitter=0.01)
    obj = b.build("env_belfry")
    bell = lathe(
        "bell",
        [(0.0, 0.0), (0.62, 0.0), (0.66, 0.08), (0.52, 0.3), (0.42, 0.7), (0.38, 1.0), (0.2, 1.1), (0.0, 1.12)],
        "bronze",
        segments=14,
        location=(0, 0, stage_top - 2.05),
    )
    segment((0, 0, stage_top - 0.95), (0, 0, stage_top - 0.55), 0.06, "iron", verts=6)
    segment((0, 0, spire_top - 0.1), (0, 0, spire_top + 1.4), 0.04, "iron", verts=6)
    segment((-0.35, 0, spire_top + 0.95), (0.35, 0, spire_top + 0.95), 0.035, "iron", verts=6)
    rock((0, 0, spire_top), 0.12, "iron", subdiv=1, squash=1.0, jitter=0.0)
    del obj, bell
    finish_building("env_belfry", "env_belfry.gltf", LANDMARK_BUDGET, height=3.0)


def wall_body(b, length, rnd, height=WALL_HEIGHT):
    t = WALL_THICKNESS
    b.box((0, 0, height / 2), (length, t, height), "stone")
    b.box((0, 0.06, 0.45), (length, t + 0.12, 0.9), "stone", jitter=0.01)
    b.box((0, 0.04, height - 1.6), (length, t + 0.08, 0.16), "stone", jitter=0.01)
    merlon = 0.9
    count = round(length / (merlon * 2))
    step = length / count
    for i in range(count):
        x = -length / 2 + step * (i + 0.5)
        b.box((x, -0.3, height + 0.55), (merlon, 0.4, 1.1), "stone", jitter=0.015)
        b.box((x, -0.3, height + 1.13), (merlon + 0.06, 0.46, 0.08), "stone", jitter=0.01)
    b.box((0, 0.35, height + 0.3), (length, 0.3, 0.6), "stone", jitter=0.01)
    for i in range(int(length / 1.6)):
        x = -length / 2 + 0.8 + i * 1.6 + rnd.uniform(-0.2, 0.2)
        z = rnd.choice((2.4, 4.6, height - 2.4))
        b.box((x, t / 2 + 0.005, z), (0.22, 0.02, 0.22), "coal")
    for i in range(int(length / 0.9)):
        x = -length / 2 + 0.45 + i * 0.9
        b.box((x, t / 2 + 0.08, height - 1.45), (0.25, 0.16, 0.18), "stone", jitter=0.01)


def wall_segment(variant):
    kit.reset(seed=40 + variant)
    rnd = random.Random(40 + variant)
    b = Builder(rnd)
    wall_body(b, WALL_SEGMENT, rnd)
    if variant == 1:
        for k in range(3):
            x = -1.8 + k * 1.8
            b.beam((x, 0.52, 0.0), (x + rnd.uniform(-0.1, 0.1), 0.52, 3.2), Y, 0.18, 0.12, "timber", jitter=0.02)
        for z in (0.8, 2.4):
            b.beam((-2.3, 0.6, z), (2.3, 0.6, z + rnd.uniform(-0.05, 0.05)), Y, 0.22, 0.05, "wood_dark", jitter=0.02)
        b.beam((-2.2, 0.62, 0.3), (2.1, 0.62, 3.0), Y, 0.16, 0.05, "wood_dark", jitter=0.02)
    if variant == 2:
        for x0 in (-1.6, 1.4):
            for k in range(rnd.randint(4, 7)):
                rock((x0 + rnd.uniform(-0.8, 0.8), rnd.uniform(0.6, 0.85), 0.1), rnd.uniform(0.15, 0.3), "stone", subdiv=1)
        b.box((0.2, 0.505, 5.2), (1.6, 0.02, 1.0), "coal")
        segment((-0.9, 0.56, 6.1), (-0.9, 0.56, 3.6), 0.02, "iron", verts=4)
        segment((-0.9, 0.56, 3.6), (0.6, 0.56, 3.3), 0.02, "iron", verts=4)
    build_and_export(b, f"env_wall_{variant}", WALL_BUDGET)


def build_and_export(b, name, budget, height=2.5):
    b.build(name)
    finish_building(name, f"{name}.gltf", budget, height=height)


def wall_tower():
    kit.reset(seed=50)
    rnd = random.Random(50)
    b = Builder(rnd)
    s, h = 5.0, 11.0
    b.box((0, 0, h / 2), (s, s, h), "stone")
    b.box((0, 0, 0.6), (s + 0.4, s + 0.4, 1.2), "stone", jitter=0.01)
    b.box((0, 0, h - 0.1), (s + 0.3, s + 0.3, 0.25), "stone", jitter=0.01)
    faces = [
        Facade((-s / 2, s / 2, 0), X, Y),
        Facade((s / 2, -s / 2, 0), -X, -Y),
        Facade((s / 2, s / 2, 0), -Y, X),
        Facade((-s / 2, -s / 2, 0), Y, -X),
    ]
    for f in faces:
        for k in range(4):
            sx = 0.35 + k * (s - 0.7) / 3
            b.box(f.at(sx, h + 0.15, 0.1), _sized(f, 0.7 if k % 3 == 0 else 0.6, 0.3, 0.4), "stone", jitter=0.01)
            b.box(f.at(sx, h + 0.8, 0.1), _sized(f, 0.7 if k % 3 == 0 else 0.6, 1.0, 0.4), "stone", jitter=0.015)
        for i in range(6):
            b.box(f.at(0.4 + i * (s - 0.8) / 5, h - 0.45, 0.12), _sized(f, 0.22, 0.4, 0.24), "stone", jitter=0.01)
        for z in (3.5, 7.0):
            b.box(f.at(s / 2, z, 0.01), _sized(f, 0.16, 1.1, 0.04), "glass")
            b.box(f.at(s / 2, z + 0.62, 0.04), _sized(f, 0.5, 0.14, 0.1), "stone", jitter=0.01)
    build_and_export(b, "env_wall_tower", WALL_BUDGET * 2)


def wall_gate():
    kit.reset(seed=60)
    rnd = random.Random(60)
    b = Builder(rnd)
    length = WALL_SEGMENT
    wall_body(b, length, rnd, height=WALL_HEIGHT + 1.5)
    gw, gh = 4.2, 4.6
    f = Facade((-length / 2, WALL_THICKNESS / 2, 0), X, Y)
    s0 = length / 2
    for i in range(int(gw / 0.3)):
        x = s0 - gw / 2 + 0.15 + i * 0.3
        top = gh + math.sqrt(max(0.0, (gw / 2) ** 2 - (x - s0) ** 2)) * 0.6 - 0.1
        b.beam(f.at(x, 0.0, 0.05), f.at(x + rnd.uniform(-0.02, 0.02), top, 0.05), f.n, 0.28, 0.06, "wood_dark", jitter=0.01)
    for z in (0.9, 2.6, 4.2):
        b.beam(f.at(s0 - gw / 2, z, 0.12), f.at(s0 + gw / 2, z + rnd.uniform(-0.08, 0.08), 0.12), f.n, 0.22, 0.08, "timber", jitter=0.02)
    b.beam(f.at(s0 - gw / 2 + 0.2, 0.5, 0.17), f.at(s0 + gw / 2 - 0.2, 4.0, 0.17), f.n, 0.2, 0.06, "timber", jitter=0.02)
    b.beam(f.at(s0 + gw / 2 - 0.2, 0.5, 0.17), f.at(s0 - gw / 2 + 0.2, 4.0, 0.17), f.n, 0.2, 0.06, "timber", jitter=0.02)
    r = gw / 2 + 0.25
    for i in range(11):
        a0 = math.pi * i / 11
        a1 = math.pi * (i + 1) / 11
        p0 = f.at(s0 + math.cos(a0) * r, gh + math.sin(a0) * r * 0.6, 0.12)
        p1 = f.at(s0 + math.cos(a1) * r, gh + math.sin(a1) * r * 0.6, 0.12)
        b.beam(p0, p1, f.n, 0.45, 0.24, "stone", jitter=0.01)
    for ds in (-r, r):
        b.beam(f.at(s0 + ds, 0.0, 0.12), f.at(s0 + ds, gh, 0.12), f.n, 0.45, 0.24, "stone", jitter=0.01)
    for sx in (-1, 1):
        cx = sx * (gw / 2 + 1.3)
        th = WALL_HEIGHT + 4.0
        b.box((cx, -1.1, th / 2), (2.4, 3.2, th), "stone")
        b.box((cx, -1.1, 0.6), (2.8, 3.6, 1.2), "stone", jitter=0.01)
        b.box((cx, 0.5 - 0.2, WALL_HEIGHT + 2.0), (2.4, 0.4, 4.0), "stone")
        for k in range(3):
            for kk in range(3):
                b.box((cx - 0.8 + k * 0.8, -1.1 - 1.2 + kk * 1.2, th + 0.5), (0.55, 0.55, 1.0), "stone", jitter=0.015)
        b.box((cx, 0.52, th - 2.5), (0.2, 0.04, 1.0), "glass")
    segment((-1.1, 0.62, gh + 1.9), (1.1, 0.62, gh + 1.9), 0.03, "iron", verts=4)
    b.obox((0, 0.56, gh + 1.4), X, Z, Y, (0.9, 0.5, 0.03), "wood", jitter=0.01)
    b.beam((-0.6, 0.6, gh + 1.0), (0.6, 0.6, gh + 1.8), Y, 0.1, 0.02, "coal")
    b.beam((0.6, 0.6, gh + 1.0), (-0.6, 0.6, gh + 1.8), Y, 0.1, 0.02, "coal")
    for sx in (-1, 1):
        x = sx * (gw / 2 + 0.9)
        segment((x, 0.6, gh + 0.2), (x, 0.6, gh + 0.6), 0.05, "iron", verts=6)
    build_and_export(b, "env_wall_gate", LANDMARK_BUDGET // 2)


def rubble():
    kit.reset(seed=70)
    rnd = random.Random(70)
    b = Builder(rnd)
    for i in range(18):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(0, 1.0)
        z = max(0.1, 0.9 - r * 0.7) * rnd.uniform(0.6, 1.0)
        rock((math.cos(a) * r * 1.0, math.sin(a) * r * 1.2, z * 0.6), rnd.uniform(0.25, 0.5), "stone", subdiv=1, squash=0.6)
    for i in range(5):
        a = rnd.uniform(0, math.tau)
        p0 = Vector((math.cos(a) * 1.1, math.sin(a) * 1.3, 0.1))
        p1 = Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(1.0, 1.7)))
        b.beam(p0, p1, Vector((-math.sin(a), math.cos(a), 0)), 0.16, 0.16, "timber", jitter=0.02)
    for i in range(6):
        c = Vector((rnd.uniform(-0.9, 0.9), rnd.uniform(-1.0, 1.0), rnd.uniform(0.3, 0.9)))
        tilt = Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), 1)).normalized()
        b.obox(c, X, tilt.cross(X), tilt, (0.25, 0.18, 0.012), rnd.choice(("slate", "tiles")))
    build_and_export(b, "env_rubble", HOUSE_BUDGET // 2, height=1.0)


def sky_house(b, x, y, base, w, length, h, rot, rnd):
    c, s = math.cos(rot), math.sin(rot)
    u = Vector((c, s, 0))
    v = Vector((-s, c, 0))
    center = Vector((x, y, base))
    b.obox(center + Z * (h / 2), u, v, Z, (w / 2, length / 2, h / 2), "plaster")
    b.obox(center + Z * 1.2, u, v, Z, (w / 2 + 0.05, length / 2 + 0.05, 1.2), "stone")
    rh = w / 2 * math.tan(PITCH)
    ridge = center + Z * (h + rh)
    for sx in (-1, 1):
        eave = center + u * (sx * (w / 2 + 0.3)) + Z * (h - 0.2)
        mid = (eave + ridge) / 2
        b.obox(mid, v, ridge - eave, u * sx * -1, (length / 2 + 0.3, (ridge - eave).length / 2, 0.1), rnd.choice(("slate", "slate", "tiles")))
    for sy in (-1, 1):
        p = [center + u * (-w / 2) + v * (sy * length / 2) + Z * h, center + u * (w / 2) + v * (sy * length / 2) + Z * h, center + v * (sy * length / 2) + Z * (h + rh)]
        b.poly(p, [(0, 1, 2) if sy > 0 else (2, 1, 0)], "plaster")
    for k in range(int(h / 2.6)):
        if rnd.random() < 0.35:
            sy = rnd.choice((-1, 1))
            p = center + v * (sy * (length / 2 + 0.02)) + u * rnd.uniform(-w / 4, w / 4) + Z * (3.4 + k * 2.6)
            b.obox(p, u, Z, v, (0.3, 0.45, 0.02), "window_lit")


def terrain(b, inner):
    step, half = 6.0, 84.0
    n = int(2 * half / step)
    verts = []
    for j in range(n + 1):
        for i in range(n + 1):
            x, y = -half + i * step, -half + j * step
            r = math.hypot(x, y)
            verts.append((x, y, (r - inner) * 0.35 - 1.3 + rnd_terrain.uniform(-0.3, 0.3)))
    faces = []
    for j in range(n):
        for i in range(n):
            x, y = -half + (i + 0.5) * step, -half + (j + 0.5) * step
            if max(abs(x), abs(y)) < 22:
                continue
            a = j * (n + 1) + i
            faces.append((a, a + 1, a + n + 2, a + n + 1))
    b.poly(verts, faces, "cobble")


rnd_terrain = random.Random(81)


def skyline():
    kit.reset(seed=80)
    rnd = random.Random(80)
    b = Builder(rnd)
    inner = 29.0
    for i in range(70):
        a = math.tau * i / 70 + rnd.uniform(-0.03, 0.03)
        r = rnd.uniform(inner, inner + 26)
        x, y = math.cos(a) * r, math.sin(a) * r
        if max(abs(x), abs(y)) < inner:
            continue
        base = (r - inner) * 0.35 - 1.0
        sky_house(b, x, y, base, rnd.uniform(4, 6), rnd.uniform(6, 10), rnd.uniform(8, 13), a + rnd.choice((0, math.pi / 2)), rnd)
    for a, r, h in ((0.6, 48, 26), (2.4, 52, 22), (4.1, 46, 30)):
        x, y = math.cos(a) * r, math.sin(a) * r
        base = (r - inner) * 0.35 - 1.0
        b.box((x, y, base + h / 2), (5, 5, h), "stone")
        n = 4
        tip = Vector((x, y, base + h + 8))
        corners = [Vector((x + sx * 3, y + sy * 3, base + h)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        b.poly([*corners, tip], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], "slate")
        b.box((x, y + 2.52, base + h - 4), (0.6, 0.05, 1.8), "window_lit")
        del n
    mx, my = math.cos(5.3) * 58, math.sin(5.3) * 58
    base = (58 - inner) * 0.35 - 1.0
    head = 20.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.beam((mx + sx * 3.5, my + sy * 3.5, base), (mx + sx * 1.2, my + sy * 1.2, base + head), Vector((sx, -sy, 0)), 0.5, 0.5, "timber")
    for z in (5, 10, 15):
        k = 1.2 + (3.5 - 1.2) * (1 - z / head)
        for sx, sy, ex, ey in ((-1, -1, 1, -1), (1, -1, 1, 1), (1, 1, -1, 1), (-1, 1, -1, -1)):
            b.beam((mx + sx * k, my + sy * k, base + z), (mx + ex * k, my + ey * k, base + z), Z, 0.3, 0.3, "timber")
    b.beam((mx - 6, my + 2, base), (mx, my, base + head - 1), Vector((1, 1, 0)), 0.4, 0.4, "timber")
    terrain(b, inner)
    b.build("env_skyline")
    wheel = lathe("wheel", [(2.6, -0.15), (2.9, -0.15), (2.9, 0.15), (2.6, 0.15), (2.6, -0.15)], "iron", segments=16, smooth=False, caps=False)
    wheel.rotation_euler = (math.pi / 2, 0, 5.3)
    wheel.location = (mx, my, base + head + 1.0)
    for i in range(4):
        a = math.tau * i / 8
        d = Vector((math.cos(a) * math.cos(5.3 + math.pi / 2), math.cos(a) * math.sin(5.3 + math.pi / 2), math.sin(a))) * 2.7
        segment(Vector((mx, my, base + head + 1.0)) - d, Vector((mx, my, base + head + 1.0)) + d, 0.08, "iron", verts=4)
    for i in range(14):
        a = rnd.uniform(4.6, 6.0)
        r = rnd.uniform(60, 72)
        rock((math.cos(a) * r, math.sin(a) * r, 4.0), rnd.uniform(5, 9), "stone", subdiv=1, squash=0.8)
    finish_building("env_skyline", "env_skyline.gltf", SKYLINE_BUDGET, ground_dark=0.6, height=8.0)


def ground():
    kit.reset(seed=90)
    rnd = random.Random(90)
    half = 25.0
    n = 25
    verts, faces = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            x = -half + 2 * half * i / n
            y = -half + 2 * half * j / n
            verts.append((x, y, rnd.uniform(-0.01, 0.01) if 0 < i < n and 0 < j < n else 0.0))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i
            faces.append((a, a + 1, a + n + 2, a + n + 1))
    obj = kit.poly("env_ground", verts, faces, "cobble")
    obj = join_all("env_ground")
    mesh = obj.data
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    mesh.color_attributes.active_color = layer
    tint = kit._tints["cobble"]
    for poly_ in mesh.polygons:
        for li in poly_.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            k = _street_light(co.x, co.y) * random.Random(hash((round(co.x), round(co.y)))).uniform(0.85, 1.05)
            layer.data[li].color = tuple(max(0.0, min(1.0, k * c)) for c in tint) + (1.0,)
    export(out_dir, "env_ground.gltf", HOUSE_BUDGET)


def _street_light(x, y):
    m = max(abs(x), abs(y))
    if m < 8.0:
        return 1.0
    if m > 23.0:
        return 0.6
    return 0.8


for build in (
    lambda: house("env_house_a", 1, "slate", 101, chimney_at=-0.4, stone=False),
    lambda: house("env_house_b", 2, "tiles", 102, chimney_at=0.3, shop=True),
    lambda: house("env_house_c", 1, "tiles", 103, ruined=True, lean=-0.02),
    lambda: house("env_house_d", 2, "slate", 104, sign=True, lean=-0.012, stone=False),
    lambda: house("env_house_e", 0, "slate", 105, jetty=0.0, chimney_at=0.0, shop=True),
    belfry,
    lambda: wall_segment(0),
    lambda: wall_segment(1),
    lambda: wall_segment(2),
    wall_tower,
    wall_gate,
    rubble,
    skyline,
    ground,
):
    build()
