import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import fetch_models  # noqa: E402
import hero  # noqa: E402
from hero import Vector, box, fabric, folds, link, loft, make_part, ring, rod, shell, solidify  # noqa: E402
from mathutils import Matrix, Quaternion  # noqa: E402

BULK = {
    "DEF-spine.001": 1.06,
    "DEF-spine.002": 1.08,
    "DEF-spine.003": 1.08,
    "DEF-neck": 1.25,
    "DEF-upper_arm.L": 1.1,
    "DEF-upper_arm.R": 1.1,
    "DEF-forearm.L": 1.12,
    "DEF-forearm.R": 1.12,
    "DEF-thigh.L": 1.04,
    "DEF-thigh.R": 1.04,
}
SKIN = (0.52, 0.66, 0.4)
STEEL = (0.52, 0.54, 0.57)
TABARD = (0.3, 0.36, 0.44)
SHIELD_FIELD = (0.27, 0.32, 0.4)
OCHRE = (0.78, 0.58, 0.27)
LANTERN_GRIP = Vector((-0.31, -0.25, 1.0))
LANTERN_RUN_GRIP = Vector((-0.33, -0.3, 1.12))
SHIELD_GRIP = Vector((0.27, -0.26, 1.04))


def import_model(name):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(fetch_models.fetch(name)))
    objs = [o for o in bpy.data.objects if o not in before]
    meshes = {}
    for o in objs:
        if o.type == "MESH":
            mw = o.matrix_world.copy()
            o.parent = None
            o.matrix_world = mw
            meshes[o.name] = o
    for o in objs:
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    for o in meshes.values():
        for m in o.data.materials:
            for key in ("metal", "cloth"):
                if key not in m:
                    m[key] = 0.0
    return meshes


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def place(objs, matrix):
    for o in objs:
        o.matrix_world = matrix @ o.matrix_world
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def prop_part(high, lows, bone):
    low = join(lows, high.name + "_low")
    hero.smooth(low)
    hero.smooth(high)
    low["high"] = high.name
    low["bone"] = bone
    low.data.calc_loop_triangles()
    print(f"  prop {low.name}: {len(low.data.loop_triangles)} tris")
    return low


def decimated(src, ratio, name):
    low = hero.copy_obj(src, name)
    low.data.materials.clear()
    if ratio < 1.0:
        hero.decimate(low, ratio)
    return low


def glass_material():
    mat = bpy.data.materials.new("LanternGlass")
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*hero.linear((0.98, 0.62, 0.22)), 1.0)
    bsdf.inputs["Roughness"].default_value = 0.25
    mat["metal"] = 0.0
    mat["cloth"] = 0.0
    return mat


def lantern(scale=0.62):
    parts = import_model("wooden_lantern_01")
    glass = glass_material()
    for o in parts.values():
        for i, m in enumerate(o.data.materials):
            if m.name.startswith("wooden_lantern_01_glass"):
                o.data.materials[i] = glass
    handle = parts["wooden_lantern_01_handle"]
    iron = handle.data.materials[0].copy()
    iron["metal"] = 0.85
    handle.data.materials[0] = iron
    objs = list(parts.values())
    apex = Vector((0.0, 0.0, 0.519 * scale))
    frame = Matrix.Translation(-apex) @ Matrix.Diagonal((scale, scale, scale, 1.0))
    place(objs, frame)
    lows = [
        decimated(parts["wooden_lantern_01"], 0.1, "LanternBodyLow"),
        decimated(parts["wooden_lantern_01_door"], 0.12, "LanternDoorLow"),
        decimated(handle, 0.35, "LanternHandleLow"),
    ]
    high = join(objs, "Lantern")
    return high, lows


def shield_paint(mat, emblem):
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    diff = next(n for n in tree.nodes if n.type == "TEX_IMAGE" and n.image and "diff" in n.image.name)
    hsv = tree.nodes.new("ShaderNodeSeparateColor")
    hsv.mode = "HSV"
    tree.links.new(diff.outputs["Color"], hsv.inputs["Color"])
    sat = tree.nodes.new("ShaderNodeMapRange")
    sat.inputs["From Min"].default_value = 0.3
    sat.inputs["From Max"].default_value = 0.5
    tree.links.new(hsv.outputs["Green"], sat.inputs["Value"])
    bright = tree.nodes.new("ShaderNodeMapRange")
    bright.inputs["From Min"].default_value = 0.35
    bright.inputs["From Max"].default_value = 0.55
    tree.links.new(hsv.outputs["Blue"], bright.inputs["Value"])
    paint = tree.nodes.new("ShaderNodeMath")
    paint.operation = "MAXIMUM"
    tree.links.new(sat.outputs["Result"], paint.inputs[0])
    tree.links.new(bright.outputs["Result"], paint.inputs[1])
    gray = tree.nodes.new("ShaderNodeRGBToBW")
    tree.links.new(diff.outputs["Color"], gray.inputs["Color"])
    shade = tree.nodes.new("ShaderNodeMapRange")
    shade.inputs["From Min"].default_value = 0.0
    shade.inputs["From Max"].default_value = 0.8
    shade.inputs["To Min"].default_value = 0.85
    shade.inputs["To Max"].default_value = 1.05
    tree.links.new(gray.outputs["Val"], shade.inputs["Value"])
    uv = tree.nodes.new("ShaderNodeUVMap")
    uv.uv_map = "Decal"
    img = tree.nodes.new("ShaderNodeTexImage")
    img.image = bpy.data.images.load(str(emblem), check_existing=True)
    img.extension = "CLIP"
    tree.links.new(uv.outputs["UV"], img.inputs["Vector"])
    field = hero._mix(tree, "MIX", img.outputs["Alpha"], (*hero.linear(SHIELD_FIELD), 1.0), (*hero.linear(OCHRE), 1.0))
    field = hero._mix(tree, "MULTIPLY", 1.0, field, shade.outputs["Result"])
    color = hero._mix(tree, "MIX", paint.outputs[0], diff.outputs["Color"], field)
    tree.links.new(color, bsdf.inputs["Base Color"])


def bell_emblem(path, size=256):
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ochre = (214, 160, 70, 255)
    u = size / 16
    d.rectangle([2 * u, 11 * u, 14 * u, 15.5 * u], fill=ochre)
    for i in range(5):
        d.rectangle([(2 + i * 2.6) * u, 9.6 * u, (3.4 + i * 2.6) * u, 11.2 * u], fill=ochre)
    d.chord([5 * u, 1.6 * u, 11 * u, 7.6 * u], 180, 360, fill=ochre)
    d.polygon([(5 * u, 4.6 * u), (11 * u, 4.6 * u), (12.2 * u, 8.6 * u), (3.8 * u, 8.6 * u)], fill=ochre)
    d.rectangle([7.4 * u, 0.6 * u, 8.6 * u, 1.8 * u], fill=ochre)
    d.ellipse([7.2 * u, 8.3 * u, 8.8 * u, 9.6 * u], fill=ochre)
    img.transpose(Image.FLIP_TOP_BOTTOM).save(path)
    return path


def decal_uv(obj, center, size):
    me = obj.data
    uv = me.uv_layers.new(name="Decal")
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = ((-(co.x - center.x)) / size + 0.5, (co.z - center.z) / size + 0.5)


def kite_shield(emblem):
    parts = import_model("kite_shield")
    body = parts["kite_shield_body"]
    shield_paint(body.data.materials[0], emblem)
    trim = parts["kite_shield_clamps_and_bolts"].data.materials[0]
    trim["metal"] = 0.9
    objs = list(parts.values())
    for o in objs:
        decal_uv(o, Vector((0.0, 0.0, 0.2)), 0.42)
    frame = Matrix.Diagonal((0.85, 0.9, 0.62, 1.0))
    place(objs, frame)
    lows = [
        decimated(body, 0.12, "ShieldBodyLow"),
        decimated(parts["kite_shield_metal_trim"], 0.12, "ShieldTrimLow"),
    ]
    high = join(objs, "Shield")
    return high, lows


def hand_frame(rig, side, fingers, palm, grip):
    rest = rig.matrix_world @ rig.data.bones[f"DEF-hand.{side}"].matrix_local
    palm_local = (rest.to_3x3().inverted() @ Vector((0, 0, -1))).normalized()
    m = hero._orient(palm_local, fingers.normalized(), palm.normalized())
    y = m.col[1].xyz
    p = (palm - y * palm.dot(y)).normalized()
    m.translation = grip - y * 0.075 - p * 0.03
    return m


def hold(rig, want_r, want_l):
    aim = bpy.data.actions["Pistol_Aim_Neutral"]
    start = hero._pose_quats(aim, aim.frame_range[0])
    for name in list(start):
        if name.startswith("DEF-f_index") and name.replace("index", "middle") in start:
            start[name] = start[name.replace("index", "middle")]
    for name, q in list(start.items()):
        if name.endswith(".R") and ("f_" in name or "thumb" in name):
            start[name[:-2] + ".L"] = Quaternion((q.w, q.x, -q.y, -q.z))
    for pb in rig.pose.bones:
        pb.rotation_quaternion = start.get(pb.name, Quaternion())
    empties = []
    for side, want in (("R", want_r), ("L", want_l)):
        e = link(bpy.data.objects.new(f"IK_{side}", None))
        e.location = want.translation
        empties.append(e)
        c = rig.pose.bones[f"DEF-forearm.{side}"].constraints.new("IK")
        c.target = e
        c.chain_count = 2
        c.use_tail = True
    bpy.context.view_layer.update()
    quats = dict(start)
    for name in ("DEF-upper_arm.R", "DEF-forearm.R", "DEF-upper_arm.L", "DEF-forearm.L"):
        pb = rig.pose.bones[name]
        quats[name] = rig.convert_space(pose_bone=pb, matrix=pb.matrix, from_space="POSE", to_space="LOCAL").to_quaternion()
    for side in ("R", "L"):
        pb = rig.pose.bones[f"DEF-forearm.{side}"]
        pb.constraints.remove(pb.constraints[0])
    for e in empties:
        bpy.data.objects.remove(e)
    for name, q in quats.items():
        rig.pose.bones[name].rotation_quaternion = q
    bpy.context.view_layer.update()
    for side, want in (("R", want_r), ("L", want_l)):
        pb = rig.pose.bones[f"DEF-hand.{side}"]
        m = rig.matrix_world.inverted() @ want
        m.translation = pb.matrix.translation
        quats[pb.name] = rig.convert_space(pose_bone=pb, matrix=m, from_space="POSE", to_space="LOCAL").to_quaternion()
        pb.rotation_quaternion = quats[pb.name]
    bpy.context.view_layer.update()
    for side, want in (("R", want_r), ("L", want_l)):
        got = rig.matrix_world @ rig.pose.bones[f"DEF-hand.{side}"].matrix
        print(f"  hold {side}: hand off {(got.translation - want.translation).length:.3f} m")
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
    bpy.context.view_layer.update()
    return quats


def pin(rig, quats, bone, high, lows):
    posed, rest = hero.posed_matrices(rig, quats)[bone]
    back = rest @ posed.inverted()
    place([high] + lows, back)
    return prop_part(high, lows, bone)


def dense(obj, levels=2):
    mod = obj.modifiers.new("Simple", "SUBSURF")
    mod.subdivision_type = "SIMPLE"
    mod.levels = levels
    mod.render_levels = levels
    hero.apply_mods(obj)


def grooves(lines, depth=0.0025, width=0.006, rivets=None):
    def apply(obj):
        dense(obj)
        me = obj.data
        me.update()
        for v in me.vertices:
            d = 0.0
            for z in lines:
                d -= depth * math.exp(-(((v.co.z - z) / width) ** 2))
            if rivets:
                for z in rivets:
                    a = math.atan2(v.co.y, v.co.x)
                    bump = math.exp(-(((v.co.z - z) / 0.006) ** 2)) * max(0.0, math.cos(a * 18.0)) ** 40
                    d += 0.004 * bump
            v.co += v.normal * d
        folds(obj, 0.0015, 30, 1.0, seed=2.0, ridged=False)

    return apply


def quilt(amp=0.004, cell=0.045):
    def apply(obj):
        dense(obj)
        me = obj.data
        me.update()
        k = math.pi / cell
        for v in me.vertices:
            u = abs(math.sin((v.co.x + v.co.y + v.co.z) * k)) * abs(math.sin((v.co.x + v.co.y - v.co.z) * k))
            v.co += v.normal * amp * (u**0.4 - 0.5)
        folds(obj, 0.004, 9, 0.5, seed=7.0)

    return apply


def tabard(body):
    rings = [(0, 0.012, 1.0, 0.2, 0.165), (0, 0.02, 0.86, 0.235, 0.205), (0, 0.025, 0.7, 0.255, 0.225), (0, 0.025, 0.56, 0.265, 0.235)]
    panel = loft("Tabard", rings, seg=40)
    sub = panel.modifiers.new("Sub", "SUBSURF")
    sub.levels = 2
    hero.apply_mods(panel)
    hero.ragged_hem(panel, 0.6, depth=0.06, amount=0.4, seed=5.0, freq=10.0)
    import bmesh

    bm = bmesh.new()
    bm.from_mesh(panel.data)
    cut = [f for f in bm.faces if abs(f.calc_center_median().x) > 0.15 and f.calc_center_median().z < 0.95]
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(panel.data)
    bm.free()
    hero.drape(panel, [body], 0.93, frames=30, clearance=0.03)
    solidify(panel, 0.006)
    return panel


def tusks(rig, mat):
    h = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    out = []
    for s in (-1, 1):
        base_at = h + Vector((s * 0.027, -0.093, -0.008))
        tip = base_at + Vector((s * 0.009, -0.01, 0.034))
        t = rod("Tusk", base_at, tip, 0.008, 0.0015, verts=8)
        out.append(make_part(t, None, mat, bone="DEF-head", subdiv=1))
    return out


def flat_metal():
    for m in bpy.data.materials:
        if not m.node_tree:
            continue
        bsdf = m.node_tree.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        for lk in list(bsdf.inputs["Metallic"].links):
            m.node_tree.links.remove(lk)
        bsdf.inputs["Metallic"].default_value = 0.0


def limb_loft(name, body, rig, bone, stations, seg=20, reach=0.12, arc=None):
    rest = rig.matrix_world @ rig.data.bones[bone].matrix_local
    inv = rest.inverted()
    length = rig.data.bones[bone].length
    local = [inv @ v.co for v in body.data.vertices]
    rings = []
    for t, margin, flare in stations:
        y = t * length
        pts = [p for p in local if abs(p.y - y) < 0.02 and p.x * p.x + p.z * p.z < reach * reach]
        xs = [p.x for p in pts]
        zs = [p.z for p in pts]
        cx, cz = (max(xs) + min(xs)) / 2, (max(zs) + min(zs)) / 2
        rx, rz = (max(xs) - min(xs)) / 2 + margin + flare, (max(zs) - min(zs)) / 2 + margin + flare
        rings.append((cx, cz, y, rx, rz))
    if arc:
        up = inv.to_3x3() @ Vector((0, 0, 1))
        mid = math.atan2(up.z, up.x)
        angles = [mid - arc + 2.0 * arc * j / seg for j in range(seg + 1)]
    else:
        angles = [math.tau * j / seg for j in range(seg)]
    n = len(angles)
    verts, faces = [], []
    for cx, cz, y, rx, rz in rings:
        for a in angles:
            verts.append(rest @ Vector((cx + math.cos(a) * rx, y, cz + math.sin(a) * rz)))
    for i in range(len(rings) - 1):
        for j in range(seg):
            j2 = (j + 1) % n
            faces.append((i * n + j, (i + 1) * n + j, (i + 1) * n + j2, i * n + j2))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.validate()
    obj = link(bpy.data.objects.new(name, mesh))
    solidify(obj, 0.006)
    return obj


def garde():
    rig = hero.start()
    b = hero.base(rig, "Male", "Hair_Buzzed", "Eyebrows_Regular", slim=BULK, skin=SKIN, hair_rgb=(0.06, 0.05, 0.04))
    body = b["body"]
    hero.face_shape([body] + b["hair"], rig, jaw=0.018, chin=0.012, brow=0.016, nose=-0.004, nose_width=0.012, cheekbones=0.008, skull=0.004)
    hero.pointed_ears(body, rig, 0.025)
    emblem = bell_emblem(Path(bpy.app.tempdir or "/tmp") / "emblem_garde.png")
    steel = fabric("Steel", STEEL, None, roughness=0.42, metallic=0.8, dirt=0.25, wear=0.6)
    dark_steel = fabric("SteelDark", (0.4, 0.41, 0.43), None, roughness=0.48, metallic=0.75, dirt=0.3, wear=0.55)
    tabard_m = fabric("Tabard", TABARD, "caban", tile=0.35, dirt=0.45, wear=0.2, cloth=1.0)
    gambeson_m = fabric("Gambeson", (0.36, 0.4, 0.46), "rough_linen", tile=0.25, dirt=0.4, cloth=1.0)
    leather_m = fabric("Leather", (0.3, 0.19, 0.1), "brown_leather", tile=0.3, roughness=0.6, dirt=0.3, wear=0.25, cloth=0.5)
    dark_leather = fabric("LeatherDark", (0.14, 0.1, 0.07), "brown_leather", tile=0.3, roughness=0.55, wear=0.2, cloth=0.5)
    trouser_m = fabric("Trousers", (0.22, 0.22, 0.24), "caban", tile=0.3, dirt=0.5, cloth=1.0)
    tusk_m = fabric("Tusk", (0.86, 0.8, 0.66), None, roughness=0.45, dirt=0.2)
    brass_m = fabric("Brass", (0.66, 0.5, 0.26), None, roughness=0.35, metallic=0.95, dirt=0.3, wear=0.5)
    lows = []

    hero.legs(body, lows, trouser_m, dark_leather)
    cuirass = shell(body, "Cuirass", lambda c: 0.95 < c.z < 1.52 and abs(c.x) < 0.25, lambda co: 0.055, cuts=(((0, 0, 0.97), (0, 0, 1)), ((0, 0, 1.47), (0, 0, -1)), ((0.225, 0, 0), (-1, 0, 0)), ((-0.225, 0, 0), (1, 0, 0))), smooth_iter=30)
    lows.append(make_part(cuirass, grooves((1.06, 1.12, 1.18), rivets=(1.43,)), steel, subdiv=0, bone="DEF-spine.002"))
    gorget = limb_loft("Gorget", body, rig, "DEF-neck", [(0.1, 0.06, 0.0), (0.38, 0.042, 0.0), (0.66, 0.034, 0.0)], seg=24, reach=0.1)
    lows.append(make_part(gorget, grooves(()), dark_steel, subdiv=0, bone="DEF-neck"))
    for s in (-1, 1):
        side = "L" if s > 0 else "R"
        arm = f"DEF-upper_arm.{side}"
        sleeve = limb_loft("Sleeve", body, rig, arm, [(0.2, 0.018, 0.0), (0.6, 0.014, 0.0), (1.0, 0.016, 0.0)], seg=14, reach=0.09)
        lows.append(make_part(sleeve, quilt(), gambeson_m, subdiv=0, bone=arm))
        for k, (t0, t1, grow) in enumerate(((-0.12, 0.12, 0.05), (0.06, 0.3, 0.038), (0.24, 0.48, 0.026))):
            lame = limb_loft("Pauldron", body, rig, arm, [(t0, grow + 0.012, 0.0), ((t0 + t1) / 2, grow, 0.0), (t1, grow - 0.004, 0.0)], seg=16, reach=0.13, arc=math.radians(140))
            lows.append(make_part(lame, grooves(()), steel, subdiv=0, bone=arm))
        vambrace = limb_loft("Vambrace", body, rig, f"DEF-forearm.{side}", [(0.08, 0.026, 0.0), (0.5, 0.018, 0.0), (0.9, 0.014, 0.0)], seg=14, reach=0.09)
        lows.append(make_part(vambrace, grooves(()), dark_steel, subdiv=0, bone=f"DEF-forearm.{side}"))
        greave = limb_loft("Greave", body, rig, f"DEF-shin.{side}", [(0.1, 0.03, 0.01), (0.2, 0.03, 0.0), (0.45, 0.03, 0.0), (0.72, 0.034, 0.0)], seg=16)
        lows.append(make_part(greave, grooves(()), steel, subdiv=0, bone=f"DEF-shin.{side}"))
    panel = tabard(body)
    lows.append(make_part(panel, lambda o: folds(o, 0.01, 8, 0.3, seed=4.0), tabard_m, decimate=0.2, subdiv=0))
    lows[-1]["skirt"] = True
    lows.append(make_part(ring("Belt", 1.0, 0.215, 0.18, 0.055), None, leather_m, subdiv=0))
    lows.append(make_part(box("Buckle", (0.0, -0.188, 1.0), (0.055, 0.012, 0.05)), None, brass_m, subdiv=0))
    for x, y in ((0.2, 0.06), (-0.17, 0.1)):
        pouch = box("Pouch", (x, y, 0.93), (0.07, 0.09, 0.1), bevel=0.012)
        lows.append(make_part(pouch, lambda o: folds(o, 0.003, 25, 1.0, seed=x * 10), dark_leather, subdiv=1, bone="DEF-hips"))
    lows += tusks(rig, tusk_m)
    for part, m in hero.ponytail(rig, hero.strands("TopKnot", (0.06, 0.05, 0.04)), length=0.16):
        lows.append(make_part(part, None, m or leather_m, subdiv=1))
        lows[-1]["tail"] = True

    want_r = hand_frame(rig, "R", Vector((0.15, -1.0, -0.35)), Vector((0.1, -0.3, -1.0)), LANTERN_GRIP)
    want_l = hand_frame(rig, "L", Vector((-0.1, -1.0, 0.05)), Vector((-1.0, 0.0, 0.0)), SHIELD_GRIP)
    quats = hold(rig, want_r, want_l)
    hero.apply_hold(quats, ("Idle_Loop", "Walk_Loop", "Crouch_Idle_Loop", "Crouch_Fwd_Loop"))
    run_r = hand_frame(rig, "R", Vector((0.1, -1.0, -0.1)), Vector((0.1, -0.1, -1.0)), LANTERN_RUN_GRIP)
    hero.apply_hold(hold(rig, run_r, want_l), ("Jog_Fwd_Loop", "Sprint_Loop"))

    mats = hero.posed_matrices(rig, quats)
    hand_r = mats["DEF-hand.R"][0]
    grip_r = hand_r.translation + hand_r.col[1].xyz * 0.075
    high, plows = lantern()
    place([high] + plows, Matrix.Translation(grip_r))
    lows.append(pin(rig, quats, "DEF-hand.R", high, plows))
    hand_l = mats["DEF-hand.L"][0]
    fore_l = mats["DEF-forearm.L"][0]
    along = (hand_l.translation - fore_l.translation).normalized()
    out = Vector((1.0, -0.55, 0.0)).normalized()
    out = (out - along * out.dot(along)).normalized()
    up = Vector((0, 0, 1))
    side = up.cross(out).normalized()
    frame = Matrix((side, -out, up)).transposed().to_4x4()
    frame.translation = hand_l.translation + out * 0.075 + Vector((0, 0, -0.08))
    high, plows = kite_shield(emblem)
    place([high] + plows, frame)
    lows.append(pin(rig, quats, "DEF-forearm.L", high, plows))

    def visible(c):
        return c.z > 1.56 or abs(c.x) > 0.63

    flat_metal()
    hero.SKIRT.update(joints=3, hem=0.52, rx=(0.24, 0.34), ry=(0.2, 0.28))
    hero.finish("garde", "Garde", rig, b, lows, visible, 1.95 / 1.83)


if __name__ == "__main__":
    garde()
