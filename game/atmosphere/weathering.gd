class_name Weathering
extends Node

const SHADER := preload("res://atmosphere/weathered.gdshader")
const NOISE := preload("res://atmosphere/weathering_noise.tres")
const LAYERS_META := &"layers"

@export var root: Node
@export var profiles: Array[WeatheringProfile] = []

var _replaced: Dictionary = {}
var _surfaces := 0


func _ready() -> void:
	add_to_group("dumpable")
	if root:
		weather(root)


func weather(node: Node) -> void:
	var by_name := {}
	for profile in profiles:
		for material_name in profile.materials:
			by_name[material_name] = profile
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if not mesh.mesh:
			continue
		for i in mesh.mesh.get_surface_count():
			var layered := mesh.get_surface_override_material(i) as ShaderMaterial
			if layered and layered.has_meta(LAYERS_META) and not _replaced.has(layered):
				_replaced[layered] = _weather_layers(layered, by_name)
			if mesh.get_surface_override_material(i) or mesh.material_override:
				continue
			var source := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if source == null or not by_name.has(source.resource_name):
				continue
			if not _replaced.has(source):
				_replaced[source] = _convert(source, by_name[source.resource_name])
			mesh.set_surface_override_material(i, _replaced[source])
			_surfaces += 1


func dump_state() -> Dictionary:
	return {
		"materials": _replaced.size(),
		"surfaces": _surfaces,
	}


func _weather_layers(material: ShaderMaterial, by_name: Dictionary) -> ShaderMaterial:
	var weather := PackedVector4Array()
	var wet_roughness := PackedFloat32Array()
	for layer: String in material.get_meta(LAYERS_META):
		var profile: WeatheringProfile = by_name.get(layer)
		if profile:
			weather.append(
				Vector4(profile.grime, profile.grime_height, profile.streaks, profile.porosity)
			)
			wet_roughness.append(profile.wet_roughness)
		else:
			weather.append(Vector4.ZERO)
			wet_roughness.append(0.0)
	material.set_shader_parameter("weather", weather)
	material.set_shader_parameter("wet_roughness", wet_roughness)
	return material


func _convert(source: StandardMaterial3D, profile: WeatheringProfile) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = source.resource_name
	material.shader = SHADER
	material.set_shader_parameter("albedo_texture", source.albedo_texture)
	material.set_shader_parameter("orm_texture", source.roughness_texture)
	material.set_shader_parameter("normal_texture", source.normal_texture)
	material.set_shader_parameter("noise", NOISE)
	material.set_shader_parameter("albedo_color", source.albedo_color)
	material.set_shader_parameter("normal_scale", source.normal_scale)
	material.set_shader_parameter(
		"vertex_color_gain", 1.0 if source.vertex_color_use_as_albedo else profile.untinted_gain
	)
	material.set_shader_parameter("grime", profile.grime)
	material.set_shader_parameter("grime_height", profile.grime_height)
	material.set_shader_parameter("streaks", profile.streaks)
	material.set_shader_parameter("porosity", profile.porosity)
	material.set_shader_parameter("wet_roughness", profile.wet_roughness)
	return material
