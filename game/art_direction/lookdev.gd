extends Control

const STYLES := {
	"gravure": preload("res://art_direction/styles/gravure.tres"),
	"peint": preload("res://art_direction/styles/peint.tres"),
	"pixel": preload("res://art_direction/styles/pixel.tres"),
}
const STREET := preload("res://assets/env_street_corner.glb")
const CAST := {
	"hooded": preload("res://assets/char_survivor_hooded.glb"),
	"soldier": preload("res://assets/char_survivor_soldier.glb"),
	"doctor": preload("res://assets/char_survivor_doctor.glb"),
	"rongeur": preload("res://assets/lookdev_rongeur.glb"),
}
const EMISSIVE := ["window_lit", "flame", "lueur"]
const SHOTS := {
	"rue_jour":
	{
		"night": false,
		"eye": Vector3(-1.6, 2.0, 3.0),
		"target": Vector3(1.2, 2.6, -12.0),
		"fov": 62.0,
		"cast":
		{
			"hooded": [Vector3(-1.0, 0, -4.5), 200.0],
			"soldier": [Vector3(0.7, 0, -6.2), 150.0],
			"doctor": [Vector3(1.7, 0, -9.6), 120.0],
		},
	},
	"rue_nuit":
	{
		"night": true,
		"eye": Vector3(-1.6, 2.0, 3.0),
		"target": Vector3(1.2, 1.8, -12.0),
		"fov": 62.0,
		"cast":
		{
			"hooded": [Vector3(-0.9, 0, -3.2), 15.0],
			"rongeur": [Vector3(1.4, 0, -9.4), 165.0],
		},
	},
	"silhouettes":
	{
		"night": true,
		"backdrop": true,
		"torches": false,
		"rim": Vector3(0.0, 2.5, -11.0),
		"eye": Vector3(0.0, 1.1, -2.2),
		"target": Vector3(0.0, 1.15, -8.0),
		"fov": 50.0,
		"cast":
		{
			"hooded": [Vector3(-2.1, 0, -8.0), 180.0],
			"soldier": [Vector3(-0.75, 0, -8.0), 180.0],
			"doctor": [Vector3(0.5, 0, -8.0), 160.0],
			"rongeur": [Vector3(2.2, 0, -8.4), 105.0],
		},
	},
	"rongeur":
	{
		"night": true,
		"eye": Vector3(2.8, 1.5, -8.9),
		"target": Vector3(1.4, 0.8, -13.2),
		"fov": 50.0,
		"torches": false,
		"rim": Vector3(0.6, 2.2, -15.5),
		"cast": {"rongeur": [Vector3(1.4, 0, -13.2), 215.0]},
	},
}

var _style_id := ""
var _shot_id := ""
var _overridden := 0
var _grime_texture: NoiseTexture2D

@onready var _container: SubViewportContainer = $Container
@onready var _world: Node3D = $Container/Viewport/World
@onready var _camera: Camera3D = $Container/Viewport/World/Camera
@onready var _environment: Environment = $Container/Viewport/World/WorldEnvironment.environment
@onready var _sun: DirectionalLight3D = $Container/Viewport/World/Sun
@onready var _rim: OmniLight3D = $Container/Viewport/World/Rim


func _ready() -> void:
	add_to_group("dumpable")
	var noise := FastNoiseLite.new()
	noise.frequency = 0.015
	noise.fractal_octaves = 4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.7, 0.7, 0.7))
	ramp.set_color(1, Color.WHITE)
	_grime_texture = NoiseTexture2D.new()
	_grime_texture.seamless = true
	_grime_texture.color_ramp = ramp
	_grime_texture.noise = noise
	var street := STREET.instantiate()
	street.name = "Street"
	_world.add_child(street)
	for id: String in CAST:
		var actor: Node3D = CAST[id].instantiate()
		actor.name = id.capitalize()
		actor.visible = false
		_world.add_child(actor)
	_add_lights(street)
	show_view("gravure", "rue_nuit")


func show_view(style_id: String, shot_id: String) -> void:
	_style_id = style_id
	_shot_id = shot_id
	var style: LookdevStyle = STYLES[style_id]
	var shot: Dictionary = SHOTS[shot_id]
	_container.stretch_shrink = style.pixel_shrink
	_apply_environment(style, shot)
	_place_cast(shot)
	_apply_materials(style)


func dump_state() -> Dictionary:
	return {
		"style": _style_id,
		"shot": _shot_id,
		"materials_overridden": _overridden,
		"camera": _camera.global_position,
	}


func _add_lights(street: Node) -> void:
	for marker in street.find_children("torch_*", "Node3D"):
		var light := OmniLight3D.new()
		light.name = "Torch"
		light.add_to_group("torch")
		marker.add_child(light)
	for marker in street.find_children("lueur_*", "Node3D"):
		var light := OmniLight3D.new()
		light.name = "Lueur"
		light.add_to_group("lueur")
		marker.add_child(light)
	var lantern := _world.get_node("Hooded").find_child("lantern", true, false) as Node3D
	var lantern_light := OmniLight3D.new()
	lantern_light.add_to_group("torch")
	lantern.add_child(lantern_light)


func _apply_environment(style: LookdevStyle, shot: Dictionary) -> void:
	var night: bool = shot["night"]
	var sky := style.night_sky if night else style.day_sky
	if shot.get("backdrop", false):
		sky = style.lueur_color * style.backdrop_strength
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = style.night_ambient if night else style.day_ambient
	_environment.ambient_light_energy = (
		style.night_ambient_energy if night else style.day_ambient_energy
	)
	_environment.fog_enabled = true
	_environment.fog_light_color = sky
	_environment.fog_density = style.night_fog_density if night else style.day_fog_density
	if shot.get("backdrop", false):
		_environment.fog_density *= 2.0
	_environment.fog_sky_affect = 1.0
	_environment.glow_enabled = style.glow
	_environment.glow_intensity = style.glow_intensity
	_environment.glow_bloom = 0.05
	_environment.tonemap_mode = style.tonemap
	_environment.tonemap_exposure = style.exposure
	_environment.adjustment_enabled = true
	_environment.adjustment_saturation = style.saturation
	_sun.light_color = style.night_moon if night else style.day_sun
	_sun.light_energy = style.night_moon_energy if night else style.day_sun_energy
	for light: OmniLight3D in get_tree().get_nodes_in_group("torch"):
		light.visible = night and shot.get("torches", true)
		light.light_color = style.torch_color
		light.light_energy = style.torch_energy
		light.omni_range = style.torch_range
		light.shadow_enabled = false
	for light: OmniLight3D in get_tree().get_nodes_in_group("lueur"):
		light.light_color = style.lueur_color
		light.light_energy = style.lueur_energy if night else style.lueur_energy * 0.3
		light.omni_range = style.lueur_range
	_rim.visible = shot.has("rim")
	if shot.has("rim"):
		_rim.position = shot["rim"]
		_rim.light_color = style.lueur_color
		_rim.light_energy = style.rim_energy
	_camera.fov = shot["fov"]
	_camera.position = shot["eye"]
	_camera.look_at(shot["target"])


func _place_cast(shot: Dictionary) -> void:
	var cast: Dictionary = shot["cast"]
	for id: String in CAST:
		var actor: Node3D = _world.get_node(id.capitalize())
		actor.visible = cast.has(id)
		if actor.visible:
			actor.position = cast[id][0]
			actor.rotation_degrees = Vector3(0, cast[id][1], 0)


func _apply_materials(style: LookdevStyle) -> void:
	var cache := {}
	_overridden = 0
	for mesh_instance: MeshInstance3D in _world.find_children("*", "MeshInstance3D", true, false):
		for i in mesh_instance.mesh.get_surface_count():
			var source := mesh_instance.mesh.surface_get_material(i)
			var key := source.resource_name if source else ""
			if not cache.has(key):
				cache[key] = _make_material(style, key)
			mesh_instance.set_surface_override_material(i, cache[key])
			_overridden += 1


func _make_material(style: LookdevStyle, key: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var color: Color = style.palette.get(key, Color.MAGENTA)
	mat.albedo_color = color
	mat.roughness = style.roughness
	mat.metallic = 0.6 if key == "metal" else 0.0
	match style.shading:
		LookdevStyle.Shading.TOON:
			mat.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
			mat.specular_mode = BaseMaterial3D.SPECULAR_TOON
		LookdevStyle.Shading.VERTEX:
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	if key in EMISSIVE:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = style.emission_energy
	elif style.grime > 0.0:
		mat.albedo_texture = _grime_texture
		mat.uv1_triplanar = true
		mat.uv1_world_triplanar = true
		mat.uv1_scale = Vector3.ONE * 0.3
		mat.albedo_color = color.lerp(color * 1.35, style.grime)
	if style.outline_width > 0.0 and key not in EMISSIVE:
		var outline := StandardMaterial3D.new()
		outline.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		outline.cull_mode = BaseMaterial3D.CULL_FRONT
		outline.grow = true
		outline.grow_amount = style.outline_width
		outline.albedo_color = style.outline_color
		mat.next_pass = outline
	return mat
