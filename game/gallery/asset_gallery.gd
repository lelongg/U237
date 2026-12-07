extends Node3D

const STYLE: LookdevStyle = preload("res://art_direction/styles/gravure.tres")
const REFERENCE := preload("res://assets/char_survivor_hooded.glb")
const RONGEUR := preload("res://assets/char_rongeur.glb")
const PROPS := [
	["prop_barrel", Vector3(-6.4, 0, 0.6)],
	["prop_crate", Vector3(-5.0, 0, 0.8)],
	["prop_lueur_ore", Vector3(-3.6, 0, 1.2)],
	["prop_brazier", Vector3(-2.4, 0, 0.8)],
	["prop_stall", Vector3(0.0, 0, -0.6)],
	["prop_lantern_post", Vector3(2.3, 0, 0.2)],
	["prop_cart", Vector3(4.2, 0, 0.4)],
	["prop_pyre", Vector3(7.6, 0, -1.2)],
]
const CAST := [
	"Villageois",
	"Voyante",
	"Chasseur",
	"Petite Fille",
	"Sonneur",
	"Mage",
	"Apothicaire",
	"Garde",
	"Mineur",
]
const CAST_COLORS := [
	Color(0.85, 0.25, 0.2),
	Color(0.2, 0.45, 0.85),
	Color(0.9, 0.75, 0.2),
	Color(0.3, 0.7, 0.3),
	Color(0.7, 0.3, 0.75),
	Color(0.95, 0.55, 0.15),
	Color(0.2, 0.75, 0.75),
	Color(0.9, 0.9, 0.9),
	Color(0.55, 0.35, 0.2),
]
const LIGHTS := {
	"prop_brazier": [Vector3(0, 1.3, 0), "torch"],
	"prop_lantern_post": [Vector3(0, 2.1, 0.55), "torch"],
	"prop_lueur_ore": [Vector3(0, 0.7, 0), "lueur"],
}
const SHOTS := {
	"wide": [Vector3(0.6, 3.2, 10.5), Vector3(0.6, 0.9, -0.5), 60.0],
	"left": [Vector3(-4.2, 1.7, 4.4), Vector3(-4.2, 0.6, 0.6), 55.0],
	"centre": [Vector3(1.0, 2.0, 4.6), Vector3(1.0, 1.1, 0.0), 55.0],
	"right": [Vector3(6.2, 2.4, 5.6), Vector3(6.2, 1.0, -0.6), 55.0],
	"rongeur": [Vector3(-2.2, 1.6, 6.4), Vector3(-0.6, 0.9, 3.2), 50.0],
	"rongeur_side": [Vector3(4.6, 1.2, 3.0), Vector3(0.2, 0.8, 3.0), 50.0],
	"cast": [Vector3(0.0, 1.6, 14.5), Vector3(0.0, 0.85, 8.0), 62.0],
	"cast_back": [Vector3(0.0, 1.5, 4.6), Vector3(0.0, 0.85, 8.0), 80.0],
	"cast_close": [Vector3(-1.6, 1.3, 10.0), Vector3(-1.0, 0.8, 8.0), 40.0],
	"cast_close_right": [Vector3(3.6, 1.3, 10.6), Vector3(3.6, 0.8, 8.0), 50.0],
}

var cast_animation := "Idle"
var rongeur_animation := "idle"

var _view := ""
var _instanced := 0
var _cast: Array[HumanVisual] = []

@onready var _environment: Environment = $WorldEnvironment.environment
@onready var _sun: DirectionalLight3D = $Sun
@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	add_to_group("dumpable")
	var reference: Node3D = REFERENCE.instantiate()
	reference.name = "Reference"
	reference.position = Vector3(-1.2, 0, 1.6)
	add_child(reference)
	var rongeur: Node3D = RONGEUR.instantiate()
	rongeur.name = "Rongeur"
	rongeur.position = Vector3(0.2, 0, 3.0)
	rongeur.rotation.y = PI - 0.6
	add_child(rongeur)
	var animation: AnimationPlayer = rongeur.find_child("AnimationPlayer") as AnimationPlayer
	animation.get_animation(&"idle").loop_mode = Animation.LOOP_LINEAR
	animation.play(&"idle")
	for entry: Array in PROPS:
		var id: String = entry[0]
		var prop: Node3D = load("res://assets/%s.gltf" % id).instantiate()
		prop.name = id.to_pascal_case()
		prop.position = entry[1]
		add_child(prop)
		_instanced += 1
		if LIGHTS.has(id):
			var light := OmniLight3D.new()
			light.position = LIGHTS[id][0]
			light.add_to_group(LIGHTS[id][1])
			prop.add_child(light)
	for i in CAST.size():
		var member := HumanVisual.new()
		member.name = "Cast%d" % i
		member.position = Vector3(-4.8 + i * 1.2, 0.9, 8.0)
		member.rotation.y = PI
		add_child(member)
		member.show_role(CAST[i])
		member.set_color(CAST_COLORS[i])
		member.set_process(false)
		_cast.append(member)
	show_view("night", "wide")


func show_view(lighting: String, shot: String) -> void:
	_view = "%s_%s" % [lighting, shot]
	var night := lighting == "night"
	var sky := STYLE.night_sky if night else STYLE.day_sky
	_environment.background_mode = Environment.BG_COLOR
	_environment.background_color = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = STYLE.night_ambient if night else STYLE.day_ambient
	_environment.ambient_light_energy = (
		STYLE.night_ambient_energy if night else STYLE.day_ambient_energy
	)
	_environment.fog_enabled = true
	_environment.fog_light_color = sky
	_environment.fog_density = (STYLE.night_fog_density if night else STYLE.day_fog_density) * 0.5
	_environment.glow_enabled = STYLE.glow
	_environment.glow_intensity = STYLE.glow_intensity
	_environment.tonemap_mode = STYLE.tonemap
	_environment.tonemap_exposure = STYLE.exposure
	_environment.adjustment_enabled = true
	_environment.adjustment_saturation = STYLE.saturation
	_sun.light_color = STYLE.night_moon if night else STYLE.day_sun
	_sun.light_energy = STYLE.night_moon_energy if night else STYLE.day_sun_energy
	for light: OmniLight3D in get_tree().get_nodes_in_group("torch"):
		light.visible = night
		light.light_color = STYLE.torch_color
		light.light_energy = STYLE.torch_energy
		light.omni_range = STYLE.torch_range
	for light: OmniLight3D in get_tree().get_nodes_in_group("lueur"):
		light.light_color = STYLE.lueur_color
		light.light_energy = STYLE.lueur_energy if night else STYLE.lueur_energy * 0.3
		light.omni_range = STYLE.lueur_range
	var framing: Array = SHOTS[shot]
	_camera.fov = framing[2]
	_camera.position = framing[0]
	_camera.look_at(framing[1])


func show_member(
	lighting: String, title: String, angle_degrees: float, distance: float, lift := NAN
) -> void:
	show_view(lighting, "cast")
	var member: HumanVisual = _cast[CAST.find(title)]
	if is_nan(lift):
		lift = 0.0 if distance > 2.5 else 0.55
	var target := member.global_position + Vector3(0.0, lift, 0.0)
	var angle := deg_to_rad(angle_degrees)
	_camera.fov = 35.0
	_camera.position = target + Vector3(sin(angle), 0.12, cos(angle)) * distance
	_camera.look_at(target)
	_view = "%s_%s_%d" % [lighting, title, int(angle_degrees)]


func pose_cast(animation: String, at_seconds: float) -> void:
	cast_animation = animation
	for member in _cast:
		var player: AnimationPlayer = member.model.find_child("AnimationPlayer", true, false)
		player.play(animation)
		player.seek(at_seconds, true)
		player.pause()


func solo(title: String) -> void:
	for member in _cast:
		member.visible = member.model_title == title


func play_cast(animation: String) -> void:
	cast_animation = animation
	for member in _cast:
		member.reset_clearance()
		var player: AnimationPlayer = member.model.find_child("AnimationPlayer", true, false)
		player.play(animation)


func pose_rongeur(animation: String, at_seconds: float) -> void:
	var player: AnimationPlayer = (
		get_node("Rongeur").find_child("AnimationPlayer") as AnimationPlayer
	)
	player.play(animation)
	player.seek(at_seconds, true)
	player.pause()
	rongeur_animation = animation


func dump_state() -> Dictionary:
	return {
		"view": _view,
		"props": _instanced,
		"cast": _cast.map(func(m: HumanVisual) -> String: return m.model_title),
		"cast_animation": cast_animation,
		"clearance": _clearance(),
		"rongeur_animation": rongeur_animation,
		"detailed":
		_cast.filter(_has_detail).map(func(m: HumanVisual) -> String: return m.model_title),
		"shown_detailed": _shown_detailed(),
	}


func _clearance() -> float:
	var best := 1.0
	for member in _cast:
		best = minf(best, member.spring_clearance())
	return snappedf(best, 0.001)


func _shown_detailed() -> Array:
	var titles := []
	for member in _cast:
		if member.visible and _has_detail(member):
			titles.append(member.model_title)
	return titles


func _has_detail(member: HumanVisual) -> bool:
	for mesh: MeshInstance3D in member.model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var material := mesh.mesh.surface_get_material(i) as ShaderMaterial
			if material and material.get_shader_parameter("detail_mask"):
				return true
	return false
