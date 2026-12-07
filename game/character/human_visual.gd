class_name HumanVisual
extends Node3D

const MODELS := {
	"Voyante": preload("res://assets/char_voyante.gltf"),
	"Chasseur": preload("res://assets/char_chasseur.gltf"),
	"Petite Fille": preload("res://assets/char_petite_fille.gltf"),
	"Sonneur": preload("res://assets/char_sonneur.gltf"),
	"Mage": preload("res://assets/char_mage.gltf"),
	"Apothicaire": preload("res://assets/char_apothicaire.gltf"),
	"Garde": preload("res://assets/char_garde.gltf"),
	"Mineur": preload("res://assets/char_mineur.gltf"),
}
const DEFAULT_MODEL := preload("res://assets/char_villageois.gltf")
const FOOT_OFFSET := -0.9
const WALK_SPEED := 0.3
const JOG_SPEED := 2.6
const JOG_NATURAL_SPEED := 4.0
const BLEND := 0.2
const COLOR_SLOT := "PlayerColor"

var model: Node3D
var model_title := "-"

var _animation: AnimationPlayer
var _color_material := StandardMaterial3D.new()
var _last_position := Vector3.ZERO
var _dead := false


func _ready() -> void:
	_last_position = global_position
	visibility_changed.connect(_sync_playback)
	if model == null:
		show_role("")


func show_role(title: String) -> void:
	if title == model_title:
		return
	model_title = title
	if model:
		model.queue_free()
	model = MODELS.get(title, DEFAULT_MODEL).instantiate()
	model.rotation.y = PI
	model.position.y = FOOT_OFFSET
	add_child(model)
	_animation = model.find_children("*", "AnimationPlayer", true, false)[0]
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i)
			if mat and mat.resource_name == COLOR_SLOT:
				mesh.set_surface_override_material(i, _color_material)
	if _dead:
		_play_death(true)
	else:
		_animation.play(&"Idle")
	_sync_playback()


func set_color(color: Color) -> void:
	_color_material.albedo_color = color


func play_death() -> void:
	_dead = true
	if _animation:
		_play_death(false)


func play_revive() -> void:
	_dead = false
	if _animation:
		_animation.play(&"Idle", BLEND)


func _play_death(instant: bool) -> void:
	_animation.speed_scale = 1.0
	_animation.play(&"Death01", 0.0 if instant else BLEND)
	if instant:
		_animation.seek(_animation.current_animation_length, true)


func _process(delta: float) -> void:
	var moved := global_position - _last_position
	_last_position = global_position
	if _dead or delta <= 0.0 or _animation == null:
		return
	var speed := Vector2(moved.x, moved.z).length() / delta
	var wanted := &"Idle"
	_animation.speed_scale = 1.0
	if speed > JOG_SPEED:
		wanted = &"Jog_Fwd"
		_animation.speed_scale = speed / (JOG_NATURAL_SPEED * model.scale.x * _rig_scale())
	elif speed > WALK_SPEED:
		wanted = &"Walk"
	if _animation.current_animation != wanted:
		_animation.play(wanted, BLEND)


func _rig_scale() -> float:
	var rig := model.find_children("*", "Skeleton3D", true, false)
	if rig.is_empty():
		return 1.0
	return (rig[0] as Node3D).global_basis.get_scale().x / global_basis.get_scale().x


func _sync_playback() -> void:
	var active := is_visible_in_tree()
	set_process(active)
	if _animation:
		_animation.active = active
	_last_position = global_position


func current_animation() -> String:
	return String(_animation.current_animation) if _animation else ""
