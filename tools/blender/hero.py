import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import numpy as np  # noqa: E402
import survivors  # noqa: E402
import ubc  # noqa: E402
from mathutils import Quaternion, Vector, noise  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = Path(ARGS[0] if ARGS else "game/assets")
ONLY = ARGS[1].split(",") if len(ARGS) > 1 else None
BAKE_TEX = Path(__file__).resolve().parent / "textures" / "bake"
ATLAS = 1024
BUDGET = 15000
SHARED_SIZE = 1024


def linear(rgb):
    return survivors.linear(rgb)


def _tex_node(tree, path, coords, scale, non_color=False):
    node = tree.nodes.new("ShaderNodeTexImage")
    img = bpy.data.images.get(path.name) or bpy.data.images.load(str(path))
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    node.image = img
    node.projection = "BOX"
    node.projection_blend = 0.3
    mapping = tree.nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (scale, scale, scale)
    tree.links.new(coords, mapping.inputs["Vector"])
    tree.links.new(mapping.outputs["Vector"], node.inputs["Vector"])
    return node


def strands(name, tint):
    mat = bpy.data.materials.new(name)
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.9
    coords = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    wave = tree.nodes.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    wave.inputs["Scale"].default_value = 60.0
    wave.inputs["Distortion"].default_value = 6.0
    wave.inputs["Detail"].default_value = 4.0
    tree.links.new(coords, wave.inputs["Vector"])
    ramp = tree.nodes.new("ShaderNodeMapRange")
    ramp.inputs["To Min"].default_value = 0.55
    ramp.inputs["To Max"].default_value = 1.25
    tree.links.new(wave.outputs["Fac"], ramp.inputs["Value"])
    mul = tree.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    mul.inputs[6].default_value = (*linear(tint), 1.0)
    tree.links.new(ramp.outputs["Result"], mul.inputs[7])
    tree.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    bump = tree.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.6
    tree.links.new(wave.outputs["Fac"], bump.inputs["Height"])
    tree.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    mat["metal"] = 0.0
    return mat


def ponytail(rig, mat, length=0.24):
    h = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    root = h + Vector((0, 0.085, 0.1))
    rings = []
    for i in range(9):
        t = i / 8
        r = 0.028 * (1.0 - 0.75 * t) + 0.012 * math.sin(math.pi * min(1.0, t * 2.0))
        p = root + Vector((0, 0.04 * t, -length * t))
        rings.append((p.x, p.y, p.z, r, r * 0.85))
    tail = loft("Ponytail", rings, seg=10, cap_top=True)
    tie = ring("HairTie", root.z - 0.02, 0.022, 0.02, 0.015, cy=root.y + 0.003, seg=10)
    tie.location.x = root.x
    return [(tail, mat), (tie, None)]


def fabric(name, tint, texture=None, tile=0.4, roughness=0.85, metallic=0.0, dirt=0.35, wear=0.0, cloth=0.0):
    mat = bpy.data.materials.new(name)
    mat["metal"] = metallic
    mat["cloth"] = cloth
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    coords = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    rgb = tree.nodes.new("ShaderNodeRGB")
    rgb.outputs[0].default_value = (*linear(tint), 1.0)
    color = rgb.outputs[0]
    if texture:
        diff = _tex_node(tree, BAKE_TEX / f"{texture}_diff.jpg", coords, 1.0 / tile)
        gray = tree.nodes.new("ShaderNodeRGBToBW")
        tree.links.new(diff.outputs["Color"], gray.inputs["Color"])
        boost = tree.nodes.new("ShaderNodeMath")
        boost.operation = "MULTIPLY"
        boost.inputs[1].default_value = 2.2
        tree.links.new(gray.outputs["Val"], boost.inputs[0])
        mul = tree.nodes.new("ShaderNodeMix")
        mul.data_type = "RGBA"
        mul.blend_type = "MULTIPLY"
        mul.inputs[0].default_value = 1.0
        tree.links.new(color, mul.inputs[6])
        tree.links.new(boost.outputs[0], mul.inputs[7])
        color = mul.outputs[2]
        nor = _tex_node(tree, BAKE_TEX / f"{texture}_nor.jpg", coords, 1.0 / tile, non_color=True)
        nmap = tree.nodes.new("ShaderNodeNormalMap")
        tree.links.new(nor.outputs["Color"], nmap.inputs["Color"])
        tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    blotch = tree.nodes.new("ShaderNodeTexNoise")
    blotch.inputs["Scale"].default_value = 6.0
    blotch.inputs["Detail"].default_value = 6.0
    tree.links.new(coords, blotch.inputs["Vector"])
    geo = tree.nodes.new("ShaderNodeNewGeometry")
    sep = tree.nodes.new("ShaderNodeSeparateXYZ")
    tree.links.new(geo.outputs["Position"], sep.inputs["Vector"])
    low = tree.nodes.new("ShaderNodeMapRange")
    low.inputs["From Min"].default_value = 0.0
    low.inputs["From Max"].default_value = 0.7
    low.inputs["To Min"].default_value = 1.0 - dirt
    low.inputs["To Max"].default_value = 1.0
    tree.links.new(sep.outputs["Z"], low.inputs["Value"])
    spots = tree.nodes.new("ShaderNodeMapRange")
    spots.inputs["From Min"].default_value = 0.35
    spots.inputs["From Max"].default_value = 0.75
    spots.inputs["To Min"].default_value = 1.0
    spots.inputs["To Max"].default_value = 1.0 - dirt * 0.8
    tree.links.new(blotch.outputs["Fac"], spots.inputs["Value"])
    shade = tree.nodes.new("ShaderNodeMath")
    shade.operation = "MULTIPLY"
    tree.links.new(low.outputs["Result"], shade.inputs[0])
    tree.links.new(spots.outputs["Result"], shade.inputs[1])
    dirty = tree.nodes.new("ShaderNodeMix")
    dirty.data_type = "RGBA"
    dirty.blend_type = "MULTIPLY"
    dirty.inputs[0].default_value = 1.0
    tree.links.new(color, dirty.inputs[6])
    tree.links.new(shade.outputs[0], dirty.inputs[7])
    color = dirty.outputs[2]
    if wear:
        edge = tree.nodes.new("ShaderNodeMapRange")
        edge.inputs["From Min"].default_value = 0.56
        edge.inputs["From Max"].default_value = 0.66
        tree.links.new(geo.outputs["Pointiness"], edge.inputs["Value"])
        worn = tree.nodes.new("ShaderNodeMix")
        worn.data_type = "RGBA"
        worn.blend_type = "MIX"
        tree.links.new(edge.outputs["Result"], worn.inputs[0])
        tree.links.new(color, worn.inputs[6])
        worn.inputs[7].default_value = (*linear((wear, wear * 0.85, wear * 0.7)), 1.0)
        color = worn.outputs[2]
    tree.links.new(color, bsdf.inputs["Base Color"])
    return mat


def link(obj):
    if obj.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(obj)
    return obj


def copy_obj(src, name):
    obj = src.copy()
    obj.data = src.data.copy()
    obj.name = name
    obj.modifiers.clear()
    obj.parent = None
    for col in list(obj.users_collection):
        col.objects.unlink(obj)
    return link(obj)


def apply_mods(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def smooth(obj):
    for p in obj.data.polygons:
        p.use_smooth = True


def folds(obj, amp, scale=9.0, stretch=0.25, seed=0.0, ridged=True):
    me = obj.data
    me.update()
    for v in me.vertices:
        p = Vector((v.co.x * scale + seed, v.co.y * scale, v.co.z * scale * stretch))
        n = noise.noise(p)
        if ridged:
            n = 1.0 - abs(n) * 2.0
        n += 0.4 * noise.noise(p * 2.3 + Vector((7.1, 0, 0)))
        v.co += v.normal * n * amp


def make_part(low, high_detail, mat, bone=None, decimate=None, subdiv=1):
    low.data.materials.clear()
    low.data.materials.append(mat)
    smooth(low)
    high = copy_obj(low, low.name + "_high")
    if subdiv:
        mod = high.modifiers.new("Sub", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
        apply_mods(high)
    if high_detail:
        high_detail(high)
    if decimate:
        mod = low.modifiers.new("Dec", "DECIMATE")
        mod.ratio = decimate
        apply_mods(low)
    low["high"] = high.name
    low.data.calc_loop_triangles()
    print(f"  part {low.name}: {len(low.data.loop_triangles)} tris")
    if bone:
        low["bone"] = bone
    return low


def relax(obj, iterations=12, factor=0.6):
    mod = obj.modifiers.new("Relax", "LAPLACIANSMOOTH")
    mod.iterations = iterations
    mod.lambda_factor = factor
    mod.use_volume_preserve = True
    mod.use_normalized = True
    apply_mods(obj)


def shell(body, name, keep, offset, cuts=(), smooth_iter=0):
    obj = copy_obj(body, name)
    obj.vertex_groups.clear()
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = [f for f in bm.faces if not keep(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    for co, no in cuts:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_inner=True)
        del res
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset(v.co)
    bm.to_mesh(obj.data)
    bm.free()
    if smooth_iter:
        relax(obj, smooth_iter)
    return obj


def solidify(obj, thickness):
    mod = obj.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = thickness
    mod.offset = 1.0
    mod.use_rim = True
    apply_mods(obj)


def loft(name, rings, seg=24, closed=True, cap_top=False):
    verts, faces = [], []
    for cx, cy, z, rx, ry in rings:
        for j in range(seg):
            a = math.tau * j / seg
            verts.append((cx + math.cos(a) * rx, cy + math.sin(a) * ry, z))
    span = seg if closed else seg - 1
    for i in range(len(rings) - 1):
        for j in range(span):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    if cap_top:
        faces.append(tuple(reversed(range(seg))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    return link(bpy.data.objects.new(name, mesh))


def ragged_hem(obj, below, depth=0.12, amount=0.55, seed=1.0, freq=7.0):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    drop = []
    for f in bm.faces:
        c = f.calc_center_median()
        if c.z >= below:
            continue
        k = (below - c.z) / depth
        n = noise.noise(Vector((c.x * freq + seed, c.y * freq, 0.3))) * 0.5 + 0.5
        n = 0.7 * n + 0.3 * (0.5 + 0.5 * math.sin(math.atan2(c.y, c.x) * 9.0 + seed))
        if n < amount * min(1.0, k):
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(obj.data)
    bm.free()


def drape(obj, colliders, pin_above, frames=36, stiffness=8.0):
    group = obj.vertex_groups.new(name="Pin")
    top = max(v.co.z for v in obj.data.vertices)
    for v in obj.data.vertices:
        w = 1.0 if v.co.z > pin_above else max(0.0, 1.0 - (pin_above - v.co.z) / 0.04)
        if w > 0:
            group.add([v.index], w, "REPLACE")
    del top
    for c in colliders:
        if not any(m.type == "COLLISION" for m in c.modifiers):
            c.modifiers.new("Collision", "COLLISION")
            c.collision.thickness_outer = 0.012
    cloth = obj.modifiers.new("Cloth", "CLOTH")
    s = cloth.settings
    s.quality = 6
    s.mass = 0.4
    s.tension_stiffness = stiffness
    s.compression_stiffness = stiffness
    s.bending_stiffness = 0.6
    s.vertex_group_mass = "Pin"
    cloth.collision_settings.use_self_collision = False
    cloth.collision_settings.distance_min = 0.008
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = frames
    cloth.point_cache.frame_start = 1
    cloth.point_cache.frame_end = frames
    for f in range(1, frames + 1):
        scene.frame_set(f)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=cloth.name)
    obj.vertex_groups.remove(obj.vertex_groups["Pin"])
    scene.frame_set(0)


def draped_skirt(name, rings, hem, colliders, seed=0.0, slit=0.025):
    skirt = loft(name, rings, seg=40)
    sub = skirt.modifiers.new("Sub", "SUBSURF")
    sub.levels = 2
    apply_mods(skirt)
    ragged_hem(skirt, hem, depth=0.2, amount=0.6, seed=seed)
    bm = bmesh.new()
    bm.from_mesh(skirt.data)
    cut = [f for f in bm.faces if f.calc_center_median().z < 0.8 and abs(f.calc_center_median().x) < slit and f.calc_center_median().y < 0]
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    bm.to_mesh(skirt.data)
    bm.free()
    drape(skirt, colliders, rings[0][2] - 0.07, frames=30)
    solidify(skirt, 0.008)
    return skirt


def strap(body, name, center, normal, width, offset=0.03):
    n = Vector(normal).normalized()
    c = Vector(center)
    return shell(body, name, lambda p: abs((p - c).dot(n)) < width * 0.75, lambda co: offset, cuts=((c - n * width / 2, n), (c + n * width / 2, -n)))


def ring(name, z, rx, ry, height, cy=0.0, seg=28):
    obj = loft(name, [(0, cy, z + height / 2, rx, ry), (0, cy, z - height / 2, rx, ry)], seg=seg)
    solidify(obj, 0.01)
    return obj


def box(name, center, size, bevel=0.004):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        apply_mods(obj)
    return obj


def rod(name, p0, p1, r0, r1=None, verts=10):
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r0, radius2=r0 if r1 is None else r1, depth=axis.length, location=(p0 + p1) / 2)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = axis.to_track_quat("Z", "Y")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return obj


def ubc_material(name, color_file, normal_file=None, roughness=0.6, tint=(1.0, 1.0, 1.0), clip=False, cull=True, rough_file=None):
    mat = bpy.data.materials.new(name)
    mat.use_backface_culling = cull
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    tex = tree.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(ubc.ROOT / color_file), check_existing=True)
    mul = tree.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs[0].default_value = 1.0
    tree.links.new(tex.outputs["Color"], mul.inputs[6])
    mul.inputs[7].default_value = (*linear(tint), 1.0)
    tree.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    if clip:
        cut = tree.nodes.new("ShaderNodeMath")
        cut.operation = "ROUND"
        tree.links.new(tex.outputs["Alpha"], cut.inputs[0])
        tree.links.new(cut.outputs[0], bsdf.inputs["Alpha"])
    if rough_file:
        rough = tree.nodes.new("ShaderNodeTexImage")
        rough.image = bpy.data.images.load(str(ubc.ROOT / rough_file), check_existing=True)
        rough.image.colorspace_settings.name = "Non-Color"
        tree.links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
    if normal_file:
        nor = tree.nodes.new("ShaderNodeTexImage")
        nor.image = bpy.data.images.load(str(ubc.ROOT / normal_file), check_existing=True)
        nor.image.colorspace_settings.name = "Non-Color"
        nmap = tree.nodes.new("ShaderNodeNormalMap")
        tree.links.new(nor.outputs["Color"], nmap.inputs["Color"])
        tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def base(rig, sex, hair, brows, beard=None, slim=None, skin=(0.85, 0.68, 0.56), hair_rgb=(0.1, 0.08, 0.06)):
    extras = [h for h in (hair, brows, beard) if h]
    meshes = ubc.load(rig, sex, extras)
    parts = {"body": None, "eyes": None, "hair": []}
    body_mat = ubc_material("Skin", f"T_Superhero_{sex}_{'Light_BaseColor' if sex == 'Female' else 'Ligh'}.png", f"T_Superhero_{sex}_Normal.png", 0.55, tint=skin, rough_file=f"T_Superhero_{sex}_Roughness.png")
    eye_mat = ubc_material("Eyes", "T_Eye_Brown.png", "T_Eye_Normal.png", 0.2)
    hair_mats = {}
    for o in meshes:
        if o.name.lower().startswith("superhero"):
            o.name = "Body"
            o.data.materials.clear()
            o.data.materials.append(body_mat)
            parts["body"] = o
        elif o.name.startswith("Eyes"):
            o.data.materials.clear()
            o.data.materials.append(eye_mat)
            parts["eyes"] = o
        elif o.name.startswith("Eyebrows") and not o.name.startswith("Eyebrows_"):
            bpy.data.objects.remove(o)
        else:
            tex = "T_Hair_2_BaseColor.png" if "Female" in o.name or "Buns" in o.name or "Long" in o.name else "T_Hair_1_BaseColor.png"
            if tex not in hair_mats:
                hair_mats[tex] = ubc_material("Hair" + tex[7], tex, tex.replace("BaseColor", "Normal"), 0.92, tint=hair_rgb, clip=True, cull=False)
            o.data.materials.clear()
            o.data.materials.append(hair_mats[tex])
            parts["hair"].append(o)
    if slim:
        ubc.reshape(parts["body"], rig, slim)
    return parts


def decimate(obj, ratio):
    mod = obj.modifiers.new("Dec", "DECIMATE")
    mod.ratio = ratio
    apply_mods(obj)


def shoe(name, side, length=0.27, width=0.055, height=0.1, heel_y=0.075, seg=12, steps=10):
    x0 = side * 0.089
    verts, faces = [], []
    for i in range(steps + 1):
        t = i / steps
        y = heel_y - length * t
        w = width * (0.75 + 0.45 * math.sin(math.pi * min(1.0, t * 1.25)) ** 0.7) * (1.0 - 0.55 * max(0.0, t - 0.8) / 0.2)
        h = height * (1.0 - 0.62 * max(0.0, t - 0.3) / 0.7) * (1.0 - 0.3 * max(0.0, t - 0.9) / 0.1)
        for j in range(seg):
            a = math.tau * j / seg
            cx, cz = math.cos(a), math.sin(a)
            sx = math.copysign(abs(cx) ** 0.7, cx)
            sz = math.copysign(abs(cz) ** 0.5, cz) if cz < 0 else cz
            verts.append((x0 + sx * w, y, max(0.0, h * 0.5 + sz * h * 0.5)))
    for i in range(steps):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, (i + 1) * seg + j, (i + 1) * seg + j2, i * seg + j2))
    faces.append(tuple(range(seg)))
    faces.append(tuple(reversed(range(steps * seg, steps * seg + seg))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    obj = link(bpy.data.objects.new(name, mesh))
    mod = obj.modifiers.new("Sub", "SUBSURF")
    mod.levels = 1
    apply_mods(obj)
    return obj


def pointed_ears(body, rig, length=0.05):
    head = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    for v in body.data.vertices:
        rel = v.co - head
        if abs(rel.x) > 0.06 and 0.02 < rel.z < 0.12 and -0.02 < rel.y < 0.05:
            k = min(1.0, (abs(rel.x) - 0.06) / 0.02) * max(0.0, 1.0 - abs(rel.z - 0.07) / 0.06)
            v.co += Vector((math.copysign(0.25, rel.x), 0.35, 1.0)).normalized() * length * k * max(0.0, (rel.z - 0.02) / 0.1)


def hide_body(body, visible):
    bm = bmesh.new()
    bm.from_mesh(body.data)
    drop = [f for f in bm.faces if not visible(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(body.data)
    bm.free()


def _bake(kind, low, sel, image, samples, margin=6, **kw):
    scene = bpy.context.scene
    scene.cycles.samples = samples
    for node in low.data.materials[0].node_tree.nodes:
        node.select = False
    target = low.data.materials[0].node_tree.nodes["Target"]
    target.image = image
    target.select = True
    low.data.materials[0].node_tree.nodes.active = target
    bpy.ops.object.select_all(action="DESELECT")
    for o in sel:
        o.select_set(True)
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.bake(type=kind, margin=margin, use_selected_to_active=bool(sel), use_clear=False, **kw)


def _pixels(image):
    arr = np.empty(len(image.pixels), dtype=np.float32)
    image.pixels.foreach_get(arr)
    return arr.reshape(-1, 4)


def bake_outfit(key, lows, extra_ao=()):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    highs = [bpy.data.objects[o["high"]] for o in lows]
    low = copy_obj(lows[0], "Outfit")
    bpy.ops.object.select_all(action="DESELECT")
    pieces = [copy_obj(o, o.name + "_tmp") for o in lows[1:]]
    for i, o in enumerate([low] + pieces):
        o.data.materials.clear()
        attr = o.data.attributes.new("part", "INT", "FACE")
        attr.data.foreach_set("value", [i] * len(o.data.polygons))
        o.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.join()
    mat = bpy.data.materials.new(f"Outfit_{key}")
    mat.use_backface_culling = True
    target = mat.node_tree.nodes.new("ShaderNodeTexImage")
    target.name = "Target"
    low.data.materials.append(mat)
    smooth(low)
    for uv in list(low.data.uv_layers):
        low.data.uv_layers.remove(uv)
    low.data.uv_layers.new(name="UVMap")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.002, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.003, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    images = {}
    for kind in ("color", "normal", "ao", "rough", "metal", "mask"):
        img = bpy.data.images.new(f"{key}_{kind}", ATLAS, ATLAS, alpha=False, float_buffer=kind == "normal")
        if kind != "color":
            img.colorspace_settings.name = "Non-Color"
        fill = {"color": 0.2, "normal": 0.5, "ao": 1.0, "rough": 0.8, "metal": 0.0, "mask": 0.0}[kind]
        px = np.full((ATLAS * ATLAS, 4), fill, dtype=np.float32)
        px[:, 3] = 1.0
        if kind == "normal":
            px[:, 2] = 1.0
        img.pixels.foreach_set(px.ravel())
        images[kind] = img
    for o in lows:
        o.hide_render = True
    bake = scene.render.bake
    bake.cage_extrusion = 0.025
    bake.max_ray_distance = 0.06
    part_ids = np.empty(len(low.data.polygons), dtype=np.int32)
    low.data.attributes["part"].data.foreach_get("value", part_ids)
    for i, high in enumerate(highs):
        piece = copy_obj(low, f"BakePiece{i}")
        bm = bmesh.new()
        bm.from_mesh(piece.data)
        layer = bm.faces.layers.int["part"]
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f[layer] != i], context="FACES")
        bm.to_mesh(piece.data)
        bm.free()
        _bake("NORMAL", piece, [high], images["normal"], 4, margin=2)
        _bake("DIFFUSE", piece, [high], images["color"], 4, margin=2, pass_filter={"COLOR"})
        _bake("ROUGHNESS", piece, [high], images["rough"], 1, margin=2)
        mats = {s.material for s in high.material_slots}
        for m in mats:
            bsdf = m.node_tree.nodes["Principled BSDF"]
            v = float(m.get("metal", 0.0))
            bsdf.inputs["Emission Color"].default_value = (v, v, v, 1.0)
            bsdf.inputs["Emission Strength"].default_value = 1.0
        _bake("EMIT", piece, [high], images["metal"], 1, margin=2)
        for m in mats:
            v = float(m.get("cloth", 0.0))
            m.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (v, v, v, 1.0)
        _bake("EMIT", piece, [high], images["mask"], 1, margin=2)
        for m in mats:
            m.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.0
        bpy.data.objects.remove(piece)
        high.hide_render = True
    for o in extra_ao:
        o.hide_render = False
    low.hide_render = False
    _bake("AO", low, [], images["ao"], 48)
    color = _pixels(images["color"])
    ao = _pixels(images["ao"])[:, :1]
    color[:, :3] *= 0.3 + 0.7 * ao
    out_color = bpy.data.images.new(f"{key}_outfit_color", ATLAS, ATLAS, alpha=False)
    out_color.pixels.foreach_set(color.ravel())
    orm = np.ones_like(color)
    orm[:, 0] = 1.0
    orm[:, 1] = _pixels(images["rough"])[:, 0]
    orm[:, 2] = _pixels(images["metal"])[:, 0]
    out_orm = bpy.data.images.new(f"{key}_outfit_orm", ATLAS, ATLAS, alpha=False)
    out_orm.colorspace_settings.name = "Non-Color"
    out_orm.pixels.foreach_set(orm.ravel())
    out_nor = bpy.data.images.new(f"{key}_outfit_normal", ATLAS, ATLAS, alpha=False)
    out_nor.colorspace_settings.name = "Non-Color"
    out_nor.pixels.foreach_set(_pixels(images["normal"]).ravel())
    out_mask = bpy.data.images.new(f"{key}_outfit_mask", ATLAS, ATLAS, alpha=False)
    out_mask.colorspace_settings.name = "Non-Color"
    out_mask.pixels.foreach_set(_pixels(images["mask"]).ravel())
    out_mask.scale(ATLAS // 4, ATLAS // 4)
    tex_dir = OUT / "textures"
    tex_dir.mkdir(parents=True, exist_ok=True)
    for img in (out_color, out_orm, out_nor, out_mask):
        img.filepath_raw = str(tex_dir / f"{img.name}.png")
        img.file_format = "PNG"
        img.save()
    tree = mat.node_tree
    tree.nodes.remove(target)
    bsdf = tree.nodes["Principled BSDF"]
    c = tree.nodes.new("ShaderNodeTexImage")
    c.image = out_color
    tree.links.new(c.outputs["Color"], bsdf.inputs["Base Color"])
    o = tree.nodes.new("ShaderNodeTexImage")
    o.image = out_orm
    sep = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(o.outputs["Color"], sep.inputs["Color"])
    tree.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    tree.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    n = tree.nodes.new("ShaderNodeTexImage")
    n.image = out_nor
    nmap = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(n.outputs["Color"], nmap.inputs["Color"])
    tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    for h in highs:
        bpy.data.objects.remove(h)
    for kind in images:
        bpy.data.images.remove(images[kind])
    detail_uv(low)
    return low


def detail_uv(obj, tile=0.12):
    me = obj.data
    uv = me.uv_layers.new(name="UVDetail")
    for poly in me.polygons:
        n = poly.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            u, v = [(co.y, co.z), (co.x, co.z), (co.x, co.y)][ax]
            uv.data[li].uv = (u / tile, v / tile)
    me.uv_layers.active = me.uv_layers["UVMap"]


def skirt_weights(low, ids, top=1.0):
    groups = {n: low.vertex_groups[n] for n in ("DEF-hips", "DEF-thigh.L", "DEF-thigh.R")}
    for g in low.vertex_groups:
        g.remove(ids)
    for i in ids:
        co = low.data.vertices[i].co
        t = max(0.0, min(1.0, (top - co.z) / 0.55))
        side = max(-1.0, min(1.0, co.x / 0.14))
        thigh = 0.55 * t * (0.35 + 0.65 * abs(side))
        groups["DEF-hips"].add([i], 1.0 - thigh, "REPLACE")
        groups["DEF-thigh.L" if side > 0 else "DEF-thigh.R"].add([i], thigh, "REPLACE")


def skin_outfit(low, lows, body, rig):
    pinned = {}
    skirts = []
    offset = 0
    for o in lows:
        n = len(o.data.vertices)
        if o.get("bone"):
            pinned.setdefault(o["bone"], []).extend(range(offset, offset + n))
        if o.get("skirt"):
            skirts.extend(range(offset, offset + n))
        offset += n
    for o in lows:
        bpy.data.objects.remove(o)
    for b in rig.data.bones:
        low.vertex_groups.new(name=b.name)
    mod = low.modifiers.new("Weights", "DATA_TRANSFER")
    mod.object = body
    mod.use_vert_data = True
    mod.data_types_verts = {"VGROUP_WEIGHTS"}
    mod.vert_mapping = "POLYINTERP_NEAREST"
    bpy.ops.object.select_all(action="DESELECT")
    low.select_set(True)
    bpy.context.view_layer.objects.active = low
    bpy.ops.object.datalayout_transfer(modifier="Weights")
    bpy.ops.object.modifier_apply(modifier="Weights")
    for bone, ids in pinned.items():
        for g in low.vertex_groups:
            g.remove(ids)
        low.vertex_groups[bone].add(ids, 1.0, "REPLACE")
    if skirts:
        skirt_weights(low, skirts)


def assemble(name, rig, objs, scale=1.0):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        o.parent = None
        o.modifiers.clear()
    for o in objs:
        keep = o.data.uv_layers.active
        for uv in list(o.data.uv_layers):
            if uv.name not in (keep.name, "UVDetail"):
                o.data.uv_layers.remove(uv)
        keep.name = "UVMap"
        if "UVDetail" not in o.data.uv_layers:
            o.data.uv_layers.new(name="UVDetail")
        o.data.uv_layers.active = o.data.uv_layers["UVMap"]
        for attr in list(o.data.color_attributes):
            o.data.color_attributes.remove(attr)
        o.data.calc_loop_triangles()
        print(f"  {o.name}: {len(o.data.loop_triangles)} tris")
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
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
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o.parent != rig:
            bpy.data.objects.remove(o)
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.data.objects:
        o.select_set(True)
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(OUT / file_name),
        export_format="GLTF_SEPARATE",
        export_texture_dir="textures",
        use_selection=True,
        export_animations=True,
        export_animation_mode="ACTIONS",
        export_vertex_color="NONE",
        export_image_format="AUTO",
    )
    shrink_shared(OUT / "textures")


def shrink_shared(tex_dir):
    from PIL import Image

    for path in tex_dir.glob("T_*.png"):
        with Image.open(path) as img:
            if img.width <= SHARED_SIZE:
                continue
            small = img.resize((SHARED_SIZE, SHARED_SIZE), Image.LANCZOS)
        small.save(path, optimize=True)


def armbands(body):
    band = bpy.data.materials.new("PlayerColor")
    band.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    obj = shell(body, "Armbands", lambda c: 0.3 < abs(c.x) < 0.37 and c.z > 1.3, lambda co: 0.036)
    solidify(obj, 0.006)
    obj.data.materials.clear()
    obj.data.materials.append(band)
    return obj


ARM_BONES = ("shoulder", "upper_arm", "forearm", "hand", "f_", "thumb")
HOLD_ACTIONS = ("Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Crouch_Idle_Loop", "Crouch_Fwd_Loop")


def _channels(action):
    return action.layers[0].strips[0].channelbag(action.slots[0])


def _bone_of(path):
    return path.split('"')[1] if path.startswith("pose.bones") else None


def _is_arm(bone):
    return bone and any(k in bone for k in ARM_BONES)


def _pose_quats(action, frame):
    out = {}
    for fc in _channels(action).fcurves:
        bone = _bone_of(fc.data_path)
        if _is_arm(bone) and fc.data_path.endswith("rotation_quaternion"):
            out.setdefault(bone, [1.0, 0.0, 0.0, 0.0])[fc.array_index] = fc.evaluate(frame)
    return {b: Quaternion(q).normalized() for b, q in out.items()}


def hold_pose(t=0.3):
    low = bpy.data.actions["Pistol_Aim_Down"]
    high = bpy.data.actions["Pistol_Idle_Loop"]
    a = _pose_quats(low, low.frame_range[1])
    b = _pose_quats(high, high.frame_range[0])
    return {bone: a[bone].slerp(b.get(bone, a[bone]), t) for bone in a}


def apply_hold(quats):
    for name in HOLD_ACTIONS:
        action = bpy.data.actions[name]
        fcurves = _channels(action).fcurves
        start = action.frame_range[0]
        for fc in list(fcurves):
            bone = _bone_of(fc.data_path)
            if _is_arm(bone) and fc.data_path.endswith("rotation_quaternion"):
                index = fc.array_index
                path = fc.data_path
                fcurves.remove(fc)
                new = fcurves.new(path, index=index, group_name=bone)
                new.keyframe_points.insert(start, quats[bone][index])


def posed_matrices(rig, quats):
    for pb in rig.pose.bones:
        pb.rotation_quaternion = quats.get(pb.name, Quaternion())
    bpy.context.view_layer.update()
    out = {pb.name: (rig.matrix_world @ pb.matrix, rig.matrix_world @ rig.data.bones[pb.name].matrix_local) for pb in rig.pose.bones}
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
    bpy.context.view_layer.update()
    return out


def crossbow(parts_mat, grip, fore):
    wood_m, iron_m, string_m = parts_mat
    axis = (fore - grip).normalized()
    side = axis.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(axis).normalized()
    objs = []

    def at(u, v=0.0, w=0.0):
        return grip + axis * u + side * v + up * w

    profile = [(-0.28, 0.022, 0.05, -0.03), (-0.12, 0.02, 0.035, -0.01), (-0.02, 0.017, 0.03, 0.0), (0.1, 0.018, 0.024, 0.01), (0.42, 0.016, 0.02, 0.015), (0.5, 0.02, 0.026, 0.012)]
    verts, faces = [], []
    seg = 8
    for u, half_w, half_h, dz in profile:
        for j in range(seg):
            a = math.tau * j / seg
            cx, cz = math.cos(a), math.sin(a)
            sx = math.copysign(abs(cx) ** 0.6, cx) * half_w
            sz = math.copysign(abs(cz) ** 0.6, cz) * half_h
            verts.append(at(u, sx, sz + dz))
    for i in range(len(profile) - 1):
        for j in range(seg):
            j2 = (j + 1) % seg
            faces.append((i * seg + j, i * seg + j2, (i + 1) * seg + j2, (i + 1) * seg + j))
    faces.append(tuple(range(seg)))
    n = len(profile) - 1
    faces.append(tuple(reversed(range(n * seg, n * seg + seg))))
    mesh = bpy.data.meshes.new("Stock")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    stock = link(bpy.data.objects.new("Stock", mesh))
    objs.append((stock, wood_m, 1))
    prod_c = at(0.46, 0, 0.03)
    for sgn in (-1, 1):
        pts = [prod_c + side * sgn * d * 0.33 - axis * (0.05 * d * d) for d in (0.0, 0.35, 0.7, 1.0)]
        for k in range(3):
            objs.append((rod("Prod", pts[k], pts[k + 1], 0.014 - 0.003 * k, 0.011 - 0.003 * k, verts=8), iron_m, 0))
    tips = [prod_c + side * sgn * 0.33 - axis * 0.05 for sgn in (-1, 1)]
    nut = at(0.06, 0, 0.03)
    objs.append((rod("String", tips[0], nut, 0.0022, verts=4), string_m, 0))
    objs.append((rod("String", tips[1], nut, 0.0022, verts=4), string_m, 0))
    stirrup = [at(0.5, 0, 0.03) + axis * 0.02, at(0.58, 0.04, 0.03), at(0.62, 0, 0.03), at(0.58, -0.04, 0.03), at(0.5, 0, 0.03) + axis * 0.02]
    for k in range(4):
        objs.append((rod("Stirrup", stirrup[k], stirrup[k + 1], 0.005, verts=6), iron_m, 0))
    objs.append((rod("Trigger", at(-0.02, 0, -0.02), at(-0.16, 0, -0.05), 0.006, 0.004, verts=6), iron_m, 0))
    objs.append((rod("Bolt", nut, at(0.5, 0, 0.042), 0.005, verts=6), wood_m, 0))
    objs.append((rod("BoltTip", at(0.5, 0, 0.042), at(0.55, 0, 0.042), 0.008, 0.001, verts=6), iron_m, 0))
    for o, _, _ in objs:
        smooth(o)
    return objs


def chasseur():
    rig, man = survivors.load_library()
    bpy.data.objects.remove(man)
    slim = {
        "DEF-spine.001": 0.86,
        "DEF-spine.002": 0.84,
        "DEF-spine.003": 0.84,
        "DEF-upper_arm.L": 0.78,
        "DEF-upper_arm.R": 0.78,
        "DEF-forearm.L": 0.85,
        "DEF-forearm.R": 0.85,
        "DEF-thigh.L": 0.86,
        "DEF-thigh.R": 0.86,
        "DEF-shin.L": 0.9,
        "DEF-shin.R": 0.9,
        "DEF-neck": 0.85,
        "DEF-shoulder.L": 0.85,
        "DEF-shoulder.R": 0.85,
    }
    b = base(rig, "Male", "Hair_SimpleParted", "Eyebrows_Regular", slim=slim, skin=(1.0, 0.9, 0.84), hair_rgb=(0.09, 0.07, 0.06))
    body = b["body"]
    pointed_ears(body, rig, 0.05)
    coat_m = fabric("Coat", (0.27, 0.22, 0.18), "caban", tile=0.35, dirt=0.45, cloth=1.0)
    ochre_m = fabric("Ochre", (0.62, 0.43, 0.2), "rough_linen", tile=0.25, dirt=0.5, cloth=1.0)
    leather_m = fabric("Leather", (0.55, 0.3, 0.14), "brown_leather", tile=0.3, roughness=0.6, dirt=0.3, wear=0.25, cloth=0.5)
    dark_leather = fabric("LeatherDark", (0.2, 0.14, 0.1), "brown_leather", tile=0.3, roughness=0.55, wear=0.2, cloth=0.5)
    scarf_m = fabric("Scarf", (0.48, 0.14, 0.1), "rough_linen", tile=0.25, dirt=0.3, cloth=1.0)
    linen_m = fabric("Linen", (0.5, 0.44, 0.34), "rough_linen", tile=0.25, dirt=0.4, cloth=1.0)
    trouser_m = fabric("Trousers", (0.26, 0.23, 0.2), "caban", tile=0.3, dirt=0.5, cloth=1.0)
    wood_m = fabric("Wood", (0.38, 0.24, 0.13), "brown_leather", tile=0.6, roughness=0.6, wear=0.3)
    iron_m = fabric("Iron", (0.32, 0.31, 0.3), None, roughness=0.4, metallic=0.9, dirt=0.2, wear=0.5)
    lows = []

    lows.append(make_part(shell(body, "Trousers", lambda c: 0.3 < c.z < 1.02, lambda co: 0.014, cuts=(((0, 0, 0.32), (0, 0, 1)),), smooth_iter=15), lambda o: folds(o, 0.01, 11, 0.35), trouser_m, decimate=0.35))
    boots = shell(body, "Boots", lambda c: 0.07 < c.z < 0.46, lambda co: 0.022 + 0.012 * max(0.0, co.z - 0.3) / 0.16, cuts=(((0, 0, 0.45), (0, 0, -1)), ((0, 0, 0.09), (0, 0, 1))))
    lows.append(make_part(boots, lambda o: folds(o, 0.006, 14, 1.6, seed=3.0), dark_leather, decimate=0.35))
    for side in (-1, 1):
        lows.append(make_part(shoe("Shoe", side), lambda o: folds(o, 0.003, 18, 1.0, seed=5.0), dark_leather, decimate=0.35, subdiv=1))

    def coat_off(co):
        return 0.02 + 0.008 * max(0.0, abs(co.x) - 0.3) / 0.3

    coat = shell(body, "Coat", lambda c: 0.92 < c.z < 1.58 and abs(c.x) < 0.6 and not (c.z > 1.48 and abs(c.x) < 0.11), coat_off, cuts=(((0.58, 0, 0), (-1, 0, 0)), ((-0.58, 0, 0), (1, 0, 0))), smooth_iter=20)
    lows.append(make_part(coat, lambda o: folds(o, 0.014, 9, 0.4, seed=1.0), coat_m, decimate=0.3))
    under = draped_skirt("UnderSkirt", [(0, 0.01, 0.97, 0.175, 0.135), (0, 0.018, 0.85, 0.21, 0.165), (0, 0.025, 0.6, 0.25, 0.19), (0, 0.025, 0.3, 0.265, 0.2)], 0.45, [body], seed=7.0)
    lows.append(make_part(under, lambda o: folds(o, 0.01, 8, 0.3, seed=7.0), ochre_m, decimate=0.18, subdiv=0))
    lows[-1]["skirt"] = True
    skirt = draped_skirt("CoatSkirt", [(0, 0.012, 1.0, 0.19, 0.15), (0, 0.02, 0.85, 0.245, 0.195), (0, 0.03, 0.62, 0.3, 0.23), (0, 0.03, 0.42, 0.32, 0.25)], 0.66, [body], seed=2.0)
    lows.append(make_part(skirt, lambda o: folds(o, 0.012, 8, 0.3, seed=4.0), coat_m, decimate=0.18, subdiv=0))
    lows[-1]["skirt"] = True
    jerkin = shell(body, "Jerkin", lambda c: 0.95 < c.z < 1.46 and abs(c.x) < 0.2, lambda co: 0.045, cuts=(((0, 0, 0.98), (0, 0, 1)),), smooth_iter=30)
    solidify(jerkin, 0.006)
    lows.append(make_part(jerkin, lambda o: folds(o, 0.005, 14, 0.6, seed=8.0), leather_m, decimate=0.2))
    cowl = loft("Cowl", [(0, 0.01, 1.585, 0.072, 0.078), (0, 0.012, 1.56, 0.1, 0.1), (0, 0.018, 1.51, 0.135, 0.125), (0, 0.025, 1.47, 0.2, 0.15), (0, 0.03, 1.43, 0.24, 0.17)], seg=32)
    sub = cowl.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    apply_mods(cowl)
    for v in cowl.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        v.co.z += 0.012 * math.sin(a * 3.0 + v.co.z * 40.0)
    ragged_hem(cowl, 1.46, depth=0.05, amount=0.45, seed=6.0, freq=12.0)
    solidify(cowl, 0.012)
    lows.append(make_part(cowl, lambda o: folds(o, 0.012, 14, 1.8, seed=6.0), scarf_m, decimate=0.35, subdiv=1))
    hood = loft("Hood", [(0, 0.1, 1.56, 0.11, 0.05), (0, 0.13, 1.5, 0.15, 0.06), (0, 0.14, 1.42, 0.13, 0.05), (0, 0.12, 1.36, 0.07, 0.03)], seg=20)
    solidify(hood, 0.01)
    lows.append(make_part(hood, lambda o: folds(o, 0.01, 12, 0.8, seed=12.0), scarf_m, decimate=0.6, subdiv=2))
    lows.append(make_part(ring("Belt", 1.0, 0.205, 0.17, 0.05), None, leather_m, subdiv=0))
    lows.append(make_part(box("Buckle", (0, -0.175, 1.0), (0.05, 0.012, 0.045)), None, iron_m, subdiv=0))
    for x, y in ((0.15, -0.12), (-0.17, -0.09), (0.2, 0.02)):
        pouch = box("Pouch", (x, y - 0.015, 0.93), (0.08, 0.04, 0.1), bevel=0.012)
        pouch.rotation_euler.z = math.atan2(x, -y) * 0.6
        apply_mods(pouch)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        lows.append(make_part(pouch, lambda o: folds(o, 0.003, 25, 1.0, seed=x * 10), leather_m, subdiv=1))
    for sx in (-1, 1):
        lows.append(make_part(strap(body, "Bandolier", (0, 0, 1.25), (sx * 0.62, 0, -0.78), 0.045, 0.06 + 0.004 * sx), None, dark_leather, decimate=0.5, subdiv=0))
    for s in (-1, 1):
        bracer = shell(body, "Bracer", lambda c, s=s: 0.5 < c.x * s < 0.68 and c.z > 1.3, lambda co: 0.02, cuts=(((s * 0.5, 0, 0), (s, 0, 0)), ((s * 0.67, 0, 0), (-s, 0, 0))))
        solidify(bracer, 0.006)
        lows.append(make_part(bracer, lambda o: folds(o, 0.003, 18, 1.0, seed=11.0), dark_leather, decimate=0.6))
    quiver = loft("Quiver", [(0.1, 0.2, 1.5, 0.045, 0.045), (0.16, 0.2, 0.95, 0.04, 0.04)], seg=12, cap_top=False)
    for o in [quiver]:
        solidify(o, 0.006)
    lows.append(make_part(quiver, None, leather_m, subdiv=1, bone="DEF-spine.003"))
    for i in range(5):
        a = i * 1.3
        p = Vector((0.1 + 0.02 * math.cos(a), 0.2 + 0.02 * math.sin(a), 1.5))
        lows.append(make_part(rod("Bolt", p - Vector((0, 0, 0.1)), p + Vector((0.004 * i, 0, 0.12)), 0.004, verts=5), None, wood_m, subdiv=0, bone="DEF-spine.003"))
        lows.append(make_part(box("Fletch", p + Vector((0.004 * i, 0, 0.1)), (0.002, 0.02, 0.04), bevel=0), None, scarf_m, subdiv=0, bone="DEF-spine.003"))
    hair_m = strands("Ponytail", (0.09, 0.07, 0.06))
    for part, m in ponytail(rig, hair_m):
        lows.append(make_part(part, None, m or dark_leather, subdiv=1, bone="DEF-head"))
    quats = hold_pose()
    apply_hold(quats)
    mats = posed_matrices(rig, quats)
    hand_r, rest_r = mats["DEF-hand.R"]
    grip = hand_r @ Vector((0, 0.05, 0.0))
    fore = grip + Vector((0.1, -1.0, -0.12)).normalized()
    back = rest_r @ hand_r.inverted()
    for p, m, sub in crossbow((wood_m, iron_m, linen_m), grip, fore):
        p.matrix_world = back @ p.matrix_world
        bpy.ops.object.select_all(action="DESELECT")
        p.select_set(True)
        bpy.context.view_layer.objects.active = p
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        lows.append(make_part(p, None, m, subdiv=sub, bone="DEF-hand.R"))
    bands = armbands(body)
    ref = copy_obj(body, "BodyRef")
    hide_body(body, lambda c: c.z > 1.5 or abs(c.x) > 0.62)
    outfit = bake_outfit("chasseur", lows, extra_ao=[body] + b["hair"])
    decimate(body, 0.42)
    for h in b["hair"]:
        decimate(h, 0.5 if h.name.startswith("Eyebrows") else 0.65)
    skin_outfit(outfit, lows, ref, rig)
    skin_outfit(bands, [], ref, rig)
    objs = [body, b["eyes"]] + b["hair"] + [outfit, bands]
    assemble("Chasseur", rig, objs, scale=1.8 / 1.83)
    export("char_chasseur.gltf", rig)


BUILDERS = {"chasseur": chasseur}

if __name__ == "__main__":
    for key, build in BUILDERS.items():
        if ONLY is None or key in ONLY:
            build()
