class_name Atmosphere
extends Node3D

const LAYOUT: JSON = preload("res://district/village_layout.json")
const MIST_SHADER := preload("res://atmosphere/mist.gdshader")
const SMOKE_SCENE := preload("res://atmosphere/chimney_smoke.tscn")

@export var settings: AtmosphereSettings
@export var dust: CPUParticles3D

var density := 1.0
var particles := true

var _mist := Node3D.new()
var _mist_material := ShaderMaterial.new()
var _smoke: Array[Node3D] = []
var _preset: LightingPreset


func _ready() -> void:
	add_to_group("dumpable")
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
	for layer: MeshInstance3D in _mist.get_children():
		var material := layer.material_override as ShaderMaterial
		material.set_shader_parameter("tint", preset.mist_color)
		material.set_shader_parameter("opacity", preset.mist_opacity)
	_mist.visible = preset.mist_opacity > 0.01
	if dust:
		dust.visible = preset.dust > 0.01 and particles
		var dust_material := dust.mesh.surface_get_material(0) as StandardMaterial3D
		if dust_material:
			dust_material.albedo_color = Color(preset.sun_color, preset.dust)
	var lit := preset.window_glow >= PhaseLighting.HEARTH_ON
	for smoke in _smoke:
		smoke.visible = particles
		(smoke as CPUParticles3D).emitting = lit


func set_density(value: float, with_particles := true) -> void:
	density = value
	particles = with_particles
	for i in _mist.get_child_count():
		(_mist.get_child(i) as Node3D).visible = i == 0 or value >= 1.0
	if _preset:
		apply(_preset)


func dump_state() -> Dictionary:
	return {
		"mist_layers": _mist.get_child_count(),
		"mist_visible": _mist.visible,
		"dust": dust != null and dust.visible,
		"chimneys": _smoke.size(),
		"smoking":
		_smoke.filter(func(n: Node3D) -> bool: return (n as CPUParticles3D).emitting).size(),
		"density": density,
		"particles": particles,
	}


func _build_mist(layout: Dictionary) -> void:
	var points: Array[Vector2] = []
	for street: Dictionary in layout["streets"].values():
		for point: Array in street["points"]:
			points.append(Vector2(point[0], point[1]))
	var low := points[0]
	var high := points[0]
	for point in points:
		low = low.min(point)
		high = high.max(point)
	low -= Vector2.ONE * settings.mist_margin
	high += Vector2.ONE * settings.mist_margin
	var size := high - low
	var ppm := settings.mist_pixels_per_metre
	var image := Image.create(int(size.x * ppm), int(size.y * ppm), false, Image.FORMAT_L8)
	for street: Dictionary in layout["streets"].values():
		var line: Array = street["points"]
		var radius: float = street["width"] * 0.5
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var steps := maxi(1, int(a.distance_to(b) * ppm))
			for s in steps + 1:
				_disc(image, (a.lerp(b, float(s) / steps) - low) * ppm, radius * ppm)
	var square := PackedVector2Array()
	for point: Array in layout["square"]:
		square.append(Vector2(point[0], point[1]))
	for y in image.get_height():
		for x in image.get_width():
			var spot := low + Vector2(x + 0.5, y + 0.5) / ppm
			if Geometry2D.is_point_in_polygon(spot, square):
				image.set_pixel(x, y, Color.WHITE)
	var full := image.get_size()
	image.resize(maxi(1, full.x / settings.mist_blur), maxi(1, full.y / settings.mist_blur))
	image.resize(full.x, full.y, Image.INTERPOLATE_CUBIC)
	_mist_material.set_shader_parameter("mask", ImageTexture.create_from_image(image))
	_mist_material.set_shader_parameter("mask_rect", Vector4(low.x, low.y, size.x, size.y))
	_mist.name = "Mist"
	add_child(_mist)
	for i in settings.mist_layers.size():
		var plane := PlaneMesh.new()
		plane.size = size
		var layer := MeshInstance3D.new()
		layer.mesh = plane
		var material := _mist_material.duplicate() as ShaderMaterial
		material.set_shader_parameter("layer_opacity", settings.mist_layer_opacity[i])
		layer.material_override = material
		layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		layer.position = Vector3(
			low.x + size.x * 0.5, settings.mist_layers[i], low.y + size.y * 0.5
		)
		_mist.add_child(layer)


func _disc(image: Image, centre: Vector2, radius: float) -> void:
	var r := int(ceil(radius))
	for y in range(maxi(0, int(centre.y) - r), mini(image.get_height(), int(centre.y) + r + 1)):
		for x in range(maxi(0, int(centre.x) - r), mini(image.get_width(), int(centre.x) + r + 1)):
			if Vector2(x + 0.5, y + 0.5).distance_to(centre) <= radius:
				image.set_pixel(x, y, Color.WHITE)


func _build_smoke(layout: Dictionary) -> void:
	for chimney: Array in layout.get("chimneys", []):
		var smoke: Node3D = SMOKE_SCENE.instantiate()
		smoke.position = Vector3(chimney[0], chimney[1], chimney[2])
		add_child(smoke)
		_smoke.append(smoke)
