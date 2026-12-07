@tool
extends EditorScenePostImport

const SHADER := "res://character/outfit.gdshader"
const DETAIL_ALBEDO := "res://assets/textures/detail_cloth_alb.png"
const DETAIL_NORMAL := "res://assets/textures/detail_cloth_nor.png"
const MASK := "res://assets/textures/%s_outfit_mask.png"
const PREFIX := "Outfit_"


func _post_import(scene: Node) -> Object:
	for mesh_instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_instance.mesh
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i) as StandardMaterial3D
			if material and material.resource_name.begins_with(PREFIX):
				mesh.surface_set_material(
					i, _outfit(material, material.resource_name.trim_prefix(PREFIX))
				)
	return scene


func _outfit(source: StandardMaterial3D, key: String) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = source.resource_name
	material.shader = load(SHADER)
	material.set_shader_parameter("albedo_texture", source.albedo_texture)
	material.set_shader_parameter("orm_texture", source.roughness_texture)
	material.set_shader_parameter("normal_texture", source.normal_texture)
	material.set_shader_parameter("detail_albedo", load(DETAIL_ALBEDO))
	material.set_shader_parameter("detail_normal", load(DETAIL_NORMAL))
	material.set_shader_parameter("detail_mask", load(MASK % key))
	return material
