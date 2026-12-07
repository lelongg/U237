class_name MonsterVisual
extends Node3D

const RUN_SPEED := 0.6
const RUN_NATURAL_SPEED := 6.5
const MIN_RUN_RATE := 0.4
const BLEND := 0.2

var _animation: AnimationPlayer
var _last_position := Vector3.ZERO
var _attacking := false


func _ready() -> void:
	_animation = find_children("*", "AnimationPlayer", true, false)[0]
	for name in [&"idle", &"run"]:
		_animation.get_animation(name).loop_mode = Animation.LOOP_LINEAR
	_animation.animation_finished.connect(func(_name: StringName) -> void: _attacking = false)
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
	var speed := Vector2(moved.x, moved.z).length() / delta
	var wanted := &"run" if speed > RUN_SPEED else &"idle"
	_animation.speed_scale = (
		maxf(MIN_RUN_RATE, speed / RUN_NATURAL_SPEED) if wanted == &"run" else 1.0
	)
	if _animation.current_animation != wanted:
		_animation.play(wanted, BLEND)


func play_attack() -> void:
	_attacking = true
	_animation.speed_scale = 1.0
	_animation.play(&"attack", BLEND)


func _sync_playback() -> void:
	var active := is_visible_in_tree()
	set_process(active)
	_animation.active = active
	if active and not _animation.is_playing():
		_animation.play(&"idle")


func current_animation() -> String:
	return _animation.current_animation
