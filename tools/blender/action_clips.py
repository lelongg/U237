import sys
from pathlib import Path

import bpy

LIBRARY = Path(__file__).resolve().parent / "third_party" / "quaternius_ual" / "AnimationLibrary_Godot_Standard.glb"
CLIPS = [
    "Interact",
    "PickUp_Table",
    "Fixing_Kneeling",
    "Hit_Chest",
    "Hit_Head",
    "Punch_Cross",
    "Pistol_Shoot",
    "Spell_Simple_Shoot",
    "Sword_Attack",
]


def export(out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(LIBRARY))
    rig = bpy.data.objects["Rig"]
    for obj in list(bpy.data.objects):
        if obj != rig:
            bpy.data.objects.remove(obj)
    for act in list(bpy.data.actions):
        if act.name not in CLIPS:
            bpy.data.actions.remove(act)
        else:
            act.use_fake_user = True
    rig.animation_data.action = None
    bpy.context.scene.frame_set(0)
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(
        filepath=str(out_dir / "anim_actions.glb"),
        export_format="GLB",
        use_selection=True,
        export_animation_mode="ACTIONS",
        export_anim_single_armature=True,
    )


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    export(Path(args[0] if args else "game/assets"))
