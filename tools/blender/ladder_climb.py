import bpy
from mathutils import Vector

ACTION = "Climb_Ladder_Loop"
FRAMES = 30
RUNG_Y = -0.42
HAND_X = 0.19
FOOT_X = 0.12
HIGH_HAND = 1.88
LOW_HAND = 1.52
HIGH_FOOT = 0.45
LOW_FOOT = 0.16
LEG_POLE = -1.5708
CHAINS = {
    "DEF-forearm.L": ("hand_l", Vector((0.55, 0.45, 1.0)), 0.0),
    "DEF-forearm.R": ("hand_r", Vector((-0.55, 0.45, 1.0)), 0.0),
    "DEF-shin.L": ("foot_l", Vector((0.15, -1.0, 0.7)), LEG_POLE),
    "DEF-shin.R": ("foot_r", Vector((-0.15, -1.0, 0.7)), LEG_POLE),
}


def _targets(phase):
    left_up = phase == 0
    return {
        "hand_l": Vector((HAND_X, RUNG_Y, HIGH_HAND if left_up else LOW_HAND)),
        "hand_r": Vector((-HAND_X, RUNG_Y, LOW_HAND if left_up else HIGH_HAND)),
        "foot_l": Vector((FOOT_X, RUNG_Y + 0.1, LOW_FOOT if left_up else HIGH_FOOT)),
        "foot_r": Vector((-FOOT_X, RUNG_Y + 0.1, HIGH_FOOT if left_up else LOW_FOOT)),
    }


def _empty(name, location):
    obj = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(obj)
    obj.location = location
    return obj


def add_climb(rig):
    scene = bpy.context.scene
    action = bpy.data.actions.new(ACTION)
    rig.animation_data_create()
    rig.animation_data.action = action
    helpers = []
    targets = {}
    for bone, (key, pole_at, pole_angle) in CHAINS.items():
        target = _empty("ik_" + key, _targets(0)[key])
        pole = _empty("pole_" + key, pole_at)
        helpers += [target, pole]
        targets[key] = target
        ik = rig.pose.bones[bone].constraints.new("IK")
        ik.target = target
        ik.pole_target = pole
        ik.pole_angle = pole_angle
        ik.chain_count = 2
    lean = rig.pose.bones["DEF-spine.001"]
    lean.rotation_mode = "XYZ"
    for frame, phase in ((0, 0), (FRAMES // 2, 1), (FRAMES, 0)):
        for key, target in targets.items():
            target.location = _targets(phase)[key]
            target.keyframe_insert("location", frame=frame)
        lean.rotation_euler = (0.12, 0.0, 0.04 if phase == 0 else -0.04)
        lean.keyframe_insert("rotation_euler", frame=frame)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="POSE")
    bpy.ops.pose.select_all(action="SELECT")
    bpy.ops.nla.bake(frame_start=0, frame_end=FRAMES, visual_keying=True, clear_constraints=True, use_current_action=True, bake_types={"POSE"})
    bpy.ops.object.mode_set(mode="OBJECT")
    for obj in helpers:
        bpy.data.objects.remove(obj)
    rig.animation_data.action = None
    scene.frame_set(0)
    return action


def export(out_dir):
    import survivors

    rig, man = survivors.load_library()
    for obj in list(bpy.data.objects):
        if obj != rig:
            bpy.data.objects.remove(obj)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    add_climb(rig)
    rig.animation_data.action = bpy.data.actions[ACTION]
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / "anim_climb_ladder.glb"),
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
