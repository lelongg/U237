import math
import random
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector, noise

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = Path(ARGS[0] if ARGS else "out/rongeur")
SUBDIV = 3
rng = random.Random(23)

JOINTS = {
    "shoulder": (0.42, 0.30, 1.62),
    "elbow": (0.66, 0.30, 1.00),
    "wrist": (0.64, 0.62, 0.20),
    "hip": (0.22, -0.46, 1.04),
    "knee": (0.36, -0.06, 0.64),
    "ankle": (0.32, -0.50, 0.20),
    "heel": (0.32, -0.40, 0.06),
}
VOXEL = 0.011


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def ellipsoid(center, radii, rot=(0.0, 0.0, 0.0), segments=24, rings=14):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=1.0, location=center, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = radii
    return obj


def capsule(p0, p1, r0, r1, bulge=0.0):
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    verts, faces = [], []
    rings, seg = 10, 16
    q = axis.to_track_quat("Z", "Y")
    for i in range(rings + 1):
        t = i / rings
        r = r0 + (r1 - r0) * t + bulge * math.sin(math.pi * t)
        for j in range(seg):
            a = math.tau * j / seg
            verts.append(p0 + axis * t + q @ Vector((math.cos(a) * r, math.sin(a) * r, 0)))
    for i in range(rings):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    faces.append(tuple(reversed(range(seg))))
    faces.append(tuple(rings * seg + j for j in range(seg)))
    mesh = bpy.data.meshes.new("capsule")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    obj = bpy.data.objects.new("capsule", mesh)
    bpy.context.collection.objects.link(obj)
    ellipsoid(p0, (r0, r0, r0), segments=12, rings=8)
    ellipsoid(p1, (r1, r1, r1), segments=12, rings=8)
    return obj


def mirror(v, side):
    return (v[0] * side, v[1], v[2])


def blockout():
    ellipsoid((0, 0.02, 1.50), (0.34, 0.40, 0.34))
    ellipsoid((0, 0.16, 1.76), (0.40, 0.30, 0.20), rot=(math.radians(-15), 0, 0))
    ellipsoid((0, -0.26, 1.30), (0.25, 0.26, 0.23), rot=(math.radians(35), 0, 0))
    ellipsoid((0, -0.46, 1.12), (0.21, 0.2, 0.25), rot=(math.radians(-25), 0, 0))
    ellipsoid((0, -0.58, 1.2), (0.07, 0.1, 0.16), rot=(math.radians(-30), 0, 0))
    capsule((0, 0.34, 1.70), (0, 0.62, 1.58), 0.15, 0.12)
    ellipsoid((0, 0.68, 1.56), (0.13, 0.15, 0.12), rot=(math.radians(-15), 0, 0))
    ellipsoid((0, 0.86, 1.48), (0.08, 0.15, 0.065), rot=(math.radians(-12), 0, 0))
    ellipsoid((0, 0.79, 1.60), (0.12, 0.05, 0.035), rot=(math.radians(-20), 0, 0))
    ellipsoid((0, 0.85, 1.33), (0.065, 0.13, 0.03), rot=(math.radians(-38), 0, 0))
    for side in (-1, 1):
        j = {k: mirror(v, side) for k, v in JOINTS.items()}
        ellipsoid(mirror((0.08, 0.76, 1.50), side), (0.05, 0.06, 0.04))
        ellipsoid(mirror((0.44, 0.30, 1.64), side), (0.2, 0.22, 0.19))
        ellipsoid(mirror((0.17, 0.30, 1.46), side), (0.2, 0.12, 0.17), rot=(0, math.radians(side * 20), 0))
        ellipsoid(mirror((0.30, 0.0, 1.50), side), (0.12, 0.3, 0.2), rot=(math.radians(-20), 0, 0))
        capsule(j["shoulder"], j["elbow"], 0.15, 0.10, bulge=0.035)
        capsule(j["elbow"], j["wrist"], 0.12, 0.07, bulge=0.03)
        wx, wy, _ = j["wrist"]
        ellipsoid((wx, wy + 0.06, 0.09), (0.09, 0.11, 0.05))
        capsule(j["hip"], j["knee"], 0.14, 0.11, bulge=0.03)
        capsule(j["knee"], j["ankle"], 0.10, 0.06, bulge=0.035)
        capsule(j["ankle"], j["heel"], 0.065, 0.06)
        hx, hy, _ = j["heel"]
        ellipsoid((hx, hy + 0.1, 0.05), (0.07, 0.12, 0.04))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    body = bpy.context.active_object
    body.name = "Rongeur"
    body.data.remesh_voxel_size = VOXEL
    bpy.ops.object.voxel_remesh()
    smooth = body.modifiers.new("Smooth", "SMOOTH")
    smooth.factor = 0.8
    smooth.iterations = 12
    bpy.ops.object.modifier_apply(modifier="Smooth")
    bpy.ops.object.shade_smooth()
    return body


def fingers():
    tips = []
    for side in (-1, 1):
        for limb in ("hand", "foot"):
            if limb == "hand":
                wx, wy, _ = mirror(JOINTS["wrist"], side)
                base_y, length, r = wy + 0.12, 0.2, 0.026
                spread = (-0.085, -0.03, 0.03, 0.085)
            else:
                wx, wy, _ = mirror(JOINTS["heel"], side)
                base_y, length, r = wy + 0.18, 0.13, 0.024
                spread = (-0.06, -0.02, 0.02, 0.06)
            for dx in spread:
                k0 = Vector((wx + dx * side, base_y, 0.07))
                k1 = Vector((wx + dx * 1.5 * side, base_y + length * 0.55, 0.06))
                k2 = Vector((wx + dx * 1.9 * side, base_y + length, 0.03))
                capsule(k0, k1, r, r * 0.85)
                capsule(k1, k2, r * 0.85, r * 0.6)
                tips.append((k1, k2, limb))
    return tips


def sculpt(obj):
    mesh = obj.data
    for v in mesh.vertices:
        p = v.co.copy()
        n = v.normal.copy()
        d = 0.0
        if p.z > 1.4 and abs(p.x) < 0.09 and n.z > 0.3 and p.y < 0.45:
            d += 0.03 * max(0.0, math.cos(p.y / 0.055 * math.pi)) * (1 - abs(p.x) / 0.09)
        if 1.25 < p.z < 1.65 and 0.2 < abs(p.x) and -0.25 < p.y < 0.3 and abs(n.x) > 0.5:
            d += 0.01 * max(0.0, math.sin((p.z - 1.25) / 0.075 * math.pi))
        if p.y > 0.72 and p.z > 1.38:
            for sx in (-1, 1):
                dn = (p - Vector((sx * 0.028, 1.0, 1.475))).length
                d -= 0.02 * max(0.0, 1 - dn / 0.022)
            if n.z > 0.3 and abs(p.x) < 0.07:
                d += 0.006 * max(0.0, math.sin(p.y * 90.0))
            dn = (p - Vector((0, 0.76, 1.63))).length
            d -= 0.012 * max(0.0, 1 - dn / 0.05)
        d += 0.02 * noise.noise(p * 2.5)
        d += 0.006 * noise.noise(Vector((p.x * 30.0, p.y * 6.0, p.z * 6.0)))
        d += 0.007 * noise.noise(p * 9.0)
        d -= 0.004 * abs(noise.noise(p * 24.0))
        v.co = p + n * d


def flaps(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    candidates = [
        v
        for v in bm.verts
        if v.normal.z > 0.05
        and v.co.y < 0.5
        and ((v.co.z > 1.4 and abs(v.co.x) < 0.55) or (v.co.z > 1.15 and 0.42 < abs(v.co.x) < 0.75 and v.normal.x * v.co.x > 0))
    ]
    rng.shuffle(candidates)
    for v in candidates[:130]:
        n = v.normal.copy()
        gravity = Vector((v.co.x * 0.6, -0.7, -1.0))
        flow = (gravity - n * gravity.dot(n)).normalized()
        side = n.cross(flow).normalized()
        length = rng.uniform(0.08, 0.22)
        width = rng.uniform(0.05, 0.12)
        steps = 6
        rows = []
        curl = rng.uniform(0.008, 0.025)
        skew = rng.uniform(-0.3, 0.3)
        for i in range(steps + 1):
            t = i / steps
            taper = (1 - t) ** 0.6 * 0.85 + 0.15
            wl = width * taper * rng.uniform(0.6, 1.25)
            wr = width * taper * rng.uniform(0.6, 1.25)
            lift = 0.002 + curl * t ** 2.5
            c = v.co + flow * length * t + side * skew * length * t * t + n * lift
            rows.append((bm.verts.new(c + side * wl), bm.verts.new(c - side * wr)))
        for i in range(steps):
            f = bm.faces.new((rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0]))
            f.material_index = 1
    bm.to_mesh(obj.data)
    bm.free()
    solid = obj.modifiers.new("Solid", "SOLIDIFY")
    solid.thickness = 0.003


def cone(base, tip, radius, name, verts=8):
    base, tip = Vector(base), Vector(tip)
    axis = tip - base
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=radius, radius2=0.0, depth=axis.length, location=(base + tip) / 2)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = axis.to_track_quat("Z", "Y")
    bpy.ops.object.shade_smooth()
    return obj


def teeth():
    parts = []
    for i in range(10):
        t = i / 9
        ang = (t - 0.5) * 2.3
        x = math.sin(ang) * 0.07
        y = 0.88 + math.cos(ang) * 0.11
        z = 1.43 - (1 - math.cos(ang)) * 0.03
        fang = i in (1, 8)
        length = 0.085 if fang else rng.uniform(0.03, 0.05)
        parts.append(cone((x, y, z + 0.01), (x * 1.05, y + 0.01, z - length), 0.013 if fang else 0.008, "Tooth"))
    for i in range(9):
        t = i / 8
        ang = (t - 0.5) * 2.1
        x = math.sin(ang) * 0.055
        y = 0.86 + math.cos(ang) * 0.09
        z = 1.36 - (1 - math.cos(ang)) * 0.05 - (y - 0.86) * 0.7
        fang = i in (1, 7)
        length = 0.07 if fang else rng.uniform(0.025, 0.04)
        parts.append(cone((x, y, z - 0.01), (x * 1.05, y + 0.012, z + length), 0.012 if fang else 0.007, "Tooth"))
    return parts


def eyes():
    parts = []
    for side in (-1, 1):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.024, location=(side * 0.07, 0.80, 1.565))
        obj = bpy.context.active_object
        obj.name = "Eye"
        bpy.ops.object.shade_smooth()
        parts.append(obj)
    return parts


def ears():
    parts = []
    for side in (-1, 1):
        parts.append(cone((side * 0.1, 0.66, 1.64), (side * 0.19, 0.56, 1.72), 0.045, "Ear", verts=8))
    return parts


def claws(tips):
    parts = []
    for knuckle, tip, limb in tips:
        d = (tip - knuckle).normalized()
        length = 0.1 if limb == "hand" else 0.065
        end = tip + d * length + Vector((0, 0, -0.035))
        parts.append(cone(tip, end, 0.018, "Claw", verts=8))
    return parts


def material(name, base, roughness, sss=0.0, emission=0.0, voronoi_bump=0.0):
    mat = bpy.data.materials.new(name)
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    if isinstance(base, tuple):
        bsdf.inputs["Base Color"].default_value = (*base, 1.0)
    if sss:
        bsdf.inputs["Subsurface Weight"].default_value = sss
        bsdf.inputs["Subsurface Radius"].default_value = (0.25, 0.12, 0.1)
        bsdf.inputs["Subsurface Scale"].default_value = 0.02
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*base, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return mat, tree, bsdf


def skin_material(name="RongeurSkin", light=1.0):
    mat, tree, bsdf = material(name, None, 0.6, sss=0.12)
    nodes, links = tree.nodes, tree.links
    coord = nodes.new("ShaderNodeTexCoord")
    mottle = nodes.new("ShaderNodeTexNoise")
    mottle.inputs["Scale"].default_value = 4.0
    mottle.inputs["Detail"].default_value = 8.0
    mottle.inputs["Roughness"].default_value = 0.6
    links.new(coord.outputs["Object"], mottle.inputs["Vector"])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[0].color = (0.10 * light, 0.085 * light, 0.08 * light, 1)
    ramp.color_ramp.elements[1].position = 0.75
    ramp.color_ramp.elements[1].color = (0.30 * light, 0.27 * light, 0.24 * light, 1)
    mauve = ramp.color_ramp.elements.new(0.5)
    mauve.color = (0.20 * light, 0.14 * light, 0.15 * light, 1)
    links.new(mottle.outputs["Fac"], ramp.inputs["Fac"])
    ao = nodes.new("ShaderNodeAmbientOcclusion")
    ao.inputs["Distance"].default_value = 0.08
    links.new(ramp.outputs["Color"], ao.inputs["Color"])
    cavity = nodes.new("ShaderNodeMix")
    cavity.data_type = "RGBA"
    cavity.blend_type = "MULTIPLY"
    links.new(ramp.outputs["Color"], cavity.inputs[6])
    cavity.inputs[7].default_value = (0.35, 0.3, 0.3, 1)
    inv = nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    links.new(ao.outputs["AO"], inv.inputs[1])
    links.new(inv.outputs["Value"], cavity.inputs[0])
    links.new(cavity.outputs[2], bsdf.inputs["Base Color"])
    wrinkle = nodes.new("ShaderNodeTexNoise")
    wrinkle.inputs["Scale"].default_value = 18.0
    wrinkle.inputs["Detail"].default_value = 10.0
    wrinkle.inputs["Distortion"].default_value = 1.5
    links.new(coord.outputs["Object"], wrinkle.inputs["Vector"])
    pores = nodes.new("ShaderNodeTexVoronoi")
    pores.inputs["Scale"].default_value = 160.0
    links.new(coord.outputs["Object"], pores.inputs["Vector"])
    height = nodes.new("ShaderNodeMath")
    height.operation = "MULTIPLY_ADD"
    links.new(pores.outputs["Distance"], height.inputs[0])
    height.inputs[1].default_value = 0.3
    links.new(wrinkle.outputs["Fac"], height.inputs[2])
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.8
    bump.inputs["Distance"].default_value = 0.003
    links.new(height.outputs["Value"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def build():
    reset()
    blockout()
    body = bpy.context.active_object
    tips = fingers()
    finger_objs = [o for o in bpy.context.scene.objects if o.type == "MESH" and o != body]
    bpy.ops.object.select_all(action="DESELECT")
    for o in finger_objs:
        o.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    bpy.ops.object.voxel_remesh()
    smooth = body.modifiers.new("Smooth", "SMOOTH")
    smooth.factor = 0.6
    smooth.iterations = 4
    bpy.ops.object.modifier_apply(modifier="Smooth")
    sculpt(body)
    flaps(body)
    skin = skin_material()
    parts = [body] + ears()
    for p in parts:
        p.data.materials.append(skin)
    peel = skin_material("RongeurPeel", 1.35)
    body.data.materials.append(peel)
    bone, _, _ = material("Bone", (0.55, 0.48, 0.36), 0.35)
    for p in teeth() + claws(tips):
        p.data.materials.append(bone)
    eye, _, _ = material("Eye", (0.85, 0.88, 0.86), 0.15, emission=0.6)
    for p in eyes():
        p.data.materials.append(eye)
    mouth, _, _ = material("Mouth", (0.10, 0.025, 0.03), 0.5)
    cavity = ellipsoid((0, 0.84, 1.40), (0.06, 0.1, 0.045))
    cavity.data.materials.append(mouth)
    print("faces", len(body.data.polygons))
    return body


def stage():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = int(ARGS[2]) if len(ARGS) > 2 else 48
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 960
    scene.render.resolution_y = 960
    scene.render.resolution_percentage = int(ARGS[3]) if len(ARGS) > 3 else 100
    scene.view_settings.exposure = -1.4
    world = bpy.data.worlds.new("World")
    scene.world = world
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.05, 0.055, 1)
    bpy.ops.mesh.primitive_plane_add(size=20)
    floor = bpy.context.active_object
    fm, _, _ = material("Floor", (0.08, 0.08, 0.085), 0.9)
    floor.data.materials.append(fm)
    for loc, energy, size in (((3, 3, 4), 300, 2.0), ((-3, 1, 3), 90, 3.0), ((0, -3.5, 3.2), 600, 1.0), ((0, 0.3, 5), 150, 2.5)):
        bpy.ops.object.light_add(type="AREA", location=loc)
        light = bpy.context.active_object
        light.data.energy = energy
        light.data.size = size
        light.rotation_euler = (Vector((0, 0, 1.1)) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    bpy.ops.object.camera_add()
    cam = bpy.context.active_object
    cam.data.lens = 60
    scene.camera = cam
    return cam


def shoot(cam, name, angle_deg, dist=5.2, height=1.4, target=(0, 0.25, 1.0)):
    a = math.radians(angle_deg)
    t = Vector(target)
    cam.location = t + Vector((math.sin(a) * dist, math.cos(a) * dist, height - t.z + 0.4))
    cam.rotation_euler = (t - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = str(OUT / f"{name}.png")
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    cache = OUT / "rongeur_high.blend"
    if cache.exists():
        bpy.ops.wm.open_mainfile(filepath=str(cache))
    else:
        build()
        bpy.ops.wm.save_as_mainfile(filepath=str(cache))
    cam = stage()
    shots = ARGS[1].split(",") if len(ARGS) > 1 else ["front34"]
    angles = {"front": 0, "front34": 35, "side": 90, "back": 180}
    for s in shots:
        shoot(cam, s, angles[s])
