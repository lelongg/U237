class_name Atmosphere
extends Node3D

const LAYOUT: JSON = preload("res://district/village_layout.json")
const HOUSE_MODELS: JSON = preload("res://district/house_models.json")
const MIST_SHADER := preload("res://atmosphere/mist.gdshader")
const SMOKE_SCENE := preload("res://atmosphere/chimney_smoke.tscn")

@export var settings: AtmosphereSettings
@export var dust: CPUParticles3D

var density := 1.0

var _mist := MultiMeshInstance3D.new()
var _mist_material := ShaderMaterial.new()
var _smoke: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _preset: LightingPreset


func _ready() -> void:
	add_to_group("dumpable")
	_rng.seed = settings.seed
	var noise := NoiseTexture2D.new()
	noise.seamless = true
	noise.width = 128
	noise.height = 128
	noise.generate_mipmaps = true
	var fast_noise := FastNoiseLite.new()
	fast_noise.frequency = 0.03
	fast_noise.fractal_octaves = 3
	noise.noise = fast_noise
	_mist_material.shader = MIST_SHADER
	_mist_material.set_shader_parameter("noise", noise)
	var layout: Dictionary = LAYOUT.data
	_build_mist(layout)
	_build_smoke(layout)
	set_density(density)


func _process(_delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if dust and camera:
		dust.global_position = camera.global_position


func apply(preset: LightingPreset) -> void:
	_preset = preset
	_mist_material.set_shader_parameter("tint", preset.mist_color)
	_mist_material.set_shader_parameter("opacity", preset.mist_opacity)
	_mist.visible = preset.mist_opacity > 0.01
	if dust:
		dust.visible = preset.dust > 0.01 and density >= 1.0
		var dust_material := dust.mesh.surface_get_material(0) as StandardMaterial3D
		if dust_material:
			dust_material.albedo_color = Color(preset.sun_color, preset.dust)
	for smoke in _smoke:
		smoke.visible = density >= 1.0


func set_density(value: float) -> void:
	density = value
	_mist.multimesh.visible_instance_count = int(_mist.multimesh.instance_count * value)
	if _preset:
		apply(_preset)


func dump_state() -> Dictionary:
	return {
		"mist_cards": _mist.multimesh.visible_instance_count,
		"mist_visible": _mist.visible,
		"dust": dust != null and dust.visible,
		"chimneys": _smoke.size(),
		"density": density,
	}


func _build_mist(layout: Dictionary) -> void:
	var spots: Array[Vector3] = []
	for street: Dictionary in layout["streets"].values():
		var points: Array = street["points"]
		var half_width: float = street["width"] * 0.3
		for i in points.size() - 1:
			var a := Vector3(points[i][0], 0, points[i][1])
			var b := Vector3(points[i + 1][0], 0, points[i + 1][1])
			var steps := maxi(1, int(a.distance_to(b) / settings.mist_spacing))
			var across := (b - a).normalized().cross(Vector3.UP)
			for s in steps:
				var t := (s + _rng.randf()) / steps
				spots.append(a.lerp(b, t) + across * _rng.randf_range(-half_width, half_width))
	var square: Array = layout["square"]
	for point: Array in square:
		spots.append(Vector3(point[0], 0, point[1]) * 0.7)
	spots.shuffle()
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0, 0.5, 0)
	multimesh.mesh = quad
	multimesh.instance_count = spots.size()
	for i in spots.size():
		var size := Vector3(
			_rng.randf_range(settings.mist_width.x, settings.mist_width.y),
			_rng.randf_range(settings.mist_height.x, settings.mist_height.y),
			1.0
		)
		var basis := Basis.from_scale(size)
		multimesh.set_instance_transform(
			i, Transform3D(basis, spots[i] + Vector3(0, settings.mist_base, 0))
		)
	_mist.name = "Mist"
	_mist.multimesh = multimesh
	_mist.material_override = _mist_material
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.custom_aabb = AABB(Vector3(-80, -2, -80), Vector3(160, 20, 160))
	add_child(_mist)


func _build_smoke(layout: Dictionary) -> void:
	for house: Dictionary in layout["houses"]:
		var models: Array = HOUSE_MODELS.data[house["type"]]
		var model: Dictionary = models[int(house["variant"]) % models.size()]
		var chimney: Variant = model.get("chimney")
		if not chimney is Array:
			continue
		var scale_by := Vector3(house.get("sx", 1.0), 1.0, house.get("sz", 1.0))
		var local := Vector3(chimney[0], chimney[1], chimney[2]) * scale_by
		var smoke: Node3D = SMOKE_SCENE.instantiate()
		smoke.position = (
			Vector3(house["x"], 0, house["z"]) + Basis(Vector3.UP, house["facing"]) * local
		)
		add_child(smoke)
		_smoke.append(smoke)
