import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import kit  # noqa: E402
from mathutils import Vector, noise  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = Path(ARGS[0] if ARGS else "game/assets")
ONLY = ARGS[1].split(",") if len(ARGS) > 1 else None
LIBRARY = Path(__file__).resolve().parent / "third_party" / "quaternius_ual" / "AnimationLibrary_Godot_Standard.glb"
KEEP_ACTIONS = [
    "Idle_Loop",
    "Walk_Loop",
    "Jog_Fwd_Loop",
    "Sprint_Loop",
    "Death01",
    "Interact",
    "Crouch_Idle_Loop",
    "Crouch_Fwd_Loop",
    "Idle_Torch_Loop",
]
BUDGET = 15000



def linear(rgb):
    return tuple(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in rgb)


def material(name, rgb, texture=None, tile=1.0, roughness=0.9, metallic=0.0, emission=0.0):
    mat = bpy.data.materials.new(name)
    rgb = linear(rgb)
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if texture:
        diff = tree.nodes.new("ShaderNodeTexImage")
        diff.image = kit._image(kit.TEXTURES / f"{texture}_diff.jpg")
        tree.links.new(diff.outputs["Color"], bsdf.inputs["Base Color"])
        nor = tree.nodes.new("ShaderNodeTexImage")
        nor.image = kit._image(kit.TEXTURES / f"{texture}_nor.jpg", non_color=True)
        nmap = tree.nodes.new("ShaderNodeNormalMap")
        tree.links.new(nor.outputs["Color"], nmap.inputs["Color"])
        tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
        kit._tints[name] = rgb
    else:
        bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        kit._tints[name] = (1.0, 1.0, 1.0)
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    kit._tiles[name] = tile
    return mat


def load_library():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit.materials()
    bpy.ops.import_scene.gltf(filepath=str(LIBRARY))
    for obj in list(bpy.data.objects):
        if obj.type == "MESH" and obj.name != "Mannequin":
            bpy.data.objects.remove(obj)
    for act in list(bpy.data.actions):
        if act.name not in KEEP_ACTIONS:
            bpy.data.actions.remove(act)
    rig = bpy.data.objects["Rig"]
    rig.animation_data.action = None
    bpy.context.scene.frame_set(0)
    return rig, bpy.data.objects["Mannequin"]


def link(obj):
    if obj.name not in bpy.context.collection.objects:
        bpy.context.collection.objects.link(obj)
    return obj


def mesh_obj(name, verts, faces, mat):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.validate()
    obj = link(bpy.data.objects.new(name, mesh))
    obj.data.materials.append(mat)
    return obj


def shell(source, name, keep, offset, mat, thickness=0.012, noise_amp=0.0):
    obj = source.copy()
    obj.data = source.data.copy()
    obj.name = name
    obj.modifiers.clear()
    obj.parent = None
    obj.vertex_groups.clear()
    link(obj)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = [f for f in bm.faces if not keep(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.normal_update()
    for v in bm.verts:
        n = noise.noise(v.co * 6.0) * noise_amp
        v.co += v.normal * (offset(v.co) + n)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    obj.modifiers.new("Decimate", "DECIMATE").ratio = 0.35
    if thickness:
        mod = obj.modifiers.new("Solid", "SOLIDIFY")
        mod.thickness = thickness
        mod.offset = 1.0
    return obj


def tube(name, rings, mat, seg=20, jag=0.0, cap_top=False):
    verts, faces = [], []
    for i, (cx, cy, z, rx, ry) in enumerate(rings):
        last = i == len(rings) - 1
        for j in range(seg):
            a = math.tau * j / seg
            zz = z
            if last and jag:
                zz += jag * (0.5 + 0.5 * math.sin(a * 7.0 + 1.3)) * (0.6 + 0.8 * abs(noise.noise(Vector((a, z, 0.3)) * 2.0)))
            verts.append((cx + math.cos(a) * rx, cy + math.sin(a) * ry, zz))
    for i in range(len(rings) - 1):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    if cap_top:
        faces.append(tuple(reversed(range(seg))))
    obj = mesh_obj(name, verts, faces, mat)
    mod = obj.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = 0.01
    return obj


def sheet(name, top, bottom, width_top, width_bottom, depth_curve, mat, nx=10, ny=8, jag=0.08, y0=0.12):
    verts, faces = [], []
    for j in range(ny + 1):
        t = j / ny
        z = top + (bottom - top) * t
        w = width_top + (width_bottom - width_top) * t
        for i in range(nx + 1):
            u = i / nx * 2 - 1
            x = u * w
            y = y0 + depth_curve * (1 - u * u) + 0.06 * t
            zz = z
            if j == ny:
                zz += jag * abs(noise.noise(Vector((u * 3.0, 0.5, 0.2)))) * 2.0 + jag * 0.5 * (i % 2)
            verts.append((x, y, zz))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    obj = mesh_obj(name, verts, faces, mat)
    mod = obj.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = 0.01
    return obj


def ellipsoid(name, center, radii, mat, seg=16, rings=10, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1.0, location=center, rotation=rot)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = radii
    obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = True
    return obj


def cone(name, p0, p1, r0, r1, mat, verts=8):
    obj = kit.segment(p0, p1, r0, "lueur", r1=r1, verts=verts)
    obj.name = name
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


def hood(name, center, radius, mat, depth=1.0, tip=0.0):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=radius, location=center)
    obj = bpy.context.active_object
    obj.name = name
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.y < -radius * 0.35 and c.z > -radius * 0.75 * depth:
            drop.append(f)
        elif c.z < -radius * 0.55 and c.y > -radius * 0.2:
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    for v in bm.verts:
        if tip and v.co.z > radius * 0.5 and v.co.y > 0:
            v.co.y += tip * (v.co.z / radius)
            v.co.z += tip * 0.5 * (v.co.z / radius)
        v.co += Vector((noise.noise(v.co * 20.0), noise.noise(v.co * 21.0), 0)) * 0.006
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.materials.append(mat)
    for p in obj.data.polygons:
        p.use_smooth = True
    mod = obj.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = 0.012
    return obj


def hand_point(rig, side):
    bone = rig.data.bones[f"DEF-hand.{side}"]
    return rig.matrix_world @ bone.head_local, rig.matrix_world @ bone.tail_local


def head_point(rig):
    bone = rig.data.bones["DEF-head"]
    return rig.matrix_world @ bone.head_local


def strip_mannequin_head(body):
    bm = bmesh.new()
    bm.from_mesh(body.data)
    drop = [f for f in bm.faces if f.calc_center_median().z > 1.53 and abs(f.calc_center_median().x) < 0.16]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(body.data)
    bm.free()


def base_body(mannequin, skin_mat, bulk=0.0):
    body = mannequin.copy()
    body.data = mannequin.data.copy()
    body.name = "Body"
    body.modifiers.clear()
    body.parent = None
    body.vertex_groups.clear()
    link(body)
    strip_mannequin_head(body)
    if bulk:
        for v in body.data.vertices:
            if 0.6 < v.co.z < 1.55 and abs(v.co.x) < 0.3:
                v.co += v.normal * bulk
    body.data.materials.clear()
    body.data.materials.append(skin_mat)
    dec = body.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = 0.3
    return body


def human_head(rig, skin, hair=None, ears="round", nose=1.0, jaw=1.0, beard=None):
    h = head_point(rig)
    c = h + Vector((0, -0.01, 0.1))
    parts = [ellipsoid("Skull", c, (0.085, 0.1, 0.115), skin)]
    parts.append(ellipsoid("Jaw", c + Vector((0, -0.03, -0.06)), (0.07 * jaw, 0.075, 0.06), skin))
    parts.append(cone("Nose", c + Vector((0, -0.09, 0.0)), c + Vector((0, -0.09 - 0.035 * nose, -0.035)), 0.018, 0.012, skin))
    parts.append(ellipsoid("Brow", c + Vector((0, -0.075, 0.035)), (0.07, 0.025, 0.018), skin))
    for s in (-1, 1):
        if ears == "pointed":
            parts.append(cone("Ear", c + Vector((s * 0.08, 0.0, 0.0)), c + Vector((s * 0.13, 0.03, 0.07)), 0.025, 0.003, skin))
        else:
            parts.append(ellipsoid("Ear", c + Vector((s * 0.085, 0.0, 0.0)), (0.012, 0.025, 0.035), skin))
        parts.append(ellipsoid("Eye", c + Vector((s * 0.035, -0.085, 0.015)), (0.012, 0.008, 0.008), EYE))
    if hair:
        parts.append(ellipsoid("Hair", c + Vector((0, 0.012, 0.03)), (0.092, 0.105, 0.105), hair))
        parts.append(cone("Tail", c + Vector((0, 0.09, 0.06)), c + Vector((0, 0.16, -0.12)), 0.03, 0.01, hair))
    if beard:
        parts.append(ellipsoid("Beard", c + Vector((0, -0.05, -0.075)), (0.065, 0.05, 0.05), beard))
    return parts


def goblin_head(rig, skin):
    h = head_point(rig)
    c = h + Vector((0, -0.03, 0.08))
    parts = [ellipsoid("Skull", c, (0.075, 0.09, 0.09), skin)]
    parts.append(cone("Nose", c + Vector((0, -0.08, 0.0)), c + Vector((0, -0.2, -0.06)), 0.03, 0.006, skin))
    parts.append(ellipsoid("Jaw", c + Vector((0, -0.05, -0.05)), (0.055, 0.06, 0.04), skin))
    for s in (-1, 1):
        parts.append(cone("Ear", c + Vector((s * 0.06, 0.0, 0.01)), c + Vector((s * 0.26, 0.05, 0.05)), 0.04, 0.004, skin))
        parts.append(ellipsoid("Eye", c + Vector((s * 0.032, -0.075, 0.02)), (0.014, 0.01, 0.01), EYE))
    return parts


def kobold_head(rig, skin, horn):
    h = head_point(rig)
    c = h + Vector((0, -0.02, 0.09))
    parts = [ellipsoid("Skull", c, (0.075, 0.09, 0.08), skin)]
    parts.append(ellipsoid("Snout", c + Vector((0, -0.12, -0.03)), (0.045, 0.1, 0.04), skin))
    for s in (-1, 1):
        parts.append(cone("Horn", c + Vector((s * 0.04, 0.04, 0.05)), c + Vector((s * 0.07, 0.2, 0.1)), 0.02, 0.002, horn))
        parts.append(cone("Frill", c + Vector((s * 0.06, 0.02, 0.0)), c + Vector((s * 0.12, 0.12, 0.03)), 0.018, 0.002, horn))
        parts.append(ellipsoid("Eye", c + Vector((s * 0.05, -0.05, 0.03)), (0.016, 0.012, 0.012), EYE_YELLOW))
    return parts


def staff_lantern(p0, p1, wood, brass, glow):
    p0, p1 = Vector(p0), Vector(p1)
    axis = (p1 - p0).normalized()
    parts = [kit.segment(p0, p1, 0.018, "timber", r1=0.014, verts=6)]
    parts[0].data.materials.clear()
    parts[0].data.materials.append(wood)
    top = p1 + axis * 0.1
    parts.append(ellipsoid("Orb", top, (0.05, 0.05, 0.05), glow, seg=10, rings=6))
    tilt = axis.to_track_quat("Z", "Y")
    for a in range(4):
        ring = tube("Cage", [(0, 0, 0.07, 0.008, 0.008), (0, 0, -0.07, 0.008, 0.008)], brass, seg=6)
        ring.rotation_mode = "QUATERNION"
        ring.rotation_quaternion = tilt @ Vector((0, 0, 1)).rotation_difference(Vector((math.cos(a * math.pi / 4), math.sin(a * math.pi / 4), 0)))
        ring.location = top
        parts.append(ring)
    parts.append(ellipsoid("Finial", top + axis * 0.09, (0.015, 0.015, 0.02), brass, seg=8, rings=5))
    return parts


def pose_delta(rig, bone, action="Idle_Loop", frame=0):
    rig.animation_data.action = bpy.data.actions[action]
    bpy.context.scene.frame_set(frame)
    posed = rig.matrix_world @ rig.pose.bones[bone].matrix
    rest = rig.matrix_world @ rig.data.bones[bone].matrix_local
    rig.animation_data.action = None
    bpy.context.scene.frame_set(0)
    for pb in rig.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.rotation_euler = (0, 0, 0)
        pb.scale = (1, 1, 1)
    bpy.context.view_layer.update()
    return posed, rest @ posed.inverted()


def crossbow(rig, side, wood, iron):
    posed, back = pose_delta(rig, f"DEF-hand.{side}")
    hand = posed.translation
    fwd = Vector((0, -1, -0.35)).normalized()
    base = hand + Vector((0, 0, -0.04))
    parts = [kit.segment(base - fwd * 0.12, base + fwd * 0.55, 0.025, "timber", verts=6)]
    parts[0].data.materials.clear()
    parts[0].data.materials.append(wood)
    bow_c = base + fwd * 0.5
    for s in (-1, 1):
        arm = kit.segment(bow_c, bow_c + Vector((s * 0.3, 0.08, 0)), 0.014, "iron", r1=0.008, verts=5)
        arm.data.materials.clear()
        arm.data.materials.append(iron)
        parts.append(arm)
    parts.append(kit.segment(bow_c + Vector((-0.3, 0.08, 0)), bow_c + Vector((0.3, 0.08, 0)), 0.003, "iron", verts=4))
    parts[-1].data.materials.clear()
    parts[-1].data.materials.append(iron)
    for p in parts:
        p.matrix_world = back @ p.matrix_world
    return parts


def bell(center, brass, size=0.08):
    rings = [
        (center.x, center.y, center.z + size * 0.9, size * 0.2, size * 0.2),
        (center.x, center.y, center.z + size * 0.6, size * 0.5, size * 0.5),
        (center.x, center.y, center.z, size * 0.6, size * 0.6),
        (center.x, center.y, center.z - size * 0.3, size * 0.95, size * 0.95),
    ]
    return [tube("Bell", rings, brass, seg=12, cap_top=True)]


def satchel(center, leather):
    box = kit.box(center, (0.14, 0.06, 0.12), "wood", bevel=0.01)
    box.data.materials.clear()
    box.data.materials.append(leather)
    return [box]


def tatter(obj, below, amount=0.5, seed=1.0):
    for mod in list(obj.modifiers):
        if mod.type == "SOLIDIFY":
            obj.modifiers.remove(mod)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    mw = obj.matrix_world
    drop = []
    for f in bm.faces:
        c = mw @ f.calc_center_median()
        if c.z < below:
            depth = (below - c.z) / 0.25
            if noise.noise(c * 9.0 + Vector((seed, 0, 0))) * 0.5 + 0.5 < amount * min(1.0, depth):
                drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    mod = obj.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = 0.01


def pin(objs, bone):
    for o in objs:
        o["bone"] = bone
    return objs


def finalize(name, rig, mannequin, parts, scale=1.0):
    band = material("PlayerColor", (1.0, 1.0, 1.0), roughness=0.8)
    parts.append(shell(mannequin, "Armbands", lambda c: 0.3 < abs(c.x) < 0.4 and c.z > 1.3, lambda co: 0.05, band, thickness=0.006))
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for p in parts:
        if not p.get("uv_done"):
            kit.box_uv(p)
        if p.get("bone"):
            p.vertex_groups.new(name="PIN_" + p["bone"]).add(range(len(p.data.vertices)), 1.0, "REPLACE")
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    kit.grime(obj, ground_dark=0.35, noise=0.12, height=0.4)
    pins = [g for g in obj.vertex_groups if g.name.startswith("PIN_")]
    pinned = {}
    for g in pins:
        pinned[g.name[4:]] = [v.index for v in obj.data.vertices if any(e.group == g.index for e in v.groups)]
    for g in pins:
        obj.vertex_groups.remove(g)
    for vg in mannequin.vertex_groups:
        obj.vertex_groups.new(name=vg.name)
    transfer = obj.modifiers.new("Weights", "DATA_TRANSFER")
    transfer.object = mannequin
    transfer.use_vert_data = True
    transfer.data_types_verts = {"VGROUP_WEIGHTS"}
    transfer.vert_mapping = "POLYINTERP_NEAREST"
    bpy.ops.object.datalayout_transfer(modifier="Weights")
    bpy.ops.object.modifier_apply(modifier="Weights")
    for bone, ids in pinned.items():
        for g in obj.vertex_groups:
            g.remove(ids)
        obj.vertex_groups[bone].add(ids, 1.0, "REPLACE")
    obj.parent = rig
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    obj.data.calc_loop_triangles()
    tris = len(obj.data.loop_triangles)
    flag = "" if tris <= BUDGET else f" OVER BUDGET {BUDGET}"
    print(f"{name}: {tris} triangles{flag}")
    rig.scale = (scale, scale, scale)
    return obj


def export(file_name, rig):
    mannequin = bpy.data.objects.get("Mannequin")
    if mannequin:
        bpy.data.objects.remove(mannequin)
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.data.objects:
        if o.type in ("MESH", "ARMATURE"):
            o.select_set(True)
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / file_name),
        export_format="GLTF_SEPARATE",
        export_texture_dir="textures",
        use_selection=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
    )


def common_mats():
    global EYE, EYE_YELLOW
    EYE = material("Eye", (0.05, 0.04, 0.035), roughness=0.3)
    EYE_YELLOW = material("EyeYellow", (0.85, 0.6, 0.1), roughness=0.3, emission=0.3)


def voyante():
    rig, man = load_library()
    common_mats()
    skin = material("SkinGoblin", (0.36, 0.38, 0.2), roughness=0.7)
    robe = material("RobeVoyante", (0.62, 0.5, 0.36), "linen_grey", 0.5)
    plum = material("CapeVoyante", (0.55, 0.26, 0.45), "wool_grey", 0.6)
    wood = material("StaffWood", (0.75, 0.62, 0.5), "rough_wood", 1.0)
    brass = material("Brass", (0.55, 0.38, 0.15), roughness=0.4, metallic=0.9)
    glow = material("OrbGlow", (1.0, 0.6, 0.25), emission=3.0)
    lueur = material("Amulet", (0.4, 0.7, 1.0), emission=2.0)
    parts = [base_body(man, skin)]
    parts.append(shell(man, "Robe", lambda c: 0.75 < c.z < 1.52 and abs(c.x) < 0.24, lambda co: 0.03, robe, noise_amp=0.01))
    parts.append(shell(man, "Sleeves", lambda c: 1.3 < c.z < 1.6 and 0.2 < abs(c.x) < 0.6, lambda co: 0.035, robe, noise_amp=0.01))
    skirt = tube("Skirt", [(0, 0.0, 1.0, 0.2, 0.15), (0, 0.0, 0.6, 0.27, 0.22), (0, 0.0, 0.18, 0.32, 0.26)], robe, jag=0.12)
    tatter(skirt, 0.45, 0.45)
    parts.append(skirt)
    cape = sheet("Cape", 1.5, 0.3, 0.26, 0.42, 0.1, plum, jag=0.12)
    tatter(cape, 0.6, 0.5, seed=3.0)
    parts.append(cape)
    parts.append(tube("Mantle", [(0, 0.02, 1.53, 0.12, 0.1), (0, 0.02, 1.4, 0.3, 0.2), (0, 0.02, 1.22, 0.36, 0.24)], plum, jag=0.08))
    parts += goblin_head(rig, skin)
    h = head_point(rig)
    parts.append(hood("Hood", h + Vector((0, 0.0, 0.1)), 0.13, plum, tip=0.06))
    parts.append(ellipsoid("Amulet", Vector((0, -0.17, 1.32)), (0.018, 0.008, 0.03), lueur, seg=6, rings=4))
    parts += bell(Vector((0.09, -0.15, 1.05)), brass, 0.03)
    parts += satchel(Vector((-0.24, -0.02, 0.92)), material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7))
    parts += pin(staff_lantern((-0.28, 0.25, 0.55), (0.3, 0.25, 1.85), wood, brass, glow), "DEF-spine.003")
    finalize("Voyante", rig, man, parts, scale=1.2 / 1.83)
    export("char_voyante.gltf", rig)


def chasseur():
    rig, man = load_library()
    common_mats()
    skin = material("SkinHalfElf", (0.62, 0.46, 0.36), roughness=0.6)
    hair = material("HairDark", (0.05, 0.04, 0.035), roughness=0.6)
    coat = material("CoatChasseur", (0.36, 0.45, 0.28), "wool_grey", 0.6)
    scarf = material("ScarfChasseur", (0.7, 0.22, 0.14), "linen_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    trousers = material("Trousers", (0.3, 0.27, 0.24), "wool_grey", 0.5)
    wood = material("BowWood", (0.7, 0.55, 0.42), "rough_wood", 1.0)
    iron = material("Iron", (0.3, 0.28, 0.26), "rusty_metal_02", 0.8, roughness=0.5, metallic=0.7)
    parts = [base_body(man, skin)]
    parts.append(shell(man, "Trousers", lambda c: 0.25 < c.z < 0.98, lambda co: 0.012, trousers))
    parts.append(shell(man, "Boots", lambda c: c.z < 0.4, lambda co: 0.02, leather))
    parts.append(shell(man, "Jerkin", lambda c: 0.85 < c.z < 1.52 and abs(c.x) < 0.22, lambda co: 0.025, leather))
    parts.append(shell(man, "Sleeves", lambda c: 1.3 < c.z < 1.6 and 0.18 < abs(c.x) < 0.62, lambda co: 0.022, coat))
    coat_skirt = tube("CoatSkirt", [(0, 0.01, 1.0, 0.19, 0.14), (0, 0.02, 0.7, 0.24, 0.19), (0, 0.03, 0.42, 0.27, 0.22)], coat, jag=0.1)
    tatter(coat_skirt, 0.6, 0.45, seed=5.0)
    parts.append(coat_skirt)
    parts.append(tube("Shawl", [(0, 0.02, 1.55, 0.1, 0.09), (0, 0.02, 1.44, 0.26, 0.18), (0, 0.03, 1.28, 0.33, 0.22)], scarf, jag=0.08))
    parts += human_head(rig, skin, hair=hair, ears="pointed", nose=1.1, beard=None)
    quiver = tube("Quiver", [(0.08, 0.16, 1.5, 0.05, 0.05), (0.14, 0.17, 1.0, 0.045, 0.045)], leather, seg=8, cap_top=True)
    parts.append(quiver)
    parts += pin(crossbow(rig, "R", wood, iron), "DEF-hand.R")
    finalize("Chasseur", rig, man, parts, scale=1.8 / 1.83)
    export("char_chasseur.gltf", rig)


def sonneur():
    rig, man = load_library()
    common_mats()
    skin = material("SkinHuman", (0.6, 0.47, 0.4), roughness=0.6)
    stubble = material("Stubble", (0.22, 0.2, 0.18), roughness=0.9)
    cloak = material("CloakSonneur", (0.42, 0.32, 0.6), "wool_grey", 0.6)
    tunic = material("TunicSonneur", (0.55, 0.47, 0.38), "linen_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    brass = material("Brass", (0.55, 0.38, 0.15), roughness=0.4, metallic=0.9)
    rope = material("Rope", (0.45, 0.36, 0.22), roughness=0.95)
    parts = [base_body(man, skin)]
    parts.append(shell(man, "Trousers", lambda c: 0.25 < c.z < 0.98, lambda co: 0.014, tunic))
    parts.append(shell(man, "Boots", lambda c: c.z < 0.35, lambda co: 0.022, leather))

    def hump(co):
        return 0.03 + 0.07 * max(0.0, 1 - (Vector((co.x * 1.3, (co.y - 0.1) * 2.0, co.z - 1.38)).length / 0.2)) if co.y > 0 else 0.03

    parts.append(shell(man, "Tunic", lambda c: 0.75 < c.z < 1.52 and abs(c.x) < 0.24, hump, tunic, noise_amp=0.01))
    parts.append(shell(man, "Sleeves", lambda c: 1.3 < c.z < 1.6 and 0.18 < abs(c.x) < 0.64, lambda co: 0.03, tunic))
    cloak_s = sheet("Cloak", 1.52, 0.3, 0.3, 0.45, 0.16, cloak, jag=0.12, y0=0.18)
    tatter(cloak_s, 0.6, 0.5, seed=7.0)
    parts.append(cloak_s)
    parts.append(tube("Capelet", [(0, 0.04, 1.53, 0.12, 0.11), (0, 0.06, 1.38, 0.32, 0.24), (0, 0.06, 1.18, 0.38, 0.27)], cloak, jag=0.1))
    parts += human_head(rig, skin, hair=None, ears="round", nose=1.3, jaw=1.1, beard=stubble)
    h = head_point(rig)
    parts.append(hood("Hood", h + Vector((0, 0.01, 0.1)), 0.135, cloak))
    parts += bell(Vector((0.0, -0.2, 1.0)), brass, 0.07)
    parts.append(tube("Strap", [(0, 0.0, 1.5, 0.2, 0.15), (0, 0.0, 1.46, 0.2, 0.15)], leather, seg=16))
    coil = tube("RopeCoil", [(-0.2, 0.0, 1.0, 0.08, 0.08), (-0.2, 0.0, 0.96, 0.08, 0.08)], rope, seg=12)
    parts.append(coil)
    finalize("Sonneur", rig, man, parts, scale=1.0)
    export("char_sonneur.gltf", rig)


def petite_fille():
    rig, man = load_library()
    common_mats()
    scales = material("ScalesKobold", (0.4, 0.2, 0.12), roughness=0.55)
    horn = material("Horn", (0.5, 0.38, 0.25), roughness=0.5)
    green = material("HoodGreen", (0.4, 0.55, 0.26), "wool_grey", 0.5)
    tunic = material("TunicKobold", (0.58, 0.46, 0.32), "linen_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    parts = [base_body(man, scales)]
    parts.append(shell(man, "Trousers", lambda c: 0.3 < c.z < 0.98, lambda co: 0.03, tunic, noise_amp=0.01))
    parts.append(shell(man, "Tunic", lambda c: 0.75 < c.z < 1.52 and abs(c.x) < 0.24, lambda co: 0.03, tunic, noise_amp=0.01))
    parts.append(shell(man, "Sleeves", lambda c: 1.3 < c.z < 1.6 and 0.18 < abs(c.x) < 0.55, lambda co: 0.03, tunic))
    parts.append(tube("Scarf", [(0, 0.0, 1.55, 0.11, 0.1), (0, 0.0, 1.42, 0.27, 0.19), (0, 0.02, 1.25, 0.31, 0.21)], green, jag=0.07))
    parts += kobold_head(rig, scales, horn)
    h = head_point(rig)
    parts.append(hood("Hood", h + Vector((0, 0.02, 0.1)), 0.13, green, depth=0.9))
    tail = tube("Tail", [(0, 0.1, 0.95, 0.06, 0.06), (0, 0.3, 0.6, 0.045, 0.045), (0, 0.5, 0.25, 0.03, 0.03), (0, 0.7, 0.05, 0.008, 0.008)], scales, seg=8)
    parts += pin([tail], "DEF-hips")
    parts += satchel(Vector((0.24, -0.03, 0.9)), leather)
    finalize("PetiteFille", rig, man, parts, scale=1.0 / 1.83)
    export("char_petite_fille.gltf", rig)


def villageois():
    rig, man = load_library()
    common_mats()
    skin = material("SkinHuman", (0.6, 0.47, 0.4), roughness=0.6)
    hair = material("HairBrown", (0.2, 0.13, 0.08), roughness=0.7)
    tunic = material("TunicVillageois", (0.68, 0.6, 0.46), "linen_grey", 0.5)
    trousers = material("Trousers", (0.4, 0.36, 0.3), "wool_grey", 0.5)
    apron = material("Apron", (0.82, 0.78, 0.68), "linen_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    parts = [base_body(man, skin)]
    parts.append(shell(man, "Trousers", lambda c: 0.25 < c.z < 0.98, lambda co: 0.014, trousers))
    parts.append(shell(man, "Boots", lambda c: c.z < 0.35, lambda co: 0.022, leather))
    parts.append(shell(man, "Tunic", lambda c: 0.8 < c.z < 1.52 and abs(c.x) < 0.24, lambda co: 0.025, tunic, noise_amp=0.01))
    parts.append(shell(man, "Sleeves", lambda c: 1.3 < c.z < 1.6 and 0.18 < abs(c.x) < 0.5, lambda co: 0.025, tunic))
    skirt = tube("Apron", [(0, -0.02, 1.02, 0.19, 0.14), (0, -0.04, 0.6, 0.22, 0.17)], apron, jag=0.06)
    tatter(skirt, 0.75, 0.35, seed=9.0)
    parts.append(skirt)
    parts += human_head(rig, skin, hair=hair, ears="round", nose=1.0)
    parts += satchel(Vector((0.24, -0.02, 0.92)), leather)
    finalize("Villageois", rig, man, parts, scale=1.72 / 1.83)
    export("char_villageois.gltf", rig)


def lantern(center, iron, glow):
    c = Vector(center)
    parts = [tube("LanternCage", [(c.x, c.y, c.z + 0.07, 0.04, 0.04), (c.x, c.y, c.z - 0.07, 0.045, 0.045)], iron, seg=6, cap_top=True)]
    parts.append(ellipsoid("LanternGlow", c, (0.03, 0.03, 0.05), glow, seg=8, rings=5))
    parts.append(tube("LanternRing", [(c.x, c.y, c.z + 0.11, 0.015, 0.015), (c.x, c.y, c.z + 0.08, 0.015, 0.015)], iron, seg=6))
    return parts


def beard(rig, mat, length=0.2, width=0.07, offset=(0, 0, 0)):
    c = head_point(rig) + Vector((0, -0.08, 0.04)) + Vector(offset)
    parts = [cone("Beard", c, c + Vector((0, -0.04, -length)), width, 0.015, mat, verts=10)]
    parts.append(ellipsoid("Moustache", c + Vector((0, -0.03, 0.02)), (width * 0.9, 0.025, 0.02), mat))
    return parts


def mage():
    rig, man = load_library()
    common_mats()
    skin = material("SkinElf", (0.78, 0.66, 0.58), roughness=0.55)
    hair = material("HairPale", (0.85, 0.8, 0.65), roughness=0.5)
    robe = material("RobeMage", (0.2, 0.26, 0.55), "wool_grey", 0.6)
    inner = material("InnerMage", (0.5, 0.48, 0.42), "linen_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    brass = material("Brass", (0.55, 0.38, 0.15), roughness=0.4, metallic=0.9)
    parts = [base_body(man, skin)]
    parts.append(shell(man, "Boots", lambda c: c.z < 0.3, lambda co: 0.02, leather))
    parts.append(shell(man, "Tunic", lambda c: 0.8 < c.z < 1.52 and abs(c.x) < 0.24, lambda co: 0.025, inner, noise_amp=0.01))
    parts.append(shell(man, "Sleeves", lambda c: 1.3 < c.z < 1.6 and 0.18 < abs(c.x) < 0.66, lambda co: 0.03 + 0.06 * max(0.0, abs(co.x) - 0.45), robe))
    skirt = tube("Robe", [(0, 0.0, 1.05, 0.2, 0.15), (0, 0.0, 0.6, 0.26, 0.21), (0, 0.01, 0.06, 0.32, 0.27)], robe, jag=0.06)
    tatter(skirt, 0.25, 0.3, seed=11.0)
    parts.append(skirt)
    cape = sheet("Cloak", 1.52, 0.12, 0.28, 0.42, 0.12, robe, jag=0.08)
    tatter(cape, 0.35, 0.35, seed=12.0)
    parts.append(cape)
    parts.append(tube("Collar", [(0, 0.02, 1.58, 0.11, 0.1), (0, 0.02, 1.45, 0.24, 0.17), (0, 0.02, 1.32, 0.3, 0.2)], robe, jag=0.04))
    parts.append(tube("Belt", [(0, 0.0, 1.04, 0.205, 0.155), (0, 0.0, 1.0, 0.205, 0.155)], leather, seg=16))
    parts += human_head(rig, skin, hair=hair, ears="pointed", nose=1.05, jaw=0.9)
    h = head_point(rig)
    parts.append(cone("HairLong", h + Vector((0, 0.07, 0.14)), h + Vector((0, 0.1, -0.2)), 0.1, 0.07, hair, verts=10))
    book = kit.box((-0.22, -0.04, 0.95), (0.05, 0.17, 0.22), "wood", bevel=0.01)
    book.data.materials.clear()
    book.data.materials.append(material("BookCover", (0.16, 0.1, 0.22), "fabric_leather_02", 0.3, roughness=0.7))
    parts += pin([book], "DEF-hips")
    parts += bell(Vector((0, -0.2, 1.36)), brass, 0.025)
    finalize("Mage", rig, man, parts, scale=1.95 / 1.83)
    export("char_mage.gltf", rig)


def apothicaire():
    rig, man = load_library()
    common_mats()
    skin = material("SkinGnome", (0.75, 0.56, 0.45), roughness=0.6)
    white = material("BeardWhite", (0.88, 0.86, 0.82), roughness=0.8)
    vest = material("VestApothicaire", (0.78, 0.58, 0.18), "linen_grey", 0.5)
    shirt = material("ShirtApothicaire", (0.62, 0.55, 0.45), "linen_grey", 0.5)
    trousers = material("Trousers", (0.36, 0.3, 0.24), "wool_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    brass = material("Brass", (0.55, 0.38, 0.15), roughness=0.4, metallic=0.9)
    glass = material("Lens", (0.5, 0.7, 0.75), roughness=0.1, metallic=0.3)
    potion_a = material("PotionLueur", (0.35, 0.65, 1.0), emission=1.5)
    potion_b = material("PotionAmber", (0.9, 0.55, 0.15), emission=0.8)
    parts = [base_body(man, skin, bulk=0.025)]
    parts.append(shell(man, "Trousers", lambda c: 0.25 < c.z < 0.98, lambda co: 0.035 + 0.025 * min(1.0, max(0.0, (co.z - 0.55) / 0.1)), trousers))
    parts.append(shell(man, "Boots", lambda c: c.z < 0.35, lambda co: 0.03, leather))
    parts.append(shell(man, "Shirt", lambda c: 0.85 < c.z < 1.6 and abs(c.x) < 0.5, lambda co: 0.04, shirt, noise_amp=0.01))
    parts.append(shell(man, "Vest", lambda c: 0.88 < c.z < 1.52 and abs(c.x) < 0.22, lambda co: 0.06, vest, noise_amp=0.01))
    apron = tube("Apron", [(0, -0.05, 1.0, 0.21, 0.16), (0, -0.07, 0.55, 0.24, 0.18)], leather, jag=0.04)
    parts.append(apron)
    parts += human_head(rig, skin, hair=None, ears="pointed", nose=1.8, jaw=1.0)
    parts += beard(rig, white, length=0.28, width=0.085)
    h = head_point(rig) + Vector((0, -0.01, 0.1))
    parts.append(ellipsoid("HairWhite", h + Vector((0, 0.03, 0.02)), (0.095, 0.095, 0.09), white))
    for sx in (-1, 1):
        parts.append(tube("Goggle", [(h.x + sx * 0.035, h.y - 0.06, h.z + 0.1, 0.03, 0.03), (h.x + sx * 0.035, h.y - 0.075, h.z + 0.1, 0.03, 0.03)], brass, seg=10, cap_top=True))
        parts.append(ellipsoid("GoggleLens", Vector((h.x + sx * 0.035, h.y - 0.078, h.z + 0.1)), (0.024, 0.006, 0.024), glass, seg=10, rings=4))
    parts.append(tube("GoggleStrap", [(h.x, h.y, h.z + 0.11, 0.098, 0.098), (h.x, h.y, h.z + 0.08, 0.098, 0.098)], leather, seg=16))
    for i, mat in enumerate((potion_a, potion_b, potion_a)):
        x = -0.14 + i * 0.1
        parts.append(ellipsoid("Vial", Vector((x, -0.21, 0.98)), (0.022, 0.022, 0.04), mat, seg=8, rings=5))
    parts.append(tube("Belt", [(0, 0.0, 1.04, 0.23, 0.18), (0, 0.0, 0.99, 0.23, 0.18)], leather, seg=16))
    parts += satchel(Vector((0.26, 0.0, 0.88)), leather)
    finalize("Apothicaire", rig, man, parts, scale=1.1 / 1.83)
    export("char_apothicaire.gltf", rig)


def garde():
    rig, man = load_library()
    common_mats()
    skin = material("SkinHalfOrc", (0.36, 0.45, 0.3), roughness=0.6)
    hair = material("HairDark", (0.05, 0.04, 0.035), roughness=0.6)
    tusk = material("Tusk", (0.85, 0.8, 0.65), roughness=0.4)
    steel = material("Steel", (0.62, 0.64, 0.68), "rusty_metal_02", 0.6, roughness=0.45, metallic=0.8)
    tabard = material("TabardGarde", (0.3, 0.36, 0.48), "wool_grey", 0.5)
    trousers = material("Trousers", (0.25, 0.24, 0.24), "wool_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    wood = material("ShieldWood", (0.6, 0.5, 0.4), "rough_wood", 0.8)
    brass = material("Brass", (0.55, 0.38, 0.15), roughness=0.4, metallic=0.9)
    glow = material("LanternGlow", (1.0, 0.7, 0.35), emission=3.0)
    parts = [base_body(man, skin, bulk=0.02)]
    parts.append(shell(man, "Trousers", lambda c: 0.25 < c.z < 0.98, lambda co: 0.02, trousers))
    parts.append(shell(man, "Boots", lambda c: c.z < 0.42, lambda co: 0.03, leather))
    parts.append(shell(man, "Gambeson", lambda c: 0.85 < c.z < 1.6 and abs(c.x) < 0.55, lambda co: 0.04, leather, noise_amp=0.008))
    parts.append(shell(man, "Cuirass", lambda c: 1.0 < c.z < 1.5 and abs(c.x) < 0.2, lambda co: 0.065, steel))
    parts.append(shell(man, "Pauldrons", lambda c: 1.36 < c.z < 1.62 and 0.14 < abs(c.x) < 0.34, lambda co: 0.08, steel, thickness=0.02))
    parts.append(shell(man, "Bracers", lambda c: 1.36 < c.z < 1.56 and 0.48 < abs(c.x) < 0.62, lambda co: 0.045, steel))
    front = tube("Tabard", [(0, -0.05, 1.42, 0.16, 0.13), (0, -0.06, 1.0, 0.2, 0.16), (0, -0.06, 0.55, 0.21, 0.17)], tabard, jag=0.05)
    parts.append(front)
    parts.append(tube("Belt", [(0, 0.0, 1.04, 0.225, 0.175), (0, 0.0, 0.99, 0.225, 0.175)], leather, seg=16))
    parts += human_head(rig, skin, hair=hair, ears="pointed", nose=1.2, jaw=1.3)
    c = head_point(rig) + Vector((0, -0.01, 0.1))
    for sx in (-1, 1):
        parts.append(cone("Tusk", c + Vector((sx * 0.035, -0.09, -0.07)), c + Vector((sx * 0.04, -0.1, -0.02)), 0.012, 0.002, tusk, verts=6))
    shield = kit.segment((0, 0.27, 1.22), (0, 0.29, 1.22), 0.25, "timber", verts=16, smooth=False)
    shield.data.materials.clear()
    shield.data.materials.append(wood)
    rim = kit.segment((0, 0.262, 1.22), (0, 0.282, 1.22), 0.265, "iron", verts=16, smooth=False)
    rim.data.materials.clear()
    rim.data.materials.append(steel)
    emblem = bell(Vector((0, 0, 0)), brass, 0.09)
    for e in emblem:
        e.scale = (1.0, 0.3, 1.0)
        e.location = (0, 0.3, 1.22)
    parts += pin([shield, rim] + emblem, "DEF-spine.003")
    parts += lantern((0.24, -0.04, 0.9), steel, glow)
    finalize("Garde", rig, man, parts, scale=1.95 / 1.83)
    export("char_garde.gltf", rig)


def mineur():
    rig, man = load_library()
    common_mats()
    skin = material("SkinDwarf", (0.72, 0.52, 0.42), roughness=0.6)
    red = material("BeardRed", (0.62, 0.28, 0.12), roughness=0.8)
    hood_mat = material("HoodMineur", (0.42, 0.3, 0.2), "wool_grey", 0.5)
    jerkin = material("JerkinMineur", (0.55, 0.4, 0.26), "linen_grey", 0.5)
    trousers = material("Trousers", (0.3, 0.26, 0.22), "wool_grey", 0.5)
    leather = material("Leather", (0.75, 0.7, 0.65), "fabric_leather_02", 0.4, roughness=0.7)
    iron = material("Iron", (0.3, 0.28, 0.26), "rusty_metal_02", 0.8, roughness=0.5, metallic=0.7)
    wood = material("HaftWood", (0.7, 0.55, 0.42), "rough_wood", 1.0)
    copper = material("Copper", (0.7, 0.4, 0.22), roughness=0.4, metallic=0.9)
    lueur = material("LanternLueur", (0.4, 0.7, 1.0), emission=2.5)
    parts = [base_body(man, skin, bulk=0.05)]
    parts.append(shell(man, "Trousers", lambda c: 0.25 < c.z < 0.98, lambda co: 0.04 + 0.05 * min(1.0, max(0.0, (co.z - 0.55) / 0.1)), trousers))
    parts.append(shell(man, "Boots", lambda c: c.z < 0.42, lambda co: 0.045, leather))
    parts.append(shell(man, "Jerkin", lambda c: 0.85 < c.z < 1.55 and abs(c.x) < 0.55, lambda co: 0.075, jerkin, noise_amp=0.012))
    parts.append(shell(man, "Harness", lambda c: 1.05 < c.z < 1.45 and abs(c.x) < 0.2, lambda co: 0.09, leather))
    parts.append(tube("Belt", [(0, 0.0, 1.04, 0.26, 0.21), (0, 0.0, 0.98, 0.26, 0.21)], leather, seg=16))
    parts.append(ellipsoid("Buckle", Vector((0, -0.21, 1.01)), (0.04, 0.012, 0.03), copper, seg=8, rings=4))
    parts += human_head(rig, skin, hair=None, ears="round", nose=1.5, jaw=1.2)
    parts += beard(rig, red, length=0.36, width=0.11)
    h = head_point(rig)
    parts.append(hood("Hood", h + Vector((0, 0.01, 0.1)), 0.14, hood_mat))
    parts.append(tube("Cowl", [(0, 0.02, 1.56, 0.13, 0.12), (0, 0.02, 1.45, 0.27, 0.2), (0, 0.03, 1.32, 0.33, 0.24)], hood_mat, jag=0.06))
    haft = kit.segment((-0.25, 0.28, 0.75), (0.25, 0.28, 1.6), 0.02, "timber", verts=6)
    haft.data.materials.clear()
    haft.data.materials.append(wood)
    top = Vector((0.25, 0.28, 1.6))
    head = kit.segment(top + Vector((-0.22, 0, -0.08)), top + Vector((0.2, 0, 0.1)), 0.025, "iron", r1=0.006, verts=5)
    head.data.materials.clear()
    head.data.materials.append(iron)
    parts += pin([haft, head], "DEF-spine.003")
    parts += lantern((0.27, -0.06, 0.9), copper, lueur)
    finalize("Mineur", rig, man, parts, scale=1.35 / 1.83)
    export("char_mineur.gltf", rig)


BUILDERS = {"villageois": villageois, "voyante": voyante, "chasseur": chasseur, "sonneur": sonneur, "petite_fille": petite_fille, "mage": mage, "apothicaire": apothicaire, "garde": garde, "mineur": mineur}

if __name__ == "__main__":
    for key, build in BUILDERS.items():
        if ONLY is None or key in ONLY:
            build()
