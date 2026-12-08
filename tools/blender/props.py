import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import kit  # noqa: E402
from mathutils import Vector  # noqa: E402
from kit import ball, box, export, grime, join_all, lathe, rng, rock, segment, sheet  # noqa: E402

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")

PROP_BUDGET = 2000
DECOR_BUDGET = 5000


def street(name, location, rz=0.0, scale=1.0):
    kit.street(out_dir, name, location, rz, scale)


def finish(name, file_name, budget, ground_dark=0.45, height=0.5):
    obj = join_all(name)
    grime(obj, ground_dark=ground_dark, height=height)
    export(out_dir, file_name, budget)


def barrel_body(x=0.0, y=0.0, h=1.1, r=0.4):
    end = r * 0.85
    profile = [(0.0, 0.02), (end, 0.0)]
    for i in range(1, 8):
        t = i / 8
        profile.append((end + (r - end) * math.sin(math.pi * t), h * t))
    profile += [(end, h), (end * 0.92, h - 0.03), (0.0, h - 0.03)]
    lathe("barrel", profile, "wood", segments=14, location=(x, y, 0), radial_noise=0.02)
    for z in (0.1, 0.32, h - 0.32, h - 0.1):
        t = z / h
        rr = end + (r - end) * math.sin(math.pi * t) + 0.012
        segment((x, y, z - 0.035), (x, y, z + 0.035), rr, "iron", verts=14, cap=False)


def crate_body(center=(0.0, 0.0), s=0.9, z0=0.0, rz=0.0):
    cx, cy = center
    c, si = math.cos(rz), math.sin(rz)

    def at(dx, dy, dz):
        return (cx + dx * c - dy * si, cy + dx * si + dy * c, z0 + dz)

    h = s / 2
    b = s * 0.09
    box(at(0, 0, h), (s - 0.04, s - 0.04, s - 0.04), "wood", rot=(0, 0, rz), bevel=0.01)
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(at(sx * (h - b / 2), sy * (h - b / 2), h), (b, b, s), "wood_dark", rot=(0, 0, rz), jitter=0.004)
    for sz in (-1, 1):
        for sy in (-1, 1):
            box(at(0, sy * (h - b / 2), h + sz * (h - b / 2)), (s, b, b), "wood_dark", rot=(0, 0, rz), jitter=0.004)
            box(at(sy * (h - b / 2), 0, h + sz * (h - b / 2)), (b, s, b), "wood_dark", rot=(0, 0, rz), jitter=0.004)
    diag = math.atan2(s, s)
    for sy in (-1, 1):
        box(at(0, sy * (h + 0.005), h), (s * 1.3, 0.03, b * 0.8), "wood_dark", rot=(0, sy * diag, rz))
        box(at(sy * (h + 0.005), 0, h), (0.03, s * 1.3, b * 0.8), "wood_dark", rot=(sy * diag, 0, rz))


def crate():
    kit.reset()
    crate_body()
    finish("prop_crate", "prop_crate.gltf", PROP_BUDGET)


def sack(x, y, z, s=0.3, rz=0.0):
    ball((x, y, z + s * 0.45), (s * 0.55, s * 0.45, s * 0.5), "sack", segments=8, rings=5, rot=(0, 0, rz), jitter=0.015)
    segment((x, y, z + s * 0.85), (x, y, z + s * 1.05), s * 0.12, "sack", r1=s * 0.06, verts=6)


def stall():
    kit.reset()
    w, d, top = 2.2, 0.9, 1.0
    box((0, 0, top / 2), (w, d, top - 0.06), "wood", bevel=0.01)
    box((0, 0, top - 0.03), (w + 0.12, d + 0.1, 0.06), "wood_dark", bevel=0.01)
    for x in (-w / 2 + 0.05, w / 2 - 0.05):
        for y in (-d / 2, d / 2):
            box((x, y, top / 2), (0.1, 0.1, top), "wood_dark", jitter=0.004)
    back_h, front_h = 2.4, 1.95
    for x in (-1.2, 1.2):
        segment((x, 0.9, 0), (x, 0.9, back_h), 0.05, "timber", verts=6)
        segment((x, -0.7, 0), (x, -0.7, front_h), 0.045, "timber", verts=6)
    run = math.hypot(1.6, back_h - front_h)
    tilt = math.atan2(back_h - front_h, 1.6)
    sheet("canopy", 2.7, run + 0.2, 0.12, "cloth_ochre", nx=8, ny=4, location=(0, 0.1, (back_h + front_h) / 2 + 0.04), tilt=tilt)
    valance = []
    for i in range(10):
        x0 = -1.35 + i * 0.27
        drop = 0.22 + 0.04 * (i % 2)
        valance.append(((x0, -0.86, front_h + 0.02), (x0 + 0.27, -0.86, front_h + 0.02), (x0 + 0.135, -0.87, front_h - drop)))
    verts = [v for tri in valance for v in tri]
    kit.poly("valance", verts, [(3 * i, 3 * i + 1, 3 * i + 2) for i in range(len(valance))], "cloth_ochre")
    street("chest", (-0.65, 0.1, top), 0.3, 0.8)
    street("pot", (0.05, -0.05, top), 0.4, 0.75)
    street("bucket", (0.5, 0.15, top), 1.2, 0.8)
    street("pot", (0.85, -0.1, top), 2.0, 0.6)
    street("sacks", (1.5, 0.45, 0), 1.9, 0.75)
    finish("prop_stall", "prop_stall.gltf", DECOR_BUDGET)


def wheel(x, y, z, r=0.45):
    rim = [(r - 0.05, -0.04), (r, -0.04), (r, 0.04), (r - 0.05, 0.04)]
    obj = lathe("rim", rim + [rim[0]], "wood_dark", segments=16, smooth=False, caps=False)
    obj.rotation_euler = (0, math.pi / 2, 0)
    obj.location = (x, y, z)
    segment((x - 0.08, y, z), (x + 0.08, y, z), 0.08, "iron", verts=8)
    for i in range(8):
        a = math.tau * i / 8
        segment((x, y, z), (x, y + math.cos(a) * (r - 0.04), z + math.sin(a) * (r - 0.04)), 0.022, "timber", verts=5)


def cart():
    kit.reset()
    r = 0.45
    bed_z = r + 0.05
    box((0, 0, bed_z), (1.0, 1.4, 0.06), "wood", bevel=0.005)
    for sx in (-1, 1):
        box((sx * 0.5, 0, bed_z + 0.15), (0.05, 1.4, 0.26), "wood", jitter=0.004)
    box((0, 0.7, bed_z + 0.15), (1.0, 0.05, 0.26), "wood", jitter=0.004)
    segment((-0.62, 0, r), (0.62, 0, r), 0.035, "iron", verts=6)
    wheel(-0.6, 0, r, r)
    wheel(0.6, 0, r, r)
    for sx in (-1, 1):
        segment((sx * 0.42, 0.6, bed_z - 0.05), (sx * 0.32, -1.6, 0.08), 0.035, "timber", verts=6)
    segment((0, -1.0, 0), (0, -1.0, bed_z - 0.12), 0.03, "timber", verts=5)
    crate_body((0.15, 0.25), 0.45, bed_z + 0.03, 0.2)
    sack(-0.25, -0.2, bed_z + 0.03, 0.4, 0.7)
    finish("prop_cart", "prop_cart.gltf", PROP_BUDGET)


def brazier():
    kit.reset()
    bowl_z = 0.72
    bowl = [(0.0, bowl_z), (0.16, bowl_z), (0.27, bowl_z + 0.1), (0.32, bowl_z + 0.22), (0.30, bowl_z + 0.24), (0.25, bowl_z + 0.12), (0.0, bowl_z + 0.1)]
    lathe("bowl", bowl, "iron", segments=12)
    for i in range(3):
        a = math.tau * i / 3
        segment((math.cos(a) * 0.14, math.sin(a) * 0.14, bowl_z + 0.02), (math.cos(a) * 0.3, math.sin(a) * 0.3, 0), 0.025, "iron", verts=5)
    segment((0, 0, 0.3), (0, 0, bowl_z), 0.03, "iron", verts=6)
    for i in range(6):
        a = math.tau * i / 6
        rock((math.cos(a) * 0.13, math.sin(a) * 0.13, bowl_z + 0.16), 0.07, "ember", subdiv=1)
    rock((0, 0, bowl_z + 0.18), 0.08, "coal", subdiv=1)
    finish("prop_brazier", "prop_brazier.gltf", PROP_BUDGET, ground_dark=0.2)


def lantern_body(x, y, z, s=1.0):
    box((x, y, z), (0.18 * s, 0.18 * s, 0.26 * s), "glass_warm")
    for sx in (-1, 1):
        for sy in (-1, 1):
            segment((x + sx * 0.1 * s, y + sy * 0.1 * s, z - 0.14 * s), (x + sx * 0.1 * s, y + sy * 0.1 * s, z + 0.14 * s), 0.012 * s, "iron", verts=4)
    segment((x, y, z + 0.13 * s), (x, y, z + 0.25 * s), 0.14 * s, "iron", r1=0.02 * s, verts=4)
    box((x, y, z - 0.15 * s), (0.24 * s, 0.24 * s, 0.04 * s), "iron")
    segment((x, y, z + 0.25 * s), (x, y, z + 0.33 * s), 0.025 * s, "iron", verts=4)


def lantern_post():
    kit.reset()
    h = 2.6
    box((0, 0, 0.1), (0.4, 0.4, 0.2), "wood_dark", bevel=0.02)
    segment((0, 0, 0), (0, 0, h), 0.07, "timber", r1=0.06, verts=8)
    segment((0, 0, h - 0.15), (0, -0.6, h - 0.15), 0.035, "timber", verts=6)
    segment((0, 0, h - 0.55), (0, -0.4, h - 0.17), 0.025, "timber", verts=5)
    segment((0, -0.55, h - 0.15), (0, -0.55, h - 0.3), 0.008, "iron", verts=4)
    lantern_body(0, -0.55, h - 0.48)
    finish("prop_lantern_post", "prop_lantern_post.gltf", PROP_BUDGET)


def lueur_ore():
    kit.reset(seed=11)
    rock((0, 0, 0.2), 0.32, "ore", subdiv=2, squash=0.7)
    rock((0.3, 0.15, 0.1), 0.18, "ore", subdiv=1)
    rock((-0.25, 0.2, 0.08), 0.15, "ore", subdiv=1)
    for _ in range(11):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(0.0, 0.22)
        base = Vector((math.cos(a) * rr, math.sin(a) * rr, 0.18))
        out = Vector((math.cos(a) * rng.uniform(0.2, 0.7), math.sin(a) * rng.uniform(0.2, 0.7), 1.0)).normalized()
        length = rng.uniform(0.22, 0.42)
        width = rng.uniform(0.04, 0.075)
        mid = base + out * length
        segment(base, mid, width, "lueur", verts=6, smooth=False)
        segment(mid, mid + out * width * 2.2, width, "lueur", r1=0.0, verts=6, smooth=False)
    for _ in range(5):
        a = rng.uniform(0, math.tau)
        rock((math.cos(a) * 0.45, math.sin(a) * 0.45, 0.03), rng.uniform(0.04, 0.07), "ore", subdiv=1)
    finish("prop_lueur_ore", "prop_lueur_ore.gltf", PROP_BUDGET, ground_dark=0.3, height=0.3)


def log(p0, p1, r):
    segment(p0, p1, r, "bark", r1=r * rng.uniform(0.8, 1.0), verts=7)


def pyre():
    kit.reset(seed=5)
    stake_h = 3.4
    segment((0, 0, 0), (0, 0, stake_h), 0.11, "bark", r1=0.09, verts=8)
    for z in (1.7, 2.35):
        segment((0, 0, z - 0.05), (0, 0, z + 0.05), 0.125, "rope", verts=8, cap=False)
    box((0, 0, 0.12), (2.2, 2.2, 0.24), "wood_dark", rot=(0, 0, 0.3), bevel=0.02, jitter=0.02)
    for layer, z in enumerate((0.3, 0.48)):
        span = 2.0 - layer * 0.5
        for i in range(5 - layer):
            off = -span / 2 + span * (i + 0.5) / (5 - layer)
            if layer % 2 == 0:
                log((-span / 2, off, z), (span / 2, off, z + 0.02), 0.09)
            else:
                log((off, -span / 2, z), (off, span / 2, z + 0.02), 0.09)
    for i in range(14):
        a = math.tau * i / 14 + rng.uniform(-0.1, 0.1)
        r0 = rng.uniform(0.85, 1.05)
        foot = (math.cos(a) * r0, math.sin(a) * r0, 0.25)
        head = (math.cos(a) * 0.22, math.sin(a) * 0.22, rng.uniform(1.3, 1.6))
        log(foot, head, rng.uniform(0.05, 0.08))
    for i in range(7):
        a = math.tau * i / 7 + 0.2
        x, y = math.cos(a) * 1.2, math.sin(a) * 1.2
        tx, ty = -math.sin(a) * 0.45, math.cos(a) * 0.45
        for k in range(5):
            dz = 0.06 + (k % 3) * 0.07
            dr = 1.0 + (k - 2) * 0.03
            segment((x * dr - tx, y * dr - ty, dz), (x * dr + tx, y * dr + ty, dz + rng.uniform(-0.03, 0.03)), 0.03, "bark", verts=5)
        segment((x - tx * 0.4, y - ty * 0.4, 0.15), (x - tx * 0.4, y - ty * 0.4, 0.17), 0.13, "rope", verts=6, cap=False)
    finish("prop_pyre", "prop_pyre.gltf", DECOR_BUDGET, ground_dark=0.35, height=0.8)


def minecart():
    kit.reset()
    r = 0.17
    for sy in (-0.42, 0.42):
        segment((-0.5, sy, r), (0.5, sy, r), 0.035, "iron", verts=6)
        for sx in (-0.45, 0.45):
            segment((sx - 0.035, sy, r), (sx + 0.035, sy, r), r, "iron", verts=12)
            segment((sx - 0.05, sy, r), (sx + 0.05, sy, r), 0.05, "wood_dark", verts=6)
    box((0, 0, 0.3), (0.84, 1.24, 0.07), "wood_dark", jitter=0.004)
    for sx in (-1, 1):
        box((sx * 0.46, 0, 0.64), (0.06, 1.3, 0.64), "wood", rot=(0, sx * 0.12, 0), jitter=0.004)
    for sy in (-1, 1):
        box((0, sy * 0.66, 0.64), (0.98, 0.06, 0.64), "wood", rot=(-sy * 0.12, 0, 0), jitter=0.004)
    for z, grow in ((0.42, 0.0), (0.9, 0.11)):
        for sx in (-1, 1):
            box((sx * (0.47 + grow / 2), 0, z), (0.035, 1.34 + grow * 2, 0.07), "iron")
        for sy in (-1, 1):
            box((0, sy * (0.67 + grow / 2), z), (1.0 + grow * 2, 0.035, 0.07), "iron")
    for sy in (-1, 1):
        segment((-0.2, sy * 0.74, 0.5), (0.2, sy * 0.74, 0.5), 0.03, "iron", verts=6)
    finish("prop_minecart", "prop_minecart.gltf", PROP_BUDGET, ground_dark=0.4, height=0.6)


def remedy():
    kit.reset()
    rim = 0.16
    profile = [(0.0, 0.0), (0.12, 0.0), (0.15, 0.04), (rim, 0.13), (rim - 0.015, 0.13), (0.13, 0.03), (0.0, 0.03)]
    lathe("basket", profile, "straw", segments=12, radial_noise=0.01)
    segment((-rim + 0.02, 0, 0.13), (rim - 0.02, 0, 0.13), 0.012, "wood_dark", verts=5)
    for t in range(1, 6):
        a = math.pi * t / 6
        segment((-rim * math.cos(a - math.pi / 6), 0, 0.13 + rim * math.sin(a - math.pi / 6)), (-rim * math.cos(a), 0, 0.13 + rim * math.sin(a)), 0.012, "wood_dark", verts=5)
    flask = [(0.0, 0.0), (0.045, 0.0), (0.055, 0.05), (0.045, 0.1), (0.018, 0.13), (0.018, 0.18), (0.0, 0.18)]
    lathe("flask", flask, "glass_warm", segments=10, location=(0.05, 0.03, 0.03))
    segment((0.05, 0.03, 0.18), (0.05, 0.03, 0.21), 0.02, "wood", verts=6)
    ball((-0.06, -0.03, 0.09), (0.07, 0.06, 0.05), "cloth_ochre", segments=8, rings=5, jitter=0.01)
    sack(-0.05, 0.06, 0.03, s=0.12, rz=0.6)
    finish("prop_remedy", "prop_remedy.gltf", PROP_BUDGET, ground_dark=0.3, height=0.15)


for build in (crate, stall, cart, brazier, lantern_post, lueur_ore, pyre, minecart, remedy):
    build()
