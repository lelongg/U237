"""Panneaux de direction : poteaux des carrefours et panneaux suspendus des tunnels.

python3 tools/blender/signposts.py -- game/assets

Lit layout["signposts"] et layout["tunnels"]["signs"] (plaques murales groupées par bouche) (tools/level/signposts.py) et l'atlas
signs_atlas (tools/textures/sign_atlas.py). Écrit env_signposts.gltf : un objet par panneau,
origine au pied du poteau ou au plafond, une seule matière (un draw call par panneau).
"""

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "textures"))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import kit  # noqa: E402
from sign_atlas import CELLS  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
LAYOUT = ROOT / "game" / "district" / "village_layout.json"
out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")

BUDGET = 6000
BLANK = len(CELLS) - 2
IRON = len(CELLS) - 1
POST_HEIGHT = 3.0
POST_RADIUS = 0.09
BOARD_TOP = 2.62
BOARD_STEP = 0.39
LEVEL_SPREAD = math.radians(40)
BOARD_LENGTH = 1.8
BOARD_TAIL = 0.14
BOARD_TIP = 0.28
BOARD_HEIGHT = 0.34
BOARD_THICK = 0.045
PLATE_LENGTH = 1.2
PLATE_HEIGHT = 0.22
PLATE_TIP = 0.2
PLATE_THICK = 0.03
PLATE_STEP = 0.25
STAKE_RADIUS = 0.045
TUNNEL_FLOOR = -3.0
GLOW_MATERIAL = "signs_glow"


def cell_v(index, t):
    n = len(CELLS)
    return 1.0 - (index + 1 - t) / n


def to_blender(x, y, z):
    return (x, -z, y)


def axes(heading):
    along = (math.cos(heading), -math.sin(heading), 0.0)
    side = (math.sin(heading), math.cos(heading), 0.0)
    return along, side


class Mesh:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def face(self, points, uvs):
        verts = [self.bm.verts.new(p) for p in points]
        f = self.bm.faces.new(verts)
        for loop, uv in zip(f.loops, uvs):
            loop[self.uv].uv = uv
        return f

    def prism(self, outline, normal, thick, origin, along, up, front_uv, back_uv, side_cell):
        def at(s, z, off):
            return tuple(origin[i] + along[i] * s + up[i] * z + normal[i] * off for i in range(3))

        front = [at(s, z, thick / 2) for s, z in outline]
        back = [at(s, z, -thick / 2) for s, z in outline]
        f = self.face(front, [front_uv(s, z) for s, z in outline])
        if f.normal.dot(normal) < 0:
            f.normal_flip()
        b = self.face(list(reversed(back)), [back_uv(s, z) for s, z in reversed(outline)])
        if b.normal.dot(normal) > 0:
            b.normal_flip()
        n = len(outline)
        for i in range(n):
            j = (i + 1) % n
            q = [front[i], front[j], back[j], back[i]]
            length = math.dist(q[0], q[1])
            side = self.face(q, [(0.0, cell_v(side_cell, 0.1)), (min(1.0, length), cell_v(side_cell, 0.1)), (min(1.0, length), cell_v(side_cell, 0.3)), (0.0, cell_v(side_cell, 0.3))])
            centre = [sum(c) / 3 for c in zip(*q[:3])]
            mid = [sum(c[k] for c in front) / n for k in range(3)]
            if side.normal.dot([centre[k] - mid[k] for k in range(3)]) < 0:
                side.normal_flip()

    def cylinder(self, base, top, radius, cell, sides=8):
        ring = []
        for k in range(sides + 1):
            a = math.tau * k / sides
            ring.append((math.cos(a) * radius, math.sin(a) * radius, a / math.tau))
        height = top[2] - base[2]
        for k in range(sides):
            c0, c1 = ring[k], ring[k + 1]
            pts = [(base[0] + c0[0], base[1] + c0[1], base[2]), (base[0] + c1[0], base[1] + c1[1], base[2]), (top[0] + c1[0], top[1] + c1[1], top[2]), (top[0] + c0[0], top[1] + c0[1], top[2])]
            uvs = [(0.0, cell_v(cell, 0.2 + 0.6 * c0[2])), (0.0, cell_v(cell, 0.2 + 0.6 * c1[2])), (height / 3.6, cell_v(cell, 0.2 + 0.6 * c1[2])), (height / 3.6, cell_v(cell, 0.2 + 0.6 * c0[2]))]
            self.face(pts, uvs)

    def cap(self, centre, radius, height, cell, sides=8):
        apex = (centre[0], centre[1], centre[2] + height)
        for k in range(sides):
            a0, a1 = math.tau * k / sides, math.tau * (k + 1) / sides
            p0 = (centre[0] + math.cos(a0) * radius, centre[1] + math.sin(a0) * radius, centre[2])
            p1 = (centre[0] + math.cos(a1) * radius, centre[1] + math.sin(a1) * radius, centre[2])
            self.face([p0, p1, apex], [(0.0, cell_v(cell, 0.2)), (0.2, cell_v(cell, 0.2)), (0.1, cell_v(cell, 0.5))])

    def finish(self, name, location, material="signs"):
        bmesh.ops.recalc_face_normals(self.bm, faces=[f for f in self.bm.faces if len(f.verts) == 3])
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.materials.append(bpy.data.materials[material])
        obj = bpy.data.objects.new(name, mesh)
        obj.location = location
        bpy.context.scene.collection.objects.link(obj)
        return obj


def board_outline():
    s1 = BOARD_LENGTH - BOARD_TIP
    h = BOARD_HEIGHT / 2
    return [(-BOARD_TAIL, -h), (s1, -h), (BOARD_LENGTH, 0.0), (s1, h), (-BOARD_TAIL, h)]


def signpost(index, x, z, boards):
    m = Mesh()
    m.cylinder((0, 0, 0), (0, 0, POST_HEIGHT), POST_RADIUS, BLANK)
    m.cap((0, 0, POST_HEIGHT), POST_RADIUS * 1.6, 0.16, BLANK)
    m.cylinder((0, 0, 0), (0, 0, 0.35), POST_RADIUS * 1.25, IRON)
    m.cap((0, 0, 0.35), POST_RADIUS * 1.25, 0.04, IRON)
    span = BOARD_LENGTH + BOARD_TAIL
    levels = []
    for name, heading in boards:
        for level in levels:
            if all(abs((heading - other + math.pi) % math.tau - math.pi) > LEVEL_SPREAD for _, other in level):
                level.append((name, heading))
                break
        else:
            levels.append([(name, heading)])
    for k, name, heading in [(k, n, h) for k, level in enumerate(levels) for n, h in level]:
        cell = [c[0] for c in CELLS].index(name)
        along, side = axes(heading)
        origin = (along[0] * POST_RADIUS, along[1] * POST_RADIUS, BOARD_TOP - k * BOARD_STEP)

        def uv_front(s, zz, cell=cell):
            return ((BOARD_LENGTH - s) / span, cell_v(cell, zz / BOARD_HEIGHT + 0.5))

        def uv_back(s, zz, cell=cell):
            return ((s + BOARD_TAIL) / span, cell_v(cell, zz / BOARD_HEIGHT + 0.5))

        m.prism(board_outline(), side, BOARD_THICK, origin, along, (0, 0, 1), uv_front, uv_back, BLANK)
    return m.finish(f"Signpost{index}", to_blender(x, 0.0, z), GLOW_MATERIAL)


def plates(index, rows):
    m = Mesh()
    ox = sum(r[1] for r in rows) / len(rows)
    oz = sum(r[3] for r in rows) / len(rows)
    floor = TUNNEL_FLOOR
    names = [c[0] for c in CELLS]
    half = PLATE_LENGTH / 2
    h = PLATE_HEIGHT / 2
    s1 = half - PLATE_TIP
    outline = [(-half, -h), (s1, -h), (half, 0.0), (s1, h), (-half, h)]
    for _, x, y, z, facing, tip, name in rows:
        cell = names.index(name)
        normal = (math.cos(facing), -math.sin(facing), 0.0)
        along, _ = axes(tip)
        right = (normal[1], -normal[0], 0.0)
        sign = -1.0 if along[0] * right[0] + along[1] * right[1] > 0 else 1.0
        bx, by, bz = to_blender(x - ox, y - floor, z - oz)
        origin = (bx + normal[0] * PLATE_THICK / 2, by + normal[1] * PLATE_THICK / 2, bz)

        def uv_front(s, zz, cell=cell, sign=sign):
            return (0.5 + sign * s / PLATE_LENGTH, cell_v(cell, zz / PLATE_HEIGHT + 0.5))

        def uv_back(s, zz):
            return (0.5 + s / PLATE_LENGTH, cell_v(BLANK, zz / PLATE_HEIGHT + 0.5))

        m.prism(outline, normal, PLATE_THICK, origin, along, (0, 0, 1), uv_front, uv_back, BLANK)
    for x, z, facing in {(r[1], r[3], r[4]) for r in rows}:
        top = max(r[2] for r in rows if (r[1], r[3]) == (x, z)) - floor + h + 0.12
        bx, by, _ = to_blender(x - ox, 0.0, z - oz)
        back = STAKE_RADIUS + PLATE_THICK
        sx, sy = bx - math.cos(facing) * back, by + math.sin(facing) * back
        m.cylinder((sx, sy, 0.0), (sx, sy, top), STAKE_RADIUS, BLANK, sides=6)
        m.cap((sx, sy, top), STAKE_RADIUS * 1.3, 0.06, BLANK, sides=6)
    return m.finish(f"TunnelSign{index}", to_blender(ox, floor, oz), GLOW_MATERIAL)


def glow_material():
    mat = kit._mats["signs"].copy()
    mat.name = GLOW_MATERIAL
    tree = mat.node_tree
    emit = tree.nodes.new("ShaderNodeTexImage")
    emit.image = bpy.data.images.load(str(kit.GENERATED / "signs_atlas_emit.png"))
    bsdf = tree.nodes["Principled BSDF"]
    tree.links.new(emit.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0


def main():
    layout = json.loads(LAYOUT.read_text())
    kit.reset()
    glow_material()
    for i, (x, z, boards) in enumerate(layout.get("signposts", [])):
        signpost(i, x, z, boards)
    groups = {}
    for row in layout["tunnels"].get("signs", []):
        groups.setdefault(row[0], []).append(row)
    for i, rows in sorted(groups.items()):
        plates(i, rows)
    kit.export(out_dir, "env_signposts.gltf", BUDGET)


main()
