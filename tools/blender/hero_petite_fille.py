import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import hero  # noqa: E402
import numpy as np  # noqa: E402
from mathutils import Vector, noise  # noqa: E402

SLIGHT = {
    "DEF-spine.001": 0.8,
    "DEF-spine.002": 0.78,
    "DEF-spine.003": 0.8,
    "DEF-upper_arm.L": 0.88,
    "DEF-upper_arm.R": 0.88,
    "DEF-forearm.L": 0.9,
    "DEF-forearm.R": 0.9,
    "DEF-thigh.L": 0.78,
    "DEF-thigh.R": 0.78,
    "DEF-shin.L": 0.8,
    "DEF-shin.R": 0.8,
    "DEF-neck": 0.7,
    "DEF-shoulder.L": 0.9,
    "DEF-shoulder.R": 0.9,
}
TAIL_BONES = 5
HEAD_SCALE = 1.3
TAIL_PATH = ((0, 0.13, 0.93), (0, 0.22, 0.8), (0, 0.33, 0.58), (0, 0.45, 0.35), (0, 0.6, 0.16), (0.04, 0.78, 0.07), (0.1, 0.95, 0.08))


def head_center(rig):
    return rig.matrix_world @ rig.data.bones["DEF-head"].head_local + Vector((0, -0.01, 0.1))


def scales(name, tint, belly, scale=150.0, roughness=0.62, depth=0.6):
    mat = bpy.data.materials.new(name)
    mat["metal"] = 0.0
    mat["cloth"] = 0.0
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    coords = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    warp = tree.nodes.new("ShaderNodeTexNoise")
    warp.inputs["Scale"].default_value = 30.0
    tree.links.new(coords, warp.inputs["Vector"])
    shift = tree.nodes.new("ShaderNodeVectorMath")
    shift.operation = "MULTIPLY_ADD"
    tree.links.new(warp.outputs["Color"], shift.inputs[0])
    shift.inputs[1].default_value = (0.004, 0.004, 0.004)
    tree.links.new(coords, shift.inputs[2])
    cells = tree.nodes.new("ShaderNodeTexVoronoi")
    cells.inputs["Scale"].default_value = scale
    cells.inputs["Randomness"].default_value = 0.75
    tree.links.new(shift.outputs[0], cells.inputs["Vector"])
    edge = tree.nodes.new("ShaderNodeTexVoronoi")
    edge.feature = "DISTANCE_TO_EDGE"
    edge.inputs["Scale"].default_value = scale
    edge.inputs["Randomness"].default_value = 0.75
    tree.links.new(shift.outputs[0], edge.inputs["Vector"])
    crease = tree.nodes.new("ShaderNodeMapRange")
    crease.inputs["From Min"].default_value = 0.0
    crease.inputs["From Max"].default_value = 0.16
    tree.links.new(edge.outputs["Distance"], crease.inputs["Value"])
    dome = tree.nodes.new("ShaderNodeMath")
    dome.operation = "POWER"
    dome.inputs[1].default_value = 0.45
    tree.links.new(crease.outputs["Result"], dome.inputs[0])
    geo = tree.nodes.new("ShaderNodeNewGeometry")
    sep = tree.nodes.new("ShaderNodeSeparateXYZ")
    tree.links.new(geo.outputs["Normal"], sep.inputs["Vector"])
    under = tree.nodes.new("ShaderNodeMapRange")
    under.inputs["From Min"].default_value = -0.1
    under.inputs["From Max"].default_value = -0.7
    tree.links.new(sep.outputs["Z"], under.inputs["Value"])
    color = hero._mix(tree, "MIX", under.outputs["Result"], (*hero.linear(tint), 1.0), (*hero.linear(belly), 1.0))
    jitter = tree.nodes.new("ShaderNodeMapRange")
    jitter.inputs["To Min"].default_value = 0.78
    jitter.inputs["To Max"].default_value = 1.18
    tree.links.new(cells.outputs["Color"], jitter.inputs["Value"])
    color = hero._mix(tree, "MULTIPLY", 1.0, color, jitter.outputs["Result"])
    blotch = tree.nodes.new("ShaderNodeTexNoise")
    blotch.inputs["Scale"].default_value = 9.0
    blotch.inputs["Detail"].default_value = 5.0
    tree.links.new(coords, blotch.inputs["Vector"])
    patches = tree.nodes.new("ShaderNodeMapRange")
    patches.inputs["From Min"].default_value = 0.4
    patches.inputs["From Max"].default_value = 0.65
    patches.inputs["To Min"].default_value = 0.72
    patches.inputs["To Max"].default_value = 1.12
    tree.links.new(blotch.outputs["Fac"], patches.inputs["Value"])
    color = hero._mix(tree, "MULTIPLY", 1.0, color, patches.outputs["Result"])
    dark = tree.nodes.new("ShaderNodeMapRange")
    dark.inputs["To Min"].default_value = 0.3
    dark.inputs["To Max"].default_value = 1.0
    tree.links.new(dome.outputs[0], dark.inputs["Value"])
    color = hero._mix(tree, "MULTIPLY", 1.0, color, dark.outputs["Result"])
    tree.links.new(color, bsdf.inputs["Base Color"])
    rough = tree.nodes.new("ShaderNodeMapRange")
    rough.inputs["To Min"].default_value = roughness + 0.2
    rough.inputs["To Max"].default_value = roughness
    tree.links.new(dome.outputs[0], rough.inputs["Value"])
    tree.links.new(rough.outputs["Result"], bsdf.inputs["Roughness"])
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = depth
    bump.inputs["Distance"].default_value = 0.002
    tree.links.new(dome.outputs[0], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def horn_material(name, tint):
    mat = bpy.data.materials.new(name)
    mat["metal"] = 0.0
    mat["cloth"] = 0.0
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.5
    coords = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    wave = tree.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "RINGS"
    wave.inputs["Scale"].default_value = 18.0
    wave.inputs["Distortion"].default_value = 3.0
    wave.inputs["Detail"].default_value = 3.0
    tree.links.new(coords, wave.inputs["Vector"])
    shade = tree.nodes.new("ShaderNodeMapRange")
    shade.inputs["To Min"].default_value = 0.7
    shade.inputs["To Max"].default_value = 1.1
    tree.links.new(wave.outputs["Fac"], shade.inputs["Value"])
    color = hero._mix(tree, "MULTIPLY", 1.0, (*hero.linear(tint), 1.0), shade.outputs["Result"])
    tree.links.new(color, bsdf.inputs["Base Color"])
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.5
    bump.inputs["Distance"].default_value = 0.002
    tree.links.new(wave.outputs["Fac"], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def eye_material(name):
    mat = bpy.data.materials.new(name)
    mat["metal"] = 0.0
    mat["cloth"] = 0.0
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.12
    attr = tree.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "EyeColor"
    tree.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    return mat


def blob(meta, center, radius, size=(1.0, 1.0, 1.0), stiffness=2.0, negative=False):
    el = meta.elements.new(type="ELLIPSOID")
    el.co = center
    el.radius = radius * 1.75
    el.size_x, el.size_y, el.size_z = size
    el.stiffness = stiffness
    el.use_negative = negative
    return el


def kobold_skull(rig):
    c = head_center(rig)
    meta = bpy.data.metaballs.new("KoboldMeta")
    meta.resolution = 0.006
    meta.render_resolution = 0.006
    meta.threshold = 0.6
    obj = bpy.data.objects.new("KoboldMeta", meta)
    bpy.context.scene.collection.objects.link(obj)

    def at(x, y, z):
        return c + Vector((x, y, z))

    blob(meta, at(0, 0.03, 0.015), 0.095, (0.78, 1.0, 0.76))
    blob(meta, at(0, 0.075, -0.02), 0.075, (0.72, 0.8, 0.72))
    for t in range(8):
        k = t / 7
        y = -0.04 - 0.165 * k
        blob(meta, at(0, y, -0.01 - 0.022 * k - 0.014 * k * k), 0.056 - 0.026 * k, (0.74 - 0.14 * k, 0.9, 0.56 - 0.06 * k))
    for t in range(6):
        k = t / 5
        y = -0.02 - 0.15 * k
        blob(meta, at(0, y, -0.056 - 0.012 * k), 0.044 - 0.022 * k, (0.8, 0.9, 0.4))
    for s in (-1, 1):
        blob(meta, at(s * 0.044, -0.058, 0.036), 0.028, (0.85, 1.4, 0.55))
        blob(meta, at(s * 0.055, 0.0, -0.03), 0.04, (0.75, 1.2, 0.8))
        blob(meta, at(s * 0.053, -0.066, 0.016), 0.016, (1.0, 1.0, 1.0), negative=True)
    blob(meta, at(0, 0.05, -0.1), 0.06, (0.8, 0.9, 1.4))
    blob(meta, at(0, 0.06, -0.16), 0.055, (0.85, 0.9, 1.2))
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(dg))
    bpy.data.objects.remove(obj)
    head = hero.link(bpy.data.objects.new("KoboldHead", mesh))
    rem = head.modifiers.new("Remesh", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = 0.0045
    hero.apply_mods(head)
    hero.relax(head, 4, 0.5)
    carve_mouth(head, c)
    bm = bmesh.new()
    bm.from_mesh(head.data)
    drop = [f for f in bm.faces if f.calc_center_median().z < c.z - 0.155]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(head.data)
    bm.free()
    return head, c


def carve_mouth(head, c):
    for v in head.data.vertices:
        r = v.co - c
        if r.y > -0.01:
            continue
        k = min(1.0, (-0.01 - r.y) / 0.04)
        z_line = -0.05 - 0.008 * max(0.0, -r.y - 0.08) / 0.11 + 0.012 * max(0.0, r.y + 0.06) / 0.05
        w = math.exp(-(((r.z - z_line) / 0.005) ** 2)) * k * min(1.0, abs(r.x) / 0.01 + 0.4)
        v.co -= Vector((math.copysign(0.5, r.x), -0.15, 0.0)).normalized() * 0.009 * w
        for s in (-1, 1):
            d = (r - Vector((s * 0.013, -0.2, -0.012))).length
            v.co -= Vector((0, -1, 0.4)).normalized() * 0.004 * math.exp(-((d / 0.006) ** 2))
        lip = math.exp(-(((r.z - (z_line + 0.008)) / 0.006) ** 2)) * k
        v.co.z += 0.0015 * lip
    for v in head.data.vertices:
        n = noise.noise(v.co * 60.0)
        v.co += v.normal * 0.0015 * n


def curved_horn(name, root, tip, bend, r0, segs=10, ridges=7):
    root, tip, bend = Vector(root), Vector(tip), Vector(bend)
    rings = []
    pts = []
    for i in range(segs + 1):
        t = i / segs
        p = root.lerp(tip, t) + bend * math.sin(math.pi * t) * 1.0
        pts.append(p)
    verts, faces = [], []
    seg = 10
    for i, p in enumerate(pts):
        t = i / segs
        fwd = (pts[min(i + 1, segs)] - pts[max(i - 1, 0)]).normalized()
        side = fwd.cross(Vector((0, 0, 1)))
        if side.length < 1e-3:
            side = fwd.cross(Vector((1, 0, 0)))
        side.normalize()
        up = side.cross(fwd).normalized()
        r = r0 * (1.0 - t) ** 0.85 + 0.0008
        r *= 1.0 + 0.08 * math.sin(t * ridges * math.tau) * (1.0 - t)
        for j in range(seg):
            a = math.tau * j / seg
            verts.append(tuple(p + (side * math.cos(a) + up * math.sin(a)) * r))
        rings.append(p)
    for i in range(segs):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    faces.append(tuple(reversed(range(seg))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    return hero.link(bpy.data.objects.new(name, mesh))


def horns(c):
    out = []
    for s in (-1, 1):
        out.append(curved_horn("Horn", c + Vector((s * 0.04, 0.02, 0.06)), c + Vector((s * 0.08, 0.27, 0.085)), Vector((s * 0.008, 0.0, 0.04)), 0.021))
        out.append(curved_horn("HornSmall", c + Vector((s * 0.018, 0.05, 0.07)), c + Vector((s * 0.03, 0.19, 0.1)), Vector((0, 0, 0.02)), 0.011))
        out.append(curved_horn("Frill", c + Vector((s * 0.068, 0.02, -0.03)), c + Vector((s * 0.13, 0.13, -0.02)), Vector((s * 0.01, 0, 0.015)), 0.012))
    return out


def eyes(c):
    out = []
    for s in (-1, 1):
        center = c + Vector((s * 0.052, -0.064, 0.017))
        look = Vector((s * 0.55, -1.0, 0.05)).normalized()
        bpy.ops.mesh.primitive_uv_sphere_add(segments=96, ring_count=48, radius=0.0155, location=center)
        eye = bpy.context.active_object
        eye.name = "Eye"
        bpy.ops.object.transform_apply(location=True)
        side = look.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(look).normalized()
        col = eye.data.color_attributes.new("EyeColor", "FLOAT_COLOR", "POINT")
        for v in eye.data.vertices:
            d = (v.co - center).normalized()
            f = d.dot(look)
            u, w = d.dot(side), d.dot(up)
            iris = max(0.0, min(1.0, (f - 0.55) / 0.06))
            ring = math.exp(-(((f - 0.6) / 0.05) ** 2))
            gold = (0.78, 0.52, 0.12) if f < 0.88 else (0.92, 0.7, 0.2)
            rgb = tuple(0.25 * (1 - iris) + g * iris * (1.0 - 0.5 * ring) for g in gold)
            if f > 0.7 and abs(u) < 0.05 + 0.07 * max(0.0, 0.45 - abs(w)) and abs(w) < 0.45:
                rgb = (0.02, 0.015, 0.01)
            col.data[v.index].color = (*hero.linear(rgb), 1.0)
        out.append(eye)
    return out


def preview(objs, path, angles=(0, 35, 90, 180), size=420, dist=0.75, target=None):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.render.resolution_x = size
    scene.render.resolution_y = size
    if scene.world is None:
        scene.world = bpy.data.worlds.new("W")
    scene.world.color = (0.25, 0.25, 0.27)
    shown = set(objs)
    for o in bpy.data.objects:
        if o.type == "MESH":
            o.hide_render = o not in shown
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = 3.5
    sun.rotation_euler = (math.radians(50), 0, math.radians(-30))
    scene.collection.objects.link(sun)
    files = []
    for a in angles:
        r = math.radians(a)
        pos = target + Vector((math.sin(r) * dist, -math.cos(r) * dist, 0.05 * dist))
        cam.location = pos
        cam.rotation_euler = (target - pos).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = f"{path}_{a:03d}.png"
        bpy.ops.render.render(write_still=True)
        files.append(scene.render.filepath)
    bpy.data.objects.remove(cam)
    bpy.data.objects.remove(sun)
    return files


def bend_action(name, bends):
    from mathutils import Quaternion

    action = bpy.data.actions[name]
    bag = hero._channels(action)
    for bone, (axis, angle) in bends.items():
        path = f'pose.bones["{bone}"].rotation_quaternion'
        curves = sorted((fc for fc in bag.fcurves if fc.data_path == path), key=lambda fc: fc.array_index)
        frames = sorted({kp.co[0] for fc in curves for kp in fc.keyframe_points})
        f0, f1 = action.frame_range
        values = {}
        for f in frames:
            k = max(0.0, min(1.0, (f - f0) / max(f1 - f0, 1.0) * 2.0))
            values[f] = Quaternion(axis, math.radians(angle) * k) @ Quaternion([fc.evaluate(f) for fc in curves])
        for i, fc in enumerate(curves):
            for kp in fc.keyframe_points:
                delta = values[kp.co[0]][i] - kp.co[1]
                kp.co[1] += delta
                kp.handle_left[1] += delta
                kp.handle_right[1] += delta


SWAY = {"Idle_Loop": (7.0, 1, 0.0), "Walk_Loop": (9.0, 1, 2.0), "Jog_Fwd_Loop": (6.0, 1, 4.0)}


def tail_sway(rig):
    from mathutils import Quaternion

    up = Vector((0, 0, 1))
    side = Vector((1, 0, 0))
    for name, (degrees, cycles, lift) in SWAY.items():
        action = bpy.data.actions[name]
        bag = hero._channels(action)
        f0, f1 = (int(x) for x in action.frame_range)
        for j in range(TAIL_BONES):
            bone = rig.data.bones[f"Tail_{j}"]
            inv = bone.matrix_local.to_3x3().inverted()
            yaw_axis = (inv @ up).normalized()
            lift_axis = (inv @ side).normalized()
            path = f'pose.bones["Tail_{j}"].rotation_quaternion'
            curves = [bag.fcurves.new(path, index=i, group_name=f"Tail_{j}") for i in range(4)]
            for f in range(f0, f1 + 1, 2):
                t = (f - f0) / max(f1 - f0, 1)
                a = math.radians(degrees) * (0.5 + 0.25 * j) * math.sin(math.tau * (cycles * t) - 0.7 * j)
                q = Quaternion(yaw_axis, a) @ Quaternion(lift_axis, math.radians(-lift))
                for i in range(4):
                    curves[i].keyframe_points.insert(f, q[i])


def tail_rig(rig):
    pts = [Vector(p) for p in TAIL_PATH]
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones
    parent = bones["DEF-hips"]
    for j in range(TAIL_BONES):
        b = bones.new(f"Tail_{j}")
        b.head = _along(pts, j / TAIL_BONES)
        b.tail = _along(pts, (j + 1) / TAIL_BONES)
        b.roll = 0.0
        b.parent = parent
        b.use_connect = j > 0
        b.use_deform = True
        parent = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in rig.pose.bones:
        if pb.name.startswith("Tail_"):
            pb.rotation_mode = "QUATERNION"


def _lengths(pts):
    acc = [0.0]
    for a, b in zip(pts, pts[1:]):
        acc.append(acc[-1] + (b - a).length)
    return acc


def _along(pts, t):
    acc = _lengths(pts)
    d = t * acc[-1]
    for i in range(len(pts) - 1):
        if d <= acc[i + 1] or i == len(pts) - 2:
            k = (d - acc[i]) / max(acc[i + 1] - acc[i], 1e-6)
            return pts[i].lerp(pts[i + 1], min(1.0, k))
    return pts[-1]


def _param(pts, p):
    acc = _lengths(pts)
    best, where = 1e9, 0.0
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ab = b - a
        k = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
        d = (a + ab * k - p).length
        if d < best:
            best, where = d, (acc[i] + k * ab.length) / acc[-1]
    return where


def tail_mesh(name):
    pts = [Vector(p) for p in TAIL_PATH]
    seg, steps = 14, 40
    verts, faces = [], []
    for i in range(steps + 1):
        t = i / steps
        p = _along(pts, t)
        fwd = (_along(pts, min(1.0, t + 0.01)) - _along(pts, max(0.0, t - 0.01))).normalized()
        side = fwd.cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 1e-3 else Vector((1, 0, 0))
        up = side.cross(fwd).normalized()
        r = 0.075 * (1.0 - t) ** 1.15 + 0.004
        for j in range(seg):
            a = math.tau * j / seg
            ridge = 1.0 + 0.12 * max(0.0, math.sin(a)) ** 6
            verts.append(tuple(p + (side * math.cos(a) * 1.05 + up * math.sin(a) * 0.92 * ridge) * r))
    for i in range(steps):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    faces.append(tuple(range(steps * seg, steps * seg + seg)))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    obj = hero.link(bpy.data.objects.new(name, mesh))
    return obj


def tail_weights(outfit, names, rig):
    pts = [Vector(p) for p in TAIL_PATH]
    ids = np.empty(len(outfit.data.polygons), dtype=np.int32)
    outfit.data.attributes["part"].data.foreach_get("value", ids)
    tail = {i for i, n in enumerate(names) if n == "Tail"}
    verts = sorted({v for poly, i in zip(outfit.data.polygons, ids) if i in tail for v in poly.vertices})
    for g in outfit.vertex_groups:
        g.remove(verts)
    groups = [outfit.vertex_groups[f"Tail_{j}"] for j in range(TAIL_BONES)]
    hips = outfit.vertex_groups["DEF-hips"]
    for v in verts:
        s = _param(pts, outfit.data.vertices[v].co) * TAIL_BONES - 0.5
        if s < 0.0:
            k = min(1.0, -s * 2.0)
            hips.add([v], k, "REPLACE")
            groups[0].add([v], 1.0 - k, "REPLACE")
            continue
        j = min(TAIL_BONES - 1, int(s))
        f = s - j if j < TAIL_BONES - 1 else 0.0
        groups[j].add([v], 1.0 - f, "REPLACE")
        if f > 0.0:
            groups[j + 1].add([v], f, "REPLACE")


def _tips(body, bone, direction):
    group = body.vertex_groups[bone].index
    best = None
    for v in body.data.vertices:
        w = sum(g.weight for g in v.groups if g.group == group)
        if w < 0.6:
            continue
        if best is None or v.co.dot(direction) > best.dot(direction):
            best = v.co.copy()
    return best


def claws(rig, body, horn):
    out = []
    for side in ("L", "R"):
        for finger in ("f_index", "f_middle", "f_ring", "f_pinky", "thumb"):
            bone = f"DEF-{finger}.03.{side}"
            b = rig.data.bones[bone]
            d = (rig.matrix_world @ b.tail_local - rig.matrix_world @ b.head_local).normalized()
            end = _tips(body, bone, d)
            tip = end + d * 0.016 - Vector((0, 0, 0.005))
            out.append(hero.make_part(hero.rod("Claw", end - d * 0.008, tip, 0.0055, 0.0008, verts=8), None, horn, subdiv=1, bone=bone))
        front = _tips(body, f"DEF-toe.{side}", Vector((0, -1, 0)))
        for dx in (-0.026, 0.0, 0.026):
            p0 = Vector((front.x + dx, front.y + 0.03, 0.02))
            p1 = Vector((front.x + dx * 1.5, front.y - 0.03, 0.002))
            out.append(hero.make_part(hero.rod("ToeClaw", p0, p1, 0.013, 0.0015, verts=8), None, horn, subdiv=1, bone=f"DEF-toe.{side}"))
    return out


def patch(body, name, center, half, offset, mat, seed):
    c = Vector(center)
    keep = lambda p: abs(p.x - c.x) < half[0] and abs(p.z - c.z) < half[1] and (p.y - c.y) * c.y > -0.02  # noqa: E731
    obj = hero.shell(body, name, keep, lambda co: offset)
    return hero.make_part(obj, lambda o: hero.folds(o, 0.002, 30, 1.0, seed=seed), mat, decimate=0.5)


def hood_shell(head, c):
    def keep(p):
        r = (p - c) / HEAD_SCALE
        face = r.y < -0.035 and r.z < 0.075
        return not face and r.z > -0.2

    def off(co):
        r = (co - c) / HEAD_SCALE
        return HEAD_SCALE * 0.016 + 0.022 * max(0.0, r.y) / 0.12 + 0.008 * max(0.0, r.z) / 0.1

    hood = hero.shell(head, "Hood", keep, off, smooth_iter=10)
    hero.ragged_hem(hood, c.z - 0.15 * HEAD_SCALE, depth=0.05, amount=0.25, seed=5.0, freq=16.0)
    hero.solidify(hood, 0.008)
    return hood


def petite_fille():
    rig = hero.start()
    b = hero.base(rig, "Female", None, None, slim=SLIGHT)
    body = b["body"]
    bpy.data.objects.remove(b["eyes"])
    skin = scales("Scales", (0.42, 0.18, 0.1), (0.62, 0.42, 0.26))
    horn = horn_material("Horn", (0.5, 0.36, 0.24))
    eye_m = eye_material("EyeKobold")
    moss = hero.fabric("Moss", (0.27, 0.31, 0.13), "caban", tile=0.3, dirt=0.45, cloth=1.0)
    linen = hero.fabric("Linen", (0.5, 0.41, 0.3), "rough_linen", tile=0.22, dirt=0.5, cloth=1.0)
    patch_m = fabric_patch = hero.fabric("Patch", (0.36, 0.3, 0.22), "caban", tile=0.25, dirt=0.4, cloth=1.0)
    patch_g = hero.fabric("PatchGreen", (0.2, 0.24, 0.12), "rough_linen", tile=0.2, dirt=0.4, cloth=1.0)
    trouser_m = hero.fabric("Trousers", (0.26, 0.21, 0.16), "caban", tile=0.3, dirt=0.55, cloth=1.0)
    wrap_m = hero.fabric("Wraps", (0.55, 0.47, 0.36), "rough_linen", tile=0.12, dirt=0.6, cloth=1.0)
    leather = hero.fabric("Leather", (0.37, 0.22, 0.12), "brown_leather", tile=0.3, roughness=0.62, dirt=0.35, wear=0.3, cloth=0.5)
    dark_leather = hero.fabric("LeatherDark", (0.2, 0.13, 0.08), "brown_leather", tile=0.3, roughness=0.6, wear=0.2, cloth=0.5)
    iron = hero.fabric("Iron", (0.3, 0.3, 0.28), None, roughness=0.5, metallic=0.85, dirt=0.3, wear=0.4)
    rope_m = hero.fabric("Rope", (0.55, 0.44, 0.3), "rough_linen", tile=0.08, dirt=0.3, cloth=0.6)
    del fabric_patch
    lows = []

    head, c = kobold_skull(rig)
    hats = horns(c)
    balls = eyes(c)
    pivot = Vector((0.0, 0.0, 1.5))
    for o in [head] + hats + balls:
        for v in o.data.vertices:
            v.co = pivot + (v.co - pivot) * HEAD_SCALE
    c = pivot + (c - pivot) * HEAD_SCALE
    lows.append(hero.make_part(head, None, skin, decimate=0.075, subdiv=1, bone="DEF-head"))
    for h in hats:
        lows.append(hero.make_part(h, None, horn, subdiv=1, bone="DEF-head"))
    for e in balls:
        lows.append(hero.make_part(e, None, eye_m, decimate=0.03, subdiv=0, bone="DEF-head"))
    lows.append(hero.make_part(hood_shell(head, c), lambda o: hero.folds(o, 0.008, 12, 0.8, seed=13.0), moss, decimate=0.18))

    neck = hero.shell(body, "Neck", lambda p: 1.4 < p.z < 1.62 and abs(p.x) < 0.1, lambda co: 0.004)
    hero.decimate(neck, 0.3)
    lows.append(hero.make_part(neck, None, skin))
    hands = hero.shell(body, "Hands", lambda p: abs(p.x) > 0.7, lambda co: 0.003)
    hero.decimate(hands, 0.3)
    lows.append(hero.make_part(hands, None, skin))
    feet = hero.shell(body, "Feet", lambda p: p.z < 0.13, lambda co: 0.004)
    front = min(v.co.y for v in feet.data.vertices)
    for v in feet.data.vertices:
        k = max(0.0, min(1.0, (front + 0.08 - v.co.y) / 0.06))
        cx = math.copysign(0.089, v.co.x)
        v.co.x = cx + (v.co.x - cx) * (1.0 + 0.3 * k)
    hero.decimate(feet, 0.45)
    lows.append(hero.make_part(feet, None, skin))
    lows += claws(rig, body, horn)
    lows.append(hero.make_part(tail_mesh("Tail"), None, skin, decimate=0.6, subdiv=1, bone="DEF-hips"))

    for s in (-1, 1):
        wrap = hero.shell(body, "Wraps", lambda p, s=s: 0.43 < p.x * s < 0.72 and p.z > 1.3, lambda co: 0.012, cuts=(((s * 0.43, 0, 0), (s, 0, 0)), ((s * 0.715, 0, 0), (-s, 0, 0))))
        lows.append(hero.make_part(wrap, lambda o: hero.folds(o, 0.004, 30, 4.0, seed=6.0, ridged=False), wrap_m, decimate=0.3))
        lows[-1]["smooth"] = True
        sleeve = hero.shell(body, "Sleeve", lambda p, s=s: 0.17 < p.x * s < 0.5 and p.z > 1.3, lambda co: 0.024 + 0.022 * max(0.0, min(1.0, (abs(co.x) - 0.3) / 0.18)), cuts=(((s * 0.17, 0, 0), (s, 0, 0)), ((s * 0.495, 0, 0), (-s, 0, 0))), smooth_iter=8)
        hero.solidify(sleeve, 0.006)
        lows.append(hero.make_part(sleeve, lambda o: hero.folds(o, 0.008, 12, 1.0, seed=5.0 + s), linen, decimate=0.18))
        lows[-1]["smooth"] = True
        shin = hero.shell(body, "LegWraps", lambda p, s=s: 0.1 < p.z < 0.42 and p.x * s > 0, lambda co: 0.009, cuts=(((0, 0, 0.11), (0, 0, 1)), ((0, 0, 0.41), (0, 0, -1))))
        lows.append(hero.make_part(shin, lambda o: hero.folds(o, 0.004, 30, 0.25, seed=7.0, ridged=False), wrap_m, decimate=0.5))
    trousers = hero.shell(body, "Trousers", lambda p: 0.36 < p.z < 1.02, lambda co: 0.018 + 0.012 * max(0.0, 0.6 - co.z) / 0.24, cuts=(((0, 0, 0.37), (0, 0, 1)),), smooth_iter=12)
    hero.ragged_hem(trousers, 0.45, depth=0.08, amount=0.4, seed=3.0, freq=18.0)
    lows.append(hero.make_part(trousers, lambda o: hero.folds(o, 0.01, 11, 0.35), trouser_m, decimate=0.28))
    lows[-1]["smooth"] = True

    tunic = hero.shell(body, "Tunic", lambda p: 0.92 < p.z < 1.56 and abs(p.x) < 0.22 and not (p.z > 1.47 and abs(p.x) < 0.1), lambda co: 0.02, cuts=(((0.2, 0, 0), (-1, 0, 0)), ((-0.2, 0, 0), (1, 0, 0))), smooth_iter=18)
    hero.ragged_hem(tunic, 1.0, depth=0.04, amount=0.3, seed=8.0)
    lows.append(hero.make_part(tunic, lambda o: hero.folds(o, 0.012, 9, 0.4, seed=3.0), linen, decimate=0.22))
    lows[-1]["smooth"] = True
    skirt = hero.draped_skirt("TunicSkirt", [(0, 0.012, 1.0, 0.18, 0.14), (0, 0.02, 0.86, 0.22, 0.175), (0, 0.025, 0.7, 0.25, 0.2), (0, 0.025, 0.56, 0.265, 0.21)], 0.66, [body], seed=21.0)
    lows.append(hero.make_part(skirt, lambda o: hero.folds(o, 0.012, 8, 0.3, seed=11.0), linen, decimate=0.14, subdiv=0))
    lows[-1]["skirt"] = True

    cowl = hero.shell(body, "Cowl", lambda p: (1.24 if p.y > 0 else 1.12) < p.z < 1.6 and abs(p.x) < 0.31 and not (p.z > 1.5 and abs(p.x) < 0.055 and p.y < 0), lambda co: 0.034 + 0.012 * max(0.0, co.y) / 0.1 + 0.015 * max(0.0, co.z - 1.48) / 0.1, smooth_iter=14)
    hero.ragged_hem(cowl, 1.36, depth=0.2, amount=0.6, seed=4.0, freq=13.0)
    hero.solidify(cowl, 0.01)
    lows.append(hero.make_part(cowl, lambda o: hero.folds(o, 0.014, 11, 0.6, seed=14.0), moss, decimate=0.2))
    lows[-1]["smooth"] = True
    scarf = hero.loft("Scarf", [(0, 0.0, 1.6, 0.085, 0.085), (0, 0.004, 1.56, 0.1, 0.1), (0, 0.01, 1.51, 0.125, 0.115), (0, 0.015, 1.47, 0.15, 0.13)], seg=32)
    sub = scarf.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    hero.apply_mods(scarf)
    hero.solidify(scarf, 0.01)
    lows.append(hero.make_part(scarf, lambda o: hero.folds(o, 0.012, 16, 1.8, seed=6.0), moss, decimate=0.2, subdiv=1))
    lows[-1]["smooth"] = True

    lows.append(patch(body, "PatchTunic", (0.07, -0.1, 1.12), (0.06, 0.05), 0.026, patch_m, 1.0))
    lows.append(patch(body, "PatchKnee", (-0.09, -0.06, 0.56), (0.05, 0.05), 0.03, patch_g, 2.0))
    lows.append(patch(body, "PatchBack", (-0.08, 0.1, 1.2), (0.05, 0.06), 0.026, patch_g, 3.0))

    lows.append(hero.make_part(hero.ring("Belt", 1.0, 0.185, 0.15, 0.045), None, leather, subdiv=0))
    lows.append(hero.make_part(hero.box("Buckle", (-0.05, -0.155, 1.0), (0.045, 0.012, 0.04)), None, iron, subdiv=0))
    lows.append(hero.make_part(hero.strap(body, "Strap", (0, 0, 1.22), (0.6, 0, -0.8), 0.045, 0.055), None, dark_leather, subdiv=0))
    satchel = hero.box("Satchel", (0.225, 0.0, 0.88), (0.08, 0.22, 0.17), bevel=0.02)
    lows.append(hero.make_part(satchel, lambda o: hero.folds(o, 0.004, 20, 1.0, seed=2.0), leather, subdiv=1, bone="DEF-hips"))
    flap = hero.box("Flap", (0.27, 0.0, 0.925), (0.012, 0.23, 0.1), bevel=0.004)
    lows.append(hero.make_part(flap, None, dark_leather, subdiv=0, bone="DEF-hips"))
    lows.append(hero.make_part(hero.box("SatchelBuckle", (0.278, 0.0, 0.885), (0.008, 0.035, 0.03)), None, iron, subdiv=0, bone="DEF-hips"))
    pouch = hero.box("Pouch", (-0.17, -0.09, 0.975), (0.07, 0.04, 0.08), bevel=0.015)
    lows.append(hero.make_part(pouch, lambda o: hero.folds(o, 0.003, 25, 1.0, seed=4.0), leather, subdiv=1, bone="DEF-hips"))
    roll = hero.rod("Bedroll", (-0.17, 0.19, 1.2), (0.17, 0.19, 1.2), 0.05, verts=16)
    lows.append(hero.make_part(roll, lambda o: hero.folds(o, 0.004, 25, 1.0, seed=9.0), patch_g, subdiv=1, bone="DEF-spine.003"))
    for x in (-0.1, 0.1):
        tie = hero.rod("RollTie", (x - 0.008, 0.19, 1.2), (x + 0.008, 0.19, 1.2), 0.054, verts=16)
        lows.append(hero.make_part(tie, None, rope_m, subdiv=0, bone="DEF-spine.003"))
    hero.bend_actions({"DEF-spine.002": ((1, 0, 0), 8.0), "DEF-spine.003": ((1, 0, 0), 9.0), "DEF-neck": ((1, 0, 0), -10.0), "DEF-head": ((1, 0, 0), -6.0)})
    bend_action("Death01", {"DEF-neck": ((1, 0, 0), 30.0), "DEF-head": ((1, 0, 0), 20.0)})
    visible = lambda p: abs(p.x) > 0.7 or p.z < 0.13  # noqa: E731
    finish(rig, b, lows, visible)


def finish(rig, b, lows, visible):
    if any(o.get("skirt") for o in lows):
        hero.skirt_rig(rig)
    tail_rig(rig)
    tail_sway(rig)
    hero.twist_rig(rig)
    hero.bake_twist()
    body = b["body"]
    hero.twist_weights(body, rig)
    bands = hero.armbands(body, 0.05)
    ref = hero.copy_obj(body, "BodyRef")
    ref.hide_render = True
    body.hide_render = True
    names = [o.name.split(".")[0] for o in lows]
    kinds = ["spring" if o.get("skirt") else "rigid" if o.get("bone") else "tight" for o in lows]
    outfit = hero.bake_outfit("petite_fille", lows, extra_ao=[])
    hero.skin_outfit(outfit, lows, ref, rig)
    hero.skin_outfit(bands, [], ref, rig)
    tail_weights(outfit, names, rig)
    hero.clip_report("petite_fille", rig, outfit, ref, names, kinds, visible)
    hero.assemble("PetiteFille", rig, [outfit, bands], scale=1.0 / 1.83)
    hero.export("char_petite_fille.gltf", rig)


if __name__ == "__main__" and "--head" in sys.argv:
    rig = hero.start()
    head, c = kobold_skull(rig)
    skin = scales("Scales", (0.42, 0.18, 0.1), (0.62, 0.42, 0.26))
    head.data.materials.append(skin)
    hero.smooth(head)
    parts = [head]
    hm = horn_material("Horn", (0.5, 0.36, 0.24))
    for h in horns(c):
        h.data.materials.append(hm)
        hero.smooth(h)
        parts.append(h)
    em = eye_material("Eye")
    for e in eyes(c):
        e.data.materials.append(em)
        hero.smooth(e)
        parts.append(e)
    print("head verts", len(head.data.vertices))
    preview(parts, "/tmp/work/head", target=c + Vector((0, 0, 0)), dist=0.6)

elif __name__ == "__main__":
    petite_fille()
