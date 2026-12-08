import json
import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import kit  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
from kit import box, export, grime, join_all, lathe, rock, segment  # noqa: E402

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")

HOUSE_BUDGET = 11000
LANDMARK_BUDGET = 8000
WALL_BUDGET = 1500
SKYLINE_BUDGET = 12000

GROUND_FLOOR = 2.8
UPPER_FLOOR = 2.5
PITCH = math.radians(55)
TIMBER = 0.16
PROUD = 0.05
REVEAL = 0.14
DETAIL_HALF = 0.3
WALL_T = 0.3
BEVEL_MIN = 0.07
DOOR_W = 1.3
DOOR_H = 2.3
LEAF_CLEARANCE = 0.02
SHUTTER_INSET = 1.3
LANTERN_GAP = 0.4
LANTERN_CORBEL_GAP = 0.22
ORIEL_CAP = 1.5

WALL_SEGMENT = 6.25
WALL_HEIGHT = 8.0
WALL_THICKNESS = 1.0

X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))

CUBE_FACES = ((0, 4, 6, 2), (1, 3, 7, 5), (0, 1, 5, 4), (2, 6, 7, 3), (0, 2, 3, 1), (4, 5, 7, 6))
GRAIN = {"timber", "charred"}


class Builder:
    def __init__(self, rnd, bevel=0.0):
        self.verts = []
        self.faces = []
        self.mats = []
        self.rnd = rnd
        self.xf = Matrix.Identity(4)
        self.bevel = bevel
        self.bevelled = []
        self.face_uvs = {}
        self.detail = False
        self.details = []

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
            self.verts.append(self.xf @ v)
        if self.bevel and min(half) >= BEVEL_MIN and max(half) >= 0.6:
            self.bevelled.append(len(self.faces))
        if mat in GRAIN:
            self._grain_uvs(half, mat)
        small = self.detail or max(half) < DETAIL_HALF
        for f in CUBE_FACES:
            self.faces.append(tuple(base + i for i in f))
            self.mats.append(mat)
            self.details.append(small)

    def _grain_uvs(self, half, mat):
        tile = kit._tiles.get(mat, 1.0)
        offset = (self.rnd.random(), self.rnd.random())
        for k, f in enumerate(CUBE_FACES):
            fixed = k // 2
            a, c = [i for i in range(3) if i != fixed]
            along, across = (a, c) if half[a] >= half[c] else (c, a)
            uvs = []
            for i in f:
                signs = (1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
                uvs.append((signs[across] * half[across] / tile + offset[0], signs[along] * half[along] / tile + offset[1]))
            self.face_uvs[len(self.faces) + k] = uvs

    def box(self, center, size, mat, jitter=0.0):
        self.obox(center, X, Y, Z, (size[0] / 2, size[1] / 2, size[2] / 2), mat, jitter)

    def beam(self, a, b, normal, width, depth, mat, jitter=0.0):
        a, b, n = Vector(a), Vector(b), Vector(normal).normalized()
        axis = b - a
        side = n.cross(axis).normalized()
        self.obox((a + b) / 2, axis, side, n, (axis.length / 2, width / 2, depth / 2), mat, jitter)

    def poly(self, verts, faces, mat):
        base = len(self.verts)
        self.verts.extend(self.xf @ Vector(v) for v in verts)
        for f in faces:
            self.faces.append(tuple(base + i for i in f))
            self.mats.append(mat)
            self.details.append(self.detail)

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
        self._uvs(mesh)
        flags = mesh.attributes.new("detail", "INT", "FACE")
        flags.data.foreach_set("value", [int(d) for d in self.details])
        mesh.validate()
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(obj)
        obj["uv_done"] = True
        if self.bevelled:
            self._bevel(obj)
        return obj

    def _uvs(self, mesh):
        uv = mesh.uv_layers.new(name="UVMap")
        for poly_, m in zip(mesh.polygons, self.mats):
            custom = self.face_uvs.get(poly_.index)
            if custom:
                for li, value in zip(poly_.loop_indices, custom):
                    uv.data[li].uv = value
                continue
            tile = kit._tiles.get(m, 1.0)
            n = poly_.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for li in poly_.loop_indices:
                co = mesh.vertices[mesh.loops[li].vertex_index].co
                u, v = (co.y, co.z) if ax == 0 else (co.x, co.z) if ax == 1 else (co.x, co.y)
                uv.data[li].uv = (u / tile, v / tile)

    def _bevel(self, obj):
        mesh = obj.data
        weight = mesh.attributes.new("bevel_weight_edge", "FLOAT", "EDGE")
        edge_of = {tuple(sorted(e.vertices)): e.index for e in mesh.edges}
        for first in self.bevelled:
            for f in range(first, first + 6):
                verts = self.faces[f]
                for a, c in zip(verts, verts[1:] + verts[:1]):
                    index = edge_of.get(tuple(sorted((a, c))))
                    if index is not None:
                        weight.data[index].value = 1.0
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = self.bevel
        mod.segments = 1
        mod.limit_method = "WEIGHT"
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)


class Facade:
    def __init__(self, origin, u, n):
        self.o, self.u, self.n = Vector(origin), Vector(u), Vector(n)

    def at(self, s, z, d=0.0):
        return self.o + self.u * s + Z * z + self.n * d


def frame_member(b, f, s0, z0, s1, z1, width=TIMBER, mat="timber"):
    b.beam(f.at(s0, z0, PROUD - 0.04), f.at(s1, z1, PROUD - 0.04), f.n, width, 0.08, mat, jitter=0.008)


def pane(b, f, s, z, w, h, mat, trim="timber", depth=REVEAL, size=0.1):
    b.box(f.at(s, z + h / 2, 0.006), _sized(f, w + 0.02, h + 0.02, 0.012), mat)
    for ds in (-1, 1):
        b.box(f.at(s + ds * (w / 2 + size / 2), z + h / 2, depth / 2), _sized(f, size, h + 2 * size, depth), trim, jitter=0.004)
    b.box(f.at(s, z - size / 2, depth / 2 + 0.01), _sized(f, w + 2 * size + 0.06, size, depth + 0.02), trim, jitter=0.004)
    b.box(f.at(s, z + h + size / 2, depth / 2), _sized(f, w + 2 * size, size, depth), trim, jitter=0.004)


def window(b, f, s, z, w, h, lit, shutters):
    pane(b, f, s, z, w, h, "window_lit" if lit else "glass")
    b.beam(f.at(s, z, 0.04), f.at(s, z + h, 0.04), f.n, 0.04, 0.05, "timber")
    b.beam(f.at(s - w / 2, z + h * 0.6, 0.04), f.at(s + w / 2, z + h * 0.6, 0.04), f.n, 0.04, 0.05, "timber")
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
            window(b, f, (s0 + s1) / 2, rail + 0.12, bw - 0.4, h - 1.35, rnd.random() < lit_chance, False)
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


def _around(x0, x1, gap0, gap1):
    return [(a, c) for a, c in ((x0, gap0), (gap1, x1)) if c - a > 0.01]


def shell(b, w, length, h, door_x, mat, solids):
    t = WALL_T
    for a, c in _around(-w / 2, w / 2, door_x - DOOR_W / 2, door_x + DOOR_W / 2):
        b.box(((a + c) / 2, length / 2 - t / 2, h / 2), (c - a, t, h), mat)
        solids.append(((a + c) / 2, length / 2 - t / 2, h / 2, c - a, t, h))
    b.box((door_x, length / 2 - t / 2, (DOOR_H + h) / 2), (DOOR_W, t, h - DOOR_H), mat)
    b.box((0, -length / 2 + t / 2, h / 2), (w, t, h), mat)
    solids.append((0, -length / 2 + t / 2, h / 2, w, t, h))
    for sx in (-1, 1):
        b.box((sx * (w / 2 - t / 2), 0, h / 2), (t, length - 2 * t, h), mat)
        solids.append((sx * (w / 2 - t / 2), 0, h / 2, t, length - 2 * t, h))
    iw, il = w - 2 * t, length - 2 * t
    b.box((0, 0, 0.02), (iw, il, 0.04), "wood")
    b.box((0, 0, h - 0.02), (iw, il, 0.04), "wood_dark")
    for sx in (-1, 1):
        b.box((sx * (iw / 2 - 0.01), 0, h / 2), (0.02, il, h - 0.06), "plaster")
    b.box((0, -il / 2 + 0.01, h / 2), (iw, 0.02, h - 0.06), "plaster")
    for a, c in _around(-iw / 2, iw / 2, door_x - DOOR_W / 2, door_x + DOOR_W / 2):
        b.box(((a + c) / 2, il / 2 - 0.01, h / 2), (c - a, 0.02, h - 0.06), "plaster")
    for k in range(int(il / 0.9)):
        y = -il / 2 + 0.45 + k * 0.9
        b.box((0, y, h - 0.13), (iw, 0.14, 0.18), "timber", jitter=0.006)


def hearth(b, w, length, h, door_x, rnd, solids):
    t = WALL_T
    iw, il = w - 2 * t, length - 2 * t
    hx = -0.5 * (1 if door_x > 0 else -1) * max(0.0, iw / 2 - 1.0)
    hy = -il / 2
    scratch = Builder(rnd)
    scratch.box((hx, hy + 0.3, 0.6), (1.4, 0.6, 1.2), "stone", jitter=0.01)
    scratch.box((hx, hy + 0.32, 0.45), (0.8, 0.6, 0.7), "coal")
    scratch.box((hx, hy + 0.5, 0.12), (0.6, 0.3, 0.1), "ember")
    scratch.box((hx, hy + 0.3, 1.25), (1.6, 0.7, 0.12), "stone", jitter=0.01)
    scratch.box((hx, hy + 0.15, (1.3 + h) / 2), (0.8, 0.3, h - 1.3), "stone", jitter=0.01)
    main_rnd, b.rnd = b.rnd, random.Random(round(hx * 1000 + w * 100 + length))
    fireplace(b, hx, hy, h)
    b.rnd = main_rnd
    solids.append((hx, hy + 0.35, 0.65, 1.6, 0.7, 1.3))
    _replay_old_furniture_rnd(rnd, w, length, door_x)


def fireplace(b, hx, hy, h):
    depth, width, mouth, mouth_h, base = 0.65, 1.6, 0.9, 0.95, 0.1
    cheek = (width - mouth) / 2
    b.box((hx, hy + depth / 2 + 0.05, base / 2), (width + 0.1, depth + 0.1, base), "stone", jitter=0.008)
    for side in (-1, 1):
        b.box((hx + side * (mouth + cheek) / 2, hy + depth / 2, base + mouth_h / 2), (cheek, depth, mouth_h), "stone", jitter=0.012)
    top = base + mouth_h
    b.box((hx, hy + depth / 2 + 0.02, top + 0.12), (width + 0.06, depth + 0.06, 0.24), "stone", jitter=0.01)
    b.box((hx, hy + depth / 2 + 0.07, top + 0.28), (width + 0.26, depth + 0.16, 0.08), "wood_dark", jitter=0.004)
    b.box((hx, hy + 0.04, base + mouth_h / 2), (mouth, 0.08, mouth_h), "soot")
    b.box((hx, hy + depth / 2, top - 0.02), (mouth, depth - 0.04, 0.04), "soot")
    for side in (-1, 1):
        b.box((hx + side * (mouth / 2 - 0.01), hy + depth / 2 + 0.01, base + mouth_h / 2), (0.02, depth - 0.1, mouth_h - 0.04), "soot")
    b.box((hx, hy + depth / 2, base + 0.005), (mouth - 0.04, depth - 0.1, 0.01), "soot")
    b.box((hx, hy + 0.3, base + 0.015), (0.62, 0.32, 0.03), "ember")
    for side in (-1, 1):
        b.beam((hx - side * 0.28, hy + 0.2, base + 0.07), (hx + side * 0.24, hy + 0.42, base + 0.12), Z, 0.1, 0.1, "timber")
    shelf = top + 0.32
    b.box((hx, hy + 0.27, shelf + 0.2), (1.35, 0.54, 0.4), "stone", jitter=0.01)
    b.box((hx, hy + 0.2, (shelf + 0.4 + h) / 2), (0.95, 0.4, h - shelf - 0.4), "stone", jitter=0.01)


def door_frames(b, length, door_x, back_door):
    main_rnd, b.rnd = b.rnd, random.Random(round(door_x * 1000 + length * 10))
    inner = length / 2 - WALL_T - 0.04
    for sign in (1, -1) if back_door else (1,):
        y = sign * inner
        for side in (-1, 1):
            b.box((door_x + side * (DOOR_W / 2 + 0.07), y, DOOR_H / 2), (0.14, 0.08, DOOR_H), "timber", jitter=0.004)
        b.box((door_x, y, DOOR_H + 0.07), (DOOR_W + 0.28, 0.08, 0.14), "timber", jitter=0.004)
        if sign < 0:
            b.box((door_x, y - 0.01, DOOR_H / 2), (DOOR_W, 0.05, DOOR_H), "wood_dark", jitter=0.003)
    b.rnd = main_rnd


def _replay_old_furniture_rnd(rnd, w, length, door_x):
    b = Builder(rnd, bevel=0.0)
    t = WALL_T
    iw, il = w - 2 * t, length - 2 * t
    scrap = []
    tw, td = min(1.6, iw - 2.2), 0.8
    tx = -door_x * 0.3
    ty = rnd.uniform(-0.3, 0.2) * il / 4
    b.box((tx, ty, 0.74), (tw, td, 0.06), "wood", jitter=0.004)
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((tx + sx * (tw / 2 - 0.08), ty + sy * (td / 2 - 0.08), 0.36), (0.08, 0.08, 0.72), "wood_dark")
        b.box((tx, ty + sx * (td / 2 + 0.3), 0.42), (tw - 0.2, 0.28, 0.05), "wood")
        for ex in (-1, 1):
            b.box((tx + ex * (tw / 2 - 0.25), ty + sx * (td / 2 + 0.3), 0.2), (0.06, 0.24, 0.4), "wood_dark")
    scrap.append((tx, ty, 0.4, tw, td + 1.0, 0.8))
    bx = (iw / 2 - 0.5) * (-1 if door_x > 0 else 1)
    if il > 4.5:
        by = il / 2 - 1.4
        b.box((bx, by - 0.5, 0.22), (0.95, 1.9, 0.24), "wood_dark", jitter=0.005)
        b.box((bx, by - 0.5, 0.38), (0.85, 1.8, 0.12), "straw", jitter=0.02)
        b.box((bx, by - 1.42, 0.5), (0.95, 0.08, 0.7), "wood_dark")
        scrap.append((bx, by - 0.5, 0.3, 0.95, 1.9, 0.6))
    shx = -bx
    for z in (1.1, 1.6):
        b.box((shx * 0.99, il / 2 - 1.2, z), (0.3, 1.0, 0.04), "wood_dark")
    for k in range(3):
        b.box((shx * 0.99, il / 2 - 1.55 + k * 0.33, 1.23), (0.14, 0.14, 0.22), rnd.choice(("bronze", "sack", "iron")))


def footing(b, f, width, height, proud, rnd, start=0.0):
    b.detail = True
    s = start - 0.04
    end = start + width + 0.04
    while s < end - 0.05:
        n = min(rnd.uniform(0.5, 1.0), end - s)
        h = height * rnd.uniform(0.75, 1.35)
        d = proud * rnd.uniform(0.4, 1.5)
        c = f.at(s + n / 2, h / 2 - 0.04, d / 2 - 0.12)
        b.obox(c, f.u, Z, f.n, (n / 2 - 0.01, h / 2, 0.12 + d / 2), "stone", jitter=0.025)
        if rnd.random() < 0.15:
            r = rnd.uniform(0.08, 0.16)
            b.obox(f.at(s + rnd.uniform(0, n), r / 2 - 0.03, d + r * 0.6), f.u, Z, f.n, (r, r * 0.6, r * 0.8), "stone", jitter=0.03)
        s += n
    b.detail = False


def planks(b, f, s, z, width, height, depth, count):
    pw = width / count
    for i in range(count):
        c = s - width / 2 + pw * (i + 0.5)
        b.box(f.at(c, z + height / 2, depth / 2), _sized(f, pw - 0.008, height, depth), "timber", jitter=0.004)


def ground_floor(b, w, length, h, rnd, door_s, door_front, shop, stone, solids, furniture):
    sides = [Facade((sx * w / 2, -sx * length / 2, 0), sx * Y, sx * X) for sx in (-1, 1)]
    front = Facade((-w / 2, length / 2, 0), X, Y)
    back = Facade((w / 2, -length / 2, 0), -X, -Y)
    door_x = -w / 2 + door_s
    solids.append(door_x)
    shell(b, w, length, h, door_x, "stone" if stone else "plaster", solids)
    hearth(b, w, length, h, door_x, rnd, furniture)
    door_frames(b, length, door_x, door_front)
    gap = (door_s - DOOR_W / 2 - 0.05, door_s + DOOR_W / 2 + 0.05)
    plinth_y = 0.3 if stone else 0.5
    plinth_t = 0.12 if stone else 0.1
    footing(b, back, w, plinth_y, plinth_t, rnd)
    for f in sides:
        footing(b, f, length, plinth_y, plinth_t, rnd)
    for a, c in _around(0.0, w, *gap):
        footing(b, front, c - a, plinth_y, plinth_t, rnd, start=a)
    if stone:
        for sx in (-1, 1):
            for sy in (-1, 1):
                quoins(b, sx * (w / 2 + 0.03), sy * (length / 2 + 0.03), 0.3, h, sx, sy, rnd)
    else:
        for f in sides:
            timber_floor(b, f, length, 0.45, h - 0.45, rnd, set(), 0.0, brace_chance=0.8, bay=1.4)
        for f in (front, back):
            frame_member(b, f, 0.0, h - 0.1, w, h - 0.1, 0.2)
            for a, c in _around(0.0, w, *gap) if f is front else ((0.0, w),):
                frame_member(b, f, a, 0.55, c, 0.55, 0.16)
            for s_ in (0.0, w):
                frame_member(b, f, s_, 0.5, s_, h - 0.1, 0.2)
    openings = {"front": [], "back": []}
    leaf = None
    for f, has_door in ((front, True), (back, door_front)):
        s = door_s if has_door else w - door_s
        side = "front" if f is front else "back"
        to_x = (lambda s_: -w / 2 + s_) if f is front else (lambda s_: w / 2 - s_)
        if has_door:
            openings[side].append((to_x(s), DOOR_W / 2 + 0.25 if f is front else 0.75))
        if has_door and f is front:
            for ds in (-1, 1):
                b.box(f.at(s + ds * (DOOR_W / 2 + 0.08), 1.15, 0.06), _sized(f, 0.16, 2.3, 0.14), "timber", jitter=0.006)
            b.box(f.at(s, DOOR_H + 0.1, 0.08), _sized(f, DOOR_W + 0.5, 0.22, 0.18), "stone", jitter=0.01)
            b.box(f.at(s, 0.03, 0.0), _sized(f, DOOR_W, 0.06, WALL_T + 0.2), "stone", jitter=0.005)
            hinge = -1 if s < w / 2 else 1
            pivot = Vector((door_x + hinge * DOOR_W / 2, length / 2 - WALL_T - 0.03, 0))
            Builder(rnd).box(pivot + Vector((-hinge * 0.04, -DOOR_W * 0.45, 1.1)), (0.06, DOOR_W * 0.9, 2.15), "wood_dark", jitter=0.004)
            leaf = {"hinge": [round(pivot.x, 3), 0.0, round(-(length / 2 - WALL_T / 2), 3)], "closed_dir": [-hinge, 0, 0], "open_yaw": round(hinge * math.pi / 2, 4), "width": round(DOOR_W - LEAF_CLEARANCE, 3), "height": DOOR_H - LEAF_CLEARANCE / 2}
        elif has_door:
            planks(b, f, s, 0.03, 0.95, 2.1, 0.06, 5)
            b.box(f.at(s + 0.32, 1.05, 0.07), _sized(f, 0.06, 0.06, 0.04), "iron")
            for ds in (-0.55, 0.55):
                b.box(f.at(s + ds, 1.1, 0.06), _sized(f, 0.16, 2.2, 0.14), "timber", jitter=0.006)
            b.box(f.at(s, 2.28, 0.08), _sized(f, 1.5, 0.22, 0.18), "stone", jitter=0.01)
            for z in (0.6, 1.5):
                b.box(f.at(s - 0.1, z, 0.06), _sized(f, 0.5, 0.05, 0.02), "iron")
        ws = w - 0.75 if s < w / 2 else 0.75
        if shop and f is front:
            pane(b, f, ws, 0.9, 1.0, 1.1, "glass")
            b.box(f.at(ws, 0.85, 0.25), _sized(f, 1.2, 0.08, 0.5), "wood_dark", jitter=0.005)
            openings[side].append((to_x(ws), 0.62))
        else:
            ws = w - SHUTTER_INSET if s < w / 2 else SHUTTER_INSET
            pane(b, f, ws, 1.2, 0.55, 0.7, "window_lit" if rnd.random() < 0.3 else "glass", trim="stone", size=0.12)
            shutter = 0.55 / 2 + 0.06
            reach = 0.55 / 2 + 0.12 + 2 * shutter
            door_half = (DOOR_W / 2 + 0.25 if f is front else 0.75) if has_door else 0.0
            if not has_door or abs(ws - s) > reach + door_half + 0.05:
                for k in (-1, 1):
                    c = ws + k * (0.55 / 2 + 0.12 + shutter / 2)
                    planks(b, f, c, 1.11, shutter, 0.88, 0.04, 3)
                    for zz in (1.27, 1.83):
                        b.box(f.at(c - k * 0.04, zz, 0.075), _sized(f, shutter * 0.85, 0.04, 0.01), "iron")
            else:
                reach = 0.55 / 2 + 0.12
            openings[side].append((to_x(ws), reach))
    for f in sides if stone else ():
        for k in range(2):
            s = length * (0.3 + 0.4 * k) + rnd.uniform(-0.6, 0.6)
            pane(b, f, s, 1.425, 0.4, 0.55, "glass", trim="stone", size=0.12)
    openings["leaf"] = leaf
    return openings


def roof(b, w, length, eave_z, mat, rnd, ruined=False, pitch=PITCH):
    ox, oy, t = 0.32, 0.35, 0.14
    rh = (w / 2) * math.tan(pitch)
    ridge = eave_z + rh
    lr = length + 2 * oy
    slope_len = (w / 2 + ox) / math.cos(pitch)
    for sx in (-1, 1):
        down = Vector((sx * math.cos(pitch), 0, -math.sin(pitch)))
        normal = Vector((sx * math.sin(pitch), 0, math.cos(pitch)))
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


def roof_at(b, xf, w, length, eave_z, mat, rnd, ruined=False, pitch=PITCH):
    saved = b.xf
    b.xf = saved @ xf
    ridge = roof(b, w, length, eave_z, mat, rnd, ruined, pitch)
    b.xf = saved
    return ridge


def hip_ends(b, w, length, eave_z, ridge, mat, depth=0.32):
    lr = length + 0.7
    zb = eave_z + (ridge - eave_z) * (1 - depth)
    half = (w / 2) * depth + 0.15
    for sy in (-1, 1):
        y = sy * (lr / 2 + 0.02)
        tip = (0, sy * (lr / 2 - (ridge - zb) * 1.1), ridge + 0.16)
        top = [(-half, y, zb), (half, y, zb), tip]
        bottom = [(x, yy - sy * 0.12, z - 0.12) for x, yy, z in top]
        faces = [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)]
        if sy < 0:
            faces = [tuple(reversed(f)) for f in faces]
        b.poly(top + bottom, faces, mat)


def corbel_xs(w, openings=()):
    bays = max(2, round(w / 1.15))
    xs = [-w / 2 + i * w / bays + (0.1 if i == 0 else -0.1 if i == bays else 0.0) for i in range(bays + 1)]
    return [x for x in xs if not any(abs(x - c) < half + 0.12 for c, half in openings)]


def corbels(b, y_wall, jetty, sy, z, w, rnd, openings=()):
    for x in corbel_xs(w, openings):
        b.beam((x, y_wall, z - 0.95), (x, y_wall + sy * (jetty - 0.06), z - 0.12), X, 0.13, 0.13, "timber", jitter=0.008)
        b.box((x, y_wall + sy * (jetty / 2 - 0.05), z - 0.06), (0.15, jetty + 0.2, 0.15), "timber", jitter=0.006)


def upper_floor(b, w, y0, y1, z, rnd, lit, side_windows, oriel_side=0):
    h = UPPER_FLOOR
    b.box((0, (y0 + y1) / 2, z + h / 2), (w, y1 - y0, h), "plaster")
    depth = y1 - y0
    front = Facade((-w / 2, y1, 0), X, Y)
    back = Facade((w / 2, y0, 0), -X, -Y)
    for f in (front, back):
        bays = max(2, round(w / 1.15))
        wins = set(range(bays)) - {rnd.randrange(bays)} if f is front else {rnd.randrange(bays)}
        if f is front and oriel_side:
            wins -= {bays - 1 if oriel_side > 0 else 0}
        timber_floor(b, f, w, z, h, rnd, wins, lit)
    for sx in (-1, 1):
        f = Facade((sx * w / 2, y0 if sx > 0 else y1, 0), sx * Y, sx * X)
        side_bay = 1.4 if depth < 7.5 else 1.8
        bays = max(2, round(depth / side_bay))
        wins = {i for i in range(bays) if rnd.random() < side_windows}
        timber_floor(b, f, depth, z, h, rnd, wins, lit * 0.6, bay=side_bay)


def dormer(b, rnd, w, y, eave_z, ridge, pitch, side, mat):
    x_face = side * (w / 2 - 0.25)
    z_base = eave_z + 0.25 * math.tan(pitch) - 0.05
    dw, dh, dd = 1.3, 1.25, 1.6
    b.box((x_face - side * dd / 2, y, z_base + dh / 2), (dd, dw, dh), "plaster")
    f = Facade((x_face, y - dw / 2, 0), Y, X) if side > 0 else Facade((x_face, y + dw / 2, 0), -Y, -X)
    frame_member(b, f, 0, z_base + 0.08, dw, z_base + 0.08, 0.14)
    for s_ in (0.05, dw - 0.05):
        frame_member(b, f, s_, z_base, s_, z_base + dh, 0.14)
    window(b, f, dw / 2, z_base + 0.3, 0.55, 0.7, rnd.random() < 0.4, False)
    xf = Matrix.Translation((x_face - side * dd / 2 + side * 0.15, y, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
    roof_at(b, xf, dw + 0.1, dd, z_base + dh, mat, rnd, pitch=math.radians(50))


def oriel(b, rnd, x, y, z0, z1, mat):
    r = 0.78
    loc = Vector((x, y, 0))
    lathe("oriel_body", [(0.0, z0), (r, z0), (r, z1), (0.0, z1)], "plaster", segments=6, location=loc, smooth=False)
    lathe("oriel_corbel", [(0.0, z0 - 0.9), (0.12, z0 - 0.9), (r + 0.06, z0 - 0.02), (r + 0.06, z0 + 0.08), (0.0, z0 + 0.08)], "timber", segments=6, location=loc, smooth=False)
    lathe("oriel_band", [(r + 0.04, z1 - 0.12), (r + 0.06, z1 + 0.02), (0.0, z1 + 0.02), (0.0, z1 - 0.12)], "timber", segments=6, location=loc, smooth=False)
    lathe("oriel_cap", [(0.0, z1), (r + 0.22, z1), (r + 0.18, z1 + 0.1), (0.05, z1 + ORIEL_CAP), (0.0, z1 + ORIEL_CAP)], mat, segments=6, location=loc, smooth=False)
    segment((x, y, z1 + ORIEL_CAP - 0.1), (x, y, z1 + ORIEL_CAP + 0.12), 0.025, "iron", verts=4)
    lit = rnd.random() < 0.5
    for k in range(6):
        a = math.tau * (k + 0.5) / 6
        n = Vector((math.cos(a), math.sin(a), 0))
        if n.dot(Vector((math.copysign(1, x), 1, 0))) <= 0.2:
            continue
        for zc in (z0 + 0.95, z1 - 1.0) if z1 - z0 > 3.5 else ((z0 + z1) / 2,):
            c = loc + n * (r * math.cos(math.pi / 6) + 0.01) + Z * zc
            b.obox(c, Vector((-n.y, n.x, 0)), Z, n, (0.2, 0.36, 0.015), "window_lit" if lit else "glass")
            b.obox(c + n * 0.02 + Z * 0.4, Vector((-n.y, n.x, 0)), Z, n, (0.27, 0.05, 0.03), "timber")
            b.obox(c + n * 0.02 - Z * 0.4, Vector((-n.y, n.x, 0)), Z, n, (0.27, 0.05, 0.03), "timber")


def house_sign(b, w, length):
    f = Facade((-w / 2, length / 2, 0), X, Y)
    s = w - 0.3
    b.beam(f.at(s, 2.55, 0.0), f.at(s, 2.55, 0.9), Z, 0.05, 0.05, "iron")
    b.beam(f.at(s, 2.2, 0.0), f.at(s, 2.55, 0.55), X, 0.03, 0.03, "iron")
    b.obox(f.at(s, 2.2, 0.6), f.n, Z, f.u, (0.3, 0.22, 0.03), "wood_dark", jitter=0.01)


def lantern_slot(w, door_x, openings, sign):
    reach = DOOR_W / 2 + LANTERN_GAP
    order = (-1, 1) if door_x < 0 else (1, -1)
    for side in order:
        x = door_x + side * reach
        if abs(x) > w / 2 - 0.3:
            continue
        if sign and abs(x - (w / 2 - 0.3)) < 0.6:
            continue
        if any(abs(x - c) < half + 0.12 for c, half in openings[1:]):
            continue
        if any(abs(x - c) < LANTERN_CORBEL_GAP for c in corbel_xs(w, openings)):
            continue
        return x
    return None


def house(name, w, length, seed, uppers=2, roof_type="gable", roof_mat="slate", jetty=0.3, back_jetty=0.08, stone=True, shop=False, sign=False, chimney_at=None, dormers=0, oriel_side=0, ruined=False, lean=0.012):
    kit.reset(seed=seed)
    rnd = random.Random(seed)
    b = Builder(rnd, bevel=0.0)
    solids = []
    furniture = []
    door_s = w * rnd.choice((0.3, 0.7))
    back_door = rnd.random() < 0.5
    openings = ground_floor(b, w, length, GROUND_FLOOR, rnd, door_s, back_door, shop, stone, solids, furniture)
    lantern_x = lantern_slot(w, solids[0], openings["front"], sign)
    z = GROUND_FLOOR
    y0, y1 = -length / 2, length / 2
    for k in range(uppers):
        corbels(b, y1, jetty, 1, z, w, rnd, openings["front"] if k == 0 else ())
        if back_jetty > 0.0:
            corbels(b, y0, back_jetty + 0.12, -1, z, w, rnd, openings["back"] if k == 0 else ())
        y1 += jetty
        y0 -= back_jetty
        upper_floor(b, w, y0, y1, z, rnd, 0.3, 0.3 if k == 0 else 0.2, oriel_side if uppers >= 1 else 0)
        solids.append((0, (y0 + y1) / 2, z + UPPER_FLOOR / 2, w, y1 - y0, UPPER_FLOOR))
        z += UPPER_FLOOR
    eave = z
    depth, yc = y1 - y0, (y0 + y1) / 2
    if roof_type == "cross":
        span_pitch = max(math.radians(45), min(math.radians(58), math.atan(4.2 / (depth / 2))))
        ridge = roof_at(b, Matrix.Translation((0, yc, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"), depth, w, eave, roof_mat, rnd, ruined, span_pitch)
        cw = min(w * 0.55, 3.4)
        cl = depth / 2 + 0.1
        roof_at(b, Matrix.Translation((rnd.uniform(-0.3, 0.3) * (w - cw) / 2, y1 - cl / 2, 0)), cw, cl, eave, roof_mat, rnd, False, math.radians(56))
        sag_axis = 0
    else:
        pitch = max(math.radians(48), min(math.radians(62), math.atan(4.8 / (w / 2))))
        ridge = roof_at(b, Matrix.Translation((0, yc, 0)), w, depth, eave, roof_mat, rnd, ruined, pitch)
        if roof_type == "jerkin":
            b.xf = Matrix.Translation((0, yc, 0))
            hip_ends(b, w, depth, eave, ridge, roof_mat)
            b.xf = Matrix.Identity(4)
        for i in range(dormers):
            side = 1 if i % 2 == 0 else -1
            dormer(b, rnd, w, yc + rnd.uniform(-0.25, 0.25) * depth, eave, ridge, pitch, side, roof_mat)
        sag_axis = 1
    if chimney_at is not None:
        cx = w * 0.2 * (1 if chimney_at > 0 else -1)
        cy = yc + chimney_at * depth / 2 * 0.6
        chimney(b, cx, cy, eave - 0.5, ridge + 0.5, rnd)
        flue = [round(cx + (ridge + 0.62 - GROUND_FLOOR) * lean, 3), round(ridge + 0.62, 3), round(-cy, 3)]
    else:
        flue = None
    if oriel_side and uppers >= 1:
        oriel(b, rnd, oriel_side * (w / 2 - 0.15), length / 2 + jetty - 0.1, GROUND_FLOOR + 0.55, eave - ORIEL_CAP - 0.35, roof_mat)
    if sign:
        house_sign(b, w, length)
    obj = b.build(name)
    half_span = (w if sag_axis == 0 else depth) / 2 + 0.4
    for v in obj.data.vertices:
        if v.co.z > GROUND_FLOOR:
            v.co.x += (v.co.z - GROUND_FLOOR) * lean
        if eave + 0.05 < v.co.z < ridge + 0.5:
            t = min(1.0, (v.co.z - eave) / (ridge - eave))
            u = (v.co.x if sag_axis == 0 else v.co.y - yc) / half_span
            v.co.z -= 0.16 * t * max(0.0, 1 - u * u)
    finish_building(name, f"{name}.gltf", HOUSE_BUDGET, height=2.5)
    extents = _extents(bpy.data.objects[name], eave)
    export_far(bpy.data.objects[name], f"{name}_far.gltf")
    door = [round(solids.pop(0), 3), 0.0, -length / 2]
    room = (0, 0, GROUND_FLOOR / 2, w - 2 * WALL_T, length - 2 * WALL_T, GROUND_FLOOR)
    lantern = None if lantern_x is None else [round(lantern_x, 3), 0.0, -length / 2]
    extents["back_door"] = back_door
    extents["door_leaf"] = openings["leaf"]
    extents["shop"] = shop
    return eave, door, lantern, flue, _godot_boxes([room])[0], _godot_boxes(solids), _godot_boxes(furniture), extents


def _extents(obj, eave):
    upper = [v.co for v in obj.data.vertices if v.co.z > GROUND_FLOOR + 0.2]
    body = [c for c in upper if c.z < eave - 0.1]

    def bounds(points):
        return [round(min(c.x for c in points), 3), round(max(c.x for c in points), 3), round(-max(c.y for c in points), 3), round(-min(c.y for c in points), 3)]

    return {"upper": bounds(body), "roof": bounds(upper), "height": round(max(c.z for c in upper), 2)}


def _godot_boxes(boxes):
    return [[round(v, 3) + 0.0 for v in (x, zc, -y, sx, sz, sy)] for x, y, zc, sx, sy, sz in boxes]


def export_far(obj, file_name):
    mesh = obj.data
    bm = bmesh.new()
    bm.from_mesh(mesh)
    layer = bm.faces.layers.int.get("detail")
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[layer]], context="FACES")
    bm.to_mesh(mesh)
    bm.free()
    export(out_dir, file_name, HOUSE_BUDGET)


def finish_building(name, file_name, budget, ground_dark=0.45, height=2.5):
    obj = join_all(name)
    grime(obj, ground_dark=ground_dark, noise=0.12, height=height)
    export(out_dir, file_name, budget)


def arch_window(b, f, s, z, w, h, mat="glass", depth=0.02, trim="stone", panel=True):
    if panel:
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


BELFRY_LAYOUT = Path(__file__).resolve().parents[2] / "game" / "district" / "village_layout.json"


def godot_box(b, box, mat, jitter=0.0, shrink=0.0):
    x, y, z, sx, sy, sz, yaw, pitch = box
    ex = Vector((math.cos(yaw), 0.0, -math.sin(yaw)))
    ey = Vector((math.sin(yaw) * math.sin(pitch), math.cos(pitch), math.cos(yaw) * math.sin(pitch)))
    ez = ex.cross(ey)
    to_b = lambda v: Vector((v.x, -v.z, v.y))
    b.obox(Vector((x, -z, y)), to_b(ex), to_b(ey), to_b(ez), (sx / 2 - shrink, sy / 2 - shrink, sz / 2 - shrink), mat, jitter)


def belfry():
    kit.reset(seed=11)
    rnd = random.Random(11)
    b = Builder(rnd)
    data = json.loads(BELFRY_LAYOUT.read_text())["belfry"]
    s = data["size"]
    shaft_top = data["shaft_top"]
    stage_top = data["stage_top"]
    door_w, door_h, frame = data["door"]
    inner = data["inner"]
    half = s / 2
    wall = half - inner
    jamb = (s - door_w) / 2
    for sx in (-1, 1):
        b.box((sx * (half + 0.25 - (jamb + 0.25) / 2), half - (wall - 0.25) / 2, 0.35), (jamb + 0.25, wall + 0.25, 0.7), "stone", jitter=0.01)
    b.box((0, -half + (wall - 0.25) / 2, 0.35), (s + 0.5, wall + 0.25, 0.7), "stone", jitter=0.01)
    for sx in (-1, 1):
        b.box((sx * (half - (wall - 0.25) / 2), 0, 0.35), (wall + 0.25, s - 2 * wall, 0.7), "stone", jitter=0.01)
    for box in data["walls"]:
        godot_box(b, box, "stone")
    b.box((0, 0, 0.03), (2 * inner, 2 * inner, 0.06), "wood_dark", jitter=0.004)
    godot_box(b, data["leaf"], "wood_dark", jitter=0.004, shrink=0.01)
    lx, _, lz, lw = data["leaf"][0], 0, data["leaf"][2], data["leaf"][3]
    for z in (0.5, 1.4, 2.1):
        godot_box(b, [lx, z, lz + 0.05, lw - 0.1, 0.06, 0.03, 0.0, 0.0], "iron")
    for box in data["ramps"]:
        soffit = list(box)
        soffit[5] -= 0.2
        godot_box(b, soffit, "stone", jitter=0.005, shrink=0.01)
    for box in data["steps"]:
        godot_box(b, box, "stone", jitter=0.004)
        nose = list(box)
        nose[1] = box[1] + box[4] / 2 + 0.02
        nose[4] = 0.06
        godot_box(b, nose, "timber", jitter=0.003)
    for box in data["landings"]:
        godot_box(b, box, "wood_dark", jitter=0.004)
    for box in data["rail_caps"]:
        godot_box(b, box, "timber", jitter=0.004)
    for box in data["rail_posts"]:
        godot_box(b, box, "timber", jitter=0.003)
    for box in data["slab"]:
        godot_box(b, box, "wood_dark", jitter=0.004)
    for sx in (-1, 1):
        for sy in (-1, 1):
            for k, (z0, z1, d) in enumerate(((0.0, 4.2, 0.55), (4.2, 7.6, 0.4), (7.6, 9.8, 0.25))):
                c = Vector((sx * (s / 2 + d / 2 - 0.25), sy * (s / 2 + d / 2 - 0.25), (z0 + z1) / 2))
                b.box(c, (d + 0.3, d + 0.3, z1 - z0), "stone", jitter=0.01)
                b.box(c + Vector((0, 0, (z1 - z0) / 2 + 0.06)), (d + 0.4, d + 0.4, 0.12), "stone", jitter=0.01)
    for z in (frame, 7.6, shaft_top):
        for sy in (-1, 1):
            b.box((0, sy * (half - 0.03), z), (s + 0.24, 0.3, 0.18), "stone", jitter=0.01)
            b.box((sy * (half - 0.03), 0, z), (0.3, s + 0.24, 0.18), "stone", jitter=0.01)
    faces = [
        Facade((-s / 2, s / 2, 0), X, Y),
        Facade((s / 2, -s / 2, 0), -X, -Y),
        Facade((s / 2, s / 2, 0), -Y, X),
        Facade((-s / 2, -s / 2, 0), Y, -X),
    ]
    front = faces[0]
    arch_window(b, front, s / 2, 0.0, door_w, door_h, panel=False)
    for i, f in enumerate(faces):
        arch_window(b, f, s / 2, 5.0, 0.35, 1.3, mat="window_lit" if i == 0 else "glass")
        if i > 0:
            arch_window(b, f, s / 2, 1.6, 0.3, 1.0)
    pier = data["pier"]
    for sx in (-1, 1):
        for sy in (-1, 1):
            b.box((sx * (s / 2 - pier / 2), sy * (s / 2 - pier / 2), (shaft_top + stage_top) / 2), (pier, pier, stage_top - shaft_top), "stone", jitter=0.01)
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


HOUSE_VARIANTS = {
    "s": [
        dict(uppers=2, roof_type="gable", roof_mat="slate", chimney_at=-0.4, stone=False, dormers=1),
        dict(uppers=3, roof_type="jerkin", roof_mat="tiles", chimney_at=0.3, shop=True, oriel_side=1),
        dict(uppers=1, roof_type="gable", roof_mat="tiles", ruined=True, stone=False, lean=-0.02),
    ],
    "m": [
        dict(uppers=2, roof_type="gable", roof_mat="slate", sign=True, lean=-0.012, dormers=2, oriel_side=-1),
        dict(uppers=3, roof_type="gable", roof_mat="slate", stone=False, chimney_at=0.35, jetty=0.35),
        dict(uppers=2, roof_type="jerkin", roof_mat="tiles", chimney_at=-0.3),
    ],
    "l": [
        dict(uppers=2, roof_type="cross", roof_mat="tiles", chimney_at=-0.3),
        dict(uppers=3, roof_type="cross", roof_mat="slate", stone=False, chimney_at=0.35, lean=0.01, oriel_side=1),
        dict(uppers=2, roof_type="gable", roof_mat="slate", dormers=2, sign=True),
    ],
    "n": [
        dict(uppers=3, roof_type="gable", roof_mat="slate", stone=False, lean=-0.015, jetty=0.32),
        dict(uppers=2, roof_type="jerkin", roof_mat="tiles", chimney_at=0.2, shop=True),
        dict(uppers=3, roof_type="gable", roof_mat="tiles", chimney_at=-0.25, oriel_side=-1),
    ],
    "t": [
        dict(uppers=1, roof_type="gable", roof_mat="slate", jetty=0.25, chimney_at=0.0, shop=True),
        dict(uppers=2, roof_type="gable", roof_mat="tiles", stone=False, jetty=0.28),
        dict(uppers=2, roof_type="jerkin", roof_mat="slate", stone=False, sign=True),
    ],
    "w": [
        dict(uppers=2, roof_type="cross", roof_mat="slate", chimney_at=-0.25, sign=True, oriel_side=1),
        dict(uppers=1, roof_type="cross", roof_mat="tiles", stone=False, chimney_at=0.25, dormers=0),
        dict(uppers=3, roof_type="cross", roof_mat="tiles", chimney_at=0.3),
    ],
}
HOUSE_SIZES = {"s": (5.0, 6.0), "m": (5.5, 7.0), "l": (6.5, 8.0), "n": (4.5, 6.5), "t": (4.0, 5.0), "w": (7.5, 6.0)}


def houses():
    manifest = {}
    seed = 100
    for kind, variants in HOUSE_VARIANTS.items():
        w, length = HOUSE_SIZES[kind]
        manifest[kind] = []
        for i, params in enumerate(variants):
            seed += 1
            name = f"env_house_{kind}{i + 1}"
            eave, door, lantern, flue, room, solids, furniture, extents = house(name, w, length, seed=seed, **params)
            manifest[kind].append(
                {"model": f"res://assets/{name}.gltf", "eave": round(eave, 3), "w": w, "d": length, "door": door, "lantern": lantern, "chimney": flue, "room": room, "solids": solids, "furniture": furniture, **extents}
            )
    MANIFEST.write_text(json.dumps(manifest, indent=1) + "\n")


MANIFEST = Path(__file__).resolve().parents[2] / "game" / "district" / "house_models.json"

if __name__ == "__main__":
    for build in (houses, belfry, lambda: wall_segment(0), lambda: wall_segment(1), lambda: wall_segment(2), wall_tower, wall_gate, rubble):
        build()
