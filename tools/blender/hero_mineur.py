import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import hero  # noqa: E402
from mathutils import Matrix, Quaternion, Vector  # noqa: E402

DWARF = {
    "DEF-hips": (0.85, 1.38, 1.3),
    "DEF-spine.001": (0.85, 1.42, 1.38),
    "DEF-spine.002": (0.85, 1.45, 1.35),
    "DEF-spine.003": (0.85, 1.4, 1.28),
    "DEF-neck": (0.55, 1.45, 1.4),
    "DEF-head": (1.12, 1.16, 1.14),
    "DEF-shoulder": (1.25, 1.3, 1.3),
    "DEF-upper_arm": (0.78, 1.35, 1.35),
    "DEF-forearm": (0.8, 1.32, 1.32),
    "DEF-hand": (1.0, 1.15, 1.15),
    "DEF-thigh": (0.58, 1.38, 1.38),
    "DEF-shin": (0.6, 1.36, 1.36),
    "DEF-foot": (1.0, 1.2, 1.15),
    "DEF-toe": (1.0, 1.2, 1.15),
}
HIPS_DROP = 0.6


def _factors(name):
    key = name[:-2] if name.endswith((".L", ".R")) else name
    return DWARF.get(key, (1.0, 1.0, 1.0))


def dwarf_maps(rig):
    maps = {}
    for b in rig.data.bones:
        ml = rig.matrix_world @ b.matrix_local
        rot = ml.to_3x3().normalized()
        length, rx, rz = _factors(b.name)
        scale = Matrix.Diagonal((rx, length, rz))
        lin = rot @ scale @ rot.transposed()
        old = ml.translation.copy()
        if b.parent is None:
            new = old.copy()
        else:
            plin, pold, pnew = maps[b.parent.name]
            new = pnew + plin @ (old - pold)
        maps[b.name] = (lin, old, new)
    return maps


def dwarf_point(maps, groups, co):
    total = 0.0
    out = Vector()
    for name, w in groups:
        if w <= 0 or name not in maps:
            continue
        lin, old, new = maps[name]
        out += (new + lin @ (co - old)) * w
        total += w
    return out / total if total > 0 else co.copy()


def dwarf_mesh(obj, maps):
    names = {g.index: g.name for g in obj.vertex_groups}
    for v in obj.data.vertices:
        v.co = dwarf_point(maps, [(names[g.group], g.weight) for g in v.groups], v.co)


def dwarf_rig(rig, maps):
    tails = {}
    for b in rig.data.bones:
        lin, old, new = maps[b.name]
        tails[b.name] = new + lin @ (rig.matrix_world @ b.tail_local - old)
    inv = rig.matrix_world.inverted()
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in rig.data.edit_bones:
        roll = eb.roll
        eb.use_connect = False
        eb.head = inv @ maps[eb.name][2]
        eb.tail = inv @ tails[eb.name]
        eb.roll = roll
    bpy.ops.object.mode_set(mode="OBJECT")


def drop_hips(factor):
    for action in bpy.data.actions:
        bag = hero._channels(action)
        if bag is None:
            continue
        for fc in bag.fcurves:
            if fc.data_path == 'pose.bones["DEF-hips"].location':
                for k in fc.keyframe_points:
                    k.co[1] *= factor
                    k.handle_left[1] *= factor
                    k.handle_right[1] *= factor


def dwarfify(rig, meshes):
    maps = dwarf_maps(rig)
    for obj in meshes:
        dwarf_mesh(obj, maps)
    dwarf_rig(rig, maps)
    drop_hips(HIPS_DROP)
    ground = min(min(v.co.z for v in obj.data.vertices) for obj in meshes)
    for obj in meshes:
        for v in obj.data.vertices:
            v.co.z -= ground
    bpy.ops.object.mode_set(mode="EDIT")
    for eb in rig.data.edit_bones:
        eb.head.z -= ground
        eb.tail.z -= ground
    bpy.ops.object.mode_set(mode="OBJECT")
    return ground


SKIRT = {"angles": (0, 36, 72, 108, 144, 180, 232, 308), "joints": 3, "top": 0.68, "hem": 0.39, "rx": (0.245, 0.31), "ry": (0.21, 0.26), "cy": 0.025}
BEARD_RGB = (0.46, 0.15, 0.05)
HEIGHT = 1.35


def miner_body():
    rig = hero.start()
    b = hero.base(rig, "Male", "Hair_Buzzed", "Eyebrows_Regular", beard="Hair_Beard", skin=(0.95, 0.74, 0.62), hair_rgb=BEARD_RGB)
    meshes = [b["body"], b["eyes"]] + b["hair"]
    dwarfify(rig, meshes)
    hero.FACE["dwarf_nose"] = ((0.0, -0.15, 0.055), 0.03, (0.0, -0.9, -0.3))
    hero.FACE["dwarf_brow"] = ((0.0, -0.125, 0.115), 0.045, (0.0, -1.0, 0.1))
    hero.FACE["dwarf_cheeks"] = ((0.06, -0.09, 0.07), 0.03, "x")
    hero.face_shape([b["body"]] + b["hair"], rig, dwarf_nose=0.016, dwarf_brow=0.008, dwarf_cheeks=0.006)
    return rig, b


def place(obj, delta):
    for v in obj.data.vertices:
        v.co += delta


def armbands(body):
    band = bpy.data.materials.new("PlayerColor")
    band.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    sides = []
    for s in (-1, 1):
        cuts = (((s * 0.375, 0, 0), (s, 0, 0)), ((s * 0.435, 0, 0), (-s, 0, 0)))
        sides.append(hero.shell(body, "Armbands", lambda c, s=s: 0.36 < c.x * s < 0.45 and c.z > 0.9, lambda co: 0.03, cuts=cuts))
    bpy.ops.object.select_all(action="DESELECT")
    for o in sides:
        o.select_set(True)
    bpy.context.view_layer.objects.active = sides[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    hero.decimate(obj, 0.4)
    hero.solidify(obj, 0.006)
    obj.data.materials.clear()
    obj.data.materials.append(band)
    return obj


def helmet(iron_m, brass_m, glass_m, leather_m, lift=0.03):
    parts = []
    dome = hero.loft("Helmet", [(0, -0.012, 1.262, 0.122, 0.132), (0, -0.012, 1.3, 0.12, 0.13), (0, -0.012, 1.34, 0.108, 0.118), (0, -0.012, 1.375, 0.084, 0.092), (0, -0.012, 1.4, 0.048, 0.052), (0, -0.012, 1.41, 0.012, 0.012)], seg=32)
    hero.solidify(dome, 0.008)
    parts.append(hero.make_part(dome, lambda o: hero.folds(o, 0.0015, 40, 1.0, seed=2.0, ridged=False), iron_m, decimate=0.5, subdiv=1, bone="DEF-head"))
    brim = hero.loft("Brim", [(0, -0.018, 1.268, 0.126, 0.137), (0, -0.022, 1.258, 0.152, 0.165), (0, -0.024, 1.252, 0.158, 0.172)], seg=32)
    hero.solidify(brim, 0.006)
    parts.append(hero.make_part(brim, None, iron_m, decimate=0.6, subdiv=1, bone="DEF-head"))
    band = hero.ring("Strap", 1.31, 0.124, 0.134, 0.022, cy=-0.012, seg=20)
    parts.append(hero.make_part(band, lambda o: hero.folds(o, 0.001, 60, 1.0, seed=5.0), leather_m, subdiv=0, bone="DEF-head"))
    for s in (-1, 1):
        c = Vector((s * 0.042, -0.142, 1.312))
        rim = hero.rod("GoggleRim", c + Vector((0, 0.022, 0)), c - Vector((0, 0.006, 0)), 0.03, 0.029, verts=16)
        parts.append(hero.make_part(rim, None, brass_m, subdiv=1, bone="DEF-head"))
        lens = hero.rod("GoggleLens", c - Vector((0, 0.002, 0)), c - Vector((0, 0.008, 0)), 0.023, 0.022, verts=16)
        parts.append(hero.make_part(lens, None, glass_m, subdiv=1, bone="DEF-head"))
    bridge = hero.box("GoggleBridge", (0, -0.15, 1.312), (0.03, 0.01, 0.01), bevel=0.003)
    parts.append(hero.make_part(bridge, None, brass_m, subdiv=0, bone="DEF-head"))
    for p in parts:
        place(p, Vector((0, 0, lift)))
        place(bpy.data.objects[p["high"]], Vector((0, 0, lift)))
    return parts


def pauldron(s, leather_m, brass_m):
    rings = []
    for k in range(7):
        t = k / 6
        a = t * math.pi * 0.5
        rings.append((0.0, 0.0, 0.07 * math.sin(a) - 0.03, 0.115 * math.cos(a) + 0.012, 0.1 * math.cos(a) + 0.01))
    cap = hero.loft("Pauldron", rings, seg=24, cap_top=True)
    hero.solidify(cap, 0.008)
    cap.rotation_euler = (0.0, math.radians(s * 62.0), 0.0)
    cap.location = (s * 0.285, 0.035, 1.055)
    bpy.ops.object.select_all(action="DESELECT")
    cap.select_set(True)
    bpy.context.view_layer.objects.active = cap
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    out = [hero.make_part(cap, lambda o: hero.folds(o, 0.002, 30, 1.0, seed=9.0 + s, ridged=False), leather_m, subdiv=1)]
    rivet = hero.rod("Rivet", (s * 0.33, 0.035, 1.122), (s * 0.34, 0.035, 1.135), 0.012, 0.008, verts=8)
    out.append(hero.make_part(rivet, None, brass_m, subdiv=1))
    return out


def beard(hair_m, iron_m):
    rings = [
        (0, -0.07, 1.205, 0.094, 0.05),
        (0, -0.1, 1.15, 0.114, 0.064),
        (0, -0.14, 1.08, 0.12, 0.06),
        (0, -0.19, 1.0, 0.104, 0.042),
        (0, -0.205, 0.93, 0.088, 0.034),
        (0, -0.205, 0.87, 0.066, 0.03),
        (0, -0.2, 0.83, 0.038, 0.022),
        (0, -0.195, 0.81, 0.012, 0.01),
    ]
    main = hero.loft("Beard", rings, seg=28)
    sub = main.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    hero.apply_mods(main)
    for v in main.data.vertices:
        a = math.atan2(v.co.y + 0.15, v.co.x)
        v.co.y -= 0.012 * math.exp(-((v.co.z - 1.04) / 0.08) ** 2) * max(0.0, -math.sin(a))
    parts = [hero.make_part(main, lambda o: strands_relief(o, 0.006), hair_m, decimate=0.4, subdiv=1)]
    for s in (-1, 1):
        pts = [Vector((s * 0.012, -0.152, 1.168)), Vector((s * 0.04, -0.15, 1.158)), Vector((s * 0.07, -0.138, 1.13)), Vector((s * 0.085, -0.13, 1.09))]
        rr = [0.012, 0.017, 0.014, 0.006]
        tube = tube_along("Moustache", pts, rr, seg=10)
        parts.append(hero.make_part(tube, lambda o: strands_relief(o, 0.003), hair_m, decimate=0.6, subdiv=1))
        top = Vector((s * 0.03, -0.205, 0.875))
        pts, rr = [], []
        for i in range(13):
            t = i / 12
            pts.append(top + Vector((s * 0.008 * t, 0.006 * t, -0.15 * t)))
            rr.append(0.017 * (1.0 - 0.45 * t) * (0.8 + 0.2 * math.cos(t * math.pi * 10)))
        braid = tube_along("Braid", pts, rr, seg=8)
        parts.append(hero.make_part(braid, lambda o: strands_relief(o, 0.002), hair_m, decimate=0.6, subdiv=1))
        bead_at = top + Vector((s * 0.006, 0.005, -0.115))
        bead = hero.rod("BeardRing", bead_at + Vector((0, 0, 0.012)), bead_at - Vector((0, 0, 0.012)), 0.014, 0.014, verts=12)
        parts.append(hero.make_part(bead, None, iron_m, subdiv=1))
    return parts


def strands_relief(obj, amp):
    from mathutils import noise

    for v in obj.data.vertices:
        p = Vector((v.co.x * 90.0, v.co.y * 90.0, v.co.z * 7.0))
        v.co += v.normal * amp * (noise.noise(p) + 0.5 * noise.noise(p * 2.1))


def tube_along(name, pts, radii, seg=10):
    verts, faces = [], []
    n = len(pts)
    for i, (p, r) in enumerate(zip(pts, radii)):
        d = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
        x = d.cross(Vector((0, 1, 0)))
        if x.length < 1e-3:
            x = d.cross(Vector((1, 0, 0)))
        x.normalize()
        y = d.cross(x).normalized()
        for j in range(seg):
            a = math.tau * j / seg
            verts.append(p + (x * math.cos(a) + y * math.sin(a)) * r)
    for i in range(n - 1):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    verts.append(pts[0])
    verts.append(pts[-1])
    a, b = len(verts) - 2, len(verts) - 1
    for j in range(seg):
        j2 = (j + 1) % seg
        faces.append((a, j2, j))
        faces.append((b, (n - 1) * seg + j, (n - 1) * seg + j2))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.validate()
    return hero.link(bpy.data.objects.new(name, mesh))


def pickaxe(wood_m, iron_m, leather_m):
    low_end = Vector((-0.2, 0.29, 0.6))
    top = Vector((0.2, 0.29, 1.25))
    d = (top - low_end).normalized()
    side = Vector((-d.z, 0.0, d.x))
    parts = []
    haft = hero.rod("Haft", low_end, top + d * 0.04, 0.016, 0.019, verts=10)
    parts.append(hero.make_part(haft, lambda o: hero.folds(o, 0.0015, 50, 0.2, seed=3.0, ridged=False), wood_m, subdiv=1, bone="DEF-spine.003"))
    for u in (0.08, 0.16):
        grip = hero.rod("Wrap", low_end + d * u, low_end + d * (u + 0.06), 0.02, 0.02, verts=10)
        parts.append(hero.make_part(grip, None, leather_m, subdiv=1, bone="DEF-spine.003"))
    socket = hero.rod("Socket", top - d * 0.03, top + d * 0.035, 0.028, 0.026, verts=8)
    parts.append(hero.make_part(socket, None, iron_m, subdiv=1, bone="DEF-spine.003"))
    for s, length in ((1, 0.21), (-1, 0.17)):
        a = top + side * s * 0.02
        b = top + side * s * length - d * 0.035
        spike = hero.rod("PickHead", a, b, 0.024, 0.004, verts=8)
        for v in spike.data.vertices:
            v.co.y = 0.29 + (v.co.y - 0.29) * 0.7
        parts.append(hero.make_part(spike, lambda o: hero.folds(o, 0.001, 70, 1.0, seed=s * 4.0, ridged=False), iron_m, subdiv=1, bone="DEF-spine.003"))
    for z in (0.75, 1.02):
        u = (z - low_end.z) / d.z
        c = low_end + d * u
        loop = hero.loft("Loop", [(c.x, c.y - 0.012, z + 0.014, 0.03, 0.024), (c.x, c.y - 0.012, z - 0.014, 0.03, 0.024)], seg=14)
        hero.solidify(loop, 0.005)
        parts.append(hero.make_part(loop, None, leather_m, subdiv=0, bone="DEF-spine.003"))
    return parts


def rope(rope_m):
    c = Vector((0.16, 0.2, 0.6))
    pts, rr = [], []
    for i in range(81):
        t = i / 80
        a = t * math.tau * 4.0
        r = 0.075 + 0.006 * math.sin(t * 37.0)
        pts.append(c + Vector((0.03 * (t - 0.5) + 0.01 * math.sin(a * 0.5), 0.0, 0.0)) + Vector((0.0, math.sin(a) * r * 0.35, math.cos(a) * r)))
        rr.append(0.009)
    coil = tube_along("Rope", pts, rr, seg=5)
    for v in coil.data.vertices:
        v.co.y = c.y + 0.035 + (v.co.y - c.y) * 0.6
    return [hero.make_part(coil, lambda o: hero.folds(o, 0.002, 160, 1.0, seed=7.0, ridged=False), rope_m, decimate=0.6, subdiv=1, bone="DEF-hips")]


def hold_left(rig, flex=40.0):
    idle = bpy.data.actions["Idle_Loop"]
    quats = hero._pose_quats(idle, idle.frame_range[0])
    q = quats.get("DEF-forearm.L", Quaternion())
    quats["DEF-forearm.L"] = q @ Quaternion(Vector((1, 0, 0)), math.radians(flex))
    for name in hero.HOLD_ACTIONS:
        action = bpy.data.actions.get(name)
        if action is None:
            continue
        fcurves = hero._channels(action).fcurves
        start = action.frame_range[0]
        for fc in list(fcurves):
            bone = hero._bone_of(fc.data_path)
            if hero._is_arm(bone) and bone.endswith(".L") and fc.data_path.endswith("rotation_quaternion"):
                index, path = fc.array_index, fc.data_path
                fcurves.remove(fc)
                new = fcurves.new(path, index=index, group_name=bone)
                new.keyframe_points.insert(start, quats[bone][index])
    return quats


def lantern(rig, quats, iron_m, brass_m):
    mats = hero.posed_matrices(rig, quats)
    hand, rest = mats["DEF-hand.L"]
    palm_local = (rest.to_3x3().inverted() @ Vector((0, 0, -1))).normalized()
    palm = (hand.to_3x3() @ palm_local).normalized()
    grip = hand.translation + hand.col[1].xyz.normalized() * 0.055 + palm * 0.028
    back = rest @ hand.inverted()
    top = grip - Vector((0, 0, 0.11))
    h, r = 0.17, 0.052
    built = []
    bail = tube_along("Bail", [top + Vector((r * math.cos(a), 0, 0.11 * math.sin(a))) for a in [math.pi * k / 10 for k in range(11)]], [0.004] * 11, seg=5)
    built.append((bail, iron_m))
    cap = hero.loft("LanternCap", [(top.x, top.y, top.z + 0.012, 0.012, 0.012), (top.x, top.y, top.z, 0.03, 0.03), (top.x, top.y, top.z - 0.025, r + 0.008, r + 0.008), (top.x, top.y, top.z - 0.032, r + 0.008, r + 0.008)], seg=16, cap_top=True)
    built.append((cap, brass_m))
    base = hero.loft("LanternBase", [(top.x, top.y, top.z - h + 0.012, r + 0.008, r + 0.008), (top.x, top.y, top.z - h, r + 0.008, r + 0.008), (top.x, top.y, top.z - h - 0.012, r - 0.004, r - 0.004)], seg=16, cap_top=False)
    built.append((base, brass_m))
    for k in range(6):
        a = math.tau * k / 6
        off = Vector((math.cos(a) * r, math.sin(a) * r, 0))
        built.append((hero.rod("Cage", top + off - Vector((0, 0, 0.03)), top + off - Vector((0, 0, h - 0.01)), 0.0035, 0.0035, verts=6), iron_m))
    out = []
    for obj, m in built:
        obj.matrix_world = back @ obj.matrix_world
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        out.append(hero.make_part(obj, None, m, subdiv=1, bone="DEF-hand.L"))
    crystal = crystal_mesh(top - Vector((0, 0, h * 0.55)))
    crystal.matrix_world = back @ crystal.matrix_world
    bpy.ops.object.select_all(action="DESELECT")
    crystal.select_set(True)
    bpy.context.view_layer.objects.active = crystal
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    crystal.vertex_groups.new(name="DEF-hand.L").add(range(len(crystal.data.vertices)), 1.0, "REPLACE")
    return out, crystal


def crystal_mesh(center):
    verts, faces = [], []
    shards = ((0.0, 0.0, 0.05, 0.016), (0.018, 0.01, 0.034, 0.011), (-0.016, -0.008, 0.03, 0.01), (0.004, -0.018, 0.026, 0.009))
    for sx, sy, height, w in shards:
        base = len(verts)
        tilt = Vector((sx, sy, 0)) * 2.5
        b = center + Vector((sx, sy, -0.03))
        tip = b + Vector((0, 0, height)) + tilt * height
        for k in range(6):
            a = math.tau * k / 6
            verts.append(b + Vector((math.cos(a) * w, math.sin(a) * w, 0)))
        for k in range(6):
            a = math.tau * k / 6
            verts.append(b + Vector((math.cos(a) * w * 0.85, math.sin(a) * w * 0.85, height * 0.75)) + tilt * height * 0.75)
        verts.append(tip)
        for k in range(6):
            k2 = (k + 1) % 6
            faces.append((base + k, base + k2, base + 6 + k2, base + 6 + k))
            faces.append((base + 6 + k, base + 6 + k2, base + 12))
        faces.append(tuple(base + k for k in reversed(range(6))))
    mesh = bpy.data.meshes.new("Lueur")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.validate()
    obj = hero.link(bpy.data.objects.new("Lueur", mesh))
    mat = bpy.data.materials.new("Lueur")
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*hero.linear((0.4, 0.66, 1.0)), 1.0)
    bsdf.inputs["Emission Color"].default_value = (*hero.linear((0.35, 0.62, 1.0)), 1.0)
    bsdf.inputs["Emission Strength"].default_value = 2.0
    bsdf.inputs["Roughness"].default_value = 0.15
    mesh.materials.append(mat)
    obj.data.uv_layers.new(name="UVMap")
    return obj


def finish(key, title, rig, b, lows, glow, visible):
    saved = hero.SKIRT
    hero.SKIRT = SKIRT
    hero.skirt_rig(rig)
    hero.twist_rig(rig)
    hero.bake_twist()
    body = b["body"]
    hero.twist_weights(body, rig)
    bands = armbands(body)
    ref = hero.copy_obj(body, "BodyRef")
    ref.hide_render = True
    glow.hide_render = True
    hero.hide_body(body, visible)
    names = [o.name.split(".")[0] for o in lows]
    kinds = ["spring" if o.get("skirt") else "rigid" if o.get("bone") else "tight" for o in lows]
    outfit = hero.bake_outfit(key, lows, extra_ao=[body] + b["hair"])
    hero.decimate(body, 0.33)
    for h in b["hair"]:
        hero.decimate(h, 0.5)
    hero.skin_outfit(outfit, lows, ref, rig)
    hero.skin_outfit(bands, [], ref, rig)
    hero.clip_report(key, rig, outfit, ref, names, kinds, visible)
    hero.SKIRT = saved
    glow.hide_render = False
    top = max(v.co.z for v in outfit.data.vertices)
    objs = [body, b["eyes"]] + b["hair"] + [outfit, bands, glow]
    hero.assemble(title, rig, objs, scale=HEIGHT / top)
    hero.export(f"char_{key}.gltf", rig)


def mineur():
    rig, b = miner_body()
    body = b["body"]
    tunic_m = hero.fabric("Tunic", (0.4, 0.3, 0.2), "caban", tile=0.3, dirt=0.5, cloth=1.0)
    leather_m = hero.fabric("Leather", (0.36, 0.22, 0.11), "brown_leather", tile=0.3, roughness=0.6, dirt=0.4, wear=0.3, cloth=0.5)
    dark_leather = hero.fabric("LeatherDark", (0.15, 0.1, 0.07), "brown_leather", tile=0.3, roughness=0.55, dirt=0.3, wear=0.25, cloth=0.5)
    trouser_m = hero.fabric("Trousers", (0.25, 0.22, 0.19), "rough_linen", tile=0.25, dirt=0.6, cloth=1.0)
    iron_m = hero.fabric("Iron", (0.4, 0.38, 0.35), None, roughness=0.62, metallic=0.6, dirt=0.35, wear=0.6)
    bronze_m = hero.fabric("Bronze", (0.46, 0.33, 0.19), None, roughness=0.6, metallic=0.55, dirt=0.4, wear=0.65)
    brass_m = hero.fabric("Brass", (0.7, 0.5, 0.24), None, roughness=0.45, metallic=0.65, dirt=0.25, wear=0.7)
    glass_m = hero.fabric("Glass", (0.12, 0.16, 0.18), None, roughness=0.1, metallic=0.3, dirt=0.0)
    wood_m = hero.fabric("Wood", (0.36, 0.22, 0.11), "brown_leather", tile=0.6, roughness=0.65, wear=0.3)
    rope_m = hero.fabric("Rope", (0.55, 0.43, 0.28), "rough_linen", tile=0.08, dirt=0.3, cloth=1.0)
    hair_m = hero.strands("BeardStrands", BEARD_RGB)
    lows = []

    lows.append(hero.make_part(hero.shell(body, "Trousers", lambda c: 0.2 < c.z < 0.7, lambda co: 0.014, cuts=(((0, 0, 0.21), (0, 0, 1)),), smooth_iter=15), lambda o: hero.folds(o, 0.009, 13, 0.4), trouser_m, decimate=0.25))
    boots = hero.shell(body, "Boots", lambda c: 0.06 < c.z < 0.3, lambda co: 0.026 + 0.016 * max(0.0, co.z - 0.2) / 0.1, cuts=(((0, 0, 0.29), (0, 0, -1)), ((0, 0, 0.08), (0, 0, 1))))
    lows.append(hero.make_part(boots, lambda o: hero.folds(o, 0.006, 16, 1.6, seed=3.0), dark_leather, decimate=0.28))
    for side in (-1, 1):
        shoe = hero.shoe("Shoe", side, length=0.32, width=0.072, height=0.11, heel_y=0.1)
        place(shoe, Vector((side * (0.123 - 0.089), 0.0, 0.0)))
        lows.append(hero.make_part(shoe, lambda o: hero.folds(o, 0.003, 18, 1.0, seed=5.0), dark_leather, decimate=0.35, subdiv=1))

    tunic = hero.shell(body, "Tunic", lambda c: 0.62 < c.z < 1.14 and abs(c.x) < 0.52, lambda co: 0.016, cuts=(((0.5, 0, 0), (-1, 0, 0)), ((-0.5, 0, 0), (1, 0, 0)), ((0, 0, 1.085), (0, 0, -1))), smooth_iter=20)
    lows.append(hero.make_part(tunic, lambda o: hero.folds(o, 0.008, 12, 0.5, seed=1.0), tunic_m, decimate=0.22))
    jerkin = hero.shell(body, "Jerkin", lambda c: 0.64 < c.z < 1.1 and abs(c.x) < 0.27, lambda co: 0.04, cuts=(((0, 0, 0.66), (0, 0, 1)), ((0, 0, 1.04), (0, 0, -1)), ((0.23, 0, 0), (-1, 0, 0)), ((-0.23, 0, 0), (1, 0, 0))), smooth_iter=30)
    lows.append(hero.make_part(jerkin, lambda o: hero.folds(o, 0.004, 16, 0.6, seed=8.0), leather_m, decimate=0.2))
    for s in (-1, 1):
        lows += pauldron(s, leather_m, brass_m)
        bracer = hero.shell(body, "Bracer", lambda c, s=s: 0.5 < c.x * s < 0.66 and c.z > 0.9, lambda co: 0.02, cuts=(((s * 0.5, 0, 0), (s, 0, 0)), ((s * 0.655, 0, 0), (-s, 0, 0))))
        lows.append(hero.make_part(bracer, lambda o: hero.folds(o, 0.003, 18, 1.0, seed=11.0), dark_leather, decimate=0.45))
    skirt = hero.draped_skirt("Tassets", [(0, 0.022, 0.7, 0.235, 0.2), (0, 0.026, 0.6, 0.268, 0.226), (0, 0.03, 0.5, 0.292, 0.246), (0, 0.03, 0.39, 0.31, 0.258)], 0.47, [body], seed=3.0, opening=0.09)
    lows.append(hero.make_part(skirt, lambda o: hero.folds(o, 0.008, 10, 0.3, seed=4.0), leather_m, decimate=0.14, subdiv=0))
    lows[-1]["skirt"] = True
    lows.append(hero.make_part(hero.ring("Belt", 0.68, 0.252, 0.218, 0.055, cy=0.022), None, dark_leather, subdiv=0))
    buckle = hero.box("Buckle", (0.0, -0.2, 0.68), (0.07, 0.014, 0.06))
    lows.append(hero.make_part(buckle, None, brass_m, subdiv=0))
    for x, y in ((-0.235, 0.09), (-0.12, 0.2)):
        pouch = hero.box("Pouch", (x * 1.12, y * 1.12, 0.61), (0.085, 0.045, 0.1), bevel=0.012)
        pouch.rotation_euler.z = math.atan2(x, -y)
        hero.apply_mods(pouch)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        lows.append(hero.make_part(pouch, lambda o: hero.folds(o, 0.003, 25, 1.0, seed=x * 10), leather_m, subdiv=1, bone="DEF-hips"))
    lows += helmet(bronze_m, brass_m, glass_m, dark_leather)
    lows += beard(hair_m, iron_m)
    lows += pickaxe(wood_m, iron_m, dark_leather)
    lows += rope(rope_m)
    quats = hold_left(rig)
    parts, glow = lantern(rig, quats, iron_m, brass_m)
    lows += parts
    for h in b["hair"]:
        if h.name.startswith("Hair_Buzzed"):
            hero.hide_body(h, lambda c: c.z < 1.31 and c.y > -0.02)
    finish("mineur", "Mineur", rig, b, lows, glow, lambda c: (1.1 < c.z < 1.3 and not (c.z < 1.21 and -0.125 < c.y < -0.01 and abs(c.x) < 0.09)) or abs(c.x) > 0.64)


BUILDERS = {"mineur": mineur}


if __name__ == "__main__":
    for key, build in BUILDERS.items():
        if hero.ONLY is None or key in hero.ONLY:
            build()
