import math
import random
from pathlib import Path

import bpy
import bmesh
from mathutils import Vector

TEXTURES = Path(__file__).resolve().parent / "textures" / "polyhaven"
GENERATED = Path(__file__).resolve().parent / "textures" / "generated"

PALETTE = {
    "wood": ((0.95, 0.85, 0.75), 0.85, 0.0, "weathered_planks", 1.2),
    "wood_dark": ((0.55, 0.48, 0.42), 0.9, 0.0, "dark_planks", 1.2),
    "bark": ((0.55, 0.50, 0.45), 0.95, 0.0, "bark_brown_01", 0.8),
    "timber": ((0.62, 0.52, 0.42), 0.9, 0.0, "rough_wood", 1.0),
    "iron": ((0.22, 0.20, 0.19), 0.6, 0.7, "rusty_metal_02", 0.8),
    "cloth_ochre": ((0.78, 0.62, 0.38), 0.95, 0.0, "hessian_230", 0.35),
    "cloth_grey": ((0.55, 0.56, 0.52), 0.95, 0.0, "hessian_230", 0.35),
    "sack": ((0.85, 0.78, 0.62), 0.95, 0.0, "hessian_230", 0.5),
    "ore": ((0.35, 0.38, 0.45), 0.55, 0.0, "dark_rock", 0.6),
    "rope": ((0.40, 0.33, 0.22), 0.95, 0.0, None, 1.0),
    "coal": ((0.04, 0.035, 0.03), 0.95, 0.0, None, 1.0),
    "soot": ((1.0, 1.0, 1.0), 0.95, 0.0, "hearth_soot", 1.2),
    "straw": ((0.50, 0.42, 0.24), 0.95, 0.0, None, 1.0),
    "glass_warm": ((1.0, 0.62, 0.28), 0.4, 0.0, None, 1.0),
    "flame": ((1.0, 0.50, 0.14), 0.5, 0.0, None, 1.0),
    "ember": ((0.9, 0.30, 0.06), 0.8, 0.0, None, 1.0),
    "lueur": ((0.30, 0.62, 1.0), 0.3, 0.0, None, 1.0),
    "plaster": ((0.66, 0.63, 0.57), 0.95, 0.0, "damaged_plaster", 2.2),
    "stone": ((0.64, 0.62, 0.58), 0.9, 0.0, "castle_wall_slates", 2.4),
    "slate": ((0.6, 0.62, 0.66), 0.8, 0.0, "grey_roof_tiles_02", 2.0),
    "tiles": ((0.62, 0.55, 0.5), 0.85, 0.0, "ceramic_roof_01", 2.0),
    "cobble": ((0.62, 0.6, 0.56), 0.9, 0.0, "cobblestone_floor_001", 2.6),
    "rock": ((0.62, 0.58, 0.54), 0.9, 0.0, "dark_rock", 3.0),
    "charred": ((0.16, 0.13, 0.11), 0.95, 0.0, "rough_wood", 1.0),
    "water": ((0.03, 0.05, 0.06), 0.06, 0.0, None, 1.0),
    "bronze": ((0.50, 0.42, 0.30), 0.45, 0.8, "rusty_metal_02", 0.8),
    "glass": ((1.0, 1.0, 1.0), 0.2, 0.0, "window_dark", 0.6),
    "window_lit": ((1.0, 1.0, 1.0), 0.4, 0.0, "window_lit", 0.6),
    "props": ((1.0, 1.0, 1.0), 0.8, 0.0, "props_atlas", 1.0),
    "signs": ((1.0, 1.0, 1.0), 0.85, 0.0, "signs_atlas", 1.0),
    "cliff": ((0.5, 0.5, 0.52), 0.9, 0.0, "marble_cliff_05", 6.0),
    "meadow": ((0.32, 0.36, 0.31), 0.95, 0.0, "aerial_grass_rock", 14.0),
    "canal": ((0.05, 0.07, 0.07), 0.1, 0.0, None, 1.0),
}
EMISSIVE = {"glass_warm": 3.0, "flame": 4.0, "ember": 2.0, "lueur": 1.6, "window_lit": 1.6}

_mats: dict = {}
_tiles: dict = {}
_tints: dict = {}
rng = random.Random(237)


def _image(path: Path, non_color=False):
    img = bpy.data.images.load(str(path))
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    return img


def reset(seed: int = 237) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    materials(seed)


def materials(seed: int = 237) -> None:
    _mats.clear()
    _tiles.clear()
    _tints.clear()
    rng.seed(seed)
    for name, (rgb, roughness, metallic, texture, tile) in PALETTE.items():
        mat = bpy.data.materials.new(name)
        tree = mat.node_tree
        bsdf = tree.nodes["Principled BSDF"]
        bsdf.inputs["Roughness"].default_value = roughness
        bsdf.inputs["Metallic"].default_value = metallic
        _tiles[name] = tile
        _tints[name] = rgb if texture else (1.0, 1.0, 1.0)
        generated = GENERATED / f"{texture}.png" if texture else None
        if generated and generated.exists():
            diff = tree.nodes.new("ShaderNodeTexImage")
            diff.image = _image(generated)
            tree.links.new(diff.outputs["Color"], bsdf.inputs["Base Color"])
            if name in EMISSIVE:
                tree.links.new(diff.outputs["Color"], bsdf.inputs["Emission Color"])
            if (GENERATED / f"{texture}_rough.png").exists():
                rough = tree.nodes.new("ShaderNodeTexImage")
                rough.image = _image(GENERATED / f"{texture}_rough.png", non_color=True)
                tree.links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
            if (GENERATED / f"{texture}_nor.png").exists():
                nor = tree.nodes.new("ShaderNodeTexImage")
                nor.image = _image(GENERATED / f"{texture}_nor.png", non_color=True)
                nmap = tree.nodes.new("ShaderNodeNormalMap")
                tree.links.new(nor.outputs["Color"], nmap.inputs["Color"])
                tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
        elif texture:
            diff = tree.nodes.new("ShaderNodeTexImage")
            diff.image = _image(TEXTURES / f"{texture}_diff.jpg")
            tree.links.new(diff.outputs["Color"], bsdf.inputs["Base Color"])
            rough = tree.nodes.new("ShaderNodeTexImage")
            rough.image = _image(TEXTURES / f"{texture}_rough.jpg", non_color=True)
            tree.links.new(rough.outputs["Color"], bsdf.inputs["Roughness"])
            nor = tree.nodes.new("ShaderNodeTexImage")
            nor.image = _image(TEXTURES / f"{texture}_nor.jpg", non_color=True)
            nmap = tree.nodes.new("ShaderNodeNormalMap")
            tree.links.new(nor.outputs["Color"], nmap.inputs["Color"])
            tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
        else:
            bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
        if name in EMISSIVE and not bsdf.inputs["Emission Color"].is_linked:
            bsdf.inputs["Emission Color"].default_value = (*rgb, 1.0)
            bsdf.inputs["Emission Strength"].default_value = EMISSIVE[name]
        _mats[name] = mat


def _finish(obj, mat: str, smooth: bool = False, jitter: float = 0.0):
    obj.data.materials.append(_mats[mat])
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
    if jitter > 0.0:
        bpy.context.view_layer.update()
        for v in obj.data.vertices:
            v.co += Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))) * jitter / max(obj.scale)
    return obj


def box(center, size, mat, rot=(0.0, 0.0, 0.0), bevel: float = 0.0, jitter: float = 0.0):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = size
    if bevel > 0.0:
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 1
        bpy.ops.object.modifier_apply(modifier=mod.name)
    return _finish(obj, mat, jitter=jitter)


def ball(center, scale, mat, segments=8, rings=5, rot=(0.0, 0.0, 0.0), jitter: float = 0.0, smooth=True):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, location=center, rotation=rot)
    obj = bpy.context.active_object
    obj.scale = scale
    return _finish(obj, mat, smooth=smooth, jitter=jitter)


def rock(center, radius, mat, subdiv=1, squash=0.75, jitter=0.25):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=radius, location=center)
    obj = bpy.context.active_object
    for v in obj.data.vertices:
        v.co *= 1.0 + rng.uniform(-jitter, jitter)
        v.co.z *= squash
    obj.rotation_euler = (0, 0, rng.uniform(0, math.tau))
    return _finish(obj, mat)


def segment(p0, p1, r0, mat, r1=None, verts=8, smooth=True, cap=True):
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    bpy.ops.mesh.primitive_cone_add(
        vertices=verts,
        radius1=r0,
        radius2=r0 if r1 is None else r1,
        depth=axis.length,
        location=(p0 + p1) / 2,
        end_fill_type="NGON" if cap else "NOTHING",
    )
    obj = bpy.context.active_object
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = axis.to_track_quat("Z", "Y")
    _cylinder_uv(obj, _tiles.get(mat, 1.0), max(r0, r1 or 0.0))
    return _finish(obj, mat, smooth=smooth)


def _cylinder_uv(obj, tile, radius):
    mesh = obj.data
    uv = mesh.uv_layers.get("UVMap") or mesh.uv_layers.new(name="UVMap")
    for poly_ in mesh.polygons:
        angles = [math.atan2(mesh.vertices[mesh.loops[li].vertex_index].co.y, mesh.vertices[mesh.loops[li].vertex_index].co.x) for li in poly_.loop_indices]
        ref = angles[0]
        for li, a in zip(poly_.loop_indices, angles):
            if a - ref > math.pi:
                a -= math.tau
            elif ref - a > math.pi:
                a += math.tau
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            uv.data[li].uv = (a * radius / tile, co.z / tile)
    obj["uv_done"] = True


def lathe(name, profile, mat, segments=12, location=(0, 0, 0), smooth=True, radial_noise=0.0, caps=True):
    verts, faces = [], []
    for s in range(segments):
        a = math.tau * s / segments
        wobble = 1.0 + rng.uniform(-radial_noise, radial_noise)
        for r, z in profile:
            verts.append((math.cos(a) * r * wobble, math.sin(a) * r * wobble, z))
    n = len(profile)
    for s in range(segments):
        s2 = (s + 1) % segments
        for i in range(n - 1):
            faces.append((s * n + i, s2 * n + i, s2 * n + i + 1, s * n + i + 1))
    if caps and profile[0][0] > 0:
        faces.append(tuple(s * n for s in reversed(range(segments))))
    if caps and profile[-1][0] > 0:
        faces.append(tuple(s * n + n - 1 for s in range(segments)))
    obj = poly(name, verts, faces, mat, smooth=smooth)
    _cylinder_uv(obj, _tiles.get(mat, 1.0), max(r for r, _ in profile))
    obj.location = location
    return obj


def poly(name, verts, faces, mat, smooth=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.validate()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return _finish(obj, mat, smooth=smooth)


def sheet(name, width, depth, sag, mat, nx=6, ny=4, location=(0, 0, 0), tilt=0.0, thickness=0.03):
    verts, faces = [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            u, v = i / nx - 0.5, j / ny - 0.5
            z = -sag * (1 - (2 * u) ** 2) * (1 - (2 * v) ** 2) + rng.uniform(-0.01, 0.01)
            verts.append((u * width, v * depth, z))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    obj = poly(name, verts, faces, mat, smooth=True)
    mod = obj.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = thickness
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.location = location
    obj.rotation_euler = (tilt, 0, 0)
    return obj


def street(out_dir, name, location, rz=0.0, scale=1.0):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(out_dir / f"street_{name}.gltf"))
    meshes = []
    for o in set(bpy.data.objects) - before:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
            continue
        meshes.append(o)
        for slot in o.material_slots:
            slot.material = _mats[slot.material.name.split(".")[0]]
        o.location = location
        o.rotation_euler = (0, 0, rz)
        o.scale = (scale, scale, scale)
        o["uv_done"] = True
    return meshes


def join_all(name, meshes=None):
    if meshes is None:
        meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in meshes:
        if not o.get("uv_done"):
            box_uv(o)
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def grime(obj, ground_dark=0.45, noise=0.18, height=0.5):
    mesh = obj.data
    layer = mesh.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    mesh.color_attributes.active_color = layer
    blotch = {}
    for poly_ in mesh.polygons:
        tint = _tints.get(obj.material_slots[poly_.material_index].material.name, (1.0, 1.0, 1.0))
        for li in poly_.loop_indices:
            vi = mesh.loops[li].vertex_index
            co = mesh.vertices[vi].co
            if vi not in blotch:
                cell = (round(co.x * 3), round(co.y * 3), round(co.z * 3))
                blotch[vi] = random.Random(hash(cell)).uniform(-noise, noise)
            g = min(1.0, max(0.0, co.z / height))
            k = ((1.0 - ground_dark) + ground_dark * g) * (1.0 + blotch[vi])
            layer.data[li].color = tuple(max(0.0, min(1.0, k * c)) for c in tint) + (1.0,)


def triangles():
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tris = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            mesh = obj.evaluated_get(depsgraph).to_mesh()
            mesh.calc_loop_triangles()
            tris += len(mesh.loop_triangles)
            obj.evaluated_get(depsgraph).to_mesh_clear()
    return tris


def export(out_dir: Path, file_name: str, budget: int) -> None:
    tris = triangles()
    flag = "" if tris <= budget else f"  OVER BUDGET ({budget})"
    print(f"{file_name}: {tris} triangles{flag}")
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / file_name),
        export_format="GLTF_SEPARATE",
        export_texture_dir="textures",
        export_apply=True,
        export_vertex_color="ACTIVE",
        export_all_vertex_colors=False,
        export_image_format="AUTO",
    )


def box_uv(obj) -> None:
    mesh = obj.data
    uv = mesh.uv_layers.get("UVMap") or mesh.uv_layers.new(name="UVMap")
    for poly_ in mesh.polygons:
        tile = _tiles.get(obj.material_slots[poly_.material_index].material.name, 1.0)
        n = poly_.normal
        ax = max(range(3), key=lambda i: abs(n[i]))
        for li in poly_.loop_indices:
            co = mesh.vertices[mesh.loops[li].vertex_index].co
            if ax == 0:
                u, v = co.y, co.z
            elif ax == 1:
                u, v = co.x, co.z
            else:
                u, v = co.x, co.y
            uv.data[li].uv = (u / tile, v / tile)
