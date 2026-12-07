class_name PlayerInput
extends Node3D

const HEAD_OFFSET := Vector3(0, 0.6, 0)
const BIG_JUMP := 1.0
const MOTION_WARMUP := 10

@export var key_turn_speed := 2.5
@export var mouse_sensitivity := 0.005
@export var touch_sensitivity := 0.005
@export var min_pitch := -1.1
@export var max_pitch := 0.3
@export var outdoor_distance := 4.0
@export var indoor_distance := 1.8
@export var distance_speed := 4.0
@export var lookout_distance := 0.0
@export var lookout_min_pitch := -0.8
@export var lookout_max_pitch := 0.35
@export var body_hide_distance := 0.6

var direction := Vector3.ZERO
var gaze := Vector3.FORWARD
var working := false
var yaw := 0.0
var pitch := -0.47
var indoor := false
var underground := false
var lookout := false

var _camera_touches := {}
var _screen_history: Array[Vector2] = []
var _screen_jitter := 0.0
var _distance_jump := 0.0
var _big_jumps := 0
var _yaw_jump := 0.0
var _last_yaw := 0.0
var _last_distance := -1.0
var _last_usec := 0
var _last_origin := Vector3.ZERO
var _speeds: Array[float] = []
var _areas := {}
var _camera_mask := 1

@onready var character: Character = get_parent()
@onready var pcam: PhantomCamera3D = $PlayerCamera
@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	if not is_multiplayer_authority():
		pcam.queue_free()
		camera.queue_free()
		set_process(false)
		set_process_unhandled_input(false)
		return
	pcam.follow_target = character
	_camera_mask = pcam.collision_mask
	camera.make_current()


func _process(delta: float) -> void:
	_set_lookout(District.at_belfry_top(character.global_position))
	var view_pitch := clampf(pitch, lookout_min_pitch, lookout_max_pitch) if lookout else pitch
	pcam.set_third_person_rotation(Vector3(view_pitch, yaw, 0))
	var distance := indoor_distance if indoor else outdoor_distance
	if lookout:
		distance = lookout_distance
	pcam.spring_length = move_toward(pcam.spring_length, distance, distance_speed * delta)
	character.set_first_person(pcam.spring_length < body_hide_distance)
	_measure_smoothness()


func _set_lookout(value: bool) -> void:
	if value == lookout:
		return
	lookout = value
	pcam.collision_mask = 0 if value else _camera_mask


func set_area(area: Node, inside: bool, is_underground: bool) -> void:
	if inside:
		_areas[area] = is_underground
	else:
		_areas.erase(area)
	indoor = not _areas.is_empty()
	underground = _areas.values().has(true)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var half := get_viewport().get_visible_rect().size.x * 0.5
		if event.pressed and event.position.x > half:
			_camera_touches[event.index] = event.position
		elif not event.pressed:
			_camera_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		if _camera_touches.has(event.index):
			_orbit((event.position - _camera_touches[event.index]) * touch_sensitivity)
			_camera_touches[event.index] = event.position
	elif event is InputEventMouseMotion:
		if (
			event.device != InputEvent.DEVICE_ID_EMULATION
			and _camera_touches.is_empty()
			and event.button_mask & MOUSE_BUTTON_MASK_LEFT
		):
			_orbit(event.relative * mouse_sensitivity)


func _physics_process(delta: float) -> void:
	if is_multiplayer_authority():
		_read_input(delta)
	if working and multiplayer.is_server():
		var board := get_tree().get_first_node_in_group(TaskBoard.GROUP) as TaskBoard
		if board:
			board.work(character)
	character.move_direction = direction
	character.gaze = gaze


func reset_smoothness() -> void:
	_screen_history.clear()
	_screen_jitter = 0.0
	_distance_jump = 0.0
	_big_jumps = 0
	_yaw_jump = 0.0
	_last_yaw = yaw
	_last_distance = -1.0
	_speeds.clear()


func set_yaw(value: float) -> void:
	yaw = value


func dump_extra() -> Dictionary:
	if not is_multiplayer_authority():
		return {}
	var head := character.global_position + HEAD_OFFSET
	var space := get_world_3d().direct_space_state
	var ray := PhysicsRayQueryParameters3D.create(
		head, camera.global_position, 0xFFFFFFFF, [character.get_rid()]
	)
	var hit := space.intersect_ray(ray)
	var point := PhysicsPointQueryParameters3D.new()
	point.position = camera.global_position
	point.exclude = [character.get_rid()]
	var inside := space.intersect_point(point)
	return {
		"camera":
		{
			"position": Character.vec_to_array(camera.global_position),
			"yaw": snappedf(yaw, 0.01),
			"indoor": indoor,
			"underground": underground,
			"lookout": lookout,
			"view_blocked": not hit.is_empty(),
			"blocked_by": str(hit.get("collider").name) if not hit.is_empty() else "",
			"inside_geometry": not inside.is_empty(),
			"body_visible": character.visibility_from(camera.global_position),
			"distance_to_head": snappedf(camera.global_position.distance_to(head), 0.01),
			"screen_jitter_px": snappedf(_screen_jitter, 0.01),
			"distance_jump": snappedf(_distance_jump, 0.01),
			"big_jumps": _big_jumps,
			"yaw_jump": snappedf(_yaw_jump, 0.001),
		},
		"motion": motion_stats(),
		"input": input_state(),
	}


func input_state() -> Dictionary:
	return {"working": working, "move": snappedf(direction.length(), 0.01)}


func _orbit(delta: Vector2) -> void:
	yaw -= delta.x
	pitch = clampf(pitch - delta.y, min_pitch, max_pitch)


func _measure_smoothness() -> void:
	_yaw_jump = maxf(_yaw_jump, absf(yaw - _last_yaw))
	_last_yaw = yaw
	var head := character.get_global_transform_interpolated().origin + HEAD_OFFSET
	_screen_history.append(camera.unproject_position(head))
	if _screen_history.size() > 3:
		_screen_history.pop_front()
	if _screen_history.size() == 3:
		var accel := _screen_history[2] - 2.0 * _screen_history[1] + _screen_history[0]
		_screen_jitter = maxf(_screen_jitter, accel.length())
	var distance := camera.global_position.distance_to(head)
	if _last_distance >= 0.0:
		var jump := absf(distance - _last_distance)
		_distance_jump = maxf(_distance_jump, jump)
		if jump > BIG_JUMP:
			_big_jumps += 1
	_last_distance = distance
	var now := Time.get_ticks_usec()
	var origin := character.get_global_transform_interpolated().origin
	if _last_usec > 0 and direction.length_squared() > 0.01:
		var step := Vector2(origin.x - _last_origin.x, origin.z - _last_origin.z).length()
		_speeds.append(step / ((now - _last_usec) / 1e6))
	_last_usec = now
	_last_origin = origin


func motion_stats() -> Dictionary:
	var samples := _speeds.slice(MOTION_WARMUP)
	if samples.size() < 2:
		return {"samples": samples.size(), "speed_mean": 0.0, "speed_jitter": 0.0, "stalls": 0}
	var mean := 0.0
	for v in samples:
		mean += v
	mean /= samples.size()
	var variance := 0.0
	var stalls := 0
	for v in samples:
		variance += (v - mean) * (v - mean)
		if v < mean * 0.25:
			stalls += 1
	return {
		"samples": samples.size(),
		"speed_mean": snappedf(mean, 0.01),
		"speed_jitter": snappedf(sqrt(variance / samples.size()) / maxf(mean, 0.001), 0.01),
		"stalls": stalls,
	}


func _read_input(delta: float) -> void:
	var turn := Input.get_axis("camera_left", "camera_right")
	if turn != 0.0:
		yaw -= turn * key_turn_speed * delta
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var view := Basis(Vector3.UP, yaw)
	direction = view * Vector3(input.x, 0, input.y)
	gaze = view * Vector3.FORWARD
	for action: StringName in [&"mutate", &"attack", &"power", &"alarm"]:
		if Input.is_action_just_pressed(action):
			_act(action)
	working = Input.is_action_pressed("work")
	if working:
		direction = Vector3.ZERO


func _act(action: StringName) -> void:
	if multiplayer.is_server():
		_perform(action)
	else:
		_request_action.rpc_id(1, action)


@rpc("any_peer", "call_remote", "reliable")
func _request_action(action: StringName) -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_perform(action)


func _perform(action: StringName) -> void:
	var carrier := character.get_node_or_null("Carrier") as Carrier
	var role := character.get_node_or_null("Role") as Role
	match action:
		&"mutate":
			if carrier:
				carrier.toggle_form()
		&"attack":
			if carrier:
				carrier.attack()
		&"power":
			if role:
				role.use_power()
		&"alarm":
			get_tree().call_group(&"council", &"raise_alarm", character)
