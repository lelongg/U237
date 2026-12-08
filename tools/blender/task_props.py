import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import kit  # noqa: E402
from kit import ball, box, export, grime, join_all, lathe, rng, rock, segment, sheet  # noqa: E402

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")
TABLE = Path(__file__).resolve().parents[2] / "game" / "district" / "task_props.json"
BUDGET = 1300
SHADOW_BUDGET = 200

kit.PALETTE.update(
    {
        "paper": ((0.86, 0.8, 0.66), 0.9, 0.0, None, 1.0),
        "wax": ((0.9, 0.85, 0.7), 0.6, 0.0, None, 1.0),
        "leather": ((0.42, 0.32, 0.24), 0.8, 0.0, "fabric_leather_02", 0.5),
        "glass_green": ((0.32, 0.45, 0.33), 0.12, 0.0, None, 1.0),
        "pelt": ((0.3, 0.22, 0.15), 0.95, 0.0, "fabric_leather_02", 0.5),
        "brew": ((0.12, 0.2, 0.08), 0.5, 0.0, None, 1.0),
    }
)

def street(name, location, rz=0.0, scale=1.0):
    for o in kit.street(out_dir, name, location, rz, scale):
        o.rotation_mode = "XYZ"
        o.rotation_euler = (0, 0, rz)


def legs(cx, cy, w, d, h, r=0.035, mat="timber"):
    for sx in (-1, 1):
        for sy in (-1, 1):
            box((cx + sx * (w / 2 - 0.06), cy + sy * (d / 2 - 0.06), h / 2), (r * 2, r * 2, h), mat, jitter=0.003)


def table(cx, cy, w, d, h, top="wood_dark", shelf=True):
    box((cx, cy, h - 0.03), (w, d, 0.06), top, bevel=0.008, jitter=0.003)
    legs(cx, cy, w, d, h - 0.06)
    if shelf:
        box((cx, cy, 0.18), (w - 0.1, d - 0.12, 0.03), "wood", jitter=0.003)
    for sy in (-1, 1):
        box((cx, cy + sy * (d / 2 - 0.06), h - 0.12), (w - 0.12, 0.03, 0.08), "timber")
    return h


def crate(centre, size, z0, rz):
    x, y = centre
    h = size / 2
    box((x, y, z0 + h), (size, size, size), "wood", rot=(0, 0, rz), jitter=0.004)
    c, si = math.cos(rz), math.sin(rz)
    for dx, dy in ((h, h), (h, -h), (-h, h), (-h, -h)):
        px, py = x + dx * c - dy * si, y + dx * si + dy * c
        box((px, py, z0 + h), (0.05, 0.05, size + 0.01), "wood_dark", rot=(0, 0, rz))
    for z in (z0 + 0.03, z0 + size - 0.03):
        box((x, y, z), (size + 0.02, size + 0.02, 0.05), "wood_dark", rot=(0, 0, rz))


def lantern(x, y, z):
    box((x, y, z), (0.16, 0.16, 0.22), "glass_warm")
    for sx in (-1, 1):
        for sy in (-1, 1):
            segment((x + sx * 0.085, y + sy * 0.085, z - 0.12), (x + sx * 0.085, y + sy * 0.085, z + 0.12), 0.01, "iron", verts=4)
    box((x, y, z - 0.13), (0.2, 0.2, 0.035), "iron")
    segment((x, y, z + 0.11), (x, y, z + 0.2), 0.12, "iron", r1=0.02, verts=4)
    segment((x, y, z + 0.2), (x, y, z + 0.27), 0.02, "iron", verts=4)


def flame(x, y, z, s=1.0):
    ball((x, y, z + 0.03 * s), (0.014 * s, 0.014 * s, 0.035 * s), "flame", segments=6, rings=4)


def candle(x, y, z, h=0.12, r=0.018):
    segment((x, y, z), (x, y, z + h), r, "wax", verts=8)
    flame(x, y, z + h)


def bottle(x, y, z, h=0.2, r=0.05, mat="glass_green"):
    profile = [(0.0, 0.0), (r, 0.0), (r, h * 0.6), (r * 0.4, h * 0.78), (r * 0.35, h), (0.0, h)]
    lathe("bottle", profile, mat, segments=8, location=(x, y, z))
    segment((x, y, z + h), (x, y, z + h + 0.025), r * 0.38, "wood_dark", verts=6)


def log(p0, p1, r):
    segment(p0, p1, r, "bark", r1=r * rng.uniform(0.85, 1.0), verts=8)


def spear(foot, top, head="spear"):
    segment(foot, top, 0.022, "timber", verts=6)
    fx, fy, fz = foot
    tx, ty, tz = top
    length = math.dist(foot, top)
    d = [(tx - fx) / length, (ty - fy) / length, (tz - fz) / length]
    tip = (tx + d[0] * 0.32, ty + d[1] * 0.32, tz + d[2] * 0.32)
    segment(top, tip, 0.045, "iron", r1=0.0, verts=4, smooth=False)
    segment((tx - d[0] * 0.04, ty - d[1] * 0.04, tz - d[2] * 0.04), top, 0.03, "iron", verts=6)
    if head == "halberd":
        blade = [(0.0, 0.0, 0.02), (0.0, 0.0, 0.2), (0.17, 0.0, 0.26), (0.2, 0.0, 0.08), (0.12, 0.0, -0.02)]
        spike = [(0.0, 0.0, 0.06), (0.0, 0.0, 0.12), (-0.12, 0.0, 0.07)]
        for name, pts in (("blade", blade), ("spike", spike)):
            verts = [(tx + x, ty + y - 0.008, tz + z) for x, y, z in pts] + [(tx + x, ty + y + 0.008, tz + z) for x, y, z in pts]
            n = len(pts)
            faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
            kit.poly(name, verts, faces, "iron")


def finish(station, ground_dark=0.45, height=0.6):
    obj = join_all(f"prop_task_{station}")
    tris = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if tris > BUDGET:
        decimate(obj, BUDGET / tris)
    grime(obj, ground_dark=ground_dark, height=height)
    shadow = obj.copy()
    shadow.data = obj.data.copy()
    shadow.name = f"prop_task_{station}_shadow"
    bpy.context.collection.objects.link(shadow)
    decimate(shadow, SHADOW_BUDGET / sum(len(p.vertices) - 2 for p in shadow.data.polygons))
    shadow.data.materials.clear()
    shadow.data.materials.append(kit._mats["wood_dark"])
    export(out_dir, f"prop_task_{station}.gltf", BUDGET + 2 * SHADOW_BUDGET)
    lo = [min(v.co[i] for v in obj.data.vertices) for i in range(3)]
    hi = [max(v.co[i] for v in obj.data.vertices) for i in range(3)]
    centre = [(a + b) / 2 for a, b in zip(lo, hi)]
    size = [b - a for a, b in zip(lo, hi)]
    return [round(v, 3) for v in (centre[0], centre[2], -centre[1], size[0], size[2], size[1])]


def decimate(obj, ratio):
    mod = obj.modifiers.new("decimate", "DECIMATE")
    mod.ratio = min(1.0, ratio)
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def seer():
    kit.reset(seed=41)
    box((0, 0.05, 0.08), (1.0, 0.85, 0.16), "wood_dark", bevel=0.015, jitter=0.004)
    box((0, -0.42, 0.05), (0.7, 0.2, 0.1), "wood_dark", bevel=0.01)
    box((0, 0.12, 0.62), (0.5, 0.4, 0.92), "wood", bevel=0.01, jitter=0.003)
    for sx in (-1, 1):
        box((sx * 0.26, 0.12, 0.62), (0.06, 0.44, 0.96), "timber")
    box((0, 0.12, 0.2), (0.6, 0.5, 0.08), "timber", bevel=0.01)
    box((0, 0.1, 1.12), (0.7, 0.5, 0.05), "wood_dark", rot=(0.32, 0, 0), bevel=0.008)
    box((0, -0.13, 1.06), (0.66, 0.03, 0.05), "timber", rot=(0.32, 0, 0))
    for sx in (-1, 1):
        box((sx * 0.13, 0.11, 1.155), (0.24, 0.32, 0.025), "paper", rot=(0.32, sx * 0.1, 0))
    box((0, 0.11, 1.143), (0.52, 0.35, 0.012), "leather", rot=(0.32, 0, 0))
    segment((0, 0.11, 1.17), (0.02, 0.28, 1.2), 0.004, "cloth_ochre", verts=4)
    segment((0.5, 0.05, 0.16), (0.5, 0.05, 1.3), 0.018, "iron", verts=6)
    for k in range(3):
        a = math.tau * k / 3
        segment((0.5, 0.05, 0.2), (0.5 + math.cos(a) * 0.16, 0.05 + math.sin(a) * 0.16, 0.16), 0.014, "iron", verts=4)
    segment((0.36, 0.05, 1.3), (0.64, 0.05, 1.3), 0.012, "iron", verts=4)
    for x, h in ((0.36, 0.14), (0.5, 0.2), (0.64, 0.11)):
        lathe("tray", [(0.0, 1.3), (0.04, 1.3), (0.045, 1.33)], "iron", segments=8, location=(x, 0.05, 0))
        candle(x, 0.05, 1.31, h)
    street("stool", (-0.5, -0.05, 0.16), 0.4, 0.75)
    bowl = [(0.0, 0.0), (0.12, 0.0), (0.18, 0.06), (0.2, 0.12), (0.17, 0.12), (0.15, 0.08), (0.0, 0.07)]
    lathe("ash_bowl", bowl, "iron", segments=12, location=(-0.5, -0.05, 0.16 + 0.33))
    for k in range(5):
        a = math.tau * k / 5
        rock((-0.5 + math.cos(a) * 0.06, -0.05 + math.sin(a) * 0.06, 0.16 + 0.42), 0.05, "coal", subdiv=1)
    rock((-0.5, -0.05, 0.16 + 0.43), 0.05, "charred", subdiv=1)
    candle(-0.25, -0.32, 0.16, 0.1, 0.025)
    candle(-0.33, -0.28, 0.16, 0.16, 0.025)
    return finish("seer", height=1.0)


def hunter():
    kit.reset(seed=42)
    top = table(0, 0, 1.6, 0.7, 0.86)
    for sx in (-1, 1):
        segment((sx * 0.74, 0.3, 0.0), (sx * 0.74, 0.3, 1.85), 0.04, "timber", verts=6)
    box((0, 0.33, 1.3), (1.56, 0.04, 0.8), "wood", jitter=0.003)
    box((0, 0.31, 1.72), (1.6, 0.06, 0.06), "timber")
    for x in (-0.55, -0.35, -0.15):
        segment((x, 0.3, 1.5), (x, 0.2, 1.5), 0.01, "iron", verts=4)
    for k, x in enumerate((-0.6, -0.5, -0.4, -0.3, -0.2)):
        segment((x, 0.27, 1.1 + 0.02 * k), (x, 0.27, 1.45), 0.008, "timber", verts=4)
        segment((x, 0.27, 1.45), (x, 0.27, 1.49), 0.014, "iron", r1=0.0, verts=4)
        box((x, 0.26, 1.15 + 0.02 * k), (0.004, 0.04, 0.07), "cloth_grey")
    hide = [(0.0, 0.32), (0.12, 0.3), (0.26, 0.36), (0.22, 0.12), (0.2, -0.2), (0.3, -0.36), (0.08, -0.28), (0.0, -0.34), (-0.08, -0.28), (-0.3, -0.36), (-0.2, -0.2), (-0.22, 0.12), (-0.26, 0.36), (-0.12, 0.3)]
    verts = [(0.38 + x, 0.295, 1.3 + z) for x, z in hide] + [(0.38 + x, 0.305, 1.3 + z) for x, z in hide]
    n = len(hide)
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    kit.poly("pelt", verts, faces, "pelt")
    for x in (0.18, 0.58):
        segment((x, 0.29, 1.66), (x, 0.24, 1.68), 0.01, "rope", verts=4)
    cx, cy, cz = -0.15, -0.05, top + 0.04
    box((cx, cy, cz), (0.72, 0.07, 0.05), "wood", rot=(0, 0, 0.1), bevel=0.006)
    box((cx - 0.38, cy - 0.04, cz - 0.01), (0.12, 0.08, 0.07), "wood_dark", rot=(0, 0, 0.1))
    tip = (cx + 0.34, cy + 0.03, cz + 0.02)
    for side in (-1, 1):
        wing = (tip[0] - 0.12, tip[1] + side * 0.36, cz + 0.02)
        segment(tip, wing, 0.016, "iron", r1=0.01, verts=5)
        segment(wing, (cx + 0.02, cy - 0.005, cz + 0.035), 0.003, "rope", verts=3)
    segment((cx + 0.05, cy - 0.06, cz - 0.02), (cx - 0.02, cy - 0.1, cz - 0.07), 0.008, "iron", verts=4)
    for k in range(6):
        y = 0.12 + k * 0.025
        segment((0.25, -0.05 + y, top + 0.012), (0.62, -0.03 + y, top + 0.012), 0.008, "timber", verts=4)
        segment((0.62, -0.03 + y, top + 0.012), (0.66, -0.03 + y, top + 0.012), 0.012, "iron", r1=0.0, verts=4)
    segment((0.42, 0.06, top + 0.01), (0.42, 0.28, top + 0.03), 0.02, "rope", verts=6, cap=False)
    box((0.68, -0.22, top + 0.05), (0.12, 0.1, 0.1), "iron", bevel=0.01)
    segment((0.68, -0.29, top + 0.08), (0.68, -0.4, top + 0.08), 0.01, "iron", verts=4)
    lathe("grease", [(0.0, 0.0), (0.06, 0.0), (0.06, 0.08), (0.0, 0.08)], "iron", segments=8, location=(-0.62, 0.15, top))
    street("bucket", (0.55, -0.1, 0.21), 0.6, 0.65)
    return finish("hunter", height=1.0)


def little_girl():
    kit.reset(seed=43)
    crate((-0.45, 0.12), 0.62, 0.0, 0.15)
    crate((-0.48, 0.1), 0.48, 0.62, -0.1)
    street("barrel", (0.45, 0.18, 0), 0.6, 0.85)
    crate((0.1, -0.35), 0.36, 0.0, 0.25)
    street("sacks", (0.35, -0.35, 0), 2.5, 0.45)
    lantern(0.45, 0.18, 0.85 + 0.17)
    ring = [(0.12 + math.cos(a) * 0.04, -0.38, 0.4 + math.sin(a) * 0.04) for a in (math.tau * i / 8 for i in range(9))]
    for a, b in zip(ring, ring[1:]):
        segment(a, b, 0.005, "iron", verts=4)
    for k in range(3):
        x = 0.1 + k * 0.03
        segment((x, -0.39, 0.37), (x + 0.01, -0.39, 0.27), 0.006, "bronze", verts=4)
        box((x + 0.01, -0.39, 0.27), (0.02, 0.006, 0.025), "bronze")
    segment((-0.05, -0.05, 0.0), (-0.12, -0.1, 0.62), 0.02, "timber", verts=5)
    sheet("cloak", 0.4, 0.75, 0.04, "cloth_ochre", nx=3, ny=5, location=(-0.1, -0.14, 0.32)).rotation_euler = (math.pi / 2 - 0.1, 0, 0.3)
    return finish("little_girl", height=1.0)


def apothecary():
    kit.reset(seed=44)
    top = table(0, 0, 1.4, 0.65, 0.84)
    x0 = -0.35
    for k in range(3):
        a = math.tau * k / 3 + 0.3
        segment((x0, 0.0, top + 0.12), (x0 + math.cos(a) * 0.14, math.sin(a) * 0.14, top), 0.01, "iron", verts=4)
    rock((x0, 0.0, top + 0.03), 0.05, "ember", subdiv=1)
    pot = [(0.0, 0.0), (0.1, 0.0), (0.16, 0.06), (0.17, 0.14), (0.13, 0.22), (0.05, 0.27), (0.04, 0.33), (0.0, 0.33)]
    lathe("still", pot, "bronze", segments=12, location=(x0, 0.0, top + 0.12))
    neck = (x0 + 0.04, 0.0, top + 0.42)
    segment((x0, 0.0, top + 0.44), neck, 0.03, "bronze", verts=6)
    flask_at = (x0 + 0.42, -0.05, top)
    segment(neck, (flask_at[0] - 0.02, flask_at[1], top + 0.18), 0.014, "bronze", r1=0.01, verts=6)
    flask = [(0.0, 0.0), (0.07, 0.01), (0.09, 0.06), (0.07, 0.12), (0.025, 0.15), (0.02, 0.2), (0.0, 0.2)]
    lathe("flask", flask, "glass_green", segments=10, location=flask_at)
    mortar = [(0.0, 0.0), (0.07, 0.0), (0.09, 0.08), (0.08, 0.09), (0.06, 0.04), (0.0, 0.035)]
    lathe("mortar", mortar, "stone", segments=10, location=(0.3, 0.12, top))
    segment((0.3, 0.12, top + 0.05), (0.36, 0.17, top + 0.2), 0.016, "stone", r1=0.012, verts=6)
    for x, y, h, r in ((0.45, -0.15, 0.2, 0.045), (0.55, -0.05, 0.16, 0.04), (0.6, 0.15, 0.24, 0.05), (0.18, -0.18, 0.12, 0.035)):
        bottle(x, y, top, h, r)
    for k in range(5):
        rock((0.1 + 0.05 * k, 0.24, top + 0.015), 0.025, "straw", subdiv=1)
    for x in (-0.55, -0.15, 0.25):
        segment((x, 0.3, top + 0.95), (x, 0.3, top + 0.75), 0.004, "rope", verts=3)
        segment((x, 0.3, top + 0.75), (x + 0.02, 0.3, top + 0.55), 0.04, "straw", r1=0.012, verts=6)
    for sx in (-1, 1):
        segment((sx * 0.66, 0.3, 0.0), (sx * 0.66, 0.3, top + 1.0), 0.03, "timber", verts=6)
    segment((-0.68, 0.3, top + 0.95), (0.68, 0.3, top + 0.95), 0.025, "timber", verts=6)
    street("pot", (-0.45, 0.05, 0.2), 0.3, 0.7)
    cx = 1.0
    for k in range(3):
        a = math.tau * k / 3 + 0.5
        segment((cx, 0.0, 0.95), (cx + math.cos(a) * 0.38, math.sin(a) * 0.38, 0.0), 0.022, "iron", verts=5)
    segment((cx, 0.0, 0.95), (cx, 0.0, 0.62), 0.006, "iron", verts=4)
    cauldron = [(0.0, 0.18), (0.14, 0.2), (0.24, 0.3), (0.26, 0.42), (0.22, 0.56), (0.24, 0.58), (0.2, 0.58), (0.2, 0.5), (0.0, 0.5)]
    lathe("cauldron", cauldron, "iron", segments=14, location=(cx, 0.0, 0.0))
    lathe("brew", [(0.0, 0.53), (0.2, 0.53)], "brew", segments=12, location=(cx, 0.0, 0.0))
    for k in range(6):
        a = math.tau * k / 6
        rock((cx + math.cos(a) * 0.13, math.sin(a) * 0.13, 0.05), 0.07, "ember" if k % 2 else "charred", subdiv=1)
    return finish("apothecary", height=1.0)


def bellringer():
    kit.reset(seed=45)
    h = 1.75
    for sx in (-1, 1):
        x = sx * 0.6
        segment((x, 0.0, 0.0), (x, 0.0, h), 0.06, "timber", verts=6)
        box((x, 0.0, 0.06), (0.14, 0.75, 0.12), "wood_dark", bevel=0.01)
        for sy in (-1, 1):
            segment((x, sy * 0.33, 0.1), (x, 0.0, 0.7), 0.03, "timber", verts=5)
        segment((x, 0.0, h - 0.4), (x - sx * 0.3, 0.0, h - 0.04), 0.03, "timber", verts=5)
    box((0, 0.0, h), (1.4, 0.14, 0.14), "wood_dark", bevel=0.01, jitter=0.003)
    box((0, 0.0, h + 0.12), (0.2, 0.16, 0.1), "iron")
    bell = [(0.0, 1.55), (0.1, 1.55), (0.15, 1.5), (0.17, 1.38), (0.19, 1.25), (0.25, 1.12), (0.29, 1.08), (0.27, 1.07), (0.0, 1.2)]
    lathe("bell", bell, "bronze", segments=16)
    segment((0, 0, h - 0.07), (0, 0, 1.55), 0.04, "iron", verts=6)
    segment((0, 0, 1.5), (0, 0, 1.12), 0.012, "iron", verts=4)
    ball((0, 0, 1.1), (0.04, 0.04, 0.05), "iron", segments=6, rings=4)
    segment((0, 0, 1.1), (0.08, -0.06, 0.55), 0.01, "rope", verts=4)
    segment((0.08, -0.06, 0.55), (0.05, -0.08, 0.35), 0.02, "rope", verts=5)
    box((0.85, -0.05, 0.15), (0.3, 0.3, 0.3), "wood", rot=(0, 0, 0.3), bevel=0.01, jitter=0.004)
    can = [(0.0, 0.0), (0.07, 0.0), (0.07, 0.1), (0.04, 0.14), (0.0, 0.14)]
    lathe("oil_can", can, "iron", segments=8, location=(0.85, -0.05, 0.3))
    segment((0.9, -0.05, 0.38), (1.02, -0.08, 0.46), 0.008, "iron", r1=0.004, verts=4)
    for x, y in ((-0.25, 0.05), (0.3, -0.04)):
        ball((x, y, h + 0.13), (0.05, 0.08, 0.045), "cloth_grey", segments=6, rings=4)
        ball((x, y - 0.07, h + 0.17), (0.03, 0.03, 0.03), "cloth_grey", segments=6, rings=4)
    return finish("bellringer", height=1.2)


def guard():
    kit.reset(seed=46)
    for sx in (-1, 1):
        x = sx * 0.62
        for sy in (-1, 1):
            segment((x, sy * 0.28, 0.0), (x, 0.0, 1.25), 0.03, "timber", verts=5)
        segment((x, -0.22, 0.3), (x, 0.22, 0.3), 0.02, "timber", verts=4)
    segment((-0.66, 0.0, 1.2), (0.66, 0.0, 1.2), 0.035, "wood_dark", verts=6)
    box((0, -0.12, 0.08), (1.3, 0.12, 0.06), "wood_dark")
    for k in range(5):
        cx = -0.48 + k * 0.24
        box((cx, -0.12, 0.11), (0.03, 0.12, 0.02), "timber")
    for k, x in enumerate((-0.36, -0.12, 0.12, 0.36)):
        spear((x, -0.12, 0.1), (x, 0.075, 1.9), "halberd" if k % 2 == 0 else "spear")
    shield = [(0.0, 0.0), (0.34, 0.0), (0.34, 0.03), (0.0, 0.05)]
    s = lathe("shield", shield, "wood", segments=14)
    s.location = (0.45, -0.25, 0.36)
    s.rotation_euler = (1.25, 0, 0)
    boss = lathe("boss", [(0.0, 0.0), (0.08, 0.0), (0.06, 0.05), (0.0, 0.07)], "iron", segments=8)
    boss.location = (0.45, -0.29, 0.37)
    boss.rotation_euler = (1.25 + math.pi, 0, 0)
    rim = lathe("rim", [(0.32, -0.005), (0.355, -0.005), (0.355, 0.035), (0.32, 0.035)], "iron", segments=14, caps=False)
    rim.location = (0.45, -0.25, 0.36)
    rim.rotation_euler = (1.25, 0, 0)
    street("stool", (-0.95, -0.1, 0), 0.2, 1.0)
    street("lantern", (-0.95, -0.1, 0.43), 0.5, 0.8)
    ring = [(-0.8 + math.cos(a) * 0.06, -0.2 + math.sin(a) * 0.06, 0.44) for a in (math.tau * i / 10 for i in range(11))]
    for a, b in zip(ring, ring[1:]):
        segment(a, b, 0.006, "iron", verts=4)
    for k in range(4):
        a = k * 0.5
        p = (-0.8 + math.cos(a) * 0.06, -0.2 + math.sin(a) * 0.06, 0.445)
        q = (p[0] + math.cos(a) * 0.09, p[1] + math.sin(a) * 0.09, 0.445)
        segment(p, q, 0.007, "bronze", verts=4)
        box(q, (0.02, 0.02, 0.008), "bronze")
    return finish("guard", height=1.2)


def miner():
    kit.reset(seed=47)
    w, d, h = 1.2, 0.7, 0.8
    for sx in (-1, 1):
        x = sx * 0.5
        for sy in (-1, 1):
            segment((x, sy * 0.3, 0.0), (x, 0.0, h - 0.1), 0.035, "timber", verts=5)
    box((0, 0, h - 0.08), (w, d, 0.04), "wood_dark")
    for sx in (-1, 1):
        box((sx * w / 2, 0, h), (0.05, d, 0.18), "wood", jitter=0.003)
    for sy in (-1, 1):
        box((0, sy * d / 2, h), (w, 0.05, 0.18), "wood", jitter=0.003)
    box((0.15, 0, h - 0.02), (0.03, d - 0.06, 0.1), "wood")
    for _ in range(14):
        x = rng.uniform(-0.5, 0.05)
        y = rng.uniform(-0.28, 0.28)
        rock((x, y, h - 0.02), rng.uniform(0.04, 0.07), "ore", subdiv=1)
    for _ in range(5):
        rock((rng.uniform(0.22, 0.52), rng.uniform(-0.25, 0.25), h - 0.03), rng.uniform(0.04, 0.06), "rock", subdiv=1)
    for k in range(4):
        rock((rng.uniform(0.25, 0.5), rng.uniform(-0.2, 0.2), h + 0.0), 0.03, "bronze", subdiv=1)
    rock((-1.05, 0.05, 0.12), 0.35, "ore", subdiv=2, squash=0.55)
    for _ in range(8):
        a = rng.uniform(0, math.tau)
        rock((-1.05 + math.cos(a) * 0.38, 0.05 + math.sin(a) * 0.32, 0.04), rng.uniform(0.05, 0.09), "ore", subdiv=1)
    for k in range(3):
        z = 0.06 + k * 0.1
        for j in range(3 - k):
            y = 0.48 + (j - (2 - k) / 2) * 0.11
            box((0.15, y + 0.06, z), (1.6, 0.1, 0.1), "timber", rot=(0, 0, 0.02 * (j - 1)), jitter=0.004)
    street("pickaxe", (0.68, -0.2, 0), -0.4, 1.0)
    street("bucket", (-0.55, -0.42, 0), 0.0, 0.8)
    return finish("miner", height=0.9)


def villager():
    kit.reset(seed=48)
    tray_z = 0.42
    box((0, 0, tray_z), (0.55, 0.75, 0.04), "wood_dark")
    for sx in (-1, 1):
        box((sx * 0.3, 0, tray_z + 0.15), (0.04, 0.78, 0.3), "wood", rot=(0, sx * 0.2, 0), jitter=0.003)
    box((0, -0.4, tray_z + 0.13), (0.6, 0.04, 0.26), "wood", rot=(0.3, 0, 0), jitter=0.003)
    box((0, 0.38, tray_z + 0.15), (0.66, 0.04, 0.3), "wood", rot=(-0.2, 0, 0), jitter=0.003)
    rim = [(0.18, -0.03), (0.22, -0.03), (0.22, 0.03), (0.18, 0.03)]
    wheel = lathe("wheel", rim + [rim[0]], "wood_dark", segments=12, smooth=False, caps=False)
    wheel.rotation_euler = (0, math.pi / 2, 0)
    wheel.location = (0, -0.62, 0.22)
    for i in range(6):
        a = math.tau * i / 6
        segment((0, -0.62, 0.22), (0, -0.62 + math.cos(a) * 0.19, 0.22 + math.sin(a) * 0.19), 0.012, "timber", verts=4)
    segment((-0.05, -0.62, 0.22), (0.05, -0.62, 0.22), 0.04, "iron", verts=6)
    for sx in (-1, 1):
        segment((sx * 0.22, -0.66, 0.24), (sx * 0.3, 0.95, 0.52), 0.03, "timber", verts=6)
        segment((sx * 0.25, 0.25, tray_z - 0.02), (sx * 0.27, 0.3, 0.0), 0.025, "timber", verts=5)
    for _ in range(10):
        rock((rng.uniform(-0.18, 0.18), rng.uniform(-0.25, 0.25), tray_z + 0.08), rng.uniform(0.07, 0.11), "straw", subdiv=1)
    for _ in range(4):
        rock((rng.uniform(-0.15, 0.15), rng.uniform(-0.2, 0.2), tray_z + 0.14), rng.uniform(0.04, 0.06), "rock", subdiv=1)
    head = (0.7, -0.15, 0.0)
    top = (0.55, 0.1, 1.3)
    segment((head[0], head[1], 0.38), top, 0.02, "timber", verts=6)
    segment((0.7, -0.15, 0.4), (0.72, -0.16, 0.02), 0.03, "straw", r1=0.09, verts=8)
    segment((0.69, -0.15, 0.38), (0.71, -0.15, 0.44), 0.035, "rope", verts=6)
    for _ in range(6):
        rock((rng.uniform(-0.9, -0.4), rng.uniform(-0.5, -0.1), 0.0), rng.uniform(0.06, 0.12), "straw", subdiv=1, squash=0.3)
    basket = [(0.0, 0.0), (0.16, 0.0), (0.2, 0.18), (0.22, 0.2), (0.19, 0.2), (0.17, 0.05), (0.0, 0.05)]
    lathe("basket", basket, "straw", segments=10, location=(-0.6, 0.25, 0))
    return finish("villager", height=0.8)


def cart():
    kit.reset(seed=49)
    r = 0.5
    bed = r + 0.08
    box((0, 0, bed), (1.7, 1.05, 0.06), "wood", bevel=0.005, jitter=0.003)
    for sy in (-1, 1):
        box((0, sy * 0.52, bed + 0.17), (1.7, 0.05, 0.3), "wood", jitter=0.004)
        for x in (-0.8, -0.27, 0.27, 0.8):
            box((x, sy * 0.55, bed + 0.17), (0.06, 0.04, 0.36), "timber")
    box((-0.85, 0, bed + 0.17), (0.05, 1.05, 0.3), "wood", jitter=0.004)
    segment((0.1, -0.66, r), (0.1, 0.66, r), 0.04, "iron", verts=6)
    for sy in (-0.62, 0.62):
        rim = [(r - 0.06, -0.045), (r, -0.045), (r, 0.045), (r - 0.06, 0.045)]
        w = lathe("rim", rim + [rim[0]], "wood_dark", segments=16, smooth=False, caps=False)
        w.rotation_euler = (math.pi / 2, 0, 0)
        w.location = (0.1, sy, r)
        segment((0.1, sy - 0.08, r), (0.1, sy + 0.08, r), 0.09, "iron", verts=8)
        for i in range(8):
            a = math.tau * i / 8
            segment((0.1, sy, r), (0.1 + math.cos(a) * (r - 0.05), sy, r + math.sin(a) * (r - 0.05)), 0.024, "timber", verts=5)
    for sy in (-1, 1):
        segment((0.75, sy * 0.42, bed - 0.04), (1.75, sy * 0.33, 0.08), 0.038, "timber", verts=6)
    segment((1.6, -0.36, 0.14), (1.6, 0.36, 0.14), 0.025, "timber", verts=5)
    segment((-0.75, 0.0, 0.0), (-0.75, 0.0, bed - 0.03), 0.035, "timber", verts=5)
    crate = kit.box((-0.4, 0.15, bed + 0.26), (0.5, 0.5, 0.46), "wood", bevel=0.01, jitter=0.004)
    crate.rotation_euler = (0, 0, 0.15)
    box((-0.4, -0.27, bed + 0.17), (0.48, 0.3, 0.28), "wood_dark", rot=(0, 0, -0.1), bevel=0.01)
    street("sacks", (0.35, 0.0, bed + 0.02), 1.6, 0.7)
    street("barrel", (-0.35, 0.15, bed + 0.5), 0.3, 0.42)
    box((-0.25, -0.75, 0.06), (0.2, 0.12, 0.12), "wood_dark", rot=(0, 0, 0.2))
    return finish("cart", height=1.0)


def well():
    kit.reset(seed=50)
    tz = 0.42
    for sx in (-1, 1):
        for sy in (-1, 1):
            segment((sx * 0.3, sy * 0.18, 0.0), (sx * 0.24, sy * 0.13, tz), 0.025, "timber", verts=5)
    box((0, 0, tz), (0.62, 0.4, 0.04), "wood_dark")
    tub = [(0.0, 0.0), (0.24, 0.0), (0.3, 0.2), (0.32, 0.22), (0.29, 0.22), (0.27, 0.04), (0.0, 0.04)]
    lathe("tub", tub, "wood", segments=14, location=(0, 0, tz + 0.02))
    for z in (0.06, 0.16):
        rr = 0.25 + z * 0.3 + 0.006
        segment((0, 0, tz + 0.02 + z - 0.012), (0, 0, tz + 0.02 + z + 0.012), rr, "iron", verts=14, cap=False)
    lathe("suds", [(0.0, 0.17), (0.27, 0.17)], "water", segments=14, location=(0, 0, tz + 0.02))
    box((0.08, 0.06, tz + 0.2), (0.3, 0.025, 0.36), "wood", rot=(0.5, 0, 0))
    for k in range(6):
        box((0.08, 0.04 - 0.012 * k, tz + 0.08 + k * 0.045), (0.27, 0.03, 0.01), "timber", rot=(0.5, 0, 0))
    sheet("linen", 0.3, 0.26, 0.04, "cloth_grey", nx=3, ny=3, location=(-0.12, -0.02, tz + 0.2))
    street("bucket", (-0.48, 0.05, 0), 0.4, 0.8)
    basket = [(0.0, 0.0), (0.16, 0.0), (0.19, 0.18), (0.21, 0.2), (0.18, 0.2), (0.17, 0.05), (0.0, 0.05)]
    lathe("basket", basket, "straw", segments=10, location=(0.47, 0.02, 0))
    sheet("pile", 0.3, 0.28, -0.07, "cloth_ochre", nx=3, ny=3, location=(0.47, 0.02, 0.21))
    return finish("well", height=0.8)


def woodpile():
    kit.reset(seed=51)
    for sx in (-1, 1):
        segment((sx * 0.7, 0.25, 0.0), (sx * 0.7, 0.25, 1.0), 0.04, "timber", verts=5)
    for row in range(4):
        z = 0.1 + row * 0.17
        n = 8 - (row % 2)
        for k in range(n):
            x = -0.6 + (k + (row % 2) * 0.5) * 1.2 / 7
            log((x, 0.02, z), (x + rng.uniform(-0.02, 0.02), 0.45, z + rng.uniform(-0.01, 0.01)), rng.uniform(0.07, 0.085))
    sheet("roof", 1.6, 0.6, -0.03, "wood_dark", nx=4, ny=2, location=(0, 0.24, 1.02), tilt=-0.2, thickness=0.04)
    block = (-0.45, -0.3)
    segment((block[0], block[1], 0.0), (block[0], block[1], 0.45), 0.22, "bark", verts=10)
    lathe("ring", [(0.0, 0.45), (0.21, 0.45)], "wood", segments=10, location=(block[0], block[1], 0.0))
    handle0 = (block[0] + 0.05, block[1], 0.47)
    handle1 = (block[0] + 0.5, block[1] - 0.1, 0.62)
    segment(handle0, handle1, 0.02, "timber", verts=6)
    box((block[0] + 0.03, block[1], 0.47), (0.14, 0.035, 0.12), "iron", rot=(0, 0.25, -0.2), bevel=0.005)
    for k in range(4):
        a = 0.6 + k * 0.5
        p = (block[0] + 0.3 + math.cos(a) * 0.15, block[1] + math.sin(a) * 0.08 - 0.05, 0.05)
        segment(p, (p[0] + math.cos(a + 1.4) * 0.28, p[1] + math.sin(a + 1.4) * 0.12, 0.05), 0.05, "wood", verts=3, smooth=False)
    log((0.15, -0.3, 0.08), (0.65, -0.25, 0.08), 0.08)
    box((0.42, -0.36, 0.17), (0.4, 0.01, 0.08), "iron", rot=(0, 0.05, 0.1))
    segment((0.62, -0.36, 0.19), (0.7, -0.36, 0.22), 0.02, "timber", verts=5)
    return finish("woodpile", height=1.0)


BUILDERS = {
    "seer": seer,
    "hunter": hunter,
    "little_girl": little_girl,
    "apothecary": apothecary,
    "bellringer": bellringer,
    "guard": guard,
    "miner": miner,
    "villager": villager,
    "cart": cart,
    "well": well,
    "woodpile": woodpile,
}


if __name__ == "__main__":
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(BUILDERS)
    table_data = json.loads(TABLE.read_text()) if TABLE.exists() else {}
    for station in only:
        entry = table_data.get(station, {"offset": [0.0, 0.0], "yaw": 0.0})
        entry["model"] = f"res://assets/prop_task_{station}.gltf"
        entry["box"] = BUILDERS[station]()
        table_data[station] = entry
    TABLE.write_text(json.dumps({k: table_data[k] for k in BUILDERS if k in table_data}, indent=1) + "\n")
