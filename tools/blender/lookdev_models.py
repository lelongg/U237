import math
import random
import sys
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")

MATERIALS = {
    "plaster": (0.62, 0.57, 0.48),
    "timber": (0.16, 0.11, 0.08),
    "stone": (0.38, 0.36, 0.34),
    "cobble": (0.30, 0.29, 0.28),
    "roof": (0.22, 0.17, 0.15),
    "window_dark": (0.03, 0.03, 0.035),
    "window_lit": (1.0, 0.62, 0.25),
    "wood": (0.33, 0.22, 0.13),
    "metal": (0.20, 0.20, 0.22),
    "cloth": (0.30, 0.26, 0.22),
    "cloth_dark": (0.12, 0.11, 0.11),
    "leather": (0.24, 0.16, 0.10),
    "skin": (0.66, 0.50, 0.42),
    "skin_pale": (0.55, 0.53, 0.50),
    "eye": (0.85, 0.87, 0.86),
    "flame": (1.0, 0.55, 0.15),
    "lueur": (0.45, 0.75, 1.0),
    "ore": (0.06, 0.07, 0.08),
}

_mats: dict = {}


def reset() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    for name, rgb in MATERIALS.items():
        mat = bpy.data.materials.new(name)
        bsdf = mat.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.85
        if name in ("window_lit", "flame", "lueur"):
            bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
            bsdf.inputs["Emission Strength"].default_value = 2.0
        if name == "metal":
            bsdf.inputs["Metallic"].default_value = 1.0
            bsdf.inputs["Roughness"].default_value = 0.5
        _mats[name] = mat


def _finish(obj, mat: str, smooth: bool = False):
    obj.data.materials.append(_mats[mat])
    if smooth:
        for poly in obj.data.polygons:
            poly.use_smooth = True
    return obj


def box(center, size, mat, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = size
    return _finish(obj, mat)


def ball(center, scale, mat, segments=10, rings=6, rot=(0.0, 0.0, 0.0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=center, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = scale
    return _finish(obj, mat, smooth=True)


def segment(p0, p1, r0, mat, r1=None, verts=8):
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    bpy.ops.mesh.primitive_cone_add(
        vertices=verts, radius1=r0, radius2=r0 if r1 is None else r1, depth=axis.length, location=(p0 + p1) / 2
    )
    obj = bpy.context.active_object
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = axis.to_track_quat("Z", "Y")
    return _finish(obj, mat, smooth=True)


def poly(name, verts, faces, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return _finish(obj, mat)


def marker(name, location):
    empty = bpy.data.objects.new(name, None)
    empty.location = location
    bpy.context.collection.objects.link(empty)


def join_all(name):
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def export(file_name):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tris = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            mesh = obj.evaluated_get(depsgraph).to_mesh()
            mesh.calc_loop_triangles()
            tris += len(mesh.loop_triangles)
            obj.evaluated_get(depsgraph).to_mesh_clear()
    print(f"{file_name}: {tris} triangles")
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / file_name), export_format="GLB", export_apply=True, use_selection=False
    )


def gable_roof(x0, x1, y0, y1, z, height, overhang=0.35):
    x0, x1, y0, y1 = x0 - overhang, x1 + overhang, y0 - 0.15, y1 + 0.15
    xm = (x0 + x1) / 2
    t = 0.12
    verts = [
        (x0, y0, z), (xm, y0, z + height), (x1, y0, z),
        (x0, y1, z), (xm, y1, z + height), (x1, y1, z),
        (x0, y0, z - t), (xm, y0, z + height - t), (x1, y0, z - t),
        (x0, y1, z - t), (xm, y1, z + height - t), (x1, y1, z - t),
    ]
    faces = [
        (0, 3, 4, 1), (1, 4, 5, 2), (6, 7, 10, 9), (7, 8, 11, 10),
        (0, 1, 7, 6), (1, 2, 8, 7), (3, 9, 10, 4), (4, 10, 11, 5), (0, 6, 9, 3), (2, 5, 11, 8),
    ]
    poly("roof", verts, faces, "roof")
    gx0, gx1 = x0 + overhang, x1 - overhang
    for yy in (y0 + 0.15, y1 - 0.15):
        poly("gable", [(gx0, yy, z), (gx1, yy, z), (xm, yy, z + height - 0.3)], [(0, 1, 2)], "plaster")


def facade_timber(face_x, sign, y0, y1, z0, z1, rng):
    x = face_x + sign * 0.04
    box((x, (y0 + y1) / 2, z0 + 0.08), (0.12, y1 - y0, 0.16), "timber")
    box((x, (y0 + y1) / 2, z1 - 0.08), (0.12, y1 - y0, 0.16), "timber")
    n = max(2, round((y1 - y0) / 1.3))
    step = (y1 - y0) / n
    for i in range(n + 1):
        box((x, y0 + i * step, (z0 + z1) / 2), (0.12, 0.16, z1 - z0), "timber")
    for i in range(n):
        ya, yb = y0 + i * step, y0 + (i + 1) * step
        if rng.random() < 0.55:
            seg = Vector((0, yb - ya, z1 - z0))
            angle = math.atan2(seg.z, seg.y) * (1 if i % 2 else -1)
            box((x, (ya + yb) / 2, (z0 + z1) / 2), (0.1, seg.length, 0.12), "timber", rot=(angle, 0, 0))
        else:
            lit = rng.random() < 0.3
            box((x + sign * 0.02, (ya + yb) / 2, (z0 + z1) / 2 + 0.1), (0.1, 0.55, 0.75), "window_lit" if lit else "window_dark")
            box((x + sign * 0.04, (ya + yb) / 2, (z0 + z1) / 2 - 0.3), (0.16, 0.75, 0.08), "timber")


def house(x_street, depth, y0, y1, floors, sign, rng, ruined=False):
    """sign = +1 when the facade faces +X (house on the left of the street)."""
    x_back = x_street - sign * depth
    jetty = 0.0
    floor_h = 3.0
    for f in range(floors):
        z0 = f * floor_h
        face = x_street + sign * jetty
        xa, xb = sorted((x_back, face))
        if ruined and f == floors - 1:
            box(((xa + xb) / 2, y0 + 0.4, z0 + 0.6), (xb - xa, 0.4, 1.2), "plaster")
            box((face - sign * 0.1, (y0 + y1) / 2, z0 + 0.7), (0.3, y1 - y0, 1.4), "plaster")
            for i in range(4):
                yy = y0 + 0.5 + i * (y1 - y0 - 1.0) / 3
                box((face - sign * 1.5, yy, z0 + 0.9), (3.6, 0.18, 0.18), "timber", rot=(0, sign * -0.25, 0))
            box((face - sign * 0.2, (y0 + y1) / 2, z0 + floor_h - 0.5), (0.18, 0.18, floor_h + 0.6), "timber", rot=(0.4, 0, 0))
            break
        mat = "stone" if f == 0 else "plaster"
        box(((xa + xb) / 2, (y0 + y1) / 2, z0 + floor_h / 2), (xb - xa, y1 - y0, floor_h), mat)
        if f == 0:
            box((face + sign * 0.03, y0 + 1.1, 1.05), (0.1, 1.0, 2.1), "wood")
            box((face + sign * 0.05, y0 + 1.1, 2.15), (0.14, 1.3, 0.16), "timber")
            wy = (y0 + y1) / 2 + 0.7
            lit = rng.random() < 0.35
            box((face + sign * 0.03, wy, 1.6), (0.1, 0.7, 0.8), "window_lit" if lit else "window_dark")
            for dz in (-0.45, 0.45):
                box((face + sign * 0.06, wy, 1.6 + dz), (0.14, 0.9, 0.1), "stone")
        else:
            facade_timber(face, sign, y0, y1, z0, z0 + floor_h, rng)
            box((x_street + sign * (jetty - 0.2), (y0 + y1) / 2, z0 + 0.1), (0.5, y1 - y0, 0.2), "timber")
        jetty += 0.45
    if not ruined:
        face = x_street + sign * (jetty - 0.45)
        xa, xb = sorted((x_back, face))
        gable_roof(xa, xb, y0, y1, floors * floor_h, 2.6 + rng.random() * 0.8)
        cx = xa + (xb - xa) * 0.3
        box((cx, y0 + 0.8, floors * floor_h + 2.2), (0.6, 0.6, 2.0), "stone")


def cobbles(x0, x1, y0, y1, rng):
    bpy.ops.mesh.primitive_grid_add(
        x_subdivisions=int(x1 - x0), y_subdivisions=int(y1 - y0), size=1.0, location=((x0 + x1) / 2, (y0 + y1) / 2, 0)
    )
    ground = bpy.context.active_object
    ground.scale = (x1 - x0, y1 - y0, 1)
    _finish(ground, "cobble")
    box((0, (y0 + y1) / 2, 0.005), (0.5, y1 - y0, 0.01), "stone")
    for _ in range(40):
        box((rng.uniform(x0, x1), rng.uniform(y0, y1), 0.0), (rng.uniform(0.3, 0.6), rng.uniform(0.2, 0.4), 0.06), "stone", rot=(0, 0, rng.uniform(0, 3.14)))


def barrel(x, y, z=0.0, lying=False):
    if lying:
        segment((x - 0.45, y, z + 0.32), (x + 0.45, y, z + 0.32), 0.32, "wood", verts=10)
    else:
        segment((x, y, z), (x, y, z + 0.9), 0.32, "wood", verts=10)
        for h in (0.15, 0.75):
            segment((x, y, z + h - 0.03), (x, y, z + h + 0.03), 0.335, "metal", verts=10)


def crate(x, y, z=0.0, s=0.7, rz=0.0):
    box((x, y, z + s / 2), (s, s, s), "wood", rot=(0, 0, rz))
    box((x, y, z + s / 2), (s + 0.04, s + 0.04, 0.08), "timber", rot=(0, 0, rz))


def lueur_chunk(x, y, z, s, rng):
    ball((x, y, z), (s, s * 0.8, s * 0.7), "ore", segments=6, rings=4, rot=(rng.random(), rng.random(), rng.random()))
    for _ in range(3):
        d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0, 1))).normalized() * s * 0.75
        segment((x, y, z), (x + d.x, y + d.y, z + d.z + s * 0.4), s * 0.22, "lueur", r1=0.0, verts=5)


def street_corner():
    reset()
    torches = build_street()
    join_all("env_street_corner")
    for i, (x, y, z) in enumerate(torches):
        sign = 1 if x < 0 else -1
        marker(f"torch_{i}", (x + sign * 0.25, y, z + 0.15))
    marker("lueur_0", (1.3, 15.0, 1.1))
    export("env_street_corner.glb")


def build_street():
    rng = random.Random(237)
    cobbles(-4, 13, -4, 26, rng)
    house(-3.2, 5, -4, 2, 3, +1, rng)
    house(-3.2, 5, 2, 7, 2, +1, rng)
    house(-3.2, 5, 7, 13, 3, +1, rng)
    house(-3.2, 5, 13, 19, 3, +1, rng)
    house(3.2, 5, -4, 2, 3, -1, rng)
    house(3.2, 5, 2, 6, 2, -1, rng)
    house(3.2, 5, 9, 14, 2, -1, rng, ruined=True)
    house(3.2, 5, 14, 19, 3, -1, rng)
    for y0, y1 in ((6, 6.4), (8.6, 9)):
        box((8.5, (y0 + y1) / 2, 2.5), (11, y1 - y0, 5), "stone")
    box((13, 7.5, 3), (0.6, 3, 6), "stone")
    box((0, 21, 5), (16, 1.6, 10), "stone")
    for x in range(-7, 9, 2):
        box((x, 21, 10.4), (1.0, 1.6, 0.8), "stone")
    segment((-4.5, 19.8, 0), (-4.5, 19.8, 13), 2.2, "stone", r1=2.0, verts=12)
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=2.6, depth=4, location=(-4.5, 19.8, 15))
    _finish(bpy.context.active_object, "roof")
    segment((0, 11, 0), (0, 11, 0.9), 0.9, "stone", verts=12)
    for dx in (-0.7, 0.7):
        box((dx, 11, 1.6), (0.12, 0.12, 1.6), "timber")
    box((0, 11, 2.45), (1.8, 0.14, 0.14), "timber")
    box((0, 11, 2.75), (2.2, 1.6, 0.08), "roof", rot=(0, 0.0, 0))
    barrel(-2.4, 4.5)
    barrel(-2.3, 5.3, lying=True)
    crate(2.4, 3.0, rz=0.3)
    crate(2.2, 3.7, 0.0, 0.5, rz=-0.2)
    crate(2.4, 3.2, 0.7, 0.5, rz=0.5)
    for i in range(5):
        box((4.2, 7.5, 0.3 + i * 0.32), (0.08, 2.6, 0.22), "wood", rot=(0.12 * (-1) ** i, 0, 0))
    for yy in (6.5, 8.5):
        box((4.3, yy, 0.9), (0.15, 0.15, 1.8), "timber")
    box((1.4, 15.0, 0.45), (1.0, 1.6, 0.5), "wood", rot=(0, 0, 0.2))
    for dy in (-0.7, 0.7):
        segment((1.0, 15.0 + dy, 0.35), (1.8, 15.0 + dy, 0.35), 0.35, "wood", verts=10)
    for i in range(4):
        lueur_chunk(1.3 + rng.uniform(-0.3, 0.3), 14.7 + i * 0.25, 0.85, 0.18, rng)
    lueur_chunk(0.6, 13.9, 0.08, 0.14, rng)
    lueur_chunk(-0.4, 13.2, 0.05, 0.1, rng)
    box((-2.7, 9.2, 4.2), (0.9, 0.06, 0.6), "wood")
    box((-2.95, 9.2, 4.6), (0.6, 0.06, 0.06), "metal")
    torches = [(-3.05, 3.0, 2.4), (3.05, 8.0, 2.4), (-3.05, 15.5, 2.4)]
    for i, (x, y, z) in enumerate(torches):
        sign = 1 if x < 0 else -1
        box((x + sign * 0.1, y, z - 0.2), (0.25, 0.06, 0.06), "metal")
        segment((x + sign * 0.25, y, z - 0.45), (x + sign * 0.25, y, z), 0.04, "wood", verts=6)
        ball((x + sign * 0.25, y, z + 0.08), (0.08, 0.08, 0.14), "flame", segments=6, rings=4)
    return torches


def survivor_hooded():
    reset()
    segment((0, 0, 0), (0, 0, 1.45), 0.42, "cloth", r1=0.2, verts=10)
    ball((0, 0, 1.42), (0.24, 0.22, 0.12), "cloth")
    ball((0, 0.02, 1.62), (0.13, 0.14, 0.15), "skin")
    segment((0, -0.04, 1.55), (0, -0.01, 1.85), 0.2, "cloth", r1=0.05, verts=10)
    ball((0, -0.02, 1.62), (0.17, 0.16, 0.2), "cloth", segments=10, rings=6)
    box((0, 0.17, 1.62), (0.18, 0.04, 0.18), "cloth_dark")
    segment((0.2, 0.0, 1.38), (0.32, 0.25, 1.05), 0.06, "cloth")
    segment((0.32, 0.25, 1.05), (0.34, 0.3, 0.98), 0.012, "metal")
    box((0.34, 0.3, 0.85), (0.14, 0.14, 0.2), "metal")
    ball((0.34, 0.3, 0.85), (0.05, 0.05, 0.07), "flame", segments=6, rings=4)
    segment((-0.2, 0.0, 1.38), (-0.25, 0.05, 0.95), 0.06, "cloth")
    box((-0.12, -0.25, 1.0), (0.3, 0.2, 0.4), "leather")
    join_all("char_survivor_hooded")
    marker("lantern", (0.34, 0.3, 0.85))
    export("char_survivor_hooded.glb")


def survivor_soldier():
    reset()
    for dx in (-0.12, 0.12):
        segment((dx, 0, 0), (dx, 0, 0.85), 0.08, "cloth_dark", r1=0.1)
        box((dx, 0.04, 0.06), (0.13, 0.26, 0.12), "leather")
    segment((0, 0, 0.75), (0, 0, 1.45), 0.2, "leather", r1=0.24, verts=10)
    ball((0, 0, 0.8), (0.27, 0.2, 0.2), "cloth")
    ball((0, 0, 1.38), (0.28, 0.17, 0.1), "metal")
    ball((0, 0.02, 1.6), (0.11, 0.12, 0.13), "skin")
    segment((0, 0, 1.68), (0, 0, 1.70), 0.32, "leather", verts=12)
    segment((0, 0, 1.68), (0, 0, 1.86), 0.13, "leather", r1=0.11, verts=10)
    box((0.12, 0.05, 1.86), (0.04, 0.02, 0.25), "cloth", rot=(0, -0.5, 0))
    segment((0.26, 0, 1.4), (0.3, 0.12, 1.0), 0.06, "leather")
    segment((-0.26, 0, 1.4), (-0.3, 0.05, 1.0), 0.06, "leather")
    segment((0.32, 0.18, 0.0), (0.32, 0.18, 2.55), 0.025, "wood", verts=6)
    poly("blade", [(0.32, 0.18, 2.3), (0.32, 0.45, 2.42), (0.32, 0.4, 2.15), (0.32, 0.18, 2.75)], [(0, 1, 2), (0, 3, 1)], "metal")
    join_all("char_survivor_soldier")
    export("char_survivor_soldier.glb")


def survivor_doctor():
    reset()
    segment((0, 0, 0), (0, 0, 1.45), 0.36, "cloth_dark", r1=0.2, verts=10)
    ball((0, 0, 1.4), (0.25, 0.18, 0.1), "cloth_dark")
    ball((0, 0, 1.58), (0.12, 0.13, 0.14), "leather")
    segment((0, 0.08, 1.56), (0, 0.42, 1.48), 0.06, "leather", r1=0.005, verts=8)
    for dx in (-0.05, 0.05):
        ball((dx, 0.11, 1.61), (0.035, 0.02, 0.035), "eye", segments=6, rings=4)
    segment((0, 0, 1.68), (0, 0, 1.70), 0.34, "cloth_dark", verts=12)
    segment((0, 0, 1.68), (0, 0, 1.9), 0.14, "cloth_dark", r1=0.12, verts=10)
    segment((0.22, 0, 1.38), (0.3, 0.2, 1.0), 0.06, "cloth_dark")
    segment((0.3, 0.25, 0.0), (0.3, 0.2, 1.15), 0.015, "wood", verts=6)
    segment((-0.22, 0, 1.38), (-0.25, 0.08, 0.98), 0.06, "cloth_dark")
    join_all("char_survivor_doctor")
    export("char_survivor_doctor.glb")


def rongeur():
    reset()
    build_rongeur()
    join_all("lookdev_rongeur")
    export("lookdev_rongeur.glb")


def build_rongeur():
    spine = [(0, -0.9, 0.95), (0, -0.4, 1.15), (0, 0.15, 1.38), (0, 0.55, 1.42)]
    for (a, b), r in zip(zip(spine, spine[1:]), (0.32, 0.36, 0.3)):
        segment(a, b, r, "skin_pale", r1=r * 0.95, verts=10)
    ball(spine[0], (0.3, 0.38, 0.3), "skin_pale")
    ball(spine[2], (0.42, 0.42, 0.35), "skin_pale")
    for i, p in enumerate(spine[1:]):
        segment((p[0], p[1], p[2] + 0.25), (p[0], p[1] - 0.15, p[2] + 0.5 - i * 0.05), 0.06, "skin_pale", r1=0.0, verts=5)
    neck = (0, 0.95, 1.35)
    segment(spine[3], neck, 0.18, "skin_pale", r1=0.13)
    head = (0, 1.1, 1.3)
    ball(head, (0.2, 0.25, 0.2), "skin_pale")
    segment(head, (0, 1.55, 1.1), 0.15, "skin_pale", r1=0.06, verts=8)
    segment((0, 1.2, 1.18), (0, 1.5, 1.04), 0.09, "skin_pale", r1=0.04, verts=8)
    for dx in (-1, 1):
        ball((dx * 0.13, 1.24, 1.37), (0.06, 0.05, 0.05), "eye", segments=6, rings=4)
        ball((dx * 0.15, 0.98, 1.47), (0.06, 0.025, 0.08), "skin_pale", segments=8, rings=4, rot=(-0.6, 0, dx * 0.4))
        for k in range(3):
            segment((dx * 0.09, 1.5 - k * 0.03, 1.07), (dx * 0.09, 1.52 - k * 0.03, 0.97), 0.012, "eye", r1=0.0, verts=4)
        shoulder = (dx * 0.33, 0.5, 1.3)
        elbow = (dx * 0.48, 0.55, 0.65)
        wrist = (dx * 0.42, 0.95, 0.12)
        segment(shoulder, elbow, 0.1, "skin_pale", r1=0.07)
        segment(elbow, wrist, 0.07, "skin_pale", r1=0.05)
        for k in (-1, 0, 1):
            segment(wrist, (wrist[0] + dx * 0.02 + k * 0.06, wrist[1] + 0.22, 0.0), 0.02, "eye", r1=0.0, verts=4)
        hip = (dx * 0.22, -0.8, 0.95)
        knee = (dx * 0.36, -0.35, 0.55)
        hock = (dx * 0.33, -0.8, 0.25)
        foot = (dx * 0.33, -0.55, 0.0)
        segment(hip, knee, 0.14, "skin_pale", r1=0.08)
        segment(knee, hock, 0.07, "skin_pale", r1=0.05)
        segment(hock, foot, 0.05, "skin_pale", r1=0.04)
    tail = [(0, -1.1, 0.9), (0, -1.6, 0.6), (0.3, -2.1, 0.25), (0.7, -2.4, 0.05), (1.1, -2.5, 0.02)]
    for i, (a, b) in enumerate(zip(tail, tail[1:])):
        segment(a, b, 0.09 - i * 0.02, "skin_pale", r1=0.07 - i * 0.02, verts=6)
    rng = random.Random(9)
    for _ in range(9):
        t = rng.random()
        p = Vector(spine[1]).lerp(Vector(spine[3]), t)
        side = rng.choice((-1, 1))
        ball((side * rng.uniform(0.2, 0.32), p.y, p.z + rng.uniform(-0.1, 0.2)), (0.03, 0.12, 0.03), "lueur", segments=6, rings=3, rot=(rng.uniform(-1, 1), 0, 0))


if __name__ == "__main__":
    street_corner()
    survivor_hooded()
    survivor_soldier()
    survivor_doctor()
    rongeur()
