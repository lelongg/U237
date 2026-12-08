import math
import runpy
import sys
from pathlib import Path

import bpy

out_dir = Path(sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "game/assets")
out_dir.mkdir(parents=True, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)


def material(name, rgb, roughness=0.6, metallic=0.0):
    mat = bpy.data.materials.new(name)
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*rgb, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat


def report_triangles(name):
    depsgraph = bpy.context.evaluated_depsgraph_get()
    tris = 0
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            mesh = obj.evaluated_get(depsgraph).to_mesh()
            mesh.calc_loop_triangles()
            tris += len(mesh.loop_triangles)
            obj.evaluated_get(depsgraph).to_mesh_clear()
    print(f"{name}: {tris} triangles")


wood = material("Wood", (0.45, 0.27, 0.12), 0.8)
iron = material("Iron", (0.25, 0.25, 0.27), 0.35, 1.0)

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0.5))
body = bpy.context.active_object
body.name = "CrateBody"
bevel = body.modifiers.new("Bevel", "BEVEL")
bevel.width = 0.04
bevel.segments = 2
body.data.materials.append(wood)

for z in (0.12, 0.88):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, z))
    band = bpy.context.active_object
    band.name = f"Band_{z}"
    band.scale = (1.04, 1.04, 0.08)
    band.data.materials.append(iron)

bpy.ops.object.select_all(action="SELECT")
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = "Crate"

report_triangles("crate.glb")
bpy.ops.export_scene.gltf(filepath=str(out_dir / "crate.glb"), export_format="GLB", export_apply=True, use_selection=False)

bpy.ops.wm.read_factory_settings(use_empty=True)
stone = material("Stone", (0.55, 0.55, 0.6), 0.9)
bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.35, depth=3.0, location=(0, 0, 1.5))
pillar = bpy.context.active_object
pillar.name = "Pillar"
pillar.data.materials.append(stone)
bpy.ops.object.shade_flat()
report_triangles("pillar.glb")
bpy.ops.export_scene.gltf(filepath=str(out_dir / "pillar.glb"), export_format="GLB", export_apply=True)

runpy.run_path(str(Path(__file__).with_name("buildings.py")), run_name="__main__")
runpy.run_path(str(Path(__file__).with_name("street_props.py")), run_name="__main__")
runpy.run_path(str(Path(__file__).with_name("props.py")), run_name="__main__")
runpy.run_path(str(Path(__file__).with_name("village_env.py")), run_name="__main__")
runpy.run_path(str(Path(__file__).with_name("signposts.py")), run_name="__main__")
runpy.run_path(str(Path(__file__).with_name("survivors.py")), run_name="__main__")

print(f"exported: {sorted(p.name for p in out_dir.glob('*.glb'))}")
