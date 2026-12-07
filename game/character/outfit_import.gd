@tool
extends EditorScenePostImport

const DETAIL_NORMAL := "res://assets/textures/detail_cloth_nor.jpg"
const MASK := "res://assets/textures/%s_outfit_mask.png"
const PREFIX := "Outfit_"


func _post_import(scene: Node) -> Object:
	for mesh_instance: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := mesh_instance.mesh
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i) as StandardMaterial3D
			if material and material.resource_name.begins_with(PREFIX):
				_add_detail(material, material.resource_name.trim_prefix(PREFIX))
	return scene


func _add_detail(material: StandardMaterial3D, key: String) -> void:
	material.detail_enabled = true
	material.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
	material.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
	material.detail_normal = load(DETAIL_NORMAL)
	material.detail_mask = load(MASK % key)
