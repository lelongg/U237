import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import bmesh  # noqa: E402
import numpy as np  # noqa: E402
import survivors  # noqa: E402
import ubc  # noqa: E402
from mathutils import Matrix, Quaternion, Vector, noise  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
OUT = Path(ARGS[0] if ARGS else "game/assets")
ONLY = ARGS[1].split(",") if len(ARGS) > 1 else None
BAKE_TEX = Path(__file__).resolve().parent / "textures" / "bake"
ATLAS = 1024
BUDGET = 15000
SHARED_SIZE = 1024
REPORT_DIR = __import__("os").environ.get("HERO_REPORT")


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
        p = root + Vector((0, 0.09 * t, -length * t))
        rings.append((p.x, p.y, p.z, r, r * 0.85))
    tail = loft("Ponytail", rings, seg=10, cap_top=True)
    tie = ring("HairTie", root.z - 0.02, 0.022, 0.02, 0.015, cy=root.y + 0.003, seg=10)
    tie.location.x = root.x
    return [(tail, mat), (tie, None)]


def fabric(name, tint, texture=None, tile=0.4, roughness=0.85, metallic=0.0, dirt=0.35, wear=0.0, cloth=0.0, decal=None):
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
        for scale, spread in ((1.0 / tile, 0.22), (0.25 / tile, 0.16)):
            color = _weave(tree, color, _tex_node(tree, BAKE_TEX / f"{texture}_diff.jpg", coords, scale), texture, spread)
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
    if cloth:
        color = _worn_cloth(tree, coords, geo, color, tint)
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
    if decal:
        color = _decal(tree, coords, color, *decal)
    tree.links.new(color, bsdf.inputs["Base Color"])
    return mat


_STATS = {}


def _stats(texture):
    if texture not in _STATS:
        from PIL import Image

        with Image.open(BAKE_TEX / f"{texture}_diff.jpg") as img:
            rgb = np.asarray(img.convert("RGB"), dtype=np.float32) / 255.0
        lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
        gray = lin @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
        _STATS[texture] = (float(gray.mean()), max(float(gray.std()), 0.002))
    return _STATS[texture]


def _mix(tree, mode, fac, a, b):
    node = tree.nodes.new("ShaderNodeMix")
    node.data_type = "RGBA"
    node.blend_type = mode
    if isinstance(fac, float):
        node.inputs[0].default_value = fac
    else:
        tree.links.new(fac, node.inputs[0])
    for socket, value in ((6, a), (7, b)):
        if isinstance(value, tuple):
            node.inputs[socket].default_value = value
        else:
            tree.links.new(value, node.inputs[socket])
    return node.outputs[2]


def _weave(tree, color, tex, texture, spread):
    mean, std = _stats(texture)
    gray = tree.nodes.new("ShaderNodeRGBToBW")
    tree.links.new(tex.outputs["Color"], gray.inputs["Color"])
    norm = tree.nodes.new("ShaderNodeMapRange")
    norm.clamp = True
    norm.inputs["From Min"].default_value = mean - 2.5 * std
    norm.inputs["From Max"].default_value = mean + 2.5 * std
    norm.inputs["To Min"].default_value = 1.0 - 2.5 * spread
    norm.inputs["To Max"].default_value = 1.0 + 2.5 * spread
    tree.links.new(gray.outputs["Val"], norm.inputs["Value"])
    return _mix(tree, "MULTIPLY", 1.0, color, norm.outputs["Result"])


def _worn_cloth(tree, coords, geo, color, tint):
    fade = tree.nodes.new("ShaderNodeTexNoise")
    fade.inputs["Scale"].default_value = 2.5
    fade.inputs["Detail"].default_value = 8.0
    fade.inputs["Roughness"].default_value = 0.65
    tree.links.new(coords, fade.inputs["Vector"])
    amount = tree.nodes.new("ShaderNodeMapRange")
    amount.inputs["From Min"].default_value = 0.42
    amount.inputs["From Max"].default_value = 0.72
    amount.inputs["To Min"].default_value = 0.0
    amount.inputs["To Max"].default_value = 0.5
    tree.links.new(fade.outputs["Fac"], amount.inputs["Value"])
    lum = sum(tint) / 3.0
    faded = tuple(0.55 * c + 0.45 * max(0.45, lum * 1.6) for c in tint)
    color = _mix(tree, "MIX", amount.outputs["Result"], color, (*linear(faded), 1.0))
    ridge = tree.nodes.new("ShaderNodeMapRange")
    ridge.inputs["From Min"].default_value = 0.46
    ridge.inputs["From Max"].default_value = 0.56
    ridge.inputs["To Min"].default_value = 0.65
    ridge.inputs["To Max"].default_value = 1.3
    tree.links.new(geo.outputs["Pointiness"], ridge.inputs["Value"])
    return _mix(tree, "MULTIPLY", 1.0, color, ridge.outputs["Result"])


def _decal(tree, coords, color, path, center, size):
    sep = tree.nodes.new("ShaderNodeSeparateXYZ")
    tree.links.new(coords, sep.inputs["Vector"])
    comb = tree.nodes.new("ShaderNodeCombineXYZ")
    tree.links.new(sep.outputs["X"], comb.inputs["X"])
    tree.links.new(sep.outputs["Z"], comb.inputs["Y"])
    mapping = tree.nodes.new("ShaderNodeMapping")
    mapping.vector_type = "TEXTURE"
    mapping.inputs["Location"].default_value = (center[0] - size / 2, center[1] - size / 2, 0.0)
    mapping.inputs["Scale"].default_value = (size, size, 1.0)
    tree.links.new(comb.outputs["Vector"], mapping.inputs["Vector"])
    img = tree.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.get(path.name) or bpy.data.images.load(str(path))
    img.extension = "CLIP"
    tree.links.new(mapping.outputs["Vector"], img.inputs["Vector"])
    back = tree.nodes.new("ShaderNodeMath")
    back.operation = "GREATER_THAN"
    back.inputs[1].default_value = 0.05
    tree.links.new(sep.outputs["Y"], back.inputs[0])
    fac = tree.nodes.new("ShaderNodeMath")
    fac.operation = "MULTIPLY"
    tree.links.new(img.outputs["Alpha"], fac.inputs[0])
    tree.links.new(back.outputs[0], fac.inputs[1])
    worn = tree.nodes.new("ShaderNodeMix")
    worn.data_type = "RGBA"
    worn.blend_type = "MULTIPLY"
    worn.inputs[0].default_value = 1.0
    tree.links.new(img.outputs["Color"], worn.inputs[6])
    tree.links.new(color, worn.inputs[7])
    boost = tree.nodes.new("ShaderNodeMix")
    boost.data_type = "RGBA"
    boost.blend_type = "MIX"
    boost.inputs[0].default_value = 0.65
    tree.links.new(img.outputs["Color"], boost.inputs[6])
    tree.links.new(worn.outputs[2], boost.inputs[7])
    mix = tree.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MIX"
    tree.links.new(fac.outputs[0], mix.inputs[0])
    tree.links.new(color, mix.inputs[6])
    tree.links.new(boost.outputs[2], mix.inputs[7])
    return mix.outputs[2]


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
        keep_borders(low)
        mod = low.modifiers.new("Dec", "DECIMATE")
        mod.ratio = decimate
        mod.vertex_group = "Borders"
        mod.invert_vertex_group = True
        mod.vertex_group_factor = 1.0
        apply_mods(low)
        low.vertex_groups.remove(low.vertex_groups["Borders"])
    low["high"] = high.name
    low.data.calc_loop_triangles()
    print(f"  part {low.name}: {len(low.data.loop_triangles)} tris")
    if bone:
        low["bone"] = bone
    return low


def keep_borders(obj):
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    border = {v.index for e in bm.edges if e.is_boundary for v in e.verts}
    ring = {n.index for v in bm.verts if v.index in border for e in v.link_edges for n in e.verts}
    bm.free()
    group = obj.vertex_groups.new(name="Borders")
    group.add(sorted(border | ring), 1.0, "REPLACE")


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


def drape(obj, colliders, pin_above, frames=36, stiffness=8.0, clearance=0.012):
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
        c.collision.thickness_outer = clearance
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


def draped_skirt(name, rings, hem, colliders, seed=0.0, slit=0.025, split=0.82, clearance=0.03, opening=0.0):
    skirt = loft(name, rings, seg=40)
    sub = skirt.modifiers.new("Sub", "SUBSURF")
    sub.levels = 2
    apply_mods(skirt)
    ragged_hem(skirt, hem, depth=0.2, amount=0.6, seed=seed)
    bm = bmesh.new()
    bm.from_mesh(skirt.data)
    cut = []
    for f in bm.faces:
        c = f.calc_center_median()
        if (c.z < split and abs(c.x) < slit) or (c.y < 0 and abs(c.x) < opening and c.z < rings[0][2] - 0.06):
            cut.append(f)
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    bm.to_mesh(skirt.data)
    bm.free()
    drape(skirt, colliders, rings[0][2] - 0.07, frames=30, clearance=clearance)
    return skirt


def strap(body, name, center, normal, width, offset=0.03, keep=lambda p: abs(p.x) < 0.25 and p.z > 0.9):
    n = Vector(normal).normalized()
    c = Vector(center)
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bm.normal_update()
    res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=c, plane_no=n)
    bm.verts.index_update()
    bm.normal_update()
    edges = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
    index, verts, faces = {}, [], []

    def pair(v):
        if v.index not in index:
            p = v.co + v.normal * offset
            index[v.index] = len(verts)
            verts.extend([tuple(p - n * width / 2), tuple(p + n * width / 2)])
        return index[v.index]

    for e in edges:
        a, b = e.verts
        if not (keep(a.co) and keep(b.co)):
            continue
        i, j = pair(a), pair(b)
        faces.append((i, j, j + 1, i + 1))
    bm.free()
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    del res
    mesh.validate()
    obj = link(bpy.data.objects.new(name, mesh))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    solidify(obj, 0.006)
    return obj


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


def shoe(name, side, length=0.27, width=0.055, height=0.1, heel_y=0.075, seg=12, steps=10, toe=0.55, drop=0.62):
    x0 = side * 0.089
    verts, faces = [], []
    for i in range(steps + 1):
        t = i / steps
        y = heel_y - length * t
        w = width * (0.75 + 0.45 * math.sin(math.pi * min(1.0, t * 1.25)) ** 0.7) * (1.0 - toe * max(0.0, t - 0.8) / 0.2)
        h = height * (1.0 - drop * max(0.0, t - 0.3) / 0.7) * (1.0 - 0.3 * max(0.0, t - 0.9) / 0.1)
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


FACE = {
    "nose": ((0.0, -0.12, 0.05), 0.032, (0.0, -1.0, -0.2)),
    "nose_width": ((0.0, -0.115, 0.04), 0.022, "x"),
    "brow": ((0.0, -0.1, 0.1), 0.05, (0.0, -1.0, 0.0)),
    "cheekbones": ((0.055, -0.075, 0.065), 0.03, "x"),
    "hollow": ((0.05, -0.075, 0.025), 0.028, "x"),
    "jaw": ((0.055, -0.035, -0.015), 0.045, "x"),
    "chin": ((0.0, -0.105, -0.025), 0.03, (0.0, -0.8, -0.6)),
    "skull": ((0.0, 0.02, 0.15), 0.09, "r"),
}


def face_shape(objs, rig, **amounts):
    h = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    for obj in objs:
        for v in obj.data.vertices:
            rel = v.co - h
            if rel.z < -0.13:
                continue
            d = Vector()
            for key, amount in amounts.items():
                c, r, mode = FACE[key]
                for sx in ((-1, 1) if c[0] else (1,)):
                    center = Vector((c[0] * sx, c[1], c[2]))
                    w = math.exp(-((rel - center).length ** 2) / (r * r))
                    if w < 0.01:
                        continue
                    if mode == "x":
                        d.x += math.copysign(1.0, rel.x) * amount * w
                    elif mode == "r":
                        d += (rel - center).normalized() * amount * w
                    else:
                        d += Vector(mode).normalized() * amount * w
            v.co += d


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
    mat.use_backface_culling = False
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
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Bake")
    scene.world.light_settings.distance = 0.08
    _bake("AO", low, [], images["ao"], 48)
    color = _pixels(images["color"])
    ao = _pixels(images["ao"])[:, :1]
    color[:, :3] *= 0.45 + 0.55 * ao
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


SKIRT = {"angles": (0, 36, 72, 108, 144, 180, 232, 308), "joints": 4, "top": 0.97, "hem": 0.32, "rx": (0.2, 0.31), "ry": (0.16, 0.24), "cy": 0.02}


def _skirt_point(a, t):
    rx = SKIRT["rx"][0] + (SKIRT["rx"][1] - SKIRT["rx"][0]) * t
    ry = SKIRT["ry"][0] + (SKIRT["ry"][1] - SKIRT["ry"][0]) * t
    return Vector((math.cos(a) * rx, SKIRT["cy"] + math.sin(a) * ry, SKIRT["top"] + (SKIRT["hem"] - SKIRT["top"]) * t))


def skirt_rig(rig):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones
    joints = SKIRT["joints"]
    for i, degrees in enumerate(SKIRT["angles"]):
        a = math.radians(degrees)
        parent = bones["DEF-hips"]
        for j in range(joints):
            b = bones.new(f"Skirt{i}_{j}")
            b.head = _skirt_point(a, j / joints)
            b.tail = _skirt_point(a, (j + 1) / joints)
            b.roll = 0.0
            b.parent = parent
            b.use_connect = j > 0
            b.use_deform = True
            parent = b
    bpy.ops.object.mode_set(mode="OBJECT")
    for pb in rig.pose.bones:
        if pb.name.startswith("Skirt"):
            pb.rotation_mode = "QUATERNION"


TWIST = (("DEF-forearm.L", "DEF-hand.L"), ("DEF-forearm.R", "DEF-hand.R"))


def twist_rig(rig):
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    bones = rig.data.edit_bones
    for arm, _ in TWIST:
        src = bones[arm]
        b = bones.new(arm.replace("forearm", "forearm_twist"))
        b.head = src.head.copy()
        b.tail = src.tail.copy()
        b.roll = src.roll
        b.parent = src
        b.use_deform = True
    bpy.ops.object.mode_set(mode="OBJECT")
    for arm, _ in TWIST:
        rig.pose.bones[arm.replace("forearm", "forearm_twist")].rotation_mode = "QUATERNION"


def twist_weights(obj, rig):
    for arm, _ in TWIST:
        bone = rig.data.bones[arm]
        head = rig.matrix_world @ bone.head_local
        axis = rig.matrix_world @ bone.tail_local - head
        src = obj.vertex_groups.get(arm)
        if src is None:
            continue
        name = arm.replace("forearm", "forearm_twist")
        dst = obj.vertex_groups.get(name) or obj.vertex_groups.new(name=name)
        for v in obj.data.vertices:
            for g in v.groups:
                if g.group != src.index or g.weight <= 0.0:
                    continue
                t = max(0.0, min(1.0, ((v.co - head).dot(axis) / axis.length_squared - 0.15) / 0.85))
                share = t * t * (3.0 - 2.0 * t)
                w = g.weight
                src.add([v.index], w * (1.0 - share), "REPLACE")
                dst.add([v.index], w * share, "REPLACE")


def bake_twist():
    for action in bpy.data.actions:
        bag = _channels(action)
        for arm, hand in TWIST:
            path = f'pose.bones["{hand}"].rotation_quaternion'
            curves = sorted((fc for fc in bag.fcurves if fc.data_path == path), key=lambda fc: fc.array_index)
            if len(curves) != 4:
                continue
            frames = sorted({kp.co[0] for fc in curves for kp in fc.keyframe_points})
            name = arm.replace("forearm", "forearm_twist")
            target = f'pose.bones["{name}"].rotation_quaternion'
            new = [bag.fcurves.new(target, index=i, group_name=name) for i in range(4)]
            for f in frames:
                q = Quaternion([fc.evaluate(f) for fc in curves])
                twist = Quaternion((q.w, 0.0, q.y, 0.0)).normalized()
                for i in range(4):
                    new[i].keyframe_points.insert(f, twist[i])


def skirt_weights(low, ids):
    angles = [math.radians(d) for d in SKIRT["angles"]]
    n, joints = len(angles), SKIRT["joints"]
    hips = low.vertex_groups["DEF-hips"]
    chain = [[low.vertex_groups[f"Skirt{i}_{j}"] for j in range(joints)] for i in range(n)]
    for g in low.vertex_groups:
        g.remove(ids)
    span = SKIRT["top"] - SKIRT["hem"]
    high = [v for v in ids if low.data.vertices[v].co.z > SKIRT["top"] + 0.03]
    if high:
        cape_weights(low, high)
    for v in ids:
        co = low.data.vertices[v].co
        if co.z > SKIRT["top"] + 0.03:
            continue
        a = math.atan2(co.y - SKIRT["cy"], co.x) % math.tau
        k0 = max((i for i in range(n) if angles[i] <= a), default=n - 1)
        lo, hi = angles[k0], angles[(k0 + 1) % n] + (math.tau if k0 == n - 1 else 0.0)
        f = min(1.0, max(0.0, ((a if a >= lo else a + math.tau) - lo) / (hi - lo)))
        s = max(0.0, (SKIRT["top"] - co.z) / span * joints)
        heights = [(None, max(0.0, 1.0 - abs(s + 0.5)))] + [(j, max(0.0, 1.0 - abs(s - j - 0.5))) for j in range(joints)]
        if s >= joints - 0.5:
            heights = [(joints - 1, 1.0)]
        total = sum(w for _, w in heights) or 1.0
        for j, w in heights:
            w /= total
            if w <= 0.0:
                continue
            if j is None:
                hips.add([v], w, "ADD")
                continue
            for c, cw in ((k0, 1.0 - f), ((k0 + 1) % n, f)):
                if cw > 0.0:
                    chain[c][j].add([v], w * cw, "ADD")


def skin_outfit(low, lows, body, rig):
    pinned = {}
    skirts = []
    capes = []
    tails = []
    smoothed = []
    spans = []
    sided = []
    offset = 0
    for o in lows:
        n = len(o.data.vertices)
        if o.get("span"):
            spans.append((range(offset, offset + n), tuple(o["span"])))
        if o.get("legs") or o.get("side"):
            sided.append((range(offset, offset + n), float(o.get("side", 0.0))))
        if o.get("smooth"):
            smoothed.extend(range(offset, offset + n))
        if o.get("bone"):
            pinned.setdefault(o["bone"], []).extend(range(offset, offset + n))
        if o.get("skirt"):
            skirts.extend(range(offset, offset + n))
        if o.get("cape"):
            capes.extend(range(offset, offset + n))
        if o.get("tail"):
            tails.extend(range(offset, offset + n))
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
    if smoothed:
        smooth_skin(low, smoothed)
    for bone, ids in pinned.items():
        for g in low.vertex_groups:
            g.remove(ids)
        low.vertex_groups[bone].add(ids, 1.0, "REPLACE")
    for ids, side in sided:
        one_side(low, ids, side)
    for ids, (z0, z1) in spans:
        for i in ids:
            t = min(1.0, max(0.0, (low.data.vertices[i].co.z - z0) / (z1 - z0)))
            low.vertex_groups["DEF-spine.003"].add([i], t, "REPLACE")
            low.vertex_groups["DEF-spine.001"].add([i], 1.0 - t, "REPLACE")
    if skirts:
        skirt_weights(low, skirts)
    if capes:
        cape_weights(low, capes)
    if tails:
        tail_weights(low, tails, rig)


def one_side(low, ids, side):
    names = {g.index: g.name for g in low.vertex_groups}
    for i in ids:
        v = low.data.vertices[i]
        s = side or (1.0 if v.co.x > 0 else -1.0)
        wrong = ".R" if s > 0 else ".L"
        keep = {names[g.group]: g.weight for g in v.groups if g.weight > 0.0 and not names[g.group].endswith(wrong)}
        for g in list(v.groups):
            if names[g.group].endswith(wrong):
                low.vertex_groups[names[g.group]].remove([i])
        total = sum(keep.values())
        if total <= 1e-4:
            keep, total = {("DEF-thigh" if v.co.z > 0.5 else "DEF-shin") + (".L" if s > 0 else ".R"): 1.0}, 1.0
        for name, w in keep.items():
            low.vertex_groups[name].add([i], w / total, "REPLACE")


def smooth_skin(low, ids, repeat=12):
    for items in (low.data.vertices, low.data.edges, low.data.polygons):
        for item in items:
            item.select = False
    for i in ids:
        low.data.vertices[i].select = True
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.object.vertex_group_smooth(group_select_mode="ALL", factor=0.5, repeat=repeat)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    bpy.ops.object.mode_set(mode="OBJECT")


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
    detail_textures(OUT / "textures")


def detail_textures(tex_dir, texture="caban", size=512):
    from PIL import Image

    with Image.open(BAKE_TEX / f"{texture}_diff.jpg") as img:
        gray = np.asarray(img.convert("L").resize((size, size), Image.LANCZOS), dtype=np.float32) / 255.0
    gray = 0.8 + (gray - gray.mean()) / max(gray.std(), 1e-3) * 0.11
    Image.fromarray((np.clip(gray, 0.0, 1.0) * 255).astype(np.uint8)).convert("RGB").save(tex_dir / "detail_cloth_alb.png", optimize=True)
    with Image.open(BAKE_TEX / f"{texture}_nor.jpg") as img:
        nor = np.asarray(img.convert("RGB").resize((size, size), Image.LANCZOS), dtype=np.float32) / 127.5 - 1.0
    nor[..., :2] *= 2.5
    nor /= np.linalg.norm(nor, axis=2, keepdims=True)
    Image.fromarray(((nor + 1.0) * 127.5).clip(0, 255).astype(np.uint8)).save(tex_dir / "detail_cloth_nor.png", optimize=True)


def shrink_shared(tex_dir):
    from PIL import Image

    for path in tex_dir.glob("T_*.png"):
        with Image.open(path) as img:
            if img.width <= SHARED_SIZE:
                continue
            small = img.resize((SHARED_SIZE, SHARED_SIZE), Image.LANCZOS)
        small.save(path, optimize=True)


def armbands(body, offset=0.036):
    band = bpy.data.materials.new("PlayerColor")
    band.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.8
    sides = []
    for s in (-1, 1):
        cuts = (((s * 0.3, 0, 0), (s, 0, 0)), ((s * 0.37, 0, 0), (-s, 0, 0)))
        sides.append(shell(body, "Armbands", lambda c, s=s: 0.28 < c.x * s < 0.39 and c.z > 1.3, lambda co: offset, cuts=cuts))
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


def _frame(origin, forward, up):
    y = forward.normalized()
    x = y.cross(up).normalized()
    z = x.cross(y).normalized()
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = origin
    return m


def _palm(m):
    return m.translation + m.col[1].xyz * 0.06


def ik_hold(rig, grip, axis, fore_u=0.22):
    aim = bpy.data.actions["Pistol_Aim_Neutral"]
    start = _pose_quats(aim, aim.frame_range[0])
    for name in list(start):
        if name.startswith("DEF-f_index") and name.replace("index", "middle") in start:
            start[name] = start[name.replace("index", "middle")]
    for name, q in list(start.items()):
        if name.endswith(".R") and ("f_" in name or "thumb" in name):
            start[name[:-2] + ".L"] = Quaternion((q.w, q.x, -q.y, -q.z))
    mats = posed_matrices(rig, start)
    hand_aim = mats["DEF-hand.R"][0]
    gun_aim = _frame(_palm(hand_aim), Vector((0, -1, 0)), Vector((0, 0, 1)))
    grip_rel = hand_aim.inverted() @ gun_aim
    gun = _frame(grip, axis, Vector((0, 0, 1)))
    want_r = gun @ grip_rel.inverted()
    side = gun.col[0].xyz
    up = gun.col[2].xyz
    rest_l = rig.matrix_world @ rig.data.bones["DEF-hand.L"].matrix_local
    palm_l = (rest_l.to_3x3().inverted() @ Vector((0, 0, -1))).normalized()
    fingers = (side * 0.8 + axis * 0.2).normalized()
    if fingers.x > 0:
        fingers = -fingers
    want_l = _orient(palm_l, fingers, up)
    want_l.translation = grip + axis * fore_u - up * 0.035 - want_l.col[1].xyz * 0.06
    def solve(want_r):
        for pb in rig.pose.bones:
            pb.rotation_quaternion = start.get(pb.name, Quaternion())
        empties = []
        for side_name, want in (("R", want_r), ("L", want_l)):
            e = link(bpy.data.objects.new(f"IK_{side_name}", None))
            e.location = want.translation
            empties.append(e)
            c = rig.pose.bones[f"DEF-forearm.{side_name}"].constraints.new("IK")
            c.target = e
            c.chain_count = 2
            c.use_tail = True
        bpy.context.view_layer.update()
        solved = dict(start)
        for name in ("DEF-upper_arm.R", "DEF-forearm.R", "DEF-upper_arm.L", "DEF-forearm.L"):
            pb = rig.pose.bones[name]
            solved[name] = rig.convert_space(pose_bone=pb, matrix=pb.matrix, from_space="POSE", to_space="LOCAL").to_quaternion()
        for side_name in ("R", "L"):
            pb = rig.pose.bones[f"DEF-forearm.{side_name}"]
            pb.constraints.remove(pb.constraints[0])
        for e in empties:
            bpy.data.objects.remove(e)
        for name, q in solved.items():
            rig.pose.bones[name].rotation_quaternion = q
        bpy.context.view_layer.update()
        return solved

    def local(pb, want):
        m = rig.matrix_world.inverted() @ want
        m.translation = pb.matrix.translation
        return rig.convert_space(pose_bone=pb, matrix=m, from_space="POSE", to_space="LOCAL").to_quaternion()

    def strain(q):
        twist = abs(2.0 * math.atan2(q.y, q.w))
        twist = min(twist, math.tau - twist)
        swing = Quaternion((q.w, 0.0, q.y, 0.0)).normalized().inverted() @ q
        bend = abs(2.0 * math.acos(min(1.0, abs(swing.w))))
        return twist + 2.0 * max(0.0, bend - math.radians(50))

    pb_r = rig.pose.bones["DEF-hand.R"]
    chosen = None
    for roll in range(-90, 91, 15):
        turn = Matrix.Translation(grip) @ Matrix.Rotation(math.radians(roll), 4, axis) @ Matrix.Translation(-grip)
        cand = turn @ want_r
        solved = solve(cand)
        q = local(pb_r, cand)
        score = strain(q) + 0.003 * abs(roll)
        if chosen is None or score < chosen[0]:
            chosen = (score, cand, roll)
    want_r = chosen[1]
    quats = solve(want_r)
    pb_l = rig.pose.bones["DEF-hand.L"]
    best = None
    for roll in range(-80, 81, 10):
        for yaw in range(-40, 41, 10):
            f = Quaternion(up, math.radians(yaw)) @ fingers
            palm = Quaternion(f, math.radians(roll)) @ up
            cand = _orient(palm_l, f, palm)
            q = local(pb_l, cand)
            score = strain(q) + 0.004 * abs(roll)
            if best is None or score < best[0]:
                best = (score, q, roll, yaw)
    quats["DEF-hand.L"] = best[1]
    pb_l.rotation_quaternion = best[1]
    quats["DEF-hand.R"] = local(pb_r, want_r)
    pb_r.rotation_quaternion = quats["DEF-hand.R"]
    bpy.context.view_layer.update()
    print(f"  hold: wrist strain right {math.degrees(strain(quats['DEF-hand.R'])):.0f} deg (roll {chosen[2]}), left {math.degrees(strain(best[1])):.0f} deg (roll {best[2]}, yaw {best[3]})")
    got_r = rig.matrix_world @ rig.pose.bones["DEF-hand.R"].matrix
    got_l = rig.matrix_world @ rig.pose.bones["DEF-hand.L"].matrix
    print(f"  hold: right hand off {(got_r.translation - want_r.translation).length:.3f} m, left hand off {(got_l.translation - want_l.translation).length:.3f} m")
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
    bpy.context.view_layer.update()
    return quats


def _orient(palm_local, fingers, palm_dir):
    y_local = Vector((0, 1, 0))
    q = (palm_local - y_local * palm_local.dot(y_local)).normalized()
    src = Matrix((y_local, q, y_local.cross(q))).transposed()
    p = (palm_dir - fingers * palm_dir.dot(fingers)).normalized()
    dst = Matrix((fingers, p, fingers.cross(p))).transposed()
    return (dst @ src.inverted()).to_4x4()


def apply_hold(quats, actions=HOLD_ACTIONS):
    for name in actions:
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
    nut = at(0.15, 0, 0.03)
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


LEAN = {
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


def start():
    rig, man = survivors.load_library()
    bpy.data.objects.remove(man)
    return rig


def leg_band(body, name, side, levels, seg=20):
    from mathutils.bvhtree import BVHTree

    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    rings = []
    for z, off in levels:
        c = Vector((side * 0.095, 0.037, z))
        ring_pts = []
        for j in range(seg):
            a = math.tau * j / seg
            d = Vector((math.cos(a), math.sin(a), 0.0))
            hit = bvh.ray_cast(c, d, 0.2)[0]
            r = min((hit - c).length, 0.085) if hit else 0.05
            p = c + d * (r + off)
            p.x = side * max(side * p.x, 0.012)
            ring_pts.append(p)
        rings.append(ring_pts)
    verts = [tuple(p) for ring_pts in rings for p in ring_pts]
    faces = [(i * seg + j, i * seg + (j + 1) % seg, (i + 1) * seg + (j + 1) % seg, (i + 1) * seg + j) for i in range(len(rings) - 1) for j in range(seg)]
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    obj = link(bpy.data.objects.new(name, mesh))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


def legs(body, lows, trouser_m, boot_m, top=1.02, sole_m=None, buckle_m=None):
    tuck = 0.32 if sole_m is None else 0.39
    lows.append(make_part(shell(body, "Trousers", lambda c: tuck - 0.02 < c.z < top and not (abs(c.x) < 0.03 and c.z < 0.85), lambda co: 0.014 if co.z > 0.8 else min(0.014, 0.6 * abs(co.x)), cuts=(((0, 0, tuck), (0, 0, 1)),), smooth_iter=15), lambda o: folds(o, 0.01, 11, 0.35), trouser_m, decimate=0.27))
    lows[-1]["legs"] = True
    if sole_m is None:
        boots = shell(body, "Boots", lambda c: 0.07 < c.z < 0.46, lambda co: 0.022 + 0.012 * max(0.0, co.z - 0.3) / 0.16, cuts=(((0, 0, 0.45), (0, 0, -1)), ((0, 0, 0.09), (0, 0, 1))))
        lows.append(make_part(boots, lambda o: folds(o, 0.006, 14, 1.6, seed=3.0), boot_m, decimate=0.35))
        for side in (-1, 1):
            lows.append(make_part(shoe("Shoe", side), lambda o: folds(o, 0.003, 18, 1.0, seed=5.0), boot_m, decimate=0.35, subdiv=1))
        return
    boots = shell(body, "Boots", lambda c: 0.07 < c.z < 0.42, lambda co: 0.022 + 0.008 * max(0.0, co.z - 0.3) / 0.12, cuts=(((0, 0, 0.415), (0, 0, -1)), ((0, 0, 0.09), (0, 0, 1))))
    lows.append(make_part(boots, lambda o: folds(o, 0.005, 16, 1.4, seed=3.0), boot_m, decimate=0.35))
    lows[-1]["legs"] = True
    for side in (-1, 1):
        cuff = leg_band(body, "BootCuff", side, [(0.375, 0.03), (0.4, 0.036), (0.44, 0.042), (0.47, 0.05)], seg=16)
        ragged_hem(cuff, 0.39, depth=0.015, amount=0.35, seed=9.0 + side, freq=9.0)
        solidify(cuff, 0.006)
        lows.append(make_part(cuff, lambda o: folds(o, 0.004, 20, 1.0, seed=7.0), boot_m, subdiv=2))
        lows[-1]["side"] = float(side)
        for z, off in ((0.2, 0.029), (0.31, 0.031)):
            band = leg_band(body, "BootStrap", side, [(z - 0.012, off), (z + 0.012, off)], seg=12)
            solidify(band, 0.004)
            lows.append(make_part(band, None, sole_m, subdiv=1))
            lows[-1]["side"] = float(side)
            out = 0.095 + {0.2: 0.038, 0.31: 0.056}[z] + off + 0.004
            lows.append(make_part(box("BootBuckle", (side * out, 0.037, z), (0.008, 0.032, 0.03), bevel=0.003), None, buckle_m, subdiv=0))
    for side in (-1, 1):
        lows.append(make_part(shoe("Shoe", side, length=0.275, width=0.058, height=0.105, toe=0.18, drop=0.5), lambda o: folds(o, 0.003, 18, 1.0, seed=5.0), boot_m, decimate=0.25, subdiv=1))
        lows.append(make_part(shoe("Sole", side, length=0.29, width=0.064, height=0.026, heel_y=0.083, toe=0.18, drop=0.0), None, sole_m, decimate=0.2, subdiv=0))
        lows.append(make_part(box("Heel", (side * 0.089, 0.047, 0.018), (0.068, 0.062, 0.036), bevel=0.004), None, sole_m, subdiv=0))


def pin_to_hand(rig, quats, build):
    mats = posed_matrices(rig, quats)
    hand_r, rest_r = mats["DEF-hand.R"]
    back = rest_r @ hand_r.inverted()
    out = []
    for p, m, sub in build(hand_r):
        p.matrix_world = back @ p.matrix_world
        bpy.ops.object.select_all(action="DESELECT")
        p.select_set(True)
        bpy.context.view_layer.objects.active = p
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        out.append(make_part(p, None, m, subdiv=sub, bone="DEF-hand.R"))
    return out


CLIP_ACTIONS = ("Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Death01")


def _signed(bvh, mesh):
    out = np.full(len(mesh.vertices), 1.0, dtype=np.float32)
    faces = np.full(len(mesh.vertices), -1, dtype=np.int32)
    for v in mesh.vertices:
        loc, normal, index, _ = bvh.find_nearest(v.co, 0.08)
        if loc is not None:
            out[v.index] = (v.co - loc).dot(normal)
            faces[v.index] = index
    return out, faces


def clip_report(key, rig, outfit, ref, names, kinds, visible, step=3):
    import json
    from mathutils.bvhtree import BVHTree

    mods = [o.modifiers.new("ClipArm", "ARMATURE") for o in (outfit, ref)]
    for m in mods:
        m.object = rig
    shown = np.array([visible(p.center) for p in ref.data.polygons], dtype=bool)
    part = np.zeros(len(outfit.data.vertices), dtype=np.int32)
    ids = np.empty(len(outfit.data.polygons), dtype=np.int32)
    outfit.data.attributes["part"].data.foreach_get("value", ids)
    for poly, i in zip(outfit.data.polygons, ids):
        part[list(poly.vertices)] = i
    loose = np.array([kinds[i] == "loose" for i in part], dtype=bool)
    rigid = np.array([kinds[i] == "rigid" for i in part], dtype=bool)
    spring = np.array([kinds[i] == "spring" for i in part], dtype=bool)
    edges = np.empty(len(outfit.data.edges) * 2, dtype=np.int32)
    outfit.data.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    edge_part = part[edges[:, 0]]
    checked = ~(spring | rigid)[edges[:, 0]]

    def measure():
        dg = bpy.context.evaluated_depsgraph_get()
        bvh = BVHTree.FromObject(ref, dg)
        mesh = outfit.evaluated_get(dg).to_mesh()
        sd, faces = _signed(bvh, mesh)
        co = np.empty(len(mesh.vertices) * 3, dtype=np.float32)
        mesh.vertices.foreach_get("co", co)
        outfit.evaluated_get(dg).to_mesh_clear()
        co = co.reshape(-1, 3)
        return sd, faces, np.linalg.norm(co[edges[:, 0]] - co[edges[:, 1]], axis=1)

    rig.animation_data_create()
    rig.animation_data.action = None
    bpy.context.scene.frame_set(0)
    rest, _, rest_len = measure()
    if REPORT_DIR:
        outfit["parts"] = names
        outfit["kinds"] = kinds
        bpy.ops.wm.save_as_mainfile(filepath=str(Path(REPORT_DIR) / f"clip_{key}.blend"), copy=True)
    report = {}
    worst = {}
    where = {}
    stretch = {}
    stretch_worst = {}
    bridges = {}
    for action in bpy.data.actions:
        if action.name not in CLIP_ACTIONS:
            continue
        rig.animation_data.action = action
        rig.animation_data.action_slot = action.slots[0]
        f0, f1 = (int(x) for x in action.frame_range)
        for frame in range(f0, f1 + 1, step):
            bpy.context.scene.frame_set(frame)
            sd, faces, length = measure()
            ratio = length / np.maximum(rest_len, 1e-5)
            torn = checked & ((ratio < 0.55) | (ratio > 1.6))
            gap = np.where(checked & (ratio > 2.0), length - rest_len, 0.0)
            k = int(np.argmax(gap))
            if gap[k] > bridges.get(action.name, {}).get("cm", 0.0) / 100.0:
                bridges[action.name] = {"cm": round(float(gap[k]) * 100.0, 1), "part": names[edge_part[k]], "frame": frame}
            for i in np.unique(edge_part[torn]):
                entry = stretch.setdefault(names[i], {})
                entry[action.name] = max(entry.get(action.name, 0), int(np.count_nonzero(torn & (edge_part == i))))
            if int(np.count_nonzero(torn)) > stretch_worst.get(action.name, -1):
                stretch_worst[action.name] = int(np.count_nonzero(torn))
                where[action.name + ":stretch"] = {"frame": frame, "vertices": np.unique(edges[torn]).tolist()}
            skin = (sd < -0.003) & shown[faces] & (faces >= 0) & ~rigid & ~spring
            through = loose & (sd < 0.01) & (sd < rest - 0.01)
            prop = rigid & (sd < -0.004) & (sd < rest - 0.008)
            bad = skin | through | prop
            for i in np.unique(part[bad]):
                n = int(np.count_nonzero(bad & (part == i)))
                entry = report.setdefault(names[i], {})
                entry[action.name] = max(entry.get(action.name, 0), n)
            count = int(np.count_nonzero(bad))
            if count > worst.get(action.name, -1):
                worst[action.name] = count
                where[action.name] = {"frame": frame, "vertices": np.flatnonzero(bad).tolist()}
    rig.animation_data.action = None
    bpy.context.scene.frame_set(0)
    for o, m in zip((outfit, ref), mods):
        o.modifiers.remove(m)
    print(f"CLIP {key}: {worst}")
    for name, entry in sorted(report.items()):
        print(f"  {name}: {entry}")
    print(f"STRETCH {key}: {stretch_worst}")
    print(f"BRIDGES {key}: {bridges}")
    for name, entry in sorted(stretch.items()):
        print(f"  {name}: {entry}")
    if REPORT_DIR:
        (Path(REPORT_DIR) / f"clip_{key}.json").write_text(json.dumps({"worst": worst, "parts": report, "where": where, "stretch": stretch_worst, "stretch_parts": stretch, "bridges": bridges}))
    return worst


def finish(key, title, rig, b, lows, visible, scale, body_ratio=0.42, hair_ratio=0.65, band=0.036):
    if any(o.get("skirt") for o in lows):
        skirt_rig(rig)
    twist_rig(rig)
    bake_twist()
    body = b["body"]
    twist_weights(body, rig)
    bands = armbands(body, band)
    ref = copy_obj(body, "BodyRef")
    ref.hide_render = True
    hide_body(body, visible)
    names = [o.name.split(".")[0] for o in lows]
    kinds = ["spring" if o.get("skirt") else "loose" if o.get("cape") else "rigid" if o.get("bone") or o.get("tail") else "tight" for o in lows]
    outfit = bake_outfit(key, lows, extra_ao=[body] + b["hair"])
    decimate(body, body_ratio)
    for h in b["hair"]:
        decimate(h, 0.5 if h.name.startswith("Eyebrows") else hair_ratio)
    skin_outfit(outfit, lows, ref, rig)
    skin_outfit(bands, [], ref, rig)
    clip_report(key, rig, outfit, ref, names, kinds, visible)
    objs = [body, b["eyes"]] + b["hair"] + [outfit, bands]
    assemble(title, rig, objs, scale=scale)
    export(f"char_{key}.gltf", rig)


def chasseur():
    rig = start()
    b = base(rig, "Male", "Hair_SimpleParted", "Eyebrows_Regular", slim=LEAN, skin=(1.0, 0.9, 0.84), hair_rgb=(0.09, 0.07, 0.06))
    body = b["body"]
    pointed_ears(body, rig, 0.05)
    coat_m = fabric("Coat", (0.36, 0.28, 0.2), "caban", tile=0.35, dirt=0.45, cloth=1.0)
    leather_m = fabric("Leather", (0.33, 0.19, 0.09), "brown_leather", tile=0.3, roughness=0.6, dirt=0.3, wear=0.25, cloth=0.5)
    dark_leather = fabric("LeatherDark", (0.13, 0.09, 0.06), "brown_leather", tile=0.3, roughness=0.55, wear=0.2, cloth=0.5)
    scarf_m = fabric("Scarf", (0.62, 0.2, 0.13), "rough_linen", tile=0.25, dirt=0.3, cloth=1.0)
    linen_m = fabric("Linen", (0.66, 0.58, 0.45), "rough_linen", tile=0.25, dirt=0.4, cloth=1.0)
    shirt_m = fabric("Shirt", (0.55, 0.48, 0.37), "rough_linen", tile=0.2, dirt=0.12, cloth=1.0)
    trouser_m = fabric("Trousers", (0.3, 0.27, 0.23), "caban", tile=0.3, dirt=0.5, cloth=1.0)
    wood_m = fabric("Wood", (0.3, 0.19, 0.1), "brown_leather", tile=0.6, roughness=0.6, wear=0.3)
    iron_m = fabric("Iron", (0.32, 0.31, 0.3), None, roughness=0.4, metallic=0.9, dirt=0.2, wear=0.5)
    lows = []

    boot_m = fabric("Boots", (0.3, 0.17, 0.08), "brown_leather", tile=0.25, roughness=0.6, dirt=0.45, wear=0.35, cloth=0.5)
    sole_m = fabric("Sole", (0.2, 0.13, 0.08), "brown_leather", tile=0.3, roughness=0.7, dirt=0.5, wear=0.2, cloth=0.5)
    legs(body, lows, trouser_m, boot_m, sole_m=sole_m, buckle_m=iron_m)

    def coat_off(co):
        return 0.02 + 0.008 * max(0.0, abs(co.x) - 0.3) / 0.3

    coat = shell(body, "Coat", lambda c: 0.92 < c.z < 1.58 and abs(c.x) < 0.21 and not (c.z > 1.48 and abs(c.x) < 0.11), coat_off, cuts=(((0.19, 0, 0), (-1, 0, 0)), ((-0.19, 0, 0), (1, 0, 0))), smooth_iter=20)
    lows.append(make_part(coat, lambda o: folds(o, 0.014, 9, 0.4, seed=1.0), coat_m, decimate=0.2))
    lows[-1]["smooth"] = True
    skirt = draped_skirt("CoatSkirt", [(0, 0.012, 1.0, 0.19, 0.15), (0, 0.02, 0.85, 0.245, 0.195), (0, 0.03, 0.62, 0.3, 0.23), (0, 0.03, 0.52, 0.31, 0.245)], 0.66, [body], seed=2.0, opening=0.11)
    lows.append(make_part(skirt, lambda o: folds(o, 0.012, 8, 0.3, seed=4.0), coat_m, decimate=0.14, subdiv=0))
    lows[-1]["skirt"] = True
    jerkin = shell(body, "Jerkin", lambda c: 0.95 < c.z < 1.46 and abs(c.x) < 0.2, lambda co: 0.045, cuts=(((0, 0, 0.98), (0, 0, 1)),), smooth_iter=30)
    lows.append(make_part(jerkin, lambda o: folds(o, 0.005, 14, 0.6, seed=8.0), leather_m, decimate=0.16))
    lows[-1]["smooth"] = True
    lows.append(make_part(strap(jerkin, "QuiverStrap", (0, 0, 1.26), (0.45, 0, 0.29), 0.04, offset=0.012, keep=lambda p: p.y < 0.05), None, dark_leather, subdiv=0))
    cowl = loft("Cowl", [(0, 0.0, 1.585, 0.1, 0.11), (0, 0.006, 1.56, 0.115, 0.12), (0, 0.018, 1.51, 0.135, 0.125), (0, 0.025, 1.47, 0.2, 0.15), (0, 0.03, 1.43, 0.24, 0.17)], seg=32)
    sub = cowl.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    apply_mods(cowl)
    for v in cowl.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        v.co.z += 0.012 * math.sin(a * 3.0 + v.co.z * 40.0) - 0.035 * max(0.0, -v.co.y - 0.02) / 0.1 * max(0.0, v.co.z - 1.5) / 0.085
    ragged_hem(cowl, 1.46, depth=0.05, amount=0.45, seed=6.0, freq=12.0)
    lows.append(make_part(cowl, lambda o: folds(o, 0.012, 14, 1.8, seed=6.0), scarf_m, decimate=0.28, subdiv=1))
    lows[-1]["smooth"] = True
    hood = loft("Hood", [(0, 0.12, 1.56, 0.11, 0.05), (0, 0.15, 1.5, 0.15, 0.06), (0, 0.16, 1.42, 0.13, 0.05), (0, 0.14, 1.36, 0.07, 0.03)], seg=20)
    lows.append(make_part(hood, lambda o: folds(o, 0.01, 12, 0.8, seed=12.0), scarf_m, decimate=0.6, subdiv=2))
    lows[-1]["smooth"] = True
    lows.append(make_part(ring("Belt", 1.0, 0.205, 0.17, 0.05), None, leather_m, subdiv=0))
    buckle = box("Buckle", (0.15, -0.128, 1.0), (0.05, 0.012, 0.045))
    buckle.rotation_euler.z = math.radians(38)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    lows.append(make_part(buckle, None, iron_m, subdiv=0))
    for x, y in ((0.19, 0.08), (-0.19, 0.08), (0.08, 0.17)):
        pouch = box("Pouch", (x, y - 0.015, 0.93), (0.08, 0.04, 0.1), bevel=0.012)
        pouch.rotation_euler.z = math.atan2(x, -y) * 0.6
        apply_mods(pouch)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
        lows.append(make_part(pouch, lambda o: folds(o, 0.003, 25, 1.0, seed=x * 10), leather_m, subdiv=1, bone="DEF-hips"))
    for s in (-1, 1):
        sleeve = shell(body, "Sleeve", lambda c, s=s: 0.19 < c.x * s < 0.74 and c.z > 1.3, lambda co: 0.009, cuts=(((s * 0.2, 0, 0), (s, 0, 0)), ((s * 0.735, 0, 0), (-s, 0, 0))))
        lows.append(make_part(sleeve, lambda o: folds(o, 0.003, 16, 0.6, seed=13.0), shirt_m, decimate=0.5))
        bracer = shell(body, "Bracer", lambda c, s=s: 0.55 < c.x * s < 0.73 and c.z > 1.3, lambda co: 0.019, cuts=(((s * 0.56, 0, 0), (s, 0, 0)), ((s * 0.725, 0, 0), (-s, 0, 0))))
        lows.append(make_part(bracer, None, dark_leather, decimate=0.7))
    top, bottom = Vector((-0.15, 0.235, 1.5)), Vector((0.1, 0.235, 1.03))
    up = (top - bottom).normalized()
    side = Vector((0, 1, 0)).cross(up).normalized()
    frame = Matrix((side, Vector((0, 1, 0)), up)).transposed().to_4x4()
    frame.translation = bottom
    length = (top - bottom).length
    pieces = [loft("Quiver", [(0, 0, 0, 0.034, 0.028), (0, 0, 0.03, 0.042, 0.034), (0, 0, length - 0.04, 0.046, 0.037), (0, 0, length, 0.05, 0.041)], seg=16, cap_top=True)]
    for h in (0.08, length - 0.1):
        pieces.append(loft("QuiverBand", [(0, 0, h + 0.015, 0.049, 0.04), (0, 0, h - 0.015, 0.049, 0.04)], seg=16))
    for piece in pieces:
        piece.data.transform(frame)
        if piece.name.startswith("QuiverBand"):
            solidify(piece, 0.004)
        lows.append(make_part(piece, None, leather_m if piece.name == "Quiver" else dark_leather, subdiv=1, bone="DEF-spine.003"))
        lows[-1]["span"] = (bottom.z, top.z - 0.1)
    for i in range(6):
        a = i * 1.05
        base_p = frame @ Vector((0.022 * math.cos(a), 0.018 * math.sin(a), length - 0.15))
        tip = base_p + up * (0.2 + 0.012 * (i % 3)) + side * 0.006 * (i - 2.5)
        lows.append(make_part(rod("Bolt", base_p, tip, 0.004, verts=5), None, wood_m, subdiv=0, bone="DEF-spine.003"))
        fletch = box("Fletch", (0, 0, 0), (0.002, 0.018, 0.035), bevel=0)
        place = frame.to_3x3().to_4x4()
        place.translation = tip - up * 0.025
        fletch.data.transform(place)
        lows.append(make_part(fletch, None, scarf_m, subdiv=0, bone="DEF-spine.003"))
    hair_m = strands("Ponytail", (0.09, 0.07, 0.06))
    for part, m in ponytail(rig, hair_m):
        lows.append(make_part(part, None, m or dark_leather, subdiv=1))
        lows[-1]["tail"] = True
    grip = Vector((-0.15, -0.2, 1.02))
    axis = Vector((0.8, -0.45, 0.35)).normalized()
    quats = ik_hold(rig, grip, axis, fore_u=0.32)
    apply_hold(quats, ("Idle_Loop", "Walk_Loop", "Crouch_Idle_Loop", "Crouch_Fwd_Loop"))
    apply_hold(ik_hold(rig, Vector((-0.12, -0.3, 1.22)), Vector((0.75, -0.45, 0.4)).normalized(), fore_u=0.32), ("Jog_Fwd_Loop", "Sprint_Loop"))

    lows += pin_to_hand(rig, quats, lambda _hand: crossbow((wood_m, iron_m, linen_m), grip, grip + axis))
    finish("chasseur", "Chasseur", rig, b, lows, lambda c: c.z > 1.575 or (c.y < -0.03 and c.z > 1.53) or abs(c.x) > 0.735, 1.8 / 1.83, body_ratio=0.34, band=0.02)


def emblem_image(path, size=256):
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ochre = (214, 160, 70, 255)
    u = size / 16
    d.rectangle([3 * u, 5 * u, 13 * u, 15 * u], fill=ochre)
    for i in range(4):
        d.rectangle([(3 + i * 2.8) * u, 3 * u, (4.6 + i * 2.8) * u, 5.2 * u], fill=ochre)
    d.rectangle([5.5 * u, 7 * u, 10.5 * u, 15 * u], fill=(0, 0, 0, 0))
    d.ellipse([5.5 * u, 4.6 * u, 10.5 * u, 9.6 * u], fill=(0, 0, 0, 0))
    d.rectangle([5.5 * u, 7 * u, 10.5 * u, 15 * u], fill=(0, 0, 0, 0))
    d.chord([6.3 * u, 6.2 * u, 9.7 * u, 10.5 * u], 180, 360, fill=ochre)
    d.polygon([(6.3 * u, 8.4 * u), (9.7 * u, 8.4 * u), (10.4 * u, 12.6 * u), (5.6 * u, 12.6 * u)], fill=ochre)
    d.ellipse([7.4 * u, 12.2 * u, 8.6 * u, 13.4 * u], fill=ochre)
    img = img.transpose(Image.FLIP_TOP_BOTTOM)
    img.save(path)
    return path


def bend_actions(bends):
    for action in bpy.data.actions:
        bag = _channels(action)
        for bone, (axis, angle) in bends.items():
            bend = Quaternion(axis, math.radians(angle))
            path = f'pose.bones["{bone}"].rotation_quaternion'
            curves = sorted((fc for fc in bag.fcurves if fc.data_path == path), key=lambda fc: fc.array_index)
            if len(curves) != 4:
                for fc in curves:
                    bag.fcurves.remove(fc)
                for i in range(4):
                    bag.fcurves.new(path, index=i, group_name=bone).keyframe_points.insert(action.frame_range[0], bend[i])
                continue
            frames = sorted({kp.co[0] for fc in curves for kp in fc.keyframe_points})
            values = {f: bend @ Quaternion([fc.evaluate(f) for fc in curves]) for f in frames}
            for i, fc in enumerate(curves):
                for kp in fc.keyframe_points:
                    delta = values[kp.co[0]][i] - kp.co[1]
                    kp.co[1] += delta
                    kp.handle_left[1] += delta
                    kp.handle_right[1] += delta


def arc_loft(name, rings, a0, a1, seg=24):
    verts, faces = [], []
    for cx, cy, z, rx, ry in rings:
        for j in range(seg + 1):
            a = a0 + (a1 - a0) * j / seg
            verts.append((cx + math.cos(a) * rx, cy + math.sin(a) * ry, z))
    n = seg + 1
    for i in range(len(rings) - 1):
        for j in range(seg):
            faces.append((i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    return link(bpy.data.objects.new(name, mesh))


def bell(name, center, height=0.13, radius=0.065):
    rings = []
    for i in range(9):
        t = i / 8
        r = radius * (0.38 + 0.25 * t + 0.4 * t**4)
        rings.append((center.x, center.y, center.z + height / 2 - height * t, r, r))
    body = loft(name, [(center.x, center.y, center.z + height / 2 + 0.004, 0.001, 0.001)] + rings, seg=20)
    lip = rings[-1]
    solidify(body, 0.006)
    del lip
    hanger = rod("BellLoop", center + Vector((0, 0, height / 2)), center + Vector((0, 0, height / 2 + 0.03)), 0.01, 0.006, verts=8)
    clapper = rod("Clapper", center, center - Vector((0, 0, height * 0.55)), 0.006, 0.016, verts=8)
    return [body, hanger, clapper]


def twist(obj, freq=120.0, amp=0.003):
    for v in obj.data.vertices:
        v.co += v.normal * amp * math.sin(math.atan2(v.co.z, v.co.x) * 3.0 + (v.co.x + v.co.z) * freq)


def tail_weights(low, ids, rig):
    top = (rig.matrix_world @ rig.data.bones["DEF-head"].head_local).z + 0.08
    groups = [low.vertex_groups[n] for n in ("DEF-head", "DEF-neck", "DEF-spine.003")]
    for g in low.vertex_groups:
        g.remove(ids)
    for i in ids:
        t = max(0.0, min(1.0, (top - low.data.vertices[i].co.z) / 0.25))
        w = (max(0.0, 1.0 - 2.0 * t), 1.0 - abs(2.0 * t - 1.0), max(0.0, 2.0 * t - 1.0))
        for g, x in zip(groups, w):
            if x > 0:
                g.add([i], x, "REPLACE")


def cape_weights(low, ids, top=1.45):
    chain = [("DEF-spine.003", 1.45), ("DEF-spine.002", 1.2), ("DEF-spine.001", 1.0), ("DEF-hips", 0.7)]
    groups = {n: low.vertex_groups[n] for n, _ in chain}
    for g in low.vertex_groups:
        g.remove(ids)
    for i in ids:
        z = min(top, low.data.vertices[i].co.z)
        for k in range(len(chain) - 1):
            (b0, z0), (b1, z1) = chain[k], chain[k + 1]
            if z >= z1 or k == len(chain) - 2:
                t = max(0.0, min(1.0, (z0 - z) / (z0 - z1)))
                groups[b0].add([i], 1.0 - t, "REPLACE")
                groups[b1].add([i], t, "REPLACE")
                break


def sonneur():
    rig = start()
    old = {**LEAN, "DEF-spine.002": 0.9, "DEF-spine.003": 0.92}
    b = base(rig, "Male", None, "Eyebrows_Regular", beard="Hair_Beard", slim=old, skin=(0.95, 0.8, 0.7), hair_rgb=(0.42, 0.4, 0.37))
    body = b["body"]
    face_shape([body] + b["hair"], rig, nose=0.012, nose_width=0.004, brow=0.008, hollow=-0.008, cheekbones=0.005, jaw=0.004, chin=0.004)
    for v in body.data.vertices:
        hump = math.exp(-(((v.co.z - 1.36) / 0.12) ** 2) - (v.co.x / 0.16) ** 2)
        if v.co.y > 0.0:
            v.co.y += 0.05 * hump
    emblem = emblem_image(Path(bpy.app.tempdir or "/tmp") / "emblem_vaudrecote.png")
    violet = (0.3, 0.2, 0.36)
    cape_m = fabric("Cape", violet, "caban", tile=0.35, dirt=0.5, wear=0.3, cloth=1.0, decal=(emblem, (0.0, 1.12), 0.3))
    hood_m = fabric("Hood", violet, "caban", tile=0.35, dirt=0.35, cloth=1.0)
    tunic_m = fabric("Tunic", (0.42, 0.3, 0.17), "rough_linen", tile=0.25, dirt=0.55, cloth=1.0)
    leather_m = fabric("Leather", (0.45, 0.27, 0.13), "brown_leather", tile=0.3, roughness=0.6, dirt=0.3, wear=0.3, cloth=0.5)
    dark_leather = fabric("LeatherDark", (0.22, 0.15, 0.1), "brown_leather", tile=0.3, roughness=0.55, wear=0.2, cloth=0.5)
    trouser_m = fabric("Trousers", (0.24, 0.22, 0.24), "caban", tile=0.3, dirt=0.55, cloth=1.0)
    rope_m = fabric("Rope", (0.62, 0.5, 0.32), "rough_linen", tile=0.08, dirt=0.3, cloth=0.6)
    wrap_m = fabric("Wraps", (0.6, 0.55, 0.45), "rough_linen", tile=0.15, dirt=0.6, cloth=1.0)
    bronze_m = fabric("Bronze", (0.62, 0.42, 0.2), None, roughness=0.35, metallic=0.95, dirt=0.3, wear=0.6)
    iron_m = fabric("Iron", (0.3, 0.29, 0.28), None, roughness=0.45, metallic=0.9, dirt=0.2, wear=0.4)
    lows = []

    legs(body, lows, trouser_m, leather_m)
    tunic = shell(body, "Tunic", lambda c: 0.9 < c.z < 1.56 and abs(c.x) < 0.56 and not (c.z > 1.47 and abs(c.x) < 0.1), lambda co: 0.022, cuts=(((0.55, 0, 0), (-1, 0, 0)), ((-0.55, 0, 0), (1, 0, 0))), smooth_iter=20)
    ragged_hem(tunic, 0.98, depth=0.08, amount=0.5, seed=3.0, freq=10.0)
    lows.append(make_part(tunic, lambda o: folds(o, 0.014, 9, 0.4, seed=3.0), tunic_m, decimate=0.3))
    satchel = box("Satchel", (0.13, 0.16, 0.92), (0.2, 0.06, 0.16), bevel=0.02)
    flap = box("Flap", (0.13, 0.192, 0.96), (0.21, 0.012, 0.09), bevel=0.004)
    cape = arc_loft("Cape", [(0, 0.06, 1.44, 0.2, 0.14), (0, 0.08, 1.3, 0.25, 0.19), (0, 0.09, 1.0, 0.3, 0.24), (0, 0.09, 0.7, 0.33, 0.27), (0, 0.09, 0.32, 0.35, 0.28)], math.radians(2), math.radians(178), seg=28)
    sub = cape.modifiers.new("Sub", "SUBSURF")
    sub.levels = 2
    apply_mods(cape)
    ragged_hem(cape, 0.55, depth=0.25, amount=0.6, seed=9.0, freq=9.0)
    drape(cape, [body, satchel, flap], 1.36, frames=30, clearance=0.03)
    lows.append(make_part(cape, lambda o: folds(o, 0.014, 7, 0.3, seed=9.0), cape_m, decimate=0.2, subdiv=0))
    lows[-1]["skirt"] = True
    for o in (satchel, flap):
        o.modifiers.clear()
    lows.append(make_part(satchel, lambda o: folds(o, 0.004, 20, 1.0, seed=2.0), leather_m, subdiv=1, bone="DEF-hips"))
    lows.append(make_part(flap, None, dark_leather, subdiv=0, bone="DEF-hips"))
    head = rig.matrix_world @ rig.data.bones["DEF-head"].head_local

    def hooded(c):
        r = c - head
        face = r.y < -0.03 and abs(r.x) < 0.075 and -0.08 < r.z < 0.13
        return c.z > 1.46 and abs(c.x) < 0.14 and not face

    def hood_off(co):
        r = co - head
        return 0.045 + 0.04 * max(0.0, r.y + 0.02) / 0.1 + 0.02 * max(0.0, r.z - 0.08) / 0.1

    hood = shell(body, "Hood", hooded, hood_off, smooth_iter=16)
    lows.append(make_part(hood, lambda o: folds(o, 0.008, 12, 0.8, seed=13.0), hood_m, decimate=0.45))
    capelet = shell(body, "Capelet", lambda c: 1.28 < c.z < 1.5 and abs(c.x) < 0.33, lambda co: 0.05 + 0.02 * max(0.0, co.y) / 0.1, smooth_iter=12)
    ragged_hem(capelet, 1.38, depth=0.1, amount=0.5, seed=3.0, freq=14.0)
    lows.append(make_part(capelet, lambda o: folds(o, 0.012, 11, 0.6, seed=14.0), hood_m, decimate=0.3))
    lows.append(make_part(ring("Belt", 1.0, 0.21, 0.175, 0.05), None, leather_m, subdiv=0))
    lows.append(make_part(box("Buckle", (0.03, -0.18, 1.0), (0.05, 0.012, 0.045)), None, iron_m, subdiv=0))
    bell_at = Vector((-0.02, -0.25, 1.17))
    for part in bell("Bell", bell_at):
        lows.append(make_part(part, None, bronze_m, subdiv=1, bone="DEF-spine.002"))
    lows.append(make_part(rod("BellCord", bell_at + Vector((0, 0.01, 0.09)), Vector((0.1, -0.17, 1.3)), 0.007, verts=6), lambda o: twist(o), rope_m, subdiv=1, bone="DEF-spine.002"))
    for s in (-1, 1):
        wrap = shell(body, "Wraps", lambda c, s=s: 0.47 < c.x * s < 0.66 and c.z > 1.3, lambda co: 0.012, cuts=(((s * 0.47, 0, 0), (s, 0, 0)), ((s * 0.65, 0, 0), (-s, 0, 0))))
        lows.append(make_part(wrap, lambda o: folds(o, 0.004, 30, 4.0, seed=6.0, ridged=False), wrap_m, decimate=0.5))
    bend_actions({"DEF-spine.002": ((1, 0, 0), 9.0), "DEF-spine.003": ((1, 0, 0), 14.0), "DEF-neck": ((1, 0, 0), -12.0), "DEF-head": ((1, 0, 0), -6.0)})
    finish("sonneur", "Sonneur", rig, b, lows, lambda c: (c.z > 1.5 and not (c.z > 1.46 and abs(c.x) < 0.14 and c.y > -0.02)) or abs(c.x) > 0.64, 1.0)


BUILDERS = {"chasseur": chasseur, "sonneur": sonneur}

if __name__ == "__main__":
    for key, build in BUILDERS.items():
        if ONLY is None or key in ONLY:
            build()
