import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import bpy  # noqa: E402
import hero  # noqa: E402
from mathutils import Quaternion, Vector  # noqa: E402

PLUM = (0.3, 0.15, 0.2)
OCHRE = (0.42, 0.28, 0.13)
SKIN = (0.5, 0.6, 0.3)
THIN = {
    "DEF-spine.001": 0.8,
    "DEF-spine.002": 0.78,
    "DEF-spine.003": 0.8,
    "DEF-upper_arm.L": 0.82,
    "DEF-upper_arm.R": 0.82,
    "DEF-forearm.L": 0.86,
    "DEF-forearm.R": 0.86,
    "DEF-thigh.L": 0.7,
    "DEF-thigh.R": 0.7,
    "DEF-shin.L": 0.72,
    "DEF-shin.R": 0.72,
    "DEF-neck": 0.7,
    "DEF-shoulder.L": 0.75,
    "DEF-shoulder.R": 0.75,
}
HEAD_SCALE = 1.3


def _weight(obj, v, group):
    g = obj.vertex_groups.get(group)
    if g is None:
        return 0.0
    for e in v.groups:
        if e.group == g.index:
            return e.weight
    return 0.0


def _smooth(x, a, b):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def goblin_face(objs, rig):
    h = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    for obj in objs:
        for v in obj.data.vertices:
            r = v.co - h
            if r.z < -0.1:
                continue
            nose = math.exp(-((r.z - 0.052) / 0.026) ** 2 - (r.x / 0.017) ** 2) * _smooth(-r.y, 0.095, 0.13)
            if nose > 0.001:
                v.co.y -= 0.055 * nose
                v.co.z -= 0.045 * nose**3.0
                v.co.x *= 1.0 + 0.5 * nose * (1.0 - nose)
            ax = abs(r.x)
            ear = _smooth(ax, 0.062, 0.078) * math.exp(-((r.z - 0.04) / 0.045) ** 2) * _smooth(-abs(r.y - 0.01), -0.045, -0.015)
            if ear > 0.001:
                lift = min(1.6, max(0.0, r.z - 0.01) / 0.05)
                reach = ear * (0.03 + 0.13 * lift)
                v.co += Vector((math.copysign(1.0, r.x), 0.8, 0.25 + 0.15 * lift)).normalized() * reach
            mouth = math.exp(-((r.z + 0.005) / 0.02) ** 2) * _smooth(-r.y, 0.07, 0.1) * math.exp(-(r.x / 0.05) ** 2)
            if mouth > 0.001:
                v.co.x += math.copysign(0.012, r.x) * mouth * min(1.0, ax / 0.02)
                v.co.y -= 0.01 * mouth
    hero.face_shape(objs, rig, brow=0.02, nose_width=0.006, cheekbones=0.012, hollow=-0.014, jaw=0.014, chin=0.02, skull=0.006)


def big_head(objs, rig, scale=HEAD_SCALE):
    pivot = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    for obj in objs:
        for v in obj.data.vertices:
            w = _weight(obj, v, "DEF-head")
            if w > 0.0:
                v.co += (v.co - pivot) * (scale - 1.0) * w


def goblin(rig):
    b = hero.base(rig, "Male", None, None, slim=THIN, skin=SKIN)
    head = [b["body"], b["eyes"]] + b["hair"]
    goblin_face([b["body"]] + b["hair"], rig)
    big_head(head, rig)
    return b


def eye_image(path, size=256):
    from PIL import Image, ImageDraw

    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ochre = (206, 128, 46, 255)
    u = size / 16
    w = max(2, int(u * 0.9))
    d.arc([1 * u, 4 * u, 15 * u, 16 * u], 200, 340, fill=ochre, width=w)
    d.arc([1 * u, 0 * u, 15 * u, 12 * u], 20, 160, fill=ochre, width=w)
    d.ellipse([5.6 * u, 5.6 * u, 10.4 * u, 10.4 * u], outline=ochre, width=w)
    d.ellipse([7.2 * u, 7.2 * u, 8.8 * u, 8.8 * u], fill=ochre)
    img.save(path)
    return path


def staff_hold(rig, grip):
    torch = bpy.data.actions["Idle_Torch_Loop"]
    quats = hero._pose_quats(torch, torch.frame_range[0])
    mats = hero.posed_matrices(rig, quats)
    side = "R" if mats["DEF-hand.R"][0].translation.z > mats["DEF-hand.L"][0].translation.z else "L"
    grip = Vector((grip.x if side == "L" else -grip.x, grip.y, grip.z))
    for pb in rig.pose.bones:
        pb.rotation_quaternion = quats.get(pb.name, Quaternion())
    target = hero.link(bpy.data.objects.new("IK_staff", None))
    target.location = grip
    c = rig.pose.bones[f"DEF-forearm.{side}"].constraints.new("IK")
    c.target = target
    c.chain_count = 2
    c.use_tail = True
    bpy.context.view_layer.update()
    for name in (f"DEF-upper_arm.{side}", f"DEF-forearm.{side}"):
        pb = rig.pose.bones[name]
        quats[name] = rig.convert_space(pose_bone=pb, matrix=pb.matrix, from_space="POSE", to_space="LOCAL").to_quaternion()
    pb = rig.pose.bones[f"DEF-forearm.{side}"]
    pb.constraints.remove(pb.constraints[0])
    bpy.data.objects.remove(target)
    for name in (f"DEF-upper_arm.{side}", f"DEF-forearm.{side}"):
        rig.pose.bones[name].rotation_quaternion = quats[name]
    bpy.context.view_layer.update()
    s = -1.0 if side == "R" else 1.0
    hand = rig.pose.bones[f"DEF-hand.{side}"]
    rest = rig.matrix_world @ rig.data.bones[hand.name].matrix_local
    palm = (rest.to_3x3().inverted() @ Vector((0, 0, -1))).normalized()
    want = hero._orient(palm, Vector((s * 0.15, -1.0, -0.2)).normalized(), Vector((-s, 0, 0)))
    m = rig.matrix_world.inverted() @ want
    m.translation = hand.matrix.translation
    quats[hand.name] = rig.convert_space(pose_bone=hand, matrix=m, from_space="POSE", to_space="LOCAL").to_quaternion()
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
    bpy.context.view_layer.update()
    held = {b: q for b, q in quats.items() if b.endswith("." + side)}
    for name in hero.HOLD_ACTIONS:
        fcurves = hero._channels(bpy.data.actions[name]).fcurves
        start = bpy.data.actions[name].frame_range[0]
        for fc in list(fcurves):
            bone = hero._bone_of(fc.data_path)
            if bone in held and fc.data_path.endswith("rotation_quaternion"):
                index, path = fc.array_index, fc.data_path
                fcurves.remove(fc)
                fcurves.new(path, index=index, group_name=bone).keyframe_points.insert(start, held[bone][index])
    return held, side


def orb_staff(mats, hand, side):
    wood_m, bronze_m, glow_m = mats
    s = -1.0 if side == "R" else 1.0
    grip = hand.translation + hand.col[1].xyz.normalized() * 0.07 + Vector((-s, 0, 0)) * 0.028
    foot = Vector((grip.x, grip.y, 0.02))
    top = Vector((grip.x, grip.y, 1.92))
    parts = []
    rings = []
    for i in range(25):
        t = i / 24
        z = foot.z + (top.z - foot.z) * t
        r = 0.016 + 0.005 * t + 0.003 * math.sin(t * 37.0)
        rings.append((grip.x + 0.012 * math.sin(z * 3.1) * (1.0 - math.exp(-abs(z - grip.z) * 4)), grip.y + 0.01 * math.sin(z * 2.3) * (1.0 - math.exp(-abs(z - grip.z) * 4)), z, r, r))
    shaft = hero.loft("Staff", rings, seg=8, cap_top=True)
    for v in shaft.data.vertices:
        a = math.atan2(v.co.y - grip.y, v.co.x - grip.x)
        v.co += (v.co - Vector((grip.x, grip.y, v.co.z))).normalized() * 0.003 * math.sin(a * 2 + v.co.z * 18.0)
    parts.append((shaft, wood_m, 0))
    center = top + Vector((0, 0, 0.11))
    for k, (rx, ry) in enumerate(((90, 0), (90, 60), (90, -60), (0, 0))):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.085, minor_radius=0.0055, major_segments=20, minor_segments=5, location=center)
        ring = bpy.context.active_object
        ring.name = f"OrbRing{k}"
        ring.rotation_euler = (math.radians(rx), 0, math.radians(ry))
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        parts.append((ring, bronze_m, 0))
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=0.045, location=center)
    core = bpy.context.active_object
    core.name = "OrbCore"
    parts.append((core, glow_m, -1))
    parts.append((hero.rod("OrbCollar", top - Vector((0, 0, 0.04)), center - Vector((0, 0, 0.07)), 0.026, 0.014, verts=10), bronze_m, 0))
    parts.append((hero.rod("OrbFinial", center + Vector((0, 0, 0.08)), center + Vector((0, 0, 0.15)), 0.012, 0.002, verts=8), bronze_m, 0))
    for k in range(3):
        a = math.tau * k / 3 + 0.4
        at = center + Vector((math.cos(a) * 0.06, math.sin(a) * 0.06, -0.12))
        parts.append((hero.rod("Chain", center + Vector((math.cos(a) * 0.07, math.sin(a) * 0.07, -0.05)), at + Vector((0, 0, 0.03)), 0.002, verts=4), bronze_m, 0))
        for i, p in enumerate(bell("Bell", at, height=0.04, radius=0.02)):
            if i == 0:
                hero.decimate(p, 0.15)
            parts.append((p, bronze_m, 0))
    for o, _, _ in parts:
        hero.smooth(o)
    return parts


def welded_shell(body, name, keep, offset, smooth_iter, cuts=()):
    import bmesh

    obj = hero.shell(body, name, keep, lambda co: 0.0, cuts=cuts)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
    seen = set()
    for f in list(bm.faces):
        if f in seen:
            continue
        island, stack = set(), [f]
        while stack:
            g = stack.pop()
            if g in island:
                continue
            island.add(g)
            stack.extend(n for e in g.edges for n in e.link_faces if n not in island)
        seen |= island
        if len(island) < 40:
            bmesh.ops.delete(bm, geom=list(island), context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * offset(v.co)
    bm.to_mesh(obj.data)
    bm.free()
    if smooth_iter:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        border = {v.index for e in bm.edges if e.is_boundary for v in e.verts}
        bm.free()
        inner = obj.vertex_groups.new(name="Inner")
        inner.add([i for i in range(len(obj.data.vertices)) if i not in border], 1.0, "REPLACE")
        mod = obj.modifiers.new("Relax", "LAPLACIANSMOOTH")
        mod.iterations = smooth_iter
        mod.lambda_factor = 0.6
        mod.use_volume_preserve = True
        mod.use_normalized = True
        mod.vertex_group = "Inner"
        hero.apply_mods(obj)
        obj.vertex_groups.remove(obj.vertex_groups["Inner"])
    return obj


HOOD = (
    (0.0, 0.0, -0.13, 0.18, 0.16),
    (0.0, 0.0, -0.03, 0.165, 0.165),
    (0.0, 0.01, 0.06, 0.17, 0.18),
    (0.0, 0.025, 0.15, 0.16, 0.175),
    (0.0, 0.05, 0.23, 0.13, 0.15),
    (0.0, 0.09, 0.28, 0.08, 0.1),
    (0.0, 0.16, 0.29, 0.04, 0.05),
    (0.0, 0.22, 0.26, 0.01, 0.012),
)


def push_out(obj, body, clearance, skip=lambda loc: False):
    from mathutils.bvhtree import BVHTree

    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    for v in obj.data.vertices:
        loc, normal, _, _ = bvh.find_nearest(v.co)
        if skip(loc):
            continue
        gap = (v.co - loc).dot(normal)
        if gap < clearance:
            v.co += normal * (clearance - gap)


def hood(body, head):
    import bmesh

    rings = [(head.x + cx, head.y + cy, head.z + z, rx, ry) for cx, cy, z, rx, ry in HOOD]
    obj = hero.loft("Hood", rings, seg=32)
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    cut = []
    for f in bm.faces:
        r = f.calc_center_median() - head
        front = r.y < -0.04 and abs(math.atan2(r.x, -r.y)) < math.radians(62) and r.z < 0.17
        if front:
            cut.append(f)
    bmesh.ops.delete(bm, geom=cut, context="FACES")
    for v in bm.verts:
        r = v.co - head
        if r.y < 0.0 and r.z > 0.1:
            v.co.y -= 0.035 * min(1.0, (r.z - 0.1) / 0.08)
    bm.to_mesh(obj.data)
    bm.free()
    sub = obj.modifiers.new("Sub", "SUBSURF")
    sub.levels = 1
    hero.apply_mods(obj)

    def is_ear(loc):
        return abs(loc.x - head.x) > 0.105 and -0.03 < loc.z - head.z < 0.2

    push_out(obj, body, 0.05, skip=is_ear)
    hero.relax(obj, 3, 0.3)
    hero.solidify(obj, 0.008)
    return obj


def mantle(body, head):
    obj = welded_shell(body, "Mantle", lambda c: 1.36 < c.z < 1.52 and abs(c.x) < 0.21 and (abs(c.x) < 0.15 or c.z > 1.44) and (c - head).z < -0.08, lambda co: 0.035 + 0.01 * max(0.0, co.y) / 0.1, 12)
    hero.ragged_hem(obj, 1.39, depth=0.03, amount=0.45, seed=3.0, freq=14.0)
    hero.solidify(obj, 0.008)
    return obj


def bell(name, center, height, radius):
    rings = []
    for i in range(9):
        t = i / 8
        r = radius * (0.38 + 0.25 * t + 0.4 * t**4)
        rings.append((center.x, center.y, center.z + height / 2 - height * t, r, r))
    body = hero.loft(name, [(center.x, center.y, center.z + height / 2 + 0.004, 0.001, 0.001)] + rings, seg=20)
    hero.solidify(body, 0.006)
    hanger = hero.rod("BellLoop", center + Vector((0, 0, height / 2)), center + Vector((0, 0, height / 2 + 0.03)), 0.01, 0.006, verts=8)
    clapper = hero.rod("Clapper", center, center - Vector((0, 0, height * 0.55)), 0.006, 0.016, verts=8)
    return [body, hanger, clapper]


def beads(name, points, radius):
    objs = []
    for p in points:
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1 if radius > 0.012 else 0, radius=radius, location=p)
        objs.append(bpy.context.active_object)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def on_surface(body, p, lift):
    from mathutils.bvhtree import BVHTree

    bvh = BVHTree.FromObject(body, bpy.context.evaluated_depsgraph_get())
    loc, normal, _, _ = bvh.find_nearest(p)
    return loc + normal * lift


def necklace(body, depth, lift, count):
    pts = []
    for i in range(count + 1):
        t = i / count
        a = math.pi * (0.15 + 0.7 * t)
        x = math.cos(a) * 0.12
        z = 1.46 - depth * math.sin(math.pi * t) ** 1.4
        pts.append(on_surface(body, Vector((x, -0.2, z)), lift))
    return pts


def voyante():
    rig = hero.start()
    b = goblin(rig)
    body = b["body"]
    head = rig.matrix_world @ rig.data.bones["DEF-head"].head_local
    eye = eye_image(Path(bpy.app.tempdir or "/tmp") / "emblem_oeil.png")
    robe_m = hero.fabric("Robe", PLUM, "caban", tile=0.35, dirt=0.5, wear=0.3, cloth=1.0, decal=(eye, (0.0, 1.17), 0.32))
    hood_m = hero.fabric("Hood", PLUM, "caban", tile=0.35, dirt=0.4, wear=0.25, cloth=1.0)
    skirt_m = hero.fabric("Skirt", (0.34, 0.2, 0.16), "caban", tile=0.35, dirt=0.55, wear=0.3, cloth=1.0)
    wrap_m = hero.fabric("Wraps", OCHRE, "rough_linen", tile=0.15, dirt=0.6, cloth=1.0)
    leather_m = hero.fabric("Leather", (0.36, 0.22, 0.11), "brown_leather", tile=0.3, roughness=0.6, dirt=0.35, wear=0.3, cloth=0.5)
    rope_m = hero.fabric("Rope", (0.55, 0.42, 0.25), "rough_linen", tile=0.08, dirt=0.35, cloth=0.6)
    wood_m = hero.fabric("Wood", (0.3, 0.2, 0.12), "brown_leather", tile=0.6, roughness=0.65, wear=0.3)
    bead_m = hero.fabric("Beads", (0.5, 0.3, 0.12), None, roughness=0.45, dirt=0.2, wear=0.4)
    bronze_m = hero.fabric("Bronze", (0.78, 0.55, 0.28), None, roughness=0.45, metallic=0.75, dirt=0.3, wear=0.6)
    crystal_m = hero.fabric("Crystal", (0.25, 0.55, 0.95), None, roughness=0.12, dirt=0.0)
    glow_m = bpy.data.materials.new("OrbGlow")
    bsdf = glow_m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*hero.linear((1.0, 0.72, 0.32)), 1.0)
    bsdf.inputs["Emission Color"].default_value = (*hero.linear((1.0, 0.62, 0.22)), 1.0)
    bsdf.inputs["Emission Strength"].default_value = 3.0
    bsdf.inputs["Roughness"].default_value = 0.3
    glass_m = hero.fabric("Glass", (0.45, 0.32, 0.55), None, roughness=0.1, dirt=0.1)
    lows = []

    robe = welded_shell(body, "Robe", lambda c: 0.96 < c.z < 1.5 and abs(c.x) < 0.38 and not (c.z > 1.42 and abs(c.x) < 0.09), lambda co: 0.022, 20, cuts=(((0.35, 0, 0), (-1, 0, 0)), ((-0.35, 0, 0), (1, 0, 0))))
    lows.append(hero.make_part(robe, lambda o: hero.folds(o, 0.014, 9, 0.4, seed=3.0), robe_m, decimate=0.3))
    skirt = hero.draped_skirt("Skirt", [(0, 0.012, 1.0, 0.18, 0.15), (0, 0.02, 0.82, 0.235, 0.19), (0, 0.03, 0.52, 0.28, 0.225), (0, 0.03, 0.2, 0.3, 0.24)], 0.55, [body], seed=7.0, slit=0.03)
    lows.append(hero.make_part(skirt, lambda o: hero.folds(o, 0.013, 8, 0.3, seed=7.0), skirt_m, decimate=0.18, subdiv=0))
    lows[-1]["skirt"] = True

    lows.append(hero.make_part(hood(body, head), lambda o: hero.folds(o, 0.01, 12, 0.8, seed=13.0), hood_m, decimate=0.5))
    lows[-1]["tail"] = True
    lows.append(hero.make_part(mantle(body, head), lambda o: hero.folds(o, 0.012, 11, 0.6, seed=14.0), hood_m, decimate=0.45))

    for s in (-1, 1):
        wrap = welded_shell(body, "Wraps", lambda c, s=s: 0.48 < c.x * s < 0.65 and c.z > 1.3, lambda co: 0.011, 4, cuts=(((s * 0.49, 0, 0), (s, 0, 0)), ((s * 0.645, 0, 0), (-s, 0, 0))))
        lows.append(hero.make_part(wrap, lambda o: hero.twist(o, 160.0, 0.0025), wrap_m, decimate=0.6))
    legwrap = hero.shell(body, "LegWraps", lambda c: 0.07 < c.z < 0.44, lambda co: 0.01, cuts=(((0, 0, 0.43), (0, 0, -1)), ((0, 0, 0.08), (0, 0, 1))))
    lows.append(hero.make_part(legwrap, lambda o: hero.twist(o, 160.0, 0.004), wrap_m, decimate=0.4))
    lows[-1]["legs"] = True
    for s in (-1, 1):
        sole = hero.box("Sole", (s * 0.089, -0.04, 0.008), (0.1, 0.27, 0.016), bevel=0.005)
        lows.append(hero.make_part(sole, None, leather_m, subdiv=0, bone=f"DEF-foot.{'L' if s > 0 else 'R'}"))

    lows.append(hero.make_part(hero.ring("Belt", 1.0, 0.2, 0.165, 0.035), lambda o: hero.twist(o, 300.0, 0.003), rope_m, subdiv=1))
    satchel = hero.box("Satchel", (0.23, -0.03, 0.88), (0.07, 0.18, 0.16), bevel=0.02)
    lows.append(hero.make_part(satchel, lambda o: hero.folds(o, 0.004, 20, 1.0, seed=2.0), leather_m, subdiv=1, bone="DEF-hips"))
    flap = hero.box("Flap", (0.268, -0.03, 0.925), (0.012, 0.19, 0.09), bevel=0.004)
    lows.append(hero.make_part(flap, None, leather_m, subdiv=0, bone="DEF-hips"))
    for k, y in enumerate((-0.07, 0.0)):
        at = Vector((-0.215, y, 0.93))
        lows.append(hero.make_part(hero.rod("Vial", at, at - Vector((0, 0, 0.07)), 0.016, verts=10), None, glass_m, subdiv=1, bone="DEF-hips"))
        lows.append(hero.make_part(hero.rod("Cork", at + Vector((0, 0, 0.02)), at, 0.01, verts=8), None, wood_m, subdiv=0, bone="DEF-hips"))
    for k, a in enumerate((0.15, -0.1, -0.35)):
        at = Vector((math.cos(a) * 0.235, math.sin(a) * 0.2, 0.92 - 0.02 * k))
        for i, p in enumerate(bell("Grelot", at, height=0.05, radius=0.024)):
            lows.append(hero.make_part(p, None, bronze_m, subdiv=1, bone="DEF-hips", decimate=0.15 if i == 0 else None))

    for depth, lift, count, r in ((0.12, 0.045, 16, 0.009), (0.2, 0.05, 20, 0.008), (0.27, 0.055, 22, 0.01)):
        lows.append(hero.make_part(beads("Beads", necklace(body, depth, lift, count), r), None, bead_m, subdiv=0))
    amulet_at = on_surface(body, Vector((0.0, -0.2, 1.19)), 0.075)
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.028, depth=0.05, location=amulet_at)
    top = bpy.context.active_object
    bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.028, depth=0.03, location=amulet_at - Vector((0, 0, 0.04)), rotation=(math.pi, 0, 0))
    bottom = bpy.context.active_object
    for o in (top, bottom):
        o.select_set(True)
    bpy.context.view_layer.objects.active = top
    bpy.ops.object.join()
    gem = bpy.context.active_object
    gem.name = "Amulet"
    gem.rotation_euler = (math.radians(10), 0, math.radians(45))
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    lows.append(hero.make_part(gem, None, crystal_m, subdiv=0))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.036, minor_radius=0.004, major_segments=16, minor_segments=4, location=amulet_at - Vector((0, 0, 0.012)), rotation=(math.pi / 2, 0, 0))
    lows.append(hero.make_part(bpy.context.active_object, None, bronze_m, subdiv=1))

    held, side = staff_hold(rig, Vector((0.4, -0.16, 1.02)))
    staff, glows = pin_hand(rig, held, side, lambda hand: orb_staff((wood_m, bronze_m, glow_m), hand, side))
    lows += staff
    b["hair"] += glows
    hero.finish("voyante", "Voyante", rig, b, lows, visible, 1.2 / 1.83, body_ratio=0.36)


def visible(c):
    return c.z > 1.47 or abs(c.x) > 0.63 or 0.33 < abs(c.x) < 0.51 or (0.42 < c.z < 0.92 and abs(c.x) < 0.3) or c.z < 0.075


def pin_hand(rig, quats, side, build):
    mats = hero.posed_matrices(rig, quats)
    hand, rest = mats[f"DEF-hand.{side}"]
    back = rest @ hand.inverted()
    out, glows = [], []
    for p, m, sub in build(hand):
        p.matrix_world = back @ p.matrix_world
        bpy.ops.object.select_all(action="DESELECT")
        p.select_set(True)
        bpy.context.view_layer.objects.active = p
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        if sub < 0:
            p.data.materials.clear()
            p.data.materials.append(m)
            hero.smooth(p)
            p.vertex_groups.new(name=f"DEF-hand.{side}").add(list(range(len(p.data.vertices))), 1.0, "REPLACE")
            p.data.uv_layers.new(name="UVMap")
            glows.append(p)
            continue
        out.append(hero.make_part(p, None, m, subdiv=sub, bone=f"DEF-hand.{side}"))
    return out, glows


if __name__ == "__main__":
    voyante()
