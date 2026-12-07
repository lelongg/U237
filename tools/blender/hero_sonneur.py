import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import hero  # noqa: E402
from hero import LEAN, SKIRT, box, fabric, make_part, ring, rod, shell, solidify  # noqa: E402
from mathutils import Vector  # noqa: E402

HUMP = (1.34, 0.13, 0.17, 0.075)
CAPE_TOP = 1.42
CAPE_HEM = 0.52
CAPE_ARC = (40.0, 140.0)
SPINE = (("DEF-spine.003", 1.45), ("DEF-spine.002", 1.2), ("DEF-spine.001", 1.0), ("DEF-hips", 0.7))
BLEND_SPAN = 0.14


def hump(body):
    z0, rz, rx, depth = HUMP
    for v in body.data.vertices:
        if v.co.y <= 0.0:
            continue
        k = math.exp(-(((v.co.z - z0) / rz) ** 2) - (v.co.x / rx) ** 2)
        v.co.y += depth * k * min(1.0, v.co.y / 0.06)
        v.co.z += 0.02 * k


def lathe(name, profile, seg=28):
    verts, faces = [], []
    for r, z in profile:
        for j in range(seg):
            a = math.tau * j / seg
            verts.append((math.cos(a) * r, math.sin(a) * r, z))
    for i in range(len(profile) - 1):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    return hero.link(bpy.data.objects.new(name, mesh))


def place(obj, at, tilt=0.0):
    obj.rotation_euler.x = math.radians(tilt)
    obj.location = at
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def bell(at, height=0.15):
    h = height
    profile = [(0.002, h * 1.0), (0.022, h * 0.99), (0.03, h * 0.95), (0.033, h * 0.85), (0.034, h * 0.65), (0.037, h * 0.45), (0.045, h * 0.25), (0.058, h * 0.1), (0.066, h * 0.03), (0.068, 0.0), (0.062, -0.004), (0.058, h * 0.02)]
    body = lathe("Bell", [(r, z - h / 2) for r, z in profile], seg=18)
    solidify(body, 0.004)
    crown = rod("BellCrown", Vector((0, 0, h / 2 - 0.005)), Vector((0, 0, h / 2 + 0.03)), 0.012, 0.008, verts=10)
    clapper = rod("Clapper", Vector((0, 0, h * 0.3)), Vector((0, 0, -h * 0.48)), 0.005, 0.014, verts=8)
    bands = [ring("BellBand", z - h / 2, r + 0.0025, r + 0.0025, 0.006, seg=18) for r, z in ((0.0345, h * 0.82), (0.059, h * 0.12))]
    return [place(o, at, tilt=-8.0) for o in [body, crown, clapper] + bands]


def rope(name, points, radius=0.009, twist=55.0, closed=False):
    path = [Vector(p) for p in points]
    strands = []
    length = 0.0
    lengths = [0.0]
    for a, b in zip(path, path[1:]):
        length += (b - a).length
        lengths.append(length)
    for k in range(3):
        curve = bpy.data.curves.new(f"{name}{k}", "CURVE")
        curve.dimensions = "3D"
        curve.bevel_depth = radius * 0.55
        curve.bevel_resolution = 0
        spline = curve.splines.new("POLY")
        spline.points.add(len(path) - 1)
        for i, p in enumerate(path):
            prev, nxt = path[max(0, i - 1)], path[min(len(path) - 1, i + 1)]
            t = (nxt - prev).normalized()
            n = t.cross(Vector((0, 0, 1)) if abs(t.z) < 0.9 else Vector((1, 0, 0))).normalized()
            bn = t.cross(n)
            a = lengths[i] * twist + k * math.tau / 3
            q = p + (n * math.cos(a) + bn * math.sin(a)) * radius * 0.5
            spline.points[i].co = (q.x, q.y, q.z, 1.0)
        spline.use_cyclic_u = closed
        obj = hero.link(bpy.data.objects.new(f"{name}{k}", curve))
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.convert(target="MESH")
        strands.append(bpy.context.active_object)
    bpy.ops.object.select_all(action="DESELECT")
    for o in strands:
        o.select_set(True)
    bpy.context.view_layer.objects.active = strands[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def coil(name, center, radius=0.065, turns=3, pitch=0.018, step=0.028):
    points = []
    n = int(turns * math.tau * radius / step)
    for i in range(n + 1):
        a = math.tau * turns * i / n
        r = radius * (1.0 + 0.06 * math.sin(a * 2.3))
        points.append(center + Vector((0.012 * math.sin(a * 0.5) + (i / n - 0.5) * pitch * turns, math.cos(a) * r, math.sin(a) * r * 1.15)))
    return rope(name, points, radius=0.011, twist=260.0)


def mantle_weights(low, ids):
    groups = {n: low.vertex_groups[n] for n, _ in SPINE}
    top = SKIRT["top"]
    for i in ids:
        v = low.data.vertices[i]
        if v.co.z <= top:
            continue
        w = min(1.0, (v.co.z - top) / BLEND_SPAN)
        for g in v.groups:
            g.weight *= 1.0 - w
        z = min(SPINE[0][1], v.co.z)
        for k in range(len(SPINE) - 1):
            (b0, z0), (b1, z1) = SPINE[k], SPINE[k + 1]
            if z >= z1:
                t = (z0 - z) / (z0 - z1)
                groups[b0].add([i], w * (1.0 - t), "ADD")
                groups[b1].add([i], w * t, "ADD")
                break


def soften_arms(low, ids, keep=0.4):
    for side in ("L", "R"):
        arm = low.vertex_groups[f"DEF-upper_arm.{side}"]
        shoulder = low.vertex_groups[f"DEF-shoulder.{side}"]
        for i in ids:
            for g in low.data.vertices[i].groups:
                if g.group == arm.index and g.weight > 0.0:
                    moved = g.weight * (1.0 - keep)
                    g.weight -= moved
                    shoulder.add([i], moved, "ADD")


def finish(rig, b, lows, visible):
    hero.skirt_rig(rig)
    hero.twist_rig(rig)
    hero.bake_twist()
    body = b["body"]
    hero.twist_weights(body, rig)
    bands = hero.armbands(body)
    ref = hero.copy_obj(body, "BodyRef")
    ref.hide_render = True
    hero.hide_body(body, visible)
    names = [o.name.split(".")[0] for o in lows]
    kinds = ["loose" if o.get("mantle") else "spring" if o.get("skirt") else "rigid" if o.get("bone") else "tight" for o in lows]
    mantle, soft = [], []
    offset = 0
    for o in lows:
        n = len(o.data.vertices)
        if o.get("mantle"):
            mantle.extend(range(offset, offset + n))
        if o.get("soft_arm"):
            soft.extend(range(offset, offset + n))
        offset += n
    outfit = hero.bake_outfit("sonneur", lows, extra_ao=[body] + b["hair"])
    hero.decimate(body, 0.38)
    for h in b["hair"]:
        hero.decimate(h, 0.5 if h.name.startswith("Eyebrows") else 0.65)
    hero.skin_outfit(outfit, lows, ref, rig)
    mantle_weights(outfit, mantle)
    soften_arms(outfit, soft)
    hero.skin_outfit(bands, [], ref, rig)
    hero.clip_report("sonneur", rig, outfit, ref, names, kinds, visible)
    hero.assemble("Sonneur", rig, [body, b["eyes"]] + b["hair"] + [outfit, bands], scale=1.0)
    hero.export("char_sonneur.gltf", rig)


def body_radius(body, cy):
    bins = {}
    for v in body.data.vertices:
        c = v.co
        if c.z > 1.3 and abs(c.x) > 0.22:
            continue
        r = math.hypot(c.x, c.y - cy)
        a = int(math.degrees(math.atan2(c.y - cy, c.x)) // 6)
        key = (a, int(c.z // 0.04))
        bins[key] = max(bins.get(key, 0.0), r)
    return bins


def cape(body):
    cy = 0.0
    bins = body_radius(body, cy)
    a0, a1 = (math.radians(a) for a in CAPE_ARC)
    cols, rows = 34, 40
    verts, faces = [], []
    for i in range(cols + 1):
        a = a0 + (a1 - a0) * i / cols
        hang = 0.0
        for j in range(rows + 1):
            t = j / rows
            z = CAPE_TOP + (CAPE_HEM - CAPE_TOP) * t
            zb = int(z // 0.04)
            ab = int(math.degrees(a) // 6)
            r = max(bins.get((ab + d, zb + e), 0.0) for d in (-1, 0, 1) for e in (-1, 0, 1)) + 0.03
            hang = max(hang, r)
            fold = 0.018 * t * math.sin(a * 11.0 + 0.8 * math.sin(z * 9.0)) + 0.008 * math.sin(a * 23.0 + 1.3)
            width = 0.05 * t * abs(math.cos(a))
            rr = hang + 0.03 * t + fold
            verts.append((math.cos(a) * (rr + width), cy + math.sin(a) * rr, z))
    for i in range(cols):
        for j in range(rows):
            k = i * (rows + 1) + j
            faces.append((k, k + 1, k + rows + 2, k + rows + 1))
    mesh = bpy.data.meshes.new("Cape")
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    obj = hero.link(bpy.data.objects.new("Cape", mesh))
    hero.ragged_hem(obj, CAPE_HEM + 0.2, depth=0.2, amount=0.6, seed=9.0, freq=9.0)
    solidify(obj, 0.007)
    return obj


def weld(body):
    obj = hero.copy_obj(body, "Welded")
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
    bm.to_mesh(obj.data)
    bm.free()
    obj.hide_render = True
    return obj


def prune(low, body, limit=0.07):
    from mathutils.bvhtree import BVHTree

    bm = bmesh.new()
    bm.from_mesh(body.data)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    bm = bmesh.new()
    bm.from_mesh(low.data)
    far = [v for v in bm.verts if tree.find_nearest(v.co)[3] > limit]
    bmesh.ops.delete(bm, geom=far, context="VERTS")
    bm.to_mesh(low.data)
    bm.free()
    print(f"  pruned {low.name}: {len(far)} spikes")
    return low


def inner(offset):
    def clamped(co):
        off = offset(co)
        return min(off, max(0.003, abs(co.x) * 0.6)) if co.z < 0.8 else off

    return clamped


def clamp_midline(obj, margin=0.012):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    seen = set()
    for start in bm.verts:
        if start.index in seen:
            continue
        island, stack = [], [start]
        seen.add(start.index)
        while stack:
            v = stack.pop()
            island.append(v)
            for e in v.link_edges:
                o = e.other_vert(v)
                if o.index not in seen:
                    seen.add(o.index)
                    stack.append(o)
        side = math.copysign(1.0, sum(v.co.x for v in island))
        for v in island:
            if v.co.z < 0.6 and v.co.x * side < margin:
                v.co.x = side * margin
    bm.to_mesh(obj.data)
    bm.free()


def separate_legs(lows):
    for low in lows:
        if low.name.startswith(("Boots", "BootCuff", "BootStrap")):
            for o in (low, bpy.data.objects[low["high"]]):
                clamp_midline(o)


def replace_trousers(body, lows, trouser_m):
    old = next(o for o in lows if o.name.startswith("Trousers"))
    bpy.data.objects.remove(bpy.data.objects[old["high"]])
    lows.remove(old)
    bpy.data.objects.remove(old)
    trousers = shell(body, "Trousers", lambda c: 0.37 < c.z < 1.02 and not (abs(c.x) < 0.03 and c.z < 0.85), inner(lambda co: 0.014), cuts=(((0, 0, 0.39), (0, 0, 1)),), smooth_iter=15)
    lows.insert(0, make_part(trousers, lambda o: hero.folds(o, 0.01, 11, 0.35), trouser_m, decimate=0.27))


def build():
    rig = hero.start()
    old = {**LEAN, "DEF-spine.002": 0.92, "DEF-spine.003": 0.95, "DEF-upper_arm.L": 0.85, "DEF-upper_arm.R": 0.85}
    b = hero.base(rig, "Male", None, "Eyebrows_Regular", beard="Hair_Beard", slim=old, skin=(0.93, 0.78, 0.68), hair_rgb=(0.3, 0.28, 0.26))
    body = b["body"]
    hero.face_shape([body] + b["hair"], rig, nose=0.014, nose_width=0.004, brow=0.009, hollow=-0.009, cheekbones=0.006, jaw=0.004, chin=0.003)
    hump(body)
    emblem = hero.emblem_image(Path(bpy.app.tempdir or "/tmp") / "emblem_vaudrecote.png")
    violet = (0.27, 0.18, 0.33)
    cape_m = fabric("Cape", violet, "caban", tile=0.3, dirt=0.5, wear=0.3, cloth=1.0, decal=(emblem, (0.0, 1.08), 0.3))
    hood_m = fabric("Hood", violet, "caban", tile=0.3, dirt=0.4, wear=0.2, cloth=1.0)
    tunic_m = fabric("Tunic", (0.4, 0.29, 0.17), "rough_linen", tile=0.25, dirt=0.55, cloth=1.0)
    leather_m = fabric("Leather", (0.4, 0.24, 0.12), "brown_leather", tile=0.3, roughness=0.6, dirt=0.3, wear=0.3, cloth=0.5)
    dark_leather = fabric("LeatherDark", (0.2, 0.13, 0.08), "brown_leather", tile=0.3, roughness=0.6, wear=0.25, cloth=0.5)
    trouser_m = fabric("Trousers", (0.26, 0.24, 0.24), "caban", tile=0.3, dirt=0.55, cloth=1.0)
    rope_m = fabric("Rope", (0.6, 0.47, 0.3), "rough_linen", tile=0.06, roughness=0.9, dirt=0.35, cloth=0.4)
    wrap_m = fabric("Wraps", (0.58, 0.52, 0.42), "rough_linen", tile=0.15, dirt=0.6, cloth=1.0)
    bronze_m = fabric("Bronze", (0.72, 0.5, 0.24), None, roughness=0.42, metallic=0.75, dirt=0.35, wear=0.6)
    iron_m = fabric("Iron", (0.3, 0.29, 0.28), None, roughness=0.45, metallic=0.9, dirt=0.2, wear=0.4)
    lows = []

    welded = weld(body)
    hero.legs(body, lows, trouser_m, leather_m, sole_m=dark_leather, buckle_m=iron_m)
    replace_trousers(body, lows, trouser_m)
    separate_legs(lows)
    for low in lows:
        if low.name.startswith(("Trousers", "Boots")):
            prune(low, welded, 0.08)
    tunic = shell(welded, "Tunic", lambda c: 0.88 < c.z < 1.55 and abs(c.x) < 0.5 and not (c.z > 1.5 and abs(c.x) < 0.09) and not (abs(c.x) > 0.3 and c.z < 1.345), lambda co: 0.02, cuts=(((0.49, 0, 0), (-1, 0, 0)), ((-0.49, 0, 0), (1, 0, 0))), smooth_iter=20)
    hero.ragged_hem(tunic, 0.95, depth=0.07, amount=0.45, seed=2.0, freq=16.0)
    lows.append(make_part(tunic, lambda o: hero.folds(o, 0.012, 10, 0.4, seed=3.0), tunic_m, decimate=0.2))
    prune(lows[-1], welded)
    lows[-1]["smooth"] = True
    head = rig.matrix_world @ rig.data.bones["DEF-head"].head_local

    def hooded(c):
        r = c - head
        face = r.y < -0.025 and abs(r.x) < 0.078 and -0.1 < r.z < 0.12
        return c.z > 1.44 and abs(c.x) < 0.15 and not face

    def hood_off(co):
        r = co - head
        return 0.022 + 0.03 * max(0.0, r.y + 0.02) / 0.1 + 0.008 * max(0.0, r.z - 0.06) / 0.1

    hood = shell(welded, "Hood", hooded, hood_off, smooth_iter=10)
    for v in hood.data.vertices:
        r = v.co - head
        if r.z > 0.04 and r.y > -0.02:
            k = min(1.0, (r.z - 0.04) / 0.14) * min(1.0, (r.y + 0.02) / 0.12)
            v.co += Vector((0.0, 0.07, -0.03)) * k * k
        if r.y < -0.04 and r.z > 0.06:
            v.co.y -= 0.025 * min(1.0, (r.z - 0.06) / 0.06)
    solidify(hood, 0.009)
    lows.append(make_part(hood, lambda o: hero.folds(o, 0.008, 12, 0.8, seed=13.0), hood_m, decimate=0.22))
    lows[-1]["smooth"] = True
    capelet = shell(welded, "Capelet", lambda c: 1.22 < c.z < 1.5 and abs(c.x) < 0.25 and not (c.z > 1.44 and abs(c.x) < 0.15), lambda co: 0.045 + 0.02 * max(0.0, co.y) / 0.12, smooth_iter=14)
    hero.ragged_hem(capelet, 1.36, depth=0.12, amount=0.55, seed=3.0, freq=14.0)
    solidify(capelet, 0.009)
    lows.append(make_part(capelet, lambda o: hero.folds(o, 0.012, 11, 0.6, seed=14.0), hood_m, decimate=0.3))
    lows[-1]["soft_arm"] = True
    lows[-1]["smooth"] = True
    drape = cape(body)
    lows.append(make_part(drape, lambda o: hero.folds(o, 0.014, 7, 0.3, seed=9.0), cape_m, decimate=0.15, subdiv=0))
    lows[-1]["skirt"] = True
    lows[-1]["mantle"] = True
    lows.append(make_part(ring("Belt", 0.98, 0.205, 0.17, 0.05), None, leather_m, subdiv=0))
    lows.append(make_part(box("Buckle", (0.03, -0.175, 0.98), (0.05, 0.012, 0.045)), None, iron_m, subdiv=0))
    lows.append(make_part(hero.strap(body, "Baldric", (0, 0, 1.22), (0.62, 0, -0.78), 0.05, 0.06), None, dark_leather, subdiv=0))
    satchel = box("Satchel", (0.2, -0.01, 0.74), (0.05, 0.15, 0.13), bevel=0.02)
    lows.append(make_part(satchel, lambda o: hero.folds(o, 0.004, 20, 1.0, seed=2.0), leather_m, subdiv=1, bone="DEF-thigh.L"))
    lows.append(make_part(box("Flap", (0.229, -0.01, 0.775), (0.012, 0.16, 0.08), bevel=0.004), None, dark_leather, subdiv=0, bone="DEF-thigh.L"))
    bell_at = Vector((-0.02, -0.25, 1.15))
    for part in bell(bell_at):
        lows.append(make_part(part, None, bronze_m, subdiv=1, bone="DEF-spine.002"))
    cord = [bell_at + Vector((0, 0.0, 0.095)), bell_at + Vector((0.0, 0.02, 0.115)), bell_at + Vector((0.0, 0.055, 0.1))]
    lows.append(make_part(rope("BellCord", cord, radius=0.008, twist=180.0), None, rope_m, subdiv=0, bone="DEF-spine.002"))
    lows.append(make_part(coil("RopeCoil", Vector((-0.21, 0.0, 0.76))), None, rope_m, decimate=0.4, subdiv=0, bone="DEF-thigh.R"))
    for s in (-1, 1):
        wrap = shell(body, "Wraps", lambda c, s=s: 0.46 < c.x * s < 0.66 and c.z > 1.3, lambda co: 0.012, cuts=(((s * 0.46, 0, 0), (s, 0, 0)), ((s * 0.65, 0, 0), (-s, 0, 0))))
        lows.append(make_part(wrap, lambda o: hero.folds(o, 0.004, 30, 4.0, seed=6.0, ridged=False), wrap_m, decimate=0.5))
    hero.bend_actions({"DEF-spine.002": ((1, 0, 0), 9.0), "DEF-spine.003": ((1, 0, 0), 14.0), "DEF-neck": ((1, 0, 0), -12.0), "DEF-head": ((1, 0, 0), -6.0)})

    def visible(c):
        r = c - head
        in_hood = c.z > 1.44 and abs(c.x) < 0.15 and not (r.y < -0.025 and abs(r.x) < 0.078 and -0.1 < r.z < 0.12)
        return (c.z > 1.5 and not in_hood) or (r.y < -0.02 and abs(r.x) < 0.08 and -0.13 < r.z < 0.12) or abs(c.x) > 0.64

    finish(rig, b, lows, visible)


if __name__ == "__main__":
    build()
