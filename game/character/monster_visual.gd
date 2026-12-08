class_name MonsterVisual
extends Node3D

const RUN_SPEED := 0.6
const RUN_NATURAL_SPEED := 6.5
const MIN_RUN_RATE := 0.4
const BLEND := 0.2
const SPEED_WINDOW := 0.15
const FLINCH_SCALE := Vector3(1.15, 0.8, 1.15)
const FLINCH_SECONDS := 0.25

var last_action := &""

var _animation: AnimationPlayer
var _flinch: Tween
var _last_position := Vector3.ZERO
var _attacking := false
var _window_distance := 0.0
var _window_time := 0.0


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


func play_attack() -> void:
	last_action = &"attack"
	_attacking = true
	_animation.speed_scale = 1.0
	_animation.play(&"attack", BLEND)


func play_hit() -> void:
	last_action = &"hit"
	if _flinch:
		_flinch.kill()
	scale = FLINCH_SCALE
	_flinch = create_tween()
	(
		_flinch
		. tween_property(self, "scale", Vector3.ONE, FLINCH_SECONDS)
		. set_trans(Tween.TRANS_ELASTIC)
		. set_ease(Tween.EASE_OUT)
	)


func _sync_playback() -> void:
	var active := is_visible_in_tree()
	set_process(active)
	_animation.active = active
	if active and not _animation.is_playing():
		_animation.play(&"idle")


func current_animation() -> String:
	return _animation.current_animation
