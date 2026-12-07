import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import hero  # noqa: E402
from hero import box, fabric, folds, legs, loft, make_part, ring, rod, shell, solidify  # noqa: E402
from mathutils import Vector  # noqa: E402
from mathutils.bvhtree import BVHTree  # noqa: E402

HEIGHT = 1.1
FOOT = 0.1
HIP = 0.93
NECK = 1.49
LEG_K = 0.62
TORSO_K = 0.85
HEAD_K = 1.3
ARM_X = 0.19
ARM_K = 0.72
CAP_BRIM = 0.13
PIVOT = Vector((0.0, 0.01, NECK))
STOCKY = {
    "DEF-spine.001": 1.18,
    "DEF-spine.002": 1.14,
    "DEF-spine.003": 1.06,
    "DEF-hips": 1.12,
    "DEF-thigh.L": 1.12,
    "DEF-thigh.R": 1.12,
    "DEF-shin.L": 1.1,
    "DEF-shin.R": 1.1,
    "DEF-upper_arm.L": 1.15,
    "DEF-upper_arm.R": 1.15,
    "DEF-forearm.L": 1.12,
    "DEF-forearm.R": 1.12,
}


def _smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3.0 - 2.0 * t)


def _z(z):
    if z <= FOOT:
        return z
    if z <= HIP:
        return FOOT + (z - FOOT) * LEG_K
    if z <= NECK:
        return _z(HIP) + (z - HIP) * TORSO_K
    return _z(NECK) + (z - NECK) * HEAD_K


def _z_inv(z):
    if z <= FOOT:
        return z
    if z <= _z(HIP):
        return FOOT + (z - FOOT) / LEG_K
    if z <= _z(NECK):
        return HIP + (z - _z(HIP)) / TORSO_K
    return NECK + (z - _z(NECK)) / HEAD_K


def _limb(x):
    return _smooth(0.17, 0.23, abs(x))


def _head_s(z, x=0.0):
    return 1.0 + (HEAD_K - 1.0) * _smooth(NECK - 0.05, NECK + 0.05, z) * (1.0 - _limb(x))


def _z_arm(z, x):
    g = _limb(x) if z > HIP else 0.0
    return (1.0 - g) * _z(z) + g * (_z(HIP) + (z - HIP) * TORSO_K)


def _arm_w(z):
    return _smooth(1.15, 1.3, z)


def warp(p):
    x, y, z = p
    w = _arm_w(z)
    ax = abs(x)
    if ax > ARM_X:
        x = math.copysign(ARM_X + (ax - ARM_X) * (1.0 - w + w * ARM_K), x)
    s = _head_s(z, p[0])
    return Vector((PIVOT.x + (x - PIVOT.x) * s, PIVOT.y + (y - PIVOT.y) * s, _z_arm(z, p[0])))


def unwarp(p):
    z = _z_inv(p.z)
    if _limb(p.x) > 0.0 and z > NECK:
        z = HIP + (p.z - _z(HIP)) / TORSO_K
    s = _head_s(z, p.x)
    x = PIVOT.x + (p.x - PIVOT.x) / s
    y = PIVOT.y + (p.y - PIVOT.y) / s
    w = _arm_w(z)
    ax = abs(x)
    if ax > ARM_X:
        x = math.copysign(ARM_X + (ax - ARM_X) / (1.0 - w + w * ARM_K), x)
    return Vector((x, y, z))


def warp_mesh(obj):
    for v in obj.data.vertices:
        v.co = warp(v.co)
    obj.data.update()


def warp_rig(rig):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    target = {b.name: (warp(b.head), warp(b.tail), b.roll) for b in rig.data.edit_bones}
    for b in rig.data.edit_bones:
        b.use_connect = False
    for b in rig.data.edit_bones:
        b.head, b.tail, b.roll = target[b.name]
    bpy.ops.object.mode_set(mode="OBJECT")
    ratio = _z(0.917) / 0.917
    for action in bpy.data.actions:
        for fc in hero._channels(action).fcurves:
            if fc.data_path in ('pose.bones["DEF-hips"].location', 'pose.bones["root"].location'):
                for kp in fc.keyframe_points:
                    kp.co[1] *= ratio
                    kp.handle_left[1] *= ratio
                    kp.handle_right[1] *= ratio


def gnome_head(body, rig):
    h = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    tip = h + Vector((0.0, -0.125, 0.035))
    for v in body.data.vertices:
        rel = v.co - tip
        d = rel.length
        if d < 0.045 and v.co.y < h.y - 0.07:
            k = math.exp(-((d / 0.028) ** 2))
            v.co += (rel.normalized() * 0.55 + Vector((0.0, -0.6, -0.35))) * 0.03 * k


def cap(rig, head_obj):
    h = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    pts = [v.co for v in head_obj.data.vertices if v.co.z > h.z + 0.05]
    cy = (max(p.y for p in pts) + min(p.y for p in pts)) / 2
    top = max(p.z for p in pts)

    def section(z):
        band = [p for p in pts if abs(p.z - z) < 0.012 and not (abs(p.x - h.x) > 0.06 and -0.03 < p.y - h.y < 0.06)]
        return max(abs(p.x) for p in band), max(abs(p.y - cy) for p in band)

    z0 = h.z + CAP_BRIM
    rx, ry = section(z0)
    rx += 0.016
    ry += 0.016
    lift = top - z0
    path = [
        (0.0, 0.0, 0.0, 1.0),
        (0.0, 0.008, 0.05, 1.07),
        (0.0, 0.025, 0.1, 1.04),
        (0.01, 0.06, lift + 0.05, 0.86),
        (0.03, 0.13, lift + 0.08, 0.6),
        (0.06, 0.2, lift + 0.04, 0.38),
        (0.08, 0.25, lift - 0.04, 0.22),
        (0.09, 0.27, lift - 0.1, 0.08),
    ]
    rings = [(x, cy + y, z0 + z, rx * k, ry * k) for x, y, z, k in path]
    c = loft("Cap", rings, seg=28, cap_top=True)
    sub = c.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    hero.apply_mods(c)
    tilt(c, z0)
    solidify(c, 0.008)
    band = loft("CapBand", [(0, cy, z0 + 0.03, rx + 0.01, ry + 0.01), (0, cy, z0 - 0.005, rx + 0.012, ry + 0.012)], seg=28)
    tilt(band, z0)
    solidify(band, 0.008)
    return c, band, (cy, z0, rx, ry)


def tilt(obj, z0, k=-0.35):
    for v in obj.data.vertices:
        v.co.z += k * max(0.0, v.co.y) * (1.0 if v.co.z < z0 + 0.06 else max(0.0, 1.0 - (v.co.z - z0 - 0.06) / 0.08))


def goggles(cy, z0, ry):
    parts = []
    for s in (-1, 1):
        at = Vector((s * 0.045, cy - ry - 0.022, z0 + 0.055))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.026, minor_radius=0.007, major_segments=16, minor_segments=6, location=at, rotation=(math.radians(70), 0.0, 0.0))
        rim = bpy.context.active_object
        rim.name = "GoggleRim"
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        lens = loft("GoggleLens", [(0, 0, 0.004, 0.023, 0.023), (0, 0, -0.006, 0.024, 0.024)], seg=20, cap_top=True)
        lens.rotation_euler = (math.radians(70), 0.0, 0.0)
        lens.location = at
        bpy.ops.object.select_all(action="DESELECT")
        lens.select_set(True)
        bpy.context.view_layer.objects.active = lens
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        parts += [("rim", rim), ("lens", lens)]
    parts.append(("rim", rod("GoggleBridge", (-0.02, cy - ry - 0.026, z0 + 0.058), (0.02, cy - ry - 0.026, z0 + 0.058), 0.005, verts=8)))
    return parts


def vial(name, base, height, radius, flask=True):
    profile = [(0.0, 0.25), (0.012, 0.75), (0.06, 1.0), (0.45, 1.0), (0.6, 0.9), (0.72, 0.42), (0.78, 0.3)]
    if flask:
        profile = [(0.0, 0.3), (0.02, 0.85), (0.15, 1.0), (0.4, 0.95), (0.55, 0.55), (0.62, 0.32), (0.78, 0.3)]
    rings = [(base.x, base.y, base.z + height * t, radius * k, radius * k) for t, k in profile]
    body = loft(name, rings, seg=10, cap_top=True)
    neck = loft(name + "Neck", [(base.x, base.y, base.z + height * 0.78, radius * 0.3, radius * 0.3), (base.x, base.y, base.z + height * 0.88, radius * 0.38, radius * 0.38)], seg=12)
    cork = rod(name + "Cork", base + Vector((0, 0, height * 0.86)), base + Vector((0, 0, height * 1.0)), radius * 0.32, radius * 0.38, verts=10)
    return body, neck, cork


JACKET = {"hem": 0.5, "rx": (0.24, 0.35), "ry": (0.2, 0.29), "joints": 3}
BANDOLIER = ((0.0, 0.0, 1.24), (0.62, 0.0, 0.78))


def bandolier_slots(body):
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    (cx, _, cz), (nx, _, nz) = BANDOLIER
    slots = []
    for i, x in enumerate((-0.1, -0.05, 0.0, 0.05, 0.1)):
        z = cz - nx * x / nz
        hit, _, _, _ = tree.ray_cast(Vector((x, -0.5, z)), Vector((0, 1, 0)))
        flask = i % 2 == 0
        radius = 0.021 if flask else 0.017
        height = 0.085 if flask else 0.075
        slots.append((Vector((x, hit.y - 0.05 - radius, z - height * 0.55)), height, radius, flask))
    return slots


def standoff(obj, body, minimum):
    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    moved = 0
    for v in obj.data.vertices:
        loc, normal, _, _ = tree.find_nearest(v.co, 0.2)
        if loc is None:
            continue
        d = (v.co - loc).dot(normal)
        if d < minimum:
            v.co += normal * (minimum - d)
            moved += 1
    obj.data.update()
    print(f"  standoff {obj.name}: {moved} vertices")
    return obj


def hull_loft(name, body, levels, offset, seg=36, half_width=0.2, cy=0.01):
    pts = [v.co.copy() for v in body.data.vertices if abs(v.co.x) < half_width]
    rings = []
    for z in levels:
        slab = [p for p in pts if abs(p.z - z) < 0.025]
        radius = [0.0] * seg
        for p in slab:
            a = math.atan2(p.y - cy, p.x) % math.tau
            k = int(a / math.tau * seg) % seg
            radius[k] = max(radius[k], math.hypot(p.x, p.y - cy))
        for _ in range(seg):
            for k in range(seg):
                if radius[k] == 0.0:
                    radius[k] = max(radius[k - 1], radius[(k + 1) % seg])
        smooth = [(radius[k - 1] + 2.0 * radius[k] + radius[(k + 1) % seg]) / 4.0 for k in range(seg)]
        rings.append([(math.cos(math.tau * (k + 0.5) / seg) * (r + offset), cy + math.sin(math.tau * (k + 0.5) / seg) * (r + offset), z) for k, r in enumerate(smooth)])
    verts = [v for ring_ in rings for v in ring_]
    faces = [(i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j) for i in range(len(rings) - 1) for j in range(seg)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    obj = hero.link(bpy.data.objects.new(name, mesh))
    sub = obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    hero.apply_mods(obj)
    return obj


def quilt(obj, step=0.045, depth=0.006):
    for v in obj.data.vertices:
        u = (v.co.x + v.co.z) / step
        w = (v.co.x - v.co.z) / step
        d = min(abs(u - round(u)), abs(w - round(w)))
        v.co -= v.normal * depth * max(0.0, 1.0 - d / 0.12)
    folds(obj, 0.004, 14, 0.6, seed=21.0)


def arm_axis(rig, side, x):
    suffix = ".L" if side > 0 else ".R"
    bones = rig.data.bones
    pts = [rig.matrix_world @ bones["DEF-upper_arm" + suffix].head_local, rig.matrix_world @ bones["DEF-forearm" + suffix].head_local, rig.matrix_world @ bones["DEF-hand" + suffix].head_local]
    for p, q in zip(pts, pts[1:]):
        if x <= q.x * side or q is pts[-1]:
            t = (x - p.x * side) / (q.x * side - p.x * side)
            return p.lerp(q, t)


def arm_tube(name, body, rig, side, x0, x1, offset, seg=24, step=0.02):
    tree = BVHTree.FromPolygons([v.co for v in body.data.vertices], [p.vertices[:] for p in body.data.polygons])
    n = max(2, round((x1 - x0) / step) + 1)
    rings = []
    for i in range(n):
        x = x0 + (x1 - x0) * i / (n - 1)
        c = arm_axis(rig, side, x)
        radius = []
        for k in range(seg):
            a = math.tau * (k + 0.5) / seg
            d = Vector((0.0, math.cos(a), math.sin(a)))
            hit = tree.ray_cast(c, d, 0.25)[0]
            radius.append((hit - c).length if hit is not None else 0.0)
        for _ in range(seg):
            for k in range(seg):
                if radius[k] == 0.0:
                    radius[k] = max(radius[k - 1], radius[(k + 1) % seg])
        smooth = [(radius[k - 1] + 2.0 * radius[k] + radius[(k + 1) % seg]) / 4.0 for k in range(seg)]
        rings.append([(x * side, c.y + math.cos(math.tau * (k + 0.5) / seg) * (r + offset), c.z + math.sin(math.tau * (k + 0.5) / seg) * (r + offset)) for k, r in enumerate(smooth)])
    verts = [v for ring_ in rings for v in ring_]
    faces = [(i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j) for i in range(len(rings) - 1) for j in range(seg)]
    if side < 0:
        faces = [tuple(reversed(f)) for f in faces]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    mesh.uv_layers.new(name="UVMap")
    return hero.link(bpy.data.objects.new(name, mesh))


def armbands(body, rig):
    band = bpy.data.materials.new("PlayerColor")
    band.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    sides = [arm_tube("Armbands", body, rig, s, 0.3, 0.36, 0.024, seg=20, step=0.03) for s in (-1, 1)]
    bpy.ops.object.select_all(action="DESELECT")
    for o in sides:
        o.select_set(True)
    bpy.context.view_layer.objects.active = sides[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    solidify(obj, 0.006)
    obj.data.materials.clear()
    obj.data.materials.append(band)
    return obj


def finish(key, title, rig, b, lows, visible, body_ratio=0.42, hair_ratio=0.65):
    if any(o.get("skirt") for o in lows):
        hero.skirt_rig(rig)
    hero.twist_rig(rig)
    hero.bake_twist()
    body = b["body"]
    hero.twist_weights(body, rig)
    bands = armbands(body, rig)
    ref = hero.copy_obj(body, "BodyRef")
    ref.hide_render = True
    hero.hide_body(body, visible)
    names = [o.name.split(".")[0] for o in lows]
    kinds = ["spring" if o.get("skirt") else "loose" if o.get("cape") else "rigid" if o.get("bone") or o.get("tail") else "tight" for o in lows]
    outfit = hero.bake_outfit(key, lows, extra_ao=[body] + b["hair"])
    hero.decimate(body, body_ratio)
    for h in b["hair"]:
        hero.decimate(h, 0.5 if h.name.startswith("Eyebrows") else hair_ratio)
    hero.skin_outfit(outfit, lows, ref, rig)
    hero.skin_outfit(bands, [], ref, rig)
    meshes = [body, b["eyes"], outfit, bands, ref] + b["hair"]
    for o in meshes:
        warp_mesh(o)
    warp_rig(rig)
    hero.clip_report(key, rig, outfit, ref, names, kinds, lambda c: visible(unwarp(c)))
    top = max(v.co.z for o in meshes for v in o.data.vertices)
    print(f"{title}: warped height {top:.3f}")
    objs = [body, b["eyes"]] + b["hair"] + [outfit, bands]
    hero.assemble(title, rig, objs, scale=HEIGHT / top)
    hero.export(f"char_{key}.gltf", rig)


def apothicaire():
    rig = hero.start()
    b = hero.base(rig, "Male", None, "Eyebrows_Regular", beard="Hair_Beard", slim=STOCKY, skin=(1.0, 0.8, 0.7), hair_rgb=(0.82, 0.8, 0.76))
    body = b["body"]
    hero.face_shape([body] + b["hair"], rig, nose=0.03, nose_width=0.008, brow=0.01, cheekbones=0.012, hollow=-0.004, jaw=0.006, chin=-0.004, skull=0.004)
    gnome_head(body, rig)
    hero.pointed_ears(body, rig, 0.075)
    vest_m = fabric("Vest", (0.62, 0.43, 0.15), "caban", tile=0.3, dirt=0.5, wear=0.2, cloth=1.0)
    shirt_m = fabric("Shirt", (0.66, 0.6, 0.48), "rough_linen", tile=0.22, dirt=0.45, cloth=1.0)
    cap_m = fabric("Cap", (0.26, 0.14, 0.15), "caban", tile=0.25, dirt=0.35, wear=0.2, cloth=1.0)
    trouser_m = fabric("Trousers", (0.3, 0.25, 0.2), "caban", tile=0.3, dirt=0.55, cloth=1.0)
    leather_m = fabric("Leather", (0.4, 0.23, 0.11), "brown_leather", tile=0.3, roughness=0.6, dirt=0.3, wear=0.3, cloth=0.5)
    dark_leather = fabric("LeatherDark", (0.17, 0.11, 0.07), "brown_leather", tile=0.3, roughness=0.55, wear=0.25, cloth=0.5)
    brass_m = fabric("Brass", (0.66, 0.46, 0.2), None, roughness=0.35, metallic=0.95, dirt=0.3, wear=0.6)
    lens_m = fabric("Lens", (0.35, 0.42, 0.4), None, roughness=0.08, metallic=0.4, dirt=0.1)
    cork_m = fabric("Cork", (0.5, 0.36, 0.22), "brown_leather", tile=0.1, roughness=0.8, dirt=0.2)
    glass_m = fabric("Glass", (0.55, 0.62, 0.6), None, roughness=0.08, metallic=0.2, dirt=0.05)
    potions = [
        fabric("PotionLueur", (0.2, 0.55, 1.0), None, roughness=0.1, dirt=0.0),
        fabric("PotionAmber", (0.95, 0.5, 0.12), None, roughness=0.1, dirt=0.0),
        fabric("PotionPoison", (0.35, 0.75, 0.2), None, roughness=0.1, dirt=0.0),
        fabric("PotionBlood", (0.7, 0.12, 0.1), None, roughness=0.1, dirt=0.0),
    ]
    lows = []

    legs(body, lows, trouser_m, dark_leather)
    for side in (-1, 1):
        sleeve = arm_tube("Sleeve", body, rig, side, 0.17, 0.6, 0.016)
        standoff(sleeve, body, 0.012)
        lows.append(make_part(sleeve, lambda o: folds(o, 0.006, 12, 1.0, seed=3.0), shirt_m, decimate=0.25))
        lows[-1]["smooth"] = True
    collar = shell(body, "Collar", lambda c: 1.41 < c.z < 1.53 and abs(c.x) < 0.16, lambda co: 0.016, cuts=(((0, 0, 1.425), (0, 0, 1)), ((0, 0, 1.51), (0, 0, -1))), smooth_iter=10)
    solidify(collar, 0.006)
    lows.append(make_part(collar, lambda o: folds(o, 0.006, 16, 1.0, seed=5.0), shirt_m, decimate=0.3))
    lows[-1]["smooth"] = True
    vest = hull_loft("Vest", body, [0.975 + i * 0.035 for i in range(15)], 0.04)
    hero.relax(vest, 6, 0.5)
    standoff(vest, body, 0.034)
    lows.append(make_part(vest, quilt, vest_m, decimate=0.25, subdiv=0))
    lows[-1]["smooth"] = True
    hero.SKIRT.update(JACKET)
    skirt = hero.draped_skirt("VestSkirt", [(0, 0.012, 0.985, 0.205, 0.165), (0, 0.02, 0.86, 0.26, 0.21), (0, 0.03, 0.68, 0.31, 0.25), (0, 0.03, 0.52, 0.33, 0.265)], 0.64, [body], seed=7.0, opening=0.15, clearance=0.045)
    lows.append(make_part(skirt, lambda o: folds(o, 0.01, 8, 0.3, seed=8.0), vest_m, decimate=0.18, subdiv=0))
    lows[-1]["skirt"] = True
    belt = shell(body, "Belt", lambda c: 0.96 < c.z < 1.05, lambda co: 0.06, cuts=(((0, 0, 0.972), (0, 0, 1)), ((0, 0, 1.028), (0, 0, -1))), smooth_iter=6)
    solidify(belt, 0.008)
    front = min(v.co.y for v in belt.data.vertices if abs(v.co.x) < 0.02)
    lows.append(make_part(belt, None, leather_m, decimate=0.4, subdiv=0))
    lows.append(make_part(box("Buckle", (0.0, front - 0.004, 1.0), (0.055, 0.012, 0.05)), None, brass_m, subdiv=0))
    for s in (-1, 1):
        cuff = shell(body, "Cuff", lambda c, s=s: 0.5 < c.x * s < 0.6 and c.z > 1.3, lambda co: 0.03, cuts=(((s * 0.5, 0, 0), (s, 0, 0)), ((s * 0.6, 0, 0), (-s, 0, 0))))
        lows.append(make_part(cuff, lambda o: folds(o, 0.003, 18, 1.0, seed=11.0), leather_m, decimate=0.6))

    tree = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    back = tree.ray_cast(Vector((0.04, 0.6, 1.16)), Vector((0, -1, 0)))[0].y + 0.075
    satchel = box("Satchel", (0.04, back + 0.035, 1.14), (0.19, 0.07, 0.16), bevel=0.02)
    lows.append(make_part(satchel, lambda o: folds(o, 0.004, 20, 1.0, seed=2.0), leather_m, subdiv=1, bone="DEF-spine.002"))
    flap = box("Flap", (0.04, back + 0.074, 1.18), (0.2, 0.012, 0.09), bevel=0.004)
    lows.append(make_part(flap, None, dark_leather, subdiv=0, bone="DEF-spine.002"))
    for x in (-0.02, 0.1):
        lows.append(make_part(box("FlapBuckle", (x, back + 0.083, 1.15), (0.025, 0.006, 0.03), bevel=0.002), None, brass_m, subdiv=0, bone="DEF-spine.002"))
    lows.append(make_part(hero.strap(body, "Bandolier", BANDOLIER[0], BANDOLIER[1], 0.05, 0.05, keep=lambda p: abs(p.x) < 0.19 and p.z > 0.9), None, dark_leather, subdiv=0))
    for i, (at, height, radius, flask) in enumerate(bandolier_slots(body)):
        glass, neck, cork = vial("Vial", at, height, radius, flask)
        for part, m in ((glass, potions[i % len(potions)]), (neck, glass_m), (cork, cork_m)):
            lows.append(make_part(part, None, m, subdiv=1, bone="DEF-spine.002"))
        loop = ring("VialLoop", at.z + height * 0.55, radius * 1.05, radius * 1.05, 0.016, cy=at.y, seg=10)
        loop.location.x = at.x
        bpy.ops.object.select_all(action="DESELECT")
        loop.select_set(True)
        bpy.context.view_layer.objects.active = loop
        bpy.ops.object.transform_apply(location=True)
        lows.append(make_part(loop, None, dark_leather, subdiv=0, bone="DEF-spine.002"))

    c, band, (cy, z0, rx, ry) = cap(rig, body)
    lows.append(make_part(c, lambda o: folds(o, 0.008, 12, 0.8, seed=13.0), cap_m, decimate=0.3, subdiv=1, bone="DEF-head"))
    lows.append(make_part(band, None, dark_leather, subdiv=1, bone="DEF-head"))
    for kind, part in goggles(cy, z0, ry):
        lows.append(make_part(part, None, brass_m if kind == "rim" else lens_m, subdiv=0, bone="DEF-head"))

    head = rig.matrix_world @ rig.data.bones["DEF-head"].head_local

    def visible(p):
        r = p - head
        under_cap = r.z > CAP_BRIM - 0.35 * max(0.0, p.y) + 0.01
        return (p.z > 1.46 and abs(p.x) < 0.12 and not under_cap) or (p.z > 1.55 and not under_cap) or abs(p.x) > 0.6

    hero.bend_actions({"DEF-neck": ((1, 0, 0), -10.0), "DEF-head": ((1, 0, 0), -10.0)})
    finish("apothicaire", "Apothicaire", rig, b, lows, visible)


if __name__ == "__main__":
    apothicaire()
