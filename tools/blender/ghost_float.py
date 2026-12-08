import bpy
from mathutils import Matrix

ACTION = "Ghost_Float_Loop"
BODY = "Swim_Idle_Loop"
ARMS = "Idle_Loop"
ARM_ROOTS = ("DEF-shoulder.L", "DEF-shoulder.R")
TOE_POINT = 0.6


def _arm_bones(rig):
    names = set()
    for root in ARM_ROOTS:
        bone = rig.pose.bones[root]
        names.add(bone.name)
        names.update(child.name for child in bone.children_recursive)
    return names


def _sample(rig, action, frame):
    rig.animation_data.action = bpy.data.actions[action]
    bpy.context.scene.frame_set(frame)
    return {bone.name: bone.matrix_basis.copy() for bone in rig.pose.bones}


def add_float(rig):
    rig.animation_data_create()
    arms = _arm_bones(rig)
    start, end = (int(v) for v in bpy.data.actions[BODY].frame_range)
    still_arms = _sample(rig, ARMS, 0)
    frames = {f: _sample(rig, BODY, f) for f in range(start, end + 1)}
    action = bpy.data.actions.new(ACTION)
    rig.animation_data.action = action
    point = Matrix.Rotation(TOE_POINT, 4, "X")
    for f, pose in frames.items():
        for bone in rig.pose.bones:
            basis = still_arms[bone.name] if bone.name in arms else pose[bone.name]
            if bone.name in ("DEF-foot.L", "DEF-foot.R"):
                basis = basis @ point
            bone.matrix_basis = basis
            bone.keyframe_insert("location", frame=f - start)
            bone.keyframe_insert("rotation_quaternion", frame=f - start)
            bone.keyframe_insert("scale", frame=f - start)
    rig.animation_data.action = None
    return action


def export(out_dir):
    import survivors

    survivors.KEEP_ACTIONS = [BODY, ARMS]
    rig, _man = survivors.load_library()
    for obj in list(bpy.data.objects):
        if obj != rig:
            bpy.data.objects.remove(obj)
    add_float(rig)
    for act in list(bpy.data.actions):
        if act.name != ACTION:
            bpy.data.actions.remove(act)
    rig.animation_data.action = bpy.data.actions[ACTION]
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / "anim_ghost_float.glb"),
        export_format="GLB",
        use_selection=True,
        export_animation_mode="ACTIONS",
        export_anim_single_armature=True,
    )


if __name__ == "__main__":
    import sys
    from pathlib import Path

    sys.path.insert(0, str(Path(__file__).resolve().parent))
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    export(Path(args[0] if args else "game/assets"))
