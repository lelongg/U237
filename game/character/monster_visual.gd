class_name MonsterVisual
extends Node3D

const RUN_SPEED := 0.6
const RUN_NATURAL_SPEED := 6.5
const MIN_RUN_RATE := 0.4
const BLEND := 0.2
const SPEED_WINDOW := 0.15
const FLINCH_SCALE := Vector3(1.15, 0.8, 1.15)
const FLINCH_SECONDS := 0.35
const RECOIL_TILT := 0.35
const RECOIL_SECONDS := 0.5
const HITSTOP_SECONDS := 0.08
const HIT_FLASH := Color(1.0, 0.25, 0.15, 0.8)
const FLASH_SECONDS := 0.3
const ACTIONS_SCENE := preload("res://assets/anim_rongeur_actions.glb")
const ACTIONS := &"act"

var last_action := &""
var hits := 0

var _animation: AnimationPlayer
var _flinch: Tween
var _turn: Tween
var _flash_material: StandardMaterial3D
var _last_position := Vector3.ZERO
var _attacking := false
var _window_distance := 0.0
var _window_time := 0.0


func _ready() -> void:
	_animation = find_children("*", "AnimationPlayer", true, false)[0]
	for name in [&"idle", &"run"]:
		_animation.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	_animation.animation_finished.connect(func(_name: StringName) -> void: _attacking = false)
	_add_actions()
	_last_position = global_position
	visibility_changed.connect(_sync_playback)
	_sync_playback()


func _process(delta: float) -> void:
	if not is_visible_in_tree() or delta <= 0.0:
		_last_position = global_position
		return
	var moved := global_position - _last_position
	_last_position = global_position
	if _attacking:
		return
	_window_distance += Vector2(moved.x, moved.z).length()
	_window_time += delta
	if _window_time < SPEED_WINDOW:
		return
	var speed := _window_distance / _window_time
	_window_distance = 0.0
	_window_time = 0.0
	var wanted := &"run" if speed > RUN_SPEED else &"idle"
	_animation.speed_scale = (
		maxf(MIN_RUN_RATE, speed / RUN_NATURAL_SPEED) if wanted == &"run" else 1.0
	)
	if _animation.current_animation != wanted:
		_animation.play(wanted, BLEND)


func play_attack(clip := &"", toward: Variant = null) -> void:
	var full := StringName("%s/%s" % [ACTIONS, clip]) if clip else &"attack"
	if not _animation.has_animation(full):
		full = &"attack"
	last_action = &"attack" if full == &"attack" else clip
	_attacking = true
	_animation.speed_scale = 1.0
	_animation.play(full, BLEND * 0.5)
	_turn_toward(toward, _animation.get_animation(full).length)


func _turn_toward(toward: Variant, seconds: float) -> void:
	if _turn:
		_turn.kill()
	if not toward is Vector3:
		rotation.y = 0.0
		return
	var to: Vector3 = toward - global_position
	if Vector2(to.x, to.z).length_squared() < 0.01:
		return
	var parent_yaw := get_parent_node_3d().global_rotation.y
	rotation.y = wrapf(atan2(-to.x, -to.z) - parent_yaw, -PI, PI)
	_turn = create_tween()
	_turn.tween_interval(seconds * 0.7)
	_turn.tween_property(self, "rotation:y", 0.0, seconds * 0.3)


func _add_actions() -> void:
	var skeleton := find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var root := _animation.get_node(_animation.root_node)
	var skeleton_path := str(root.get_path_to(skeleton))
	var scene := ACTIONS_SCENE.instantiate()
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var library := AnimationLibrary.new()
	for clip_name in player.get_animation_list():
		var source := player.get_animation(clip_name)
		var clip := source.duplicate() as Animation
		clip.loop_mode = Animation.LOOP_NONE
		for i in range(clip.get_track_count() - 1, -1, -1):
			var bone := String(clip.track_get_path(i).get_concatenated_subnames())
			if skeleton.find_bone(bone) < 0:
				clip.remove_track(i)
			else:
				clip.track_set_path(i, NodePath(skeleton_path + ":" + bone))
		library.add_animation(clip_name, clip)
	_animation.add_animation_library(ACTIONS, library)
	scene.free()


func play_hit() -> void:
	last_action = &"hit"
	hits += 1
	if _flinch:
		_flinch.kill()
	scale = FLINCH_SCALE
	rotation.x = RECOIL_TILT
	_animation.speed_scale = 0.0
	_set_flash(HIT_FLASH)
	_flinch = create_tween()
	_flinch.tween_interval(HITSTOP_SECONDS)
	_flinch.tween_callback(func() -> void: _animation.speed_scale = 1.0)
	_flinch.set_parallel()
	(
		_flinch
		. tween_property(self, "scale", Vector3.ONE, FLINCH_SECONDS)
		. set_trans(Tween.TRANS_ELASTIC)
		. set_ease(Tween.EASE_OUT)
	)
	(
		_flinch
		. tween_property(self, "rotation:x", 0.0, RECOIL_SECONDS)
		. set_trans(Tween.TRANS_ELASTIC)
		. set_ease(Tween.EASE_OUT)
	)
	_flinch.tween_method(_set_flash, HIT_FLASH, Color(HIT_FLASH, 0.0), FLASH_SECONDS)


func _set_flash(color: Color) -> void:
	if _flash_material == null:
		_flash_material = StandardMaterial3D.new()
		_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = color
	for mesh in find_children("*", "GeometryInstance3D", true, false):
		var geometry := mesh as GeometryInstance3D
		var free := (
			geometry.material_overlay == null or geometry.material_overlay == _flash_material
		)
		if color.a > 0.0 and free:
			geometry.material_overlay = _flash_material
		elif color.a <= 0.0 and geometry.material_overlay == _flash_material:
			geometry.material_overlay = null


func _sync_playback() -> void:
	var active := is_visible_in_tree()
	set_process(active)
	_animation.active = active
	if active and not _animation.is_playing():
		_animation.play(&"idle")


func current_animation() -> String:
	return _animation.current_animation
