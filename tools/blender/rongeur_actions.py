import math
import sys
from pathlib import Path

import bpy
from mathutils import Quaternion, Vector

FPS = 30
X = Vector((1, 0, 0))
Y = Vector((0, 1, 0))
Z = Vector((0, 0, 1))

POUNCE = [
    (1, {}, (0, 0, 0)),
    (4, {"spine": [(X, -8)], "chest": [(X, -4)], "neck": [(X, 12)], "head": [(X, 6)], "upper_arm": [(X, -20)], "jaw": [(X, -10)]}, (0, -0.1, -0.15)),
    (7, {
        "spine": [(X, 6)], "chest": [(X, 4)], "neck": [(X, -6)], "head": [(X, -4)], "jaw": [(X, -40)],
        "upper_arm": [(X, 65)], "forearm": [(X, 15)], "hand": [(X, 20)],
        "thigh": [(X, -20)], "shin": [(X, 15)],
    }, (0, 0.5, 0.15)),
    (10, {
        "spine": [(X, -10)], "chest": [(X, -6)], "neck": [(X, -6)], "head": [(X, -4)], "jaw": [(X, -30)],
        "upper_arm": [(X, 15)], "forearm": [(X, -10)], "hand": [(X, -15)],
    }, (0, 0.7, -0.08)),
    (15, {
        "spine": [(X, -8)], "chest": [(X, -4)], "neck": [(X, -8)], "head": [(X, -4)], "jaw": [(X, -42)],
        "upper_arm": [(X, 40)], "forearm": [(X, -15)], "hand": [(X, -20)],
    }, (0, 0.7, -0.26)),
    (18, {
        "spine": [(X, -8)], "chest": [(X, -4)], "neck": [(X, -14)], "head": [(X, -8)], "jaw": [(X, 0)],
        "upper_arm": [(X, 40)], "forearm": [(X, -15)], "hand": [(X, -20)],
    }, (0, 0.7, -0.28)),
    (21, {
        "spine": [(X, -8)], "chest": [(X, -4)], "neck": [(X, -10), (Z, 14)], "head": [(X, -6), (Z, -18)],
        "jaw": [(X, -6)], "upper_arm": [(X, 40)], "forearm": [(X, -15)], "hand": [(X, -20)],
    }, (0, 0.7, -0.26)),
    (24, {
        "spine": [(X, -8)], "chest": [(X, -4)], "neck": [(X, -10), (Z, -14)], "head": [(X, -6), (Z, 18)],
        "jaw": [(X, -4)], "upper_arm": [(X, 40)], "forearm": [(X, -15)], "hand": [(X, -20)],
    }, (0, 0.7, -0.26)),
    (31, {
        "spine": [(X, 4)], "chest": [(X, 6)], "neck": [(X, 14)], "head": [(X, 8)], "jaw": [(X, -45)],
        "upper_arm": [(X, 10)],
    }, (0, 0.45, 0.02)),
    (42, {}, (0, 0, 0)),
]

BITE = [
    (1, {}, (0, 0, 0)),
    (5, {"spine": [(X, 4)], "neck": [(X, 18)], "head": [(X, 8)], "jaw": [(X, -12)], "upper_arm": [(X, -10)]}, (0, -0.12, 0.0)),
    (9, {
        "spine": [(X, -6)], "chest": [(X, -4)], "neck": [(X, -14)], "head": [(X, 4)], "jaw": [(X, -50)],
        "upper_arm": [(X, 25)], "forearm": [(X, 10)],
    }, (0, 0.4, 0.04)),
    (12, {
        "spine": [(X, -8)], "chest": [(X, -4)], "neck": [(X, -16)], "head": [(X, -6)], "jaw": [(X, 2)],
        "upper_arm": [(X, 30)], "forearm": [(X, 10)],
    }, (0, 0.45, 0.02)),
    (15, {
        "spine": [(X, -8)], "neck": [(X, -14), (Z, 12)], "head": [(X, -6), (Z, -22)], "jaw": [(X, 2)],
        "upper_arm": [(X, 25)], "forearm": [(X, 10)],
    }, (0, 0.42, 0.02)),
    (18, {
        "spine": [(X, -8)], "neck": [(X, -14), (Z, -12)], "head": [(X, -6), (Z, 22)], "jaw": [(X, 2)],
        "upper_arm": [(X, 25)], "forearm": [(X, 10)],
    }, (0, 0.42, 0.02)),
    (21, {
        "spine": [(X, -8)], "neck": [(X, -14), (Z, 10)], "head": [(X, -6), (Z, -16)], "jaw": [(X, 2)],
        "upper_arm": [(X, 20)], "forearm": [(X, 10)],
    }, (0, 0.4, 0.02)),
    (25, {"spine": [(X, 2)], "neck": [(X, 10)], "head": [(X, 6)], "jaw": [(X, -28)], "upper_arm": [(X, 10)]}, (0, 0.1, 0.0)),
    (34, {}, (0, 0, 0)),
]

SWIPE = [
    (1, {}, (0, 0, 0)),
    (6, {
        "chest": [(Z, 22)], "spine": [(Z, 8)], "neck": [(Z, -10)], "jaw": [(X, -30)],
        "upper_arm.R": [(X, 120), (Y, -20)], "forearm.R": [(X, 30)],
    }, (0, -0.05, 0.05)),
    (10, {
        "chest": [(Z, -24), (X, -10)], "spine": [(Z, -10)], "neck": [(Z, 12)], "jaw": [(X, -20)],
        "upper_arm.R": [(X, 25), (Z, 25)], "forearm.R": [(X, -15)],
    }, (0, 0.25, -0.05)),
    (14, {"chest": [(Z, -12)], "jaw": [(X, -8)], "upper_arm.R": [(X, 10), (Z, 15)]}, (0, 0.15, -0.02)),
    (24, {}, (0, 0, 0)),
]


def side_names(name):
    if name in ("upper_arm", "forearm", "hand", "thigh", "shin", "foot"):
        return [name + ".L", name + ".R"]
    return [name]


def key(rig, frame, pose, hips_offset):
    for pb in rig.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    for name, turns in pose.items():
        for bone_name in side_names(name):
            pb = rig.pose.bones[bone_name]
            rest = pb.bone.matrix_local.to_3x3()
            local = Quaternion()
            for axis, degrees in turns:
                mirrored = -1.0 if bone_name.endswith(".R") and axis != X else 1.0
                local = local @ Quaternion(rest.inverted() @ axis, math.radians(degrees * mirrored))
            pb.rotation_quaternion = local
    hips = rig.pose.bones["hips"]
    hips.location = hips.bone.matrix_local.to_3x3().inverted() @ Vector(hips_offset)
    for pb in rig.pose.bones:
        pb.keyframe_insert("rotation_quaternion", frame=frame)
    hips.keyframe_insert("location", frame=frame)


def make_action(rig, name, poses):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    rig.animation_data.action = act
    for frame, pose, offset in poses:
        key(rig, frame, pose, offset)
    act.frame_range = (1, poses[-1][0])
    return act


def export(source, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS
    bpy.ops.import_scene.gltf(filepath=str(source))
    rig = bpy.data.objects["RongeurRig"]
    for obj in list(bpy.data.objects):
        if obj != rig:
            bpy.data.objects.remove(obj)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    rig.animation_data_create()
    for name, poses in (("pounce", POUNCE), ("bite", BITE), ("swipe", SWIPE)):
        make_action(rig, name, poses)
    rig.animation_data.action = None
    for pb in rig.pose.bones:
        pb.rotation_quaternion = Quaternion()
        pb.location = Vector()
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / "anim_rongeur_actions.glb"),
        export_format="GLB",
        use_selection=True,
        export_animation_mode="ACTIONS",
        export_anim_single_armature=True,
    )


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    out = Path(args[0] if args else "game/assets")
    export(out / "char_rongeur.gltf", out)
