import json
import math
import os
import sys
import tempfile
from pathlib import Path

import bpy
import bmesh  # noqa: I001
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import rongeur_sdf as sdf  # noqa: E402

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
HIGH = Path(ARGS[0] if ARGS else "out/rongeur/rongeur_high.blend")
OUT = Path(ARGS[1] if len(ARGS) > 1 else "game/assets")
REPORT = Path(ARGS[2]) if len(ARGS) > 2 else HIGH.parent / "deform_report.json"
ATLAS = 1024
BODY_TRIS = 10500
FPS = 30
RUN_FRAMES = 12
RUN_SPEED = 6.5
RUN_DUTY = 0.38
RUN_PHASES = {"hand.L": 0.0, "hand.R": 0.12, "foot.L": 0.5, "foot.R": 0.62}
RUN_LIFT = {"hand": 0.2, "foot": 0.24}
RUN_CENTER = {"hand": -0.2, "foot": 0.0}
LIMITS = {"stretch_max": 1.9, "squash_min": 0.35, "flipped": 40, "below_ground": 0.03, "limb_overlap": 60}

BONES = {
    "hips": ((0, -0.50, 1.05), (0, -0.22, 1.32), None),
    "spine": ((0, -0.22, 1.32), (0, 0.05, 1.55), "hips"),
    "chest": ((0, 0.05, 1.55), (0, 0.32, 1.70), "spine"),
    "neck": ((0, 0.32, 1.70), (0, 0.62, 1.58), "chest"),
    "head": ((0, 0.62, 1.58), (0, 1.00, 1.46), "neck"),
    "jaw": (tuple(sdf.jaw(0, 0.05, -0.045)), tuple(sdf.jaw(0, 0.24, -0.07)), "head"),
}
LIMB_BONES = {
    "upper_arm": ((0.42, 0.30, 1.62), (0.66, 0.30, 1.00), "chest"),
    "forearm": ((0.66, 0.30, 1.00), (0.64, 0.62, 0.20), "upper_arm"),
    "hand": ((0.64, 0.62, 0.20), (0.64, 0.95, 0.06), "forearm"),
    "thigh": ((0.22, -0.46, 1.04), (0.36, -0.06, 0.64), "hips"),
    "shin": ((0.36, -0.06, 0.64), (0.32, -0.50, 0.20), "thigh"),
    "foot": ((0.32, -0.50, 0.20), (0.32, -0.12, 0.05), "shin"),
}
DISTAL = ("forearm", "hand", "shin", "foot")
TORSO = ("hips", "spine", "chest")


def select_only(objs, active=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or objs[0]


def copy_obj(src, name):
    obj = src.copy()
    obj.data = src.data.copy()
    obj.name = name
    bpy.context.collection.objects.link(obj)
    return obj


def join(objs, name):
    select_only(objs)
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def tris(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def pixels(image):
    arr = np.empty(len(image.pixels), dtype=np.float32)
    image.pixels.foreach_get(arr)
    return arr.reshape(-1, 4)


def build_meshes():
    bpy.ops.wm.open_mainfile(filepath=str(HIGH))
    highs = [o for o in bpy.data.objects if o.type == "MESH"]
    body = bpy.data.objects["Rongeur"]
    low_body = copy_obj(body, "LowBody")
    dec = low_body.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = BODY_TRIS / tris(low_body)
    select_only([low_body])
    bpy.ops.object.modifier_apply(modifier="Decimate")
    parts = [copy_obj(o, "Low" + o.name) for o in highs if o is not body]
    for o in parts:
        o.data.materials.clear()
    low = join([low_body] + parts, "Low")
    low.data.materials.clear()
    for poly in low.data.polygons:
        poly.use_smooth = True
    return highs, low


def unwrap(low):
    for uv in list(low.data.uv_layers):
        low.data.uv_layers.remove(uv)
    low.data.uv_layers.new(name="UVMap")
    select_only([low])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.003, area_weight=0.0, scale_to_bounds=False)
    bpy.ops.uv.pack_islands(margin=0.004, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_image(kind, low, highs, image, samples, **kw):
    scene = bpy.context.scene
    scene.cycles.samples = samples
    tree = low.data.materials[0].node_tree
    target = tree.nodes["Target"]
    target.image = image
    tree.nodes.active = target
    select_only(highs + [low], active=low)
    bpy.ops.object.bake(type=kind, use_selected_to_active=bool(highs), use_clear=True, margin=6, **kw)


def new_image(name, fill, non_color=True, size=ATLAS):
    img = bpy.data.images.new(name, size, size, alpha=False, float_buffer=False)
    if non_color:
        img.colorspace_settings.name = "Non-Color"
    px = np.zeros((size * size, 4), dtype=np.float32)
    px[:, :3] = fill
    px[:, 3] = 1.0
    img.pixels.foreach_set(px.ravel())
    return img


def save_png(img, path):
    img.filepath_raw = str(path)
    img.file_format = "PNG"
    img.save()


def bake(highs, low):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    bake = scene.render.bake
    bake.cage_extrusion = 0.02
    bake.max_ray_distance = 0.05
    mat = bpy.data.materials.new("Rongeur")
    mat.use_backface_culling = False
    target = mat.node_tree.nodes.new("ShaderNodeTexImage")
    target.name = "Target"
    low.data.materials.append(mat)
    color = new_image("bake_color", 0.15, non_color=False)
    normal = new_image("bake_normal", (0.5, 0.5, 1.0))
    rough = new_image("bake_rough", 0.7)
    glow = new_image("bake_glow", 0.0)
    ao = new_image("bake_ao", 1.0)
    bake_image("NORMAL", low, highs, normal, 4)
    bake_image("DIFFUSE", low, highs, color, 4, pass_filter={"COLOR"})
    bake_image("ROUGHNESS", low, highs, rough, 1)
    bake_image("EMIT", low, highs, glow, 1)
    for h in highs:
        h.hide_render = True
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Bake")
    scene.world.light_settings.distance = 0.12
    bake_image("AO", low, [], ao, 64)
    c = pixels(color)
    a = pixels(ao)[:, :1]
    c[:, :3] *= 0.35 + 0.65 * a
    out = {}
    tex_dir = OUT / "textures"
    tex_dir.mkdir(parents=True, exist_ok=True)
    out["color"] = bpy.data.images.new("rongeur_color", ATLAS, ATLAS, alpha=False)
    out["color"].pixels.foreach_set(c.ravel())
    orm = np.ones_like(c)
    orm[:, 0] = a[:, 0]
    orm[:, 1] = pixels(rough)[:, 0]
    orm[:, 2] = 0.0
    out["orm"] = bpy.data.images.new("rongeur_orm", ATLAS, ATLAS, alpha=False)
    out["orm"].colorspace_settings.name = "Non-Color"
    out["orm"].pixels.foreach_set(orm.ravel())
    out["normal"] = bpy.data.images.new("rongeur_normal", ATLAS, ATLAS, alpha=False)
    out["normal"].colorspace_settings.name = "Non-Color"
    out["normal"].pixels.foreach_set(pixels(normal).ravel())
    g = pixels(glow)
    out["glow"] = bpy.data.images.new("rongeur_glow", ATLAS, ATLAS, alpha=False)
    out["glow"].pixels.foreach_set(g.ravel())
    out["glow"].scale(ATLAS // 4, ATLAS // 4)
    for key, img in out.items():
        save_png(img, tex_dir / f"{img.name}.png")
    tree = mat.node_tree
    tree.nodes.remove(target)
    bsdf = tree.nodes["Principled BSDF"]
    nodes = {}
    for key, img in out.items():
        nd = tree.nodes.new("ShaderNodeTexImage")
        nd.image = img
        nodes[key] = nd
    tree.links.new(nodes["color"].outputs["Color"], bsdf.inputs["Base Color"])
    sep = tree.nodes.new("ShaderNodeSeparateColor")
    tree.links.new(nodes["orm"].outputs["Color"], sep.inputs["Color"])
    tree.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
    tree.links.new(sep.outputs["Blue"], bsdf.inputs["Metallic"])
    nmap = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(nodes["normal"].outputs["Color"], nmap.inputs["Color"])
    tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    tree.links.new(nodes["glow"].outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 1.0
    for h in highs:
        bpy.data.objects.remove(h)
    for img in (color, normal, rough, glow, ao):
        bpy.data.images.remove(img)


def armature():
    arm_data = bpy.data.armatures.new("RongeurRig")
    rig = bpy.data.objects.new("RongeurRig", arm_data)
    bpy.context.collection.objects.link(rig)
    select_only([rig])
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    for name, (head, tail, parent) in BONES.items():
        b = eb.new(name)
        b.head, b.tail = head, tail
        if parent:
            b.parent = eb[parent]
    for side, suffix in ((1, ".L"), (-1, ".R")):
        for name, (head, tail, parent) in LIMB_BONES.items():
            b = eb.new(name + suffix)
            b.head = (head[0] * side, head[1], head[2])
            b.tail = (tail[0] * side, tail[1], tail[2])
            b.parent = eb[parent] if parent in BONES else eb[parent + suffix]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


def jaw_weight(p):
    rel = p - sdf.HEAD_ORIGIN
    a = rel @ sdf.HEAD_FWD / sdf.HS
    b = rel @ sdf.HEAD_UP / sdf.HS
    hinge_a, hinge_b = 0.05, -0.045
    ang = np.arctan2(b - hinge_b, a - hinge_a)
    split = -sdf.JAW_OPEN * 0.5
    w = np.clip((split - ang) / 0.25 + 0.5, 0.0, 1.0)
    near = np.linalg.norm(rel, axis=1) < 0.5 * sdf.HS
    return np.where(near & (a > hinge_a - 0.06), w, 0.0)


def skin(low, rig):
    proxy = copy_obj(low, "WeightProxy")
    bm = bmesh.new()
    bm.from_mesh(proxy.data)
    islands = []
    seen = set()
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, island = [f], []
        seen.add(f.index)
        while stack:
            cur = stack.pop()
            island.append(cur)
            for e in cur.edges:
                for g in e.link_faces:
                    if g.index not in seen:
                        seen.add(g.index)
                        stack.append(g)
        islands.append(island)
    biggest = max(islands, key=len)
    keep = {f.index for f in biggest}
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in keep], context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(proxy.data)
    bm.free()
    select_only([proxy, rig], active=rig)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    p = np.array([v.co[:] for v in proxy.data.vertices])
    jw = jaw_weight(p)
    jaw_g = proxy.vertex_groups["jaw"]
    for i, w in enumerate(jw):
        if w <= 0.0:
            continue
        for g in proxy.vertex_groups:
            try:
                old = g.weight(i)
            except RuntimeError:
                continue
            g.add([i], old * (1 - w), "REPLACE")
        jaw_g.add([i], float(w), "ADD")
    for vg in proxy.vertex_groups:
        if vg.name not in low.vertex_groups:
            low.vertex_groups.new(name=vg.name)
    transfer = low.modifiers.new("Weights", "DATA_TRANSFER")
    transfer.object = proxy
    transfer.use_vert_data = True
    transfer.data_types_verts = {"VGROUP_WEIGHTS"}
    transfer.vert_mapping = "POLYINTERP_NEAREST"
    select_only([low])
    bpy.ops.object.datalayout_transfer(modifier="Weights")
    bpy.ops.object.modifier_apply(modifier="Weights")
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.ops.object.vertex_group_limit_total(limit=4)
    bpy.ops.object.vertex_group_normalize_all(lock_active=False)
    bpy.data.objects.remove(proxy)
    low.name = "Rongeur"
    low.parent = rig
    mod = low.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    return low


def key_pose(rig, frame, rotations, hips_z=0.0):
    for pb in rig.pose.bones:
        pb.rotation_mode = "XYZ"
        rot = rotations.get(pb.name, (0.0, 0.0, 0.0))
        pb.rotation_euler = tuple(math.radians(a) for a in rot)
        pb.keyframe_insert("rotation_euler", frame=frame)
    hips = rig.pose.bones["hips"]
    hips.location = (0, hips_z, 0)
    hips.keyframe_insert("location", frame=frame)


def mirrored(base, phase_l, phase_r):
    out = dict(base)
    for name, rot in phase_l.items():
        out[name + ".L"] = rot
    for name, rot in phase_r.items():
        out[name + ".R"] = rot
    return out


def limb_targets(rig, limbs):
    targets = {}
    for limb in limbs:
        name, side = limb.split(".")
        bone = rig.pose.bones[("forearm." if name == "hand" else "shin.") + side]
        empty = bpy.data.objects.new("ik_" + limb, None)
        bpy.context.collection.objects.link(empty)
        empty.location = rig.matrix_world @ bone.bone.tail_local
        ik = bone.constraints.new("IK")
        ik.target = empty
        ik.chain_count = 2
        targets[limb] = empty
        end = rig.pose.bones[limb]
        level = bpy.data.objects.new("rot_" + limb, None)
        bpy.context.collection.objects.link(level)
        level.matrix_world = rig.matrix_world @ end.bone.matrix_local
        level.parent = empty
        level.matrix_parent_inverse = empty.matrix_world.inverted()
        lock = end.constraints.new("COPY_ROTATION")
        lock.target = level
        targets["rot_" + limb] = level
    return targets


def bake_pose(rig, length, targets):
    select_only([rig])
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.nla.bake(
        frame_start=1,
        frame_end=length,
        only_selected=True,
        visual_keying=True,
        clear_constraints=True,
        use_current_action=True,
        bake_types={"POSE"},
    )
    bpy.ops.object.mode_set(mode="OBJECT")
    for empty in targets.values():
        bpy.data.objects.remove(empty)


def run_cycle(rig, action):
    action("run", RUN_FRAMES + 1, [])
    period = RUN_FRAMES / FPS
    stance = RUN_SPEED * RUN_DUTY * period
    empties = limb_targets(rig, RUN_PHASES)
    targets = {}
    for limb, phase in RUN_PHASES.items():
        name = limb.split(".")[0]
        empty = empties[limb]
        targets[limb] = (empty, empty.location + Vector((0, RUN_CENTER[name], 0)), phase, RUN_LIFT[name])
    hips = rig.pose.bones["hips"]
    for frame in range(1, RUN_FRAMES + 2):
        t = (frame - 1) / RUN_FRAMES
        for empty, rest, phase, lift in targets.values():
            u = (t - phase) % 1.0
            if u < RUN_DUTY:
                y = stance / 2 - stance * u / RUN_DUTY
                z = 0.0
            else:
                w = (u - RUN_DUTY) / (1.0 - RUN_DUTY)
                y = -stance / 2 + stance * (0.5 - 0.5 * math.cos(math.pi * w))
                z = lift * math.sin(math.pi * w)
            empty.location = rest + Vector((0, y, z))
            empty.keyframe_insert("location", frame=frame)
        wave = math.cos(math.tau * t)
        hips.rotation_mode = "XYZ"
        hips.location = (0, 0.04 * wave, 0)
        hips.keyframe_insert("location", frame=frame)
        for name, amp in (("spine", 7), ("chest", 5), ("head", -9), ("jaw", 6)):
            pb = rig.pose.bones[name]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (math.radians(amp * math.sin(math.tau * t)), 0, 0)
            pb.keyframe_insert("rotation_euler", frame=frame)
    bake_pose(rig, RUN_FRAMES + 1, empties)


def animate(rig):
    rig.animation_data_create()
    actions = {}

    def action(name, length, poses):
        act = bpy.data.actions.new(name)
        rig.animation_data.action = act
        for frame, rots, z in poses:
            key_pose(rig, frame, rots, z)
        act.use_fake_user = True
        act.frame_range = (1, length)
        actions[name] = act

    breath = [
        (1, {"chest": (0, 0, 0), "neck": (0, 0, 0), "jaw": (0, 0, 0)}, 0.0),
        (31, {"chest": (-3, 0, 0), "neck": (4, 0, 3), "jaw": (-5, 0, 0)}, 0.01),
        (61, {"chest": (0, 0, 0), "neck": (0, 0, 0), "jaw": (0, 0, 0)}, 0.0),
    ]
    idle_targets = limb_targets(rig, RUN_PHASES)
    action("idle", 61, breath)
    bake_pose(rig, 61, idle_targets)
    run_cycle(rig, action)
    attack_targets = limb_targets(rig, RUN_PHASES)
    attack = [
        (1, {}, 0.0),
        (8, {"spine": (12, 0, 0), "chest": (8, 0, 0), "neck": (-6, 0, 0), "head": (6, 0, 0), "jaw": (-22, 0, 0)}, -0.04),
        (14, {"spine": (-6, 0, 0), "chest": (-4, 0, 0), "neck": (6, 0, 0), "head": (-8, 0, 0), "jaw": (8, 0, 0)}, 0.08),
        (24, {}, 0.0),
    ]
    hand_keys = ((1, 0.0, 0.0, 0.0), (8, -0.05, 0.55, -40.0), (14, 0.38, 0.03, 15.0), (19, 0.3, 0.03, 10.0), (24, 0.0, 0.0, 0.0))
    action("attack", 24, attack)
    for limb in ("hand.L", "hand.R"):
        empty = attack_targets[limb]
        rest = empty.location.copy()
        for frame, dy, dz, pitch in hand_keys:
            empty.location = rest + Vector((0, dy, dz))
            empty.rotation_euler = (math.radians(pitch), 0, 0)
            empty.keyframe_insert("location", frame=frame)
            empty.keyframe_insert("rotation_euler", frame=frame)
    bake_pose(rig, 24, attack_targets)
    for act in actions.values():
        track = rig.animation_data.nla_tracks.new()
        track.name = act.name
        track.strips.new(act.name, 1, act)
    rig.animation_data.action = None
    return actions


def dominant_groups(obj):
    names = {g.index: g.name for g in obj.vertex_groups}
    out = []
    for v in obj.data.vertices:
        best = max(v.groups, key=lambda g: g.weight, default=None)
        out.append((names[best.group], best.weight) if best else ("hips", 0.0))
    return out


def evaluated(obj):
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    mesh = ev.to_mesh()
    co = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    return co.reshape(-1, 3)


def face_normals(co, faces):
    a, b, c = co[faces[:, 0]], co[faces[:, 1]], co[faces[:, 2]]
    n = np.cross(b - a, c - a)
    return n / np.maximum(np.linalg.norm(n, axis=1), 1e-12)[:, None]


def overlap_pairs(co, faces, set_a, set_b):
    ta = BVHTree.FromPolygons([tuple(x) for x in co], [tuple(f) for f in faces[set_a]])
    tb = BVHTree.FromPolygons([tuple(x) for x in co], [tuple(f) for f in faces[set_b]])
    return len(ta.overlap(tb))


def deformation_report(obj, rig, actions):
    obj.data.calc_loop_triangles()
    faces = np.array([t.vertices[:] for t in obj.data.loop_triangles])
    edges = np.array([e.vertices[:] for e in obj.data.edges])
    groups = dominant_groups(obj)
    full = np.array([g[0] for g in groups])
    kinds = np.array([g.split(".")[0] for g in full])
    strong = np.array([g[1] > 0.85 for g in groups])
    face_kind = kinds[faces[:, 0]]
    face_bone = full[faces[:, 0]]
    face_strong = strong[faces].all(axis=1)
    distal = np.where(np.isin(face_kind, DISTAL) & face_strong)[0]
    torso = np.where(np.isin(face_kind, TORSO) & face_strong)[0]
    rig.animation_data.action = None
    for t in rig.animation_data.nla_tracks:
        t.mute = True
    bpy.context.scene.frame_set(1)
    for pb in rig.pose.bones:
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (0, 0, 0)
        pb.location = (0, 0, 0)
    bpy.context.view_layer.update()
    rest = evaluated(obj)
    rest_len = np.linalg.norm(rest[edges[:, 0]] - rest[edges[:, 1]], axis=1)
    rest_n = face_normals(rest, faces)
    base_overlap = overlap_pairs(rest, faces, distal, torso)
    report = {"limits": LIMITS, "rest_overlap": base_overlap, "actions": {}}
    ok = True
    for name, act in actions.items():
        rig.animation_data.action = act
        start, end = (int(x) for x in act.frame_range)
        worst = {"stretch_max": 0.0, "squash_min": 9.0, "flipped": 0, "below_ground": 0.0, "limb_overlap": 0}
        for frame in range(start, end + 1, 2):
            bpy.context.scene.frame_set(frame)
            co = evaluated(obj)
            ratio = np.linalg.norm(co[edges[:, 0]] - co[edges[:, 1]], axis=1) / np.maximum(rest_len, 1e-6)
            worst["stretch_max"] = max(worst["stretch_max"], float(np.percentile(ratio, 99.9)))
            worst["squash_min"] = min(worst["squash_min"], float(np.percentile(ratio, 0.1)))
            rots = {}
            for pb in rig.pose.bones:
                m = pb.matrix @ pb.bone.matrix_local.inverted()
                rots[pb.name.split(".")[0] + ("" if "." not in pb.name else "." + pb.name.split(".")[1])] = np.array(m.to_3x3())
            expected = np.einsum("fij,fj->fi", np.stack([rots[b] for b in face_bone]), rest_n)
            flipped = np.sum(face_normals(co, faces) * expected, axis=1) < -0.2
            if int(flipped.sum()) > worst["flipped"]:
                worst["flipped"] = int(flipped.sum())
                kinds_f, counts = np.unique(face_kind[flipped], return_counts=True)
                worst["flipped_where"] = {str(k): int(c) for k, c in zip(kinds_f, counts)}
                worst["flipped_frame"] = frame
            world = np.array(obj.matrix_world)[:3, :3] @ co.T
            low_i = int(np.argmin(world[2]))
            if -world[2][low_i] > worst["below_ground"]:
                worst["below_ground"] = float(-world[2][low_i])
                worst["below_where"] = [str(kinds[low_i]), frame]
            worst["limb_overlap"] = max(worst["limb_overlap"], overlap_pairs(co, faces, distal, torso) - base_overlap)
        bad = [k for k, lim in LIMITS.items() if (worst[k] < lim if k == "squash_min" else worst[k] > lim)]
        worst["failed"] = bad
        ok = ok and not bad
        report["actions"][name] = worst
    rig.animation_data.action = None
    for t in rig.animation_data.nla_tracks:
        t.mute = False
    report["passed"] = ok
    return report


def export(path):
    bpy.context.scene.render.fps = FPS
    select_only([o for o in bpy.data.objects if o.type in ("MESH", "ARMATURE")])
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLTF_SEPARATE",
        export_texture_dir="textures",
        use_selection=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
        export_image_format="AUTO",
    )


if __name__ == "__main__":
    baked = Path(tempfile.gettempdir()) / "rongeur_baked.blend"
    if os.environ.get("RONGEUR_REUSE_BAKE") and baked.exists():
        bpy.ops.wm.open_mainfile(filepath=str(baked))
        low = bpy.data.objects["Low"]
    else:
        highs, low = build_meshes()
        print("low triangles", tris(low))
        unwrap(low)
        bake(highs, low)
        bpy.ops.wm.save_as_mainfile(filepath=str(baked))
    rig = armature()
    body = skin(low, rig)
    actions = animate(rig)
    report = deformation_report(body, rig, actions)
    report["triangles"] = tris(body)
    REPORT.parent.mkdir(parents=True, exist_ok=True)
    REPORT.write_text(json.dumps(report, indent=1))
    print(json.dumps(report, indent=1))
    export(OUT / "char_rongeur.gltf")
    bpy.ops.wm.save_as_mainfile(filepath=str(Path(tempfile.gettempdir()) / "rongeur_game.blend"))
    if not report["passed"]:
        sys.exit("deformation check failed: see " + str(REPORT))
