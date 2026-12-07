import math
import sys
import tempfile
from pathlib import Path

import bpy
from mathutils import Vector

ARGS = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
HIGH = Path(ARGS[0] if ARGS else "out/rongeur/rongeur_high.blend")
OUT = Path(ARGS[1] if len(ARGS) > 1 else "game/assets")
BAKE_SIZE = 1024
BODY_TRIS = 9000
FPS = 30
RUN_FRAMES = 12
RUN_SPEED = 6.5
RUN_DUTY = 0.38
RUN_PHASES = {"hand.L": 0.0, "hand.R": 0.12, "foot.L": 0.5, "foot.R": 0.62}
RUN_LIFT = {"hand": 0.2, "foot": 0.24}
RUN_CENTER = {"hand": -0.2, "foot": 0.0}

BONES = {
    "hips": ((0, -0.50, 1.05), (0, -0.22, 1.32), None),
    "spine": ((0, -0.22, 1.32), (0, 0.05, 1.55), "hips"),
    "chest": ((0, 0.05, 1.55), (0, 0.32, 1.70), "spine"),
    "neck": ((0, 0.32, 1.70), (0, 0.62, 1.58), "chest"),
    "head": ((0, 0.62, 1.58), (0, 1.00, 1.46), "neck"),
}
LIMB_BONES = {
    "upper_arm": ((0.42, 0.30, 1.62), (0.66, 0.30, 1.00), "chest"),
    "forearm": ((0.66, 0.30, 1.00), (0.64, 0.62, 0.20), "upper_arm"),
    "hand": ((0.64, 0.62, 0.20), (0.64, 0.95, 0.06), "forearm"),
    "thigh": ((0.22, -0.46, 1.04), (0.36, -0.06, 0.64), "hips"),
    "shin": ((0.36, -0.06, 0.64), (0.32, -0.50, 0.20), "thigh"),
    "foot": ((0.32, -0.50, 0.20), (0.32, -0.12, 0.05), "shin"),
}


def select_only(objs, active=None):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = active or objs[0]


def duplicate(objs):
    select_only(objs)
    bpy.ops.object.duplicate()
    return list(bpy.context.selected_objects)


def join(objs, name):
    select_only(objs)
    bpy.ops.object.convert(target="MESH")
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    return obj


def tris(obj):
    obj.data.calc_loop_triangles()
    return len(obj.data.loop_triangles)


def build_meshes():
    bpy.ops.wm.open_mainfile(filepath=str(HIGH))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    eyes = [o for o in meshes if o.name.startswith("Eye")]
    others = [o for o in meshes if o not in eyes]
    high = join(duplicate(others), "High")

    body = bpy.data.objects["Rongeur"]
    select_only([body])
    for mod in list(body.modifiers):
        body.modifiers.remove(mod)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="DESELECT")
    bpy.ops.object.mode_set(mode="OBJECT")
    for poly in body.data.polygons:
        poly.select = poly.material_index == 1
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.separate(type="SELECTED")
    bpy.ops.object.mode_set(mode="OBJECT")
    flaps = [o for o in bpy.context.selected_objects if o != body][0]
    dec = body.modifiers.new("Decimate", "DECIMATE")
    dec.ratio = BODY_TRIS / tris(body)
    select_only([body])
    bpy.ops.object.modifier_apply(modifier="Decimate")
    proxy = duplicate([body])[0]
    proxy.name = "WeightProxy"
    low = join([body, flaps] + [o for o in others if o not in (body, high)], "Low")
    for poly in low.data.polygons:
        poly.use_smooth = True
    return high, low, eyes, proxy


def unwrap(low):
    select_only([low])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")


def drop_occlusion():
    for mat in bpy.data.materials:
        if not mat.node_tree:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "AMBIENT_OCCLUSION":
                for link in list(node.outputs["AO"].links):
                    mat.node_tree.links.remove(link)


def bake(high, low):
    drop_occlusion()
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 8
    images = {}
    for kind in ("color", "normal"):
        img = bpy.data.images.new(f"rongeur_{kind}", BAKE_SIZE, BAKE_SIZE)
        if kind == "normal":
            img.colorspace_settings.name = "Non-Color"
        images[kind] = img
    mat = bpy.data.materials.new("Rongeur")
    tree = mat.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 0.6
    tex = {}
    for kind, img in images.items():
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = img
        tex[kind] = node
    low.data.materials.clear()
    low.data.materials.append(mat)
    select_only([high, low], active=low)
    bake = scene.render.bake
    bake.use_selected_to_active = True
    bake.cage_extrusion = 0.03
    bake.max_ray_distance = 0.08
    bake.margin = 8
    tree.nodes.active = tex["color"]
    bake.use_pass_direct = False
    bake.use_pass_indirect = False
    bake.use_pass_color = True
    bpy.ops.object.bake(type="DIFFUSE")
    tree.nodes.active = tex["normal"]
    bpy.ops.object.bake(type="NORMAL")
    for kind, img in images.items():
        path = Path(tempfile.gettempdir()) / f"char_rongeur_{kind}.png"
        img.filepath_raw = str(path)
        img.file_format = "PNG"
        img.save()
    tree.links.new(tex["color"].outputs["Color"], bsdf.inputs["Base Color"])
    nmap = tree.nodes.new("ShaderNodeNormalMap")
    tree.links.new(tex["normal"].outputs["Color"], nmap.inputs["Color"])
    tree.links.new(nmap.outputs["Normal"], bsdf.inputs["Normal"])
    bpy.data.objects.remove(high)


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


def skin(low, eyes, rig, proxy):
    obj = join([low] + eyes, "Rongeur")
    select_only([proxy, rig], active=rig)
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    for vg in proxy.vertex_groups:
        obj.vertex_groups.new(name=vg.name)
    transfer = obj.modifiers.new("Weights", "DATA_TRANSFER")
    transfer.object = proxy
    transfer.use_vert_data = True
    transfer.data_types_verts = {"VGROUP_WEIGHTS"}
    transfer.vert_mapping = "POLYINTERP_NEAREST"
    select_only([obj])
    bpy.ops.object.datalayout_transfer(modifier="Weights")
    bpy.ops.object.modifier_apply(modifier="Weights")
    bpy.data.objects.remove(proxy)
    obj.parent = rig
    mod = obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig
    return obj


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


def run_cycle(rig, action):
    action("run", RUN_FRAMES + 1, [])
    period = RUN_FRAMES / FPS
    stance = RUN_SPEED * RUN_DUTY * period
    targets = {}
    for limb, phase in RUN_PHASES.items():
        name, side = limb.split(".")
        bone = rig.pose.bones[("forearm." if name == "hand" else "shin.") + side]
        empty = bpy.data.objects.new("ik_" + limb, None)
        bpy.context.collection.objects.link(empty)
        rest = rig.matrix_world @ bone.bone.tail_local
        ik = bone.constraints.new("IK")
        ik.target = empty
        ik.chain_count = 2
        targets[limb] = (empty, rest + Vector((0, RUN_CENTER[name], 0)), phase, RUN_LIFT[name])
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
        for name, amp in (("spine", 7), ("chest", 5), ("head", -9)):
            pb = rig.pose.bones[name]
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (math.radians(amp * math.sin(math.tau * t)), 0, 0)
            pb.keyframe_insert("rotation_euler", frame=frame)
    select_only([rig])
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.nla.bake(
        frame_start=1,
        frame_end=RUN_FRAMES + 1,
        only_selected=True,
        visual_keying=True,
        clear_constraints=True,
        use_current_action=True,
        bake_types={"POSE"},
    )
    bpy.ops.object.mode_set(mode="OBJECT")
    for empty, _, _, _ in targets.values():
        bpy.data.objects.remove(empty)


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

    breath = [(1, {"chest": (0, 0, 0), "neck": (0, 0, 0)}, 0.0), (31, {"chest": (-3, 0, 0), "neck": (4, 0, 3)}, 0.01), (61, {"chest": (0, 0, 0), "neck": (0, 0, 0)}, 0.0)]
    action("idle", 61, breath)

    run_cycle(rig, action)

    attack = [
        (1, {}, 0.0),
        (8, mirrored({"spine": (-18, 0, 0), "chest": (-15, 0, 0), "head": (-10, 0, 0)}, {"upper_arm": (-70, 0, -20), "forearm": (-30, 0, 0)}, {"upper_arm": (-70, 0, 20), "forearm": (-30, 0, 0)}), 0.05),
        (14, mirrored({"spine": (12, 0, 0), "chest": (10, 0, 0), "head": (15, 0, 0)}, {"upper_arm": (40, 0, 10), "forearm": (-10, 0, 0)}, {"upper_arm": (40, 0, -10), "forearm": (-10, 0, 0)}), -0.03),
        (24, {}, 0.0),
    ]
    action("attack", 24, attack)
    for act in actions.values():
        track = rig.animation_data.nla_tracks.new()
        track.name = act.name
        track.strips.new(act.name, 1, act)
    rig.animation_data.action = None


def export(path):
    bpy.context.scene.render.fps = FPS
    select_only([o for o in bpy.data.objects if o.type in ("MESH", "ARMATURE")])
    bpy.ops.export_scene.gltf(
        filepath=str(path),
        export_format="GLB",
        use_selection=True,
        export_animations=True,
        export_animation_mode="NLA_TRACKS",
    )


if __name__ == "__main__":
    high, low, eyes, proxy = build_meshes()
    print("low triangles", tris(low) + sum(tris(e) for e in eyes))
    unwrap(low)
    bake(high, low)
    rig = armature()
    body = skin(low, eyes, rig, proxy)
    animate(rig)
    export(OUT / "char_rongeur.glb")
    if len(ARGS) > 2:
        bpy.ops.wm.save_as_mainfile(filepath=ARGS[2])
