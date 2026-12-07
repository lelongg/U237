import math
import os
import random
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import rongeur_sdf as sdf  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = Path(ARGS[0] if ARGS else "out/rongeur")
VOXEL = float(os.environ.get("RONGEUR_VOXEL", "0.0045"))
rng = random.Random(23)

SHOTS = {
    "front": (0, 5.2, 1.4, (0, 0.25, 1.0), 60),
    "front34": (35, 5.2, 1.4, (0, 0.25, 1.0), 60),
    "side": (90, 5.2, 1.4, (0, 0.25, 1.0), 60),
    "back34": (145, 5.2, 1.6, (0, 0.1, 1.0), 60),
    "back": (180, 5.2, 1.6, (0, 0.1, 1.0), 60),
    "left": (-90, 5.2, 1.4, (0, 0.25, 1.0), 60),
    "top": (20, 3.4, 4.2, (0, 0.1, 1.0), 60),
    "head": (30, 1.5, 1.55, (0, 0.85, 1.42), 60),
    "head_side": (90, 1.5, 1.45, (0, 0.85, 1.40), 60),
    "mouth": (5, 1.1, 1.35, (0, 0.93, 1.38), 60),
    "hand": (40, 1.3, 0.5, (0.64, 0.78, 0.12), 60),
    "foot": (60, 1.3, 0.45, (0.32, -0.30, 0.10), 60),
    "back_close": (160, 1.9, 2.4, (0, -0.05, 1.55), 60),
}


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def new_object(name, verts, faces, smooth=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(p) for p in verts], [], [tuple(f) for f in faces])
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    if smooth:
        mesh.shade_smooth()
    return obj


def vertex_array(obj, attr="co"):
    arr = np.empty(len(obj.data.vertices) * 3, dtype=np.float64)
    if attr == "normal":
        obj.data.vertex_normals.foreach_get("vector", arr)
    else:
        obj.data.vertices.foreach_get("co", arr)
    return arr.reshape(-1, 3)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def masks(p, n):
    dorsal = smoothstep(0.05, 0.45, n @ sdf.v(0, -0.25, 1.0)) * smoothstep(1.15, 1.45, p[:, 2])
    outer_arm = smoothstep(0.2, 0.7, np.sign(p[:, 0]) * n[:, 0]) * smoothstep(0.55, 1.1, p[:, 2]) * (np.abs(p[:, 0]) > 0.35)
    plates = np.clip(dorsal + 0.8 * outer_arm, 0.0, 1.0)
    head_d = np.linalg.norm(p - sdf.head(0, 0.05, 0.0), axis=1)
    plates *= smoothstep(0.16, 0.30, head_d)
    extremity = 1.0 - smoothstep(0.12, 0.32, p[:, 2])
    mc = 0.5 * (sdf.head(0, 0.15, -0.065) + sdf.jaw(0, 0.14, -0.035))
    mouth = 1.0 - smoothstep(0.06, 0.13, np.linalg.norm(p - mc, axis=1))
    nape = np.linalg.norm((p - sdf.v(0, 0.35, 1.78)) * sdf.v(1.6, 0.8, 1.4), axis=1)
    fur = (1.0 - smoothstep(0.12, 0.34, nape)) * smoothstep(0.0, 0.4, n[:, 2])
    return np.stack([plates, extremity, mouth, fur], axis=1)


def shingles(p, n, m):
    from scipy.spatial import cKDTree

    zone = np.where(m[:, 0] > 0.05)[0]
    info = np.zeros((len(p), 4))
    info[:, 3] = 1.0
    pick = np.random.default_rng(5).permutation(zone)
    taken = np.zeros(len(p), dtype=bool)
    tree = cKDTree(p[zone])
    seeds = []
    for i in pick:
        if taken[i]:
            continue
        seeds.append(p[i])
        taken[zone[tree.query_ball_point(p[i], 0.045)]] = True
    seeds = np.array(seeds)
    flow = np.stack([p[:, 0] * 1.5, np.full(len(p), -0.8), np.full(len(p), -1.0)], axis=1)
    flow -= n * np.sum(flow * n, axis=1)[:, None]
    flow /= np.maximum(np.linalg.norm(flow, axis=1), 1e-6)[:, None]
    _, idx = cKDTree(seeds).query(p[zone], k=1)
    off = p[zone] - seeds[idx]
    u = np.sum(off * flow[zone], axis=1) / 0.05
    jitter = np.random.default_rng(9).uniform(0.6, 1.2, len(seeds))[idx]
    h = np.zeros(len(p))
    lift = np.clip(0.5 + u, 0.0, 1.0) ** 1.6
    h[zone] = 0.01 * jitter * lift * smoothstep(0.05, 0.4, m[zone, 0])
    info[zone, 0] = lift
    info[zone, 1] = np.random.default_rng(11).random(len(seeds))[idx]
    print("shingles", len(seeds))
    return h, info


def displace(p, n):
    out = np.zeros(len(p))
    vein_zone = smoothstep(0.25, 0.45, np.abs(p[:, 0])) * smoothstep(0.2, 0.5, p[:, 2]) * (1 - smoothstep(1.45, 1.6, p[:, 2]))
    for i, (q, m) in enumerate(zip(p, n)):
        pv = Vector(q)
        d = 0.006 * noise.noise(pv * 3.0)
        d += 0.0025 * noise.noise(pv * 11.0)
        if vein_zone[i] > 0.0:
            w = noise.noise(Vector((q[0] * 5.0, q[1] * 5.0, q[2] * 1.6)) + Vector((3.1, 0.0, 0.0)))
            ridge = max(0.0, 1.0 - abs(w) / 0.07)
            d += 0.0035 * ridge * ridge * vein_zone[i]
        out[i] = d
    return out


def body():
    s = sdf.build(VOXEL)
    verts, faces = s.mesh()
    obj = new_object("Rongeur", verts, faces)
    p = vertex_array(obj)
    n = vertex_array(obj, "normal")
    m = masks(p, n)
    lift, info = shingles(p, n, m)
    p = p + n * (displace(p, n) + lift)[:, None]
    obj.data.vertices.foreach_set("co", p.ravel())
    obj.data.update()
    attr = obj.data.color_attributes.new("masks", "FLOAT_COLOR", "POINT")
    attr.data.foreach_set("color", m.astype(np.float32).ravel())
    attr = obj.data.color_attributes.new("plate", "FLOAT_COLOR", "POINT")
    attr.data.foreach_set("color", info.astype(np.float32).ravel())
    print("body faces", len(obj.data.polygons))
    return obj, s.tips


def tube(name, points, radii, sides=6, cap=True):
    verts, faces = [], []
    prev = None
    for i, (c, r) in enumerate(zip(points, radii)):
        nxt = points[min(i + 1, len(points) - 1)]
        prv = points[max(i - 1, 0)]
        axis = (Vector(nxt) - Vector(prv)).normalized()
        q = axis.to_track_quat("Z", "Y")
        if r <= 1e-5:
            verts.append(tuple(c))
            ring = [len(verts) - 1] * sides
        else:
            ring = []
            for j in range(sides):
                a = math.tau * j / sides
                verts.append(tuple(Vector(c) + q @ Vector((math.cos(a) * r, math.sin(a) * r, 0))))
                ring.append(len(verts) - 1)
        if prev is not None:
            for j in range(sides):
                j2 = (j + 1) % sides
                quad = (prev[j], prev[j2], ring[j2], ring[j])
                uniq = []
                for k in quad:
                    if k not in uniq:
                        uniq.append(k)
                if len(uniq) >= 3:
                    faces.append(tuple(uniq))
        elif cap:
            faces.append(tuple(reversed(ring)))
        prev = ring
    return new_object(name, verts, faces)


def tooth(base, down, back, length, radius, name="Tooth"):
    pts, radii = [], []
    for i in range(5):
        t = i / 4
        bend = back * (length * 0.35 * t * t)
        pts.append(base + down * (length * t - 0.012) + bend)
        radii.append(radius * (1 - t) ** 0.8 if i < 4 else 0.0)
    return tube(name, pts, radii, sides=6)


def teeth():
    parts = []
    hs = sdf.HS
    up = Vector(sdf.HEAD_UP)
    fwd = Vector(sdf.HEAD_FWD)
    count = 16
    for i in range(count):
        a = math.radians(-78 + 156 * i / (count - 1))
        lat = 0.056 * math.sin(a)
        f = 0.145 + 0.095 * math.cos(a)
        base = Vector(sdf.head(lat, f, -0.058))
        fang = abs(abs(math.degrees(a)) - 38) < 8
        length = hs * (0.052 if fang else rng.uniform(0.018, 0.03))
        radius = hs * (0.0095 if fang else rng.uniform(0.005, 0.0068))
        parts.append(tooth(base, -up, -fwd, length, radius))
    jaw_up = (Vector(sdf.jaw(0, 0, 1)) - Vector(sdf.jaw(0, 0, 0))).normalized()
    jaw_fwd = (Vector(sdf.jaw(0, 1, 0)) - Vector(sdf.jaw(0, 0, 0))).normalized()
    for i in range(count - 2):
        a = math.radians(-75 + 150 * i / (count - 3))
        lat = 0.05 * math.sin(a)
        f = 0.12 + 0.085 * math.cos(a)
        base = Vector(sdf.jaw(lat, f, -0.04))
        fang = abs(abs(math.degrees(a)) - 34) < 8
        length = hs * (0.045 if fang else rng.uniform(0.015, 0.026))
        radius = hs * (0.0085 if fang else rng.uniform(0.0045, 0.006))
        parts.append(tooth(base, jaw_up, -jaw_fwd, length, radius))
    return parts


def claws(tips):
    parts = []
    for k2, k3, limb in tips:
        k2, k3 = Vector(k2), Vector(k3)
        d = (k3 - k2).normalized()
        length = {"hand": 0.085, "thumb": 0.06, "foot": 0.055}[limb]
        r = {"hand": 0.015, "thumb": 0.013, "foot": 0.013}[limb]
        pts, radii = [], []
        for i in range(5):
            t = i / 4
            dirn = (d + Vector((0, 0, -0.9)) * t).normalized()
            p = k3 - d * 0.012 + dirn * length * t
            p.z = max(p.z, 0.003)
            pts.append(p)
            radii.append(r * (1 - t) ** 0.7 if i < 4 else 0.0)
        parts.append(tube("Claw", pts, radii, sides=6))
    return parts


def eyes():
    parts = []
    for side in (-1, 1):
        c = sdf.head(side * 0.062, 0.122, 0.031)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=sdf.HS * 0.019, location=tuple(c))
        obj = bpy.context.active_object
        obj.name = "Eye"
        bpy.ops.object.shade_smooth()
        parts.append(obj)
    return parts


def surface_tree(obj):
    p = vertex_array(obj)
    faces = [tuple(f.vertices) for f in obj.data.polygons]
    return BVHTree.FromPolygons([tuple(x) for x in p], faces)


def strip(tree, root, length, width, name, gravity=Vector((0, 0, -1)), steps=6, seed=0.0):
    loc, nrm, _, _ = tree.find_nearest(Vector(root))
    verts, faces = [], []
    pos = loc + nrm * 0.004
    for i in range(steps + 1):
        t = i / steps
        hit = tree.find_nearest(pos)
        n = hit[1] if hit[0] is not None else nrm
        flow = gravity - n * gravity.dot(n) * (1 - t * 0.7)
        if flow.length < 1e-4:
            flow = gravity
        flow.normalize()
        side = n.cross(flow).normalized()
        jag = 0.55 + 0.45 * noise.noise(Vector((seed, t * 7.0, 0.0)))
        w = width * ((1 - t) ** 0.7 * 0.85 + 0.12) * jag
        lift = 0.004 + 0.02 * t * t
        c = pos + n * lift
        verts += [tuple(c + side * w), tuple(c - side * w * (0.6 + 0.4 * jag))]
        if i:
            a = 2 * i
            faces.append((a - 2, a - 1, a + 1, a))
        pos = pos + flow * (length / steps)
    return new_object(name, verts, faces)


def flaps(body_obj):
    tree = surface_tree(body_obj)
    parts = []
    roots = []
    for side in (-1, 1):
        for i in range(7):
            t = i / 6
            roots.append((sdf.v(side * (0.10 + 0.05 * t), 0.42 - 0.22 * t, 1.38 - 0.05 * t), rng.uniform(0.10, 0.2)))
        for i in range(5):
            t = i / 4
            j = {k: sdf.mirror(p, side) for k, p in sdf.JOINTS.items()}
            roots.append((j["shoulder"] + (j["elbow"] - j["shoulder"]) * (0.2 + 0.6 * t) + sdf.v(side * 0.12, -0.02, 0), rng.uniform(0.08, 0.15)))
            roots.append((j["elbow"] + (j["wrist"] - j["elbow"]) * (0.1 + 0.4 * t) + sdf.v(side * 0.07, -0.04, 0), rng.uniform(0.06, 0.11)))
        for i in range(4):
            roots.append((sdf.v(side * rng.uniform(0.1, 0.2), rng.uniform(-0.2, 0.15), 1.24), rng.uniform(0.07, 0.12)))
        for i in range(3):
            roots.append((sdf.v(side * 0.28, -0.4 + 0.08 * i, 1.0 - 0.06 * i), rng.uniform(0.06, 0.1)))
    for k, (root, length) in enumerate(roots):
        parts.append(strip(tree, root, length, rng.uniform(0.024, 0.042), "Flap", seed=k * 3.7))
    return parts


def node(tree, kind, **inputs):
    nd = tree.nodes.new(kind)
    for key, val in inputs.items():
        if key.startswith("_"):
            setattr(nd, key[1:], val)
        else:
            nd.inputs[key].default_value = val
    return nd


def mix(tree, blend, fac, a, b):
    m = tree.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = blend
    for sock, val in ((0, fac), (6, a), (7, b)):
        if isinstance(val, (int, float)):
            m.inputs[sock].default_value = val
        elif isinstance(val, tuple):
            m.inputs[sock].default_value = val
        else:
            tree.links.new(val, m.inputs[sock])
    return m.outputs[2]


def math_node(tree, op, a, b=0.0, clamp=False):
    m = tree.nodes.new("ShaderNodeMath")
    m.operation = op
    m.use_clamp = clamp
    for i, val in enumerate((a, b)):
        if isinstance(val, (int, float)):
            m.inputs[i].default_value = val
        else:
            tree.links.new(val, m.inputs[i])
    return m.outputs[0]


def ramp(tree, fac, stops):
    r = tree.nodes.new("ShaderNodeValToRGB")
    els = r.color_ramp.elements
    els[0].position, els[0].color = stops[0][0], (*stops[0][1], 1)
    els[1].position, els[1].color = stops[-1][0], (*stops[-1][1], 1)
    for pos, col in stops[1:-1]:
        e = els.new(pos)
        e.color = (*col, 1)
    tree.links.new(fac, r.inputs["Fac"])
    return r.outputs["Color"]


def skin_material():
    mat = bpy.data.materials.new("RongeurSkin")
    tree = mat.node_tree
    links = tree.links
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Subsurface Weight"].default_value = 0.08
    bsdf.inputs["Subsurface Radius"].default_value = (0.3, 0.12, 0.1)
    bsdf.inputs["Subsurface Scale"].default_value = 0.01
    coord = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    attr = node(tree, "ShaderNodeAttribute", _attribute_name="masks")
    sep = tree.nodes.new("ShaderNodeSeparateColor")
    links.new(attr.outputs["Color"], sep.inputs["Color"])
    plates_m, extremity_m, mouth_m = sep.outputs[0], sep.outputs[1], sep.outputs[2]
    fur_m = attr.outputs["Alpha"]
    comb = tree.nodes.new("ShaderNodeMapping")
    comb.inputs["Scale"].default_value = (260.0, 18.0, 260.0)
    links.new(coord, comb.inputs["Vector"])
    hair = node(tree, "ShaderNodeTexNoise", Scale=1.0, Detail=2.0)
    links.new(comb.outputs["Vector"], hair.inputs["Vector"])
    strands = math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", hair.outputs["Fac"], 0.42, True), 4.0, True)
    fur_amt = math_node(tree, "MULTIPLY", fur_m, strands)
    mottle = node(tree, "ShaderNodeTexNoise", Scale=3.5, Detail=8.0, Roughness=0.62)
    links.new(coord, mottle.inputs["Vector"])
    base = ramp(tree, mottle.outputs["Fac"], [(0.32, (0.085, 0.075, 0.068)), (0.5, (0.15, 0.125, 0.115)), (0.62, (0.135, 0.105, 0.115)), (0.75, (0.2, 0.18, 0.15))])
    blotch = node(tree, "ShaderNodeTexNoise", Scale=1.2, Detail=3.0)
    links.new(coord, blotch.inputs["Vector"])
    green = math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", blotch.outputs["Fac"], 0.5, True), 1.6)
    base = mix(tree, "MIX", green, base, (0.11, 0.115, 0.095, 1))
    pattr = node(tree, "ShaderNodeAttribute", _attribute_name="plate")
    psep = tree.nodes.new("ShaderNodeSeparateColor")
    links.new(pattr.outputs["Color"], psep.inputs["Color"])
    plate_col = ramp(tree, psep.outputs[1], [(0.0, (0.17, 0.15, 0.135)), (0.5, (0.25, 0.22, 0.19)), (1.0, (0.2, 0.16, 0.165))])
    plate_col = mix(tree, "MIX", math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", psep.outputs[0], 0.75, True), 2.4), plate_col, (0.34, 0.31, 0.27, 1))
    plate_col = mix(tree, "MULTIPLY", math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", 0.2, psep.outputs[0], True), 3.5), plate_col, (0.25, 0.15, 0.17, 1))
    base = mix(tree, "MIX", math_node(tree, "MULTIPLY", plates_m, 0.9), base, plate_col)
    cracks = node(tree, "ShaderNodeTexVoronoi", Scale=95.0, Randomness=1.0, _feature="DISTANCE_TO_EDGE")
    links.new(coord, cracks.inputs["Vector"])
    crack_zone = node(tree, "ShaderNodeTexNoise", Scale=6.0, Detail=2.0)
    links.new(coord, crack_zone.inputs["Vector"])
    crack = math_node(tree, "SUBTRACT", 1.0, math_node(tree, "MULTIPLY", cracks.outputs["Distance"], 40.0, True), True)
    crack = math_node(tree, "MULTIPLY", crack, math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", crack_zone.outputs["Fac"], 0.35, True), 2.5, True))
    base = mix(tree, "MULTIPLY", math_node(tree, "MULTIPLY", crack, 0.4), base, (0.4, 0.3, 0.32, 1))
    base = mix(tree, "MIX", math_node(tree, "MULTIPLY", extremity_m, 0.65), base, (0.2, 0.1, 0.1, 1))
    base = mix(tree, "MIX", mouth_m, base, (0.16, 0.025, 0.03, 1))
    base = mix(tree, "MIX", math_node(tree, "MULTIPLY", fur_m, 0.7), base, (0.06, 0.05, 0.045, 1))
    base = mix(tree, "MIX", math_node(tree, "MULTIPLY", fur_amt, 0.8), base, (0.2, 0.17, 0.14, 1))
    links.new(base, bsdf.inputs["Base Color"])
    rough = math_node(tree, "SUBTRACT", 0.68, math_node(tree, "MULTIPLY", mouth_m, 0.38))
    rough = math_node(tree, "ADD", rough, math_node(tree, "MULTIPLY", plates_m, 0.12))
    links.new(rough, bsdf.inputs["Roughness"])
    wrinkle = node(tree, "ShaderNodeTexNoise", Scale=22.0, Detail=10.0, Distortion=1.2)
    links.new(coord, wrinkle.inputs["Vector"])
    pores = node(tree, "ShaderNodeTexVoronoi", Scale=180.0)
    links.new(coord, pores.inputs["Vector"])
    height = math_node(tree, "ADD", math_node(tree, "MULTIPLY", wrinkle.outputs["Fac"], 0.5), math_node(tree, "MULTIPLY", pores.outputs["Distance"], 0.25))
    height = math_node(tree, "SUBTRACT", height, math_node(tree, "MULTIPLY", crack, 0.6))
    height = math_node(tree, "ADD", height, math_node(tree, "MULTIPLY", fur_amt, 1.5))
    bump = node(tree, "ShaderNodeBump", Strength=0.9, Distance=0.004)
    links.new(height, bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def flap_material():
    mat = bpy.data.materials.new("RongeurFlap")
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    coord = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    tex = node(tree, "ShaderNodeTexNoise", Scale=30.0, Detail=8.0)
    tree.links.new(coord, tex.inputs["Vector"])
    col = ramp(tree, tex.outputs["Fac"], [(0.35, (0.07, 0.05, 0.05)), (0.65, (0.16, 0.12, 0.115))])
    tree.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.78
    bump = node(tree, "ShaderNodeBump", Strength=0.6, Distance=0.002)
    tree.links.new(tex.outputs["Fac"], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def keratin_material(name, root, tip, roughness):
    mat = bpy.data.materials.new(name)
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    coord = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    tex = node(tree, "ShaderNodeTexNoise", Scale=60.0, Detail=4.0)
    tree.links.new(coord, tex.inputs["Vector"])
    col = mix(tree, "MIX", tex.outputs["Fac"], (*root, 1), (*tip, 1))
    tree.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def eye_material():
    mat = bpy.data.materials.new("RongeurEye")
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.75, 0.76, 0.7, 1)
    bsdf.inputs["Roughness"].default_value = 0.12
    bsdf.inputs["Emission Color"].default_value = (0.8, 0.85, 0.78, 1)
    bsdf.inputs["Emission Strength"].default_value = 0.25
    return mat


def assign(objs, mat):
    for o in objs:
        o.data.materials.clear()
        o.data.materials.append(mat)


def build():
    reset()
    body_obj, tips = body()
    assign([body_obj], skin_material())
    assign(teeth(), keratin_material("RongeurTooth", (0.62, 0.55, 0.40), (0.42, 0.36, 0.25), 0.35))
    assign(claws(tips), keratin_material("RongeurClaw", (0.25, 0.2, 0.16), (0.5, 0.44, 0.34), 0.32))
    assign(eyes(), eye_material())
    assign(flaps(body_obj), flap_material())
    return body_obj


def material(name, base, roughness):
    mat = bpy.data.materials.new(name)
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*base, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    return mat


def stage(samples=48, size=960):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    scene.view_settings.exposure = -1.4
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.05, 0.055, 1)
    bpy.ops.mesh.primitive_plane_add(size=20)
    floor = bpy.context.active_object
    floor.name = "StageFloor"
    floor.data.materials.append(material("Floor", (0.08, 0.08, 0.085), 0.9))
    lights = []
    for loc, energy, size_l in (((3, 3, 4), 300, 2.0), ((-3, 1, 3), 90, 3.0), ((0, -3.5, 3.2), 600, 1.0), ((0, 0.3, 5), 150, 2.5)):
        bpy.ops.object.light_add(type="AREA", location=loc)
        light = bpy.context.active_object
        light.data.energy = energy
        light.data.size = size_l
        light.rotation_euler = (Vector((0, 0, 1.1)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
        lights.append(light)
    bpy.ops.object.camera_add()
    cam = bpy.context.active_object
    scene.camera = cam
    return cam


def shoot(cam, name, out_dir):
    angle, dist, height, target, lens = SHOTS[name]
    a = math.radians(angle)
    t = Vector(target)
    cam.data.lens = lens
    cam.location = t + Vector((math.sin(a) * dist, math.cos(a) * dist, height - t.z))
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = str(Path(out_dir) / f"{name}.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    cache = OUT / "rongeur_high.blend"
    if cache.exists():
        bpy.ops.wm.open_mainfile(filepath=str(cache))
    else:
        build()
        bpy.ops.wm.save_as_mainfile(filepath=str(cache))
    shots = ARGS[1].split(",") if len(ARGS) > 1 else ["front34"]
    samples = int(ARGS[2]) if len(ARGS) > 2 else 48
    size = int(ARGS[3]) if len(ARGS) > 3 else 960
    cam = stage(samples, size)
    for s in shots:
        shoot(cam, s, OUT)
