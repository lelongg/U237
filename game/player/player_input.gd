class_name PlayerInput
extends Node3D

const HEAD_OFFSET := Vector3(0, 0.6, 0)
const BIG_JUMP := 1.0
const MOTION_WARMUP := 10
const LATE_FRAME_FACTOR := 2.5
const LATE_RECOVERY_USEC := 250000
const LOCAL_GROUP := &"local_camera"
const PREFS_PATH := "user://settings.cfg"
const FOLLOW_LEVELS := [["non", 0.0], ["douce", 1.2], ["normale", 2.5], ["rapide", 5.0]]
const DEFAULT_FOLLOW_LEVEL := 2
const CAMERA_NODES := ["PlayerCamera", "LookoutCamera", "ShaftCamera", "Camera3D"]

@export var key_turn_speed := 2.5
@export var mouse_sensitivity := 0.005
@export var touch_sensitivity := 0.005
@export var min_pitch := -1.1
@export var max_pitch := 0.3
@export var outdoor_distance := 4.0
@export var indoor_distance := 1.8
@export var distance_speed := 4.0
@export var lookout_radius := 3.3
@export var lookout_height := 2.4
@export var lookout_min_pitch := -0.8
@export var lookout_max_pitch := 0.35
@export var spyglass_max_zoom := 6.0
@export var wheel_zoom_step := 1.15
@export var body_hide_distance := 0.6
@export var look_delay := 0.8
@export var move_delay := 0.3
@export var follow_ramp := 0.4
@export var backpedal_angle := 2.2
@export var backpedal_fade := 0.4
@export var relatch_angle := 0.35
@export var cart_follow := 6.0
@export var tunnel_distance := 2.0
@export var tunnel_min_pitch := -0.2
@export var tunnel_max_pitch := 0.1
@export var stair_distance := 2.4
@export var stair_pitch := -0.25
@export var stair_descent_pitch := -0.5
@export var stair_descent_distance := 2.0
@export var stair_back := 1.6
@export var stair_lookahead := 0.45
@export var stair_turn := 5.0
@export var stair_dead_zone := 0.3
@export var view_pitch_rate := 5.0

var direction := Vector3.ZERO
var gaze := Vector3.FORWARD
var autopilot := false
var yaw := 0.0
var pitch := -0.47
var indoor := false
var underground := false
var tunnels := false
var lookout := false
var spyglass := false
var zoom := 1.0
var stairwell := false
var shaft := false
var follow_level := DEFAULT_FOLLOW_LEVEL
var follow_rate := 0.0
var follow_gap := 0.0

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
var _late_frames := 0
var _excused_samples := 0
var _excuse_until := 0
var _areas := {}
var _since_look := INF
var _moving_for := 0.0
var _follow_blend := 0.0
var _move_yaw := 0.0
var _was_riding := false
var _ride_heading := 0.0
var _latched_input := Vector2.ZERO
var _stair_sign := 1.0
var _stair_climb := 0.0
var _was_stairwell := false
var _pitch_zone := -1
var _pitch_offset := 0.0
var _camera_mask := 0
var _base_fov := 70.0
var _pinch := -1.0

@onready var character: Character = get_parent()
@onready var pcam: PhantomCamera3D = $PlayerCamera
@onready var lookout_pcam: PhantomCamera3D = $LookoutCamera
@onready var shaft_pcam: PhantomCamera3D = $ShaftCamera
@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	if not is_multiplayer_authority():
		_park_cameras()
		return
	_take_cameras()
	if not Harness.is_running():
		var config := ConfigFile.new()
		if config.load(PREFS_PATH) == OK:
			set_follow_level(config.get_value("camera", "follow_level", follow_level))


func take_control() -> void:
	var fresh := (load(scene_file_path) as PackedScene).instantiate()
	for node_name: String in CAMERA_NODES:
		var node := fresh.get_node(node_name)
		fresh.remove_child(node)
		add_child(node)
	fresh.free()
	pcam = $PlayerCamera
	lookout_pcam = $LookoutCamera
	shaft_pcam = $ShaftCamera
	camera = $Camera3D
	set_process(true)
	set_process_unhandled_input(true)
	_take_cameras()


func _park_cameras() -> void:
	for node: Node in [pcam, lookout_pcam, shaft_pcam, camera]:
		node.queue_free()
	set_process(false)
	set_process_unhandled_input(false)


func _take_cameras() -> void:
	add_to_group(LOCAL_GROUP)
	_camera_mask = pcam.collision_mask
	_base_fov = camera.fov
	pcam.follow_target = character
	shaft_pcam.look_at_target = character
	camera.make_current()


func _process(delta: float) -> void:
	_set_lookout(_bellringer() and BelfryTop.contains(character.global_position))
	stairwell = (
		not lookout and character.alive and BelfryStairwell.contains(character.feet_position())
	)
	_set_shaft(Ladder.viewing(character))
	pcam.set_third_person_rotation(Vector3(_blend_pitch(delta), yaw, 0))
	var distance := _view_distance()
	pcam.spring_length = move_toward(pcam.spring_length, distance, distance_speed * delta)
	character.set_first_person(not shaft and pcam.spring_length < body_hide_distance)
	var mask := _camera_mask if character.alive else 0
	if pcam.collision_mask != mask:
		pcam.collision_mask = mask
	character.hide_label = true
	if lookout:
		_place_lookout()
	_apply_zoom()
	_measure_smoothness()


func _bellringer() -> bool:
	return character.role_title == Match.ROLES["bellringer"]["title"]


func _set_lookout(value: bool) -> void:
	if value == lookout:
		return
	lookout = value
	lookout_pcam.priority = pcam.priority + 2 if value else 0


func _place_lookout() -> void:
	var forward := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	var eye := Vector3(0, BelfryTop.floor_height() + lookout_height, 0)
	var reach := lookout_radius / maxf(absf(forward.x), absf(forward.z))
	lookout_pcam.global_position = eye + forward * reach
	var view_pitch := clampf(pitch, lookout_min_pitch, lookout_max_pitch)
	lookout_pcam.global_rotation = Vector3(view_pitch, yaw, 0)


func set_zoom(value: float) -> void:
	zoom = clampf(value, 1.0, spyglass_max_zoom)


func _zooming() -> bool:
	return lookout and spyglass


func _apply_zoom() -> void:
	if not _zooming():
		zoom = 1.0
	var fov := _base_fov / zoom
	if not is_equal_approx(camera.fov, fov):
		camera.fov = fov


func _pinch_zoom() -> bool:
	if not _zooming() or _camera_touches.size() < 2:
		_pinch = -1.0
		return false
	var points: Array = _camera_touches.values()
	var spread := (points[0] as Vector2).distance_to(points[1])
	if _pinch > 0.0 and spread > 0.0:
		set_zoom(zoom * spread / _pinch)
	_pinch = spread
	return true


func _blend_pitch(delta: float) -> float:
	var zone := 0
	if stairwell:
		zone = 2 if _stair_sign > 0.0 else 3
	elif tunnels:
		zone = 1
	var target := _zone_pitch(zone)
	if zone != _pitch_zone and _pitch_zone >= 0:
		_pitch_offset += _zone_pitch(_pitch_zone) - target
	_pitch_zone = zone
	_pitch_offset *= exp(-view_pitch_rate * delta)
	return target + _pitch_offset


func _zone_pitch(zone: int) -> float:
	match zone:
		3:
			return stair_descent_pitch
		2:
			return stair_pitch
		1:
			return clampf(pitch, tunnel_min_pitch, tunnel_max_pitch)
	return pitch


func _view_distance() -> float:
	if not character.alive:
		return outdoor_distance
	if stairwell:
		return stair_distance if _stair_sign > 0.0 else stair_descent_distance
	if tunnels:
		return tunnel_distance
	return indoor_distance if indoor else outdoor_distance


func _set_shaft(ladder: Ladder) -> void:
	if ladder:
		shaft_pcam.global_position = ladder.view_position(character.feet_position())
	if (ladder != null) == shaft:
		return
	shaft = ladder != null
	shaft_pcam.priority = pcam.priority + 1 if shaft else 0


func set_area(area: Node, inside: bool, place: District.Place) -> void:
	if inside:
		_areas[area] = place
	else:
		_areas.erase(area)
	indoor = not _areas.is_empty()
	tunnels = _areas.values().has(District.Place.TUNNEL)
	underground = tunnels or _areas.values().has(District.Place.CAVE)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var half := get_viewport().get_visible_rect().size.x * 0.5
		if event.pressed and event.position.x > half:
			_camera_touches[event.index] = event.position
		elif not event.pressed:
			_camera_touches.erase(event.index)
		_pinch = -1.0
	elif event is InputEventScreenDrag:
		if _camera_touches.has(event.index):
			var moved: Vector2 = event.position - _camera_touches[event.index]
			_camera_touches[event.index] = event.position
			if not _pinch_zoom():
				_orbit(moved * touch_sensitivity)
	elif event is InputEventMagnifyGesture:
		if _zooming():
			set_zoom(zoom * event.factor)
	elif event is InputEventMouseButton and event.pressed and _zooming():
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_zoom(zoom * wheel_zoom_step)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_zoom(zoom / wheel_zoom_step)
	elif event is InputEventMouseMotion:
		if (
			event.device != InputEvent.DEVICE_ID_EMULATION
			and _camera_touches.is_empty()
			and event.button_mask & MOUSE_BUTTON_MASK_LEFT
		):
			_orbit(event.relative * mouse_sensitivity)


func _physics_process(delta: float) -> void:
	if autopilot:
		direction = character.move_direction
		if direction != Vector3.ZERO:
			gaze = direction
	elif is_multiplayer_authority():
		_read_input(delta)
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
	_late_frames = 0
	_excused_samples = 0
	_excuse_until = 0


func set_yaw(value: float) -> void:
	yaw = value


func set_follow_level(level: int) -> void:
	follow_level = clampi(level, 0, FOLLOW_LEVELS.size() - 1)


func save_follow_level() -> void:
	if Harness.is_running():
		return
	var config := ConfigFile.new()
	config.load(PREFS_PATH)
	config.set_value("camera", "follow_level", follow_level)
	config.save(PREFS_PATH)


func follow_label() -> String:
	return FOLLOW_LEVELS[follow_level][0]


func is_local() -> bool:
	return is_multiplayer_authority() and not autopilot


func dump_extra() -> Dictionary:
	if not is_local():
		return {}
	var head := character.global_position + HEAD_OFFSET
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [character.get_rid()]
	for clip in get_tree().get_nodes_in_group(BelfryStairwell.CLIP_GROUP):
		exclude.append((clip as CollisionObject3D).get_rid())
	var ray := PhysicsRayQueryParameters3D.create(head, camera.global_position, 0xFFFFFFFF, exclude)
	var hit := space.intersect_ray(ray)
	var point := PhysicsPointQueryParameters3D.new()
	point.position = camera.global_position
	point.exclude = exclude
	var inside := space.intersect_point(point)
	return {
		"camera":
		{
			"position": Character.vec_to_array(camera.global_position),
			"yaw": snappedf(yaw, 0.01),
			"indoor": indoor,
			"underground": underground,
			"tunnels": tunnels,
			"lookout": lookout,
			"zoom": snappedf(zoom, 0.01),
			"fov": snappedf(camera.fov, 0.1),
			"stairwell": stairwell,
			"shaft": shaft,
			"view_blocked": not hit.is_empty(),
			"blocked_by": str(hit.get("collider").name) if not hit.is_empty() else "",
			"inside_geometry": not inside.is_empty(),
			"body_visible": character.visibility_from(camera.global_position, exclude),
			"distance_to_head": snappedf(camera.global_position.distance_to(head), 0.01),
			"screen_jitter_px": snappedf(_screen_jitter, 0.01),
			"distance_jump": snappedf(_distance_jump, 0.01),
			"big_jumps": _big_jumps,
			"yaw_jump": snappedf(_yaw_jump, 0.001),
			"follow_level": follow_level,
			"follow_rate": snappedf(follow_rate, 0.01),
			"follow_gap": snappedf(follow_gap, 0.01),
		},
		"motion": motion_stats(),
		"input": input_state(),
	}


func camera_state() -> Dictionary:
	return {
		"yaw": snappedf(yaw, 0.01),
		"follow_level": follow_level,
		"follow_rate": snappedf(follow_rate, 0.01),
		"follow_gap": snappedf(follow_gap, 0.01),
	}


func input_state() -> Dictionary:
	return {"move": snappedf(direction.length(), 0.01)}


func _orbit(delta: Vector2) -> void:
	_hold_follow()
	delta /= zoom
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
	if _last_usec > 0 and (now - _last_usec) / 1e6 > LATE_FRAME_FACTOR / _expected_fps():
		_late_frames += 1
		_excuse_until = now + LATE_RECOVERY_USEC
	if _last_usec > 0 and direction.length_squared() > 0.01:
		if now <= _excuse_until:
			_excused_samples += 1
		else:
			var step := Vector2(origin.x - _last_origin.x, origin.z - _last_origin.z).length()
			_speeds.append(step / ((now - _last_usec) / 1e6))
	_last_usec = now
	_last_origin = origin


func _expected_fps() -> float:
	return float(Engine.max_fps) if Engine.max_fps > 0 else 60.0


func motion_stats() -> Dictionary:
	var samples := _speeds.slice(MOTION_WARMUP)
	if samples.size() < 2:
		return {
			"samples": samples.size(),
			"speed_mean": 0.0,
			"speed_jitter": 0.0,
			"stalls": 0,
			"late_frames": _late_frames,
			"excused": _excused_samples,
		}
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
		"late_frames": _late_frames,
		"excused": _excused_samples,
	}


func _read_input(delta: float) -> void:
	var turn := Input.get_axis("camera_left", "camera_right")
	if turn != 0.0:
		_hold_follow()
		yaw -= turn * key_turn_speed * delta
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if (
		_latched_input == Vector2.ZERO
		or _since_look == 0.0
		or absf(input.angle_to(_latched_input)) > relatch_angle
	):
		_move_yaw = yaw
		_latched_input = input
		_stair_climb = 0.0
	if input == Vector2.ZERO:
		_latched_input = Vector2.ZERO
	if stairwell:
		_climb_stairs(input, delta)
		_was_stairwell = true
		_read_actions()
		return
	if _was_stairwell:
		_was_stairwell = false
		if input != Vector2.ZERO and direction != Vector3.ZERO:
			_move_yaw = _heading(direction) - _heading(Vector3(input.x, 0, input.y))
			_latched_input = input
	var cart := character.riding()
	var flat := Vector2(character.velocity.x, character.velocity.z)
	if cart and flat.length() > 1.0:
		_ride_heading = atan2(-flat.x, -flat.y)
	if _was_riding and not cart:
		_move_yaw = _ride_heading
		_latched_input = input
	_was_riding = cart
	_follow(input, delta)
	direction = Vector3(input.x, 0, input.y)
	if not cart:
		direction = Basis(Vector3.UP, _move_yaw) * direction
	gaze = Basis(Vector3.UP, yaw) * Vector3.FORWARD
	_read_actions()


func _read_actions() -> void:
	for action: StringName in [
		&"mutate", &"attack", &"bite", &"erase", &"scream", &"power", &"alarm"
	]:
		if Input.is_action_just_pressed(action):
			_act(action)


func _climb_stairs(input: Vector2, delta: float) -> void:
	_since_look += delta
	var curve := BelfryStairwell.path()
	var feet := character.feet_position()
	var offset := curve.get_closest_offset(feet)
	var wanted := Basis(Vector3.UP, _move_yaw) * Vector3(input.x, 0, input.y)
	if _stair_climb == 0.0 and input.length() > stair_dead_zone:
		var ahead := _flat(
			(
				curve.sample_baked(offset + stair_lookahead)
				- curve.sample_baked(offset - stair_lookahead)
			)
		)
		var along := wanted.dot(ahead.normalized()) / wanted.length()
		if absf(along) > stair_dead_zone:
			_stair_climb = signf(along)
			_stair_sign = _stair_climb
	direction = Vector3.ZERO
	if _stair_climb != 0.0:
		var target := curve.sample_baked(offset + _stair_climb * stair_lookahead)
		direction = _flat(target - feet).normalized() * input.length()
	var anchor := curve.sample_baked(maxf(offset - _stair_sign * stair_back, 0.0))
	var view := _flat(feet - anchor)
	if view.length() > 0.1:
		yaw += angle_difference(yaw, _heading(view)) * (1.0 - exp(-stair_turn * delta))
	gaze = Basis(Vector3.UP, yaw) * Vector3.FORWARD


static func _heading(v: Vector3) -> float:
	return atan2(-v.x, -v.z)


static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


func _follow(input: Vector2, delta: float) -> void:
	_since_look += delta
	if not _camera_touches.is_empty():
		_hold_follow()
	var moving := input != Vector2.ZERO and not character.frozen
	_moving_for = _moving_for + delta if moving else 0.0
	var waited := _since_look >= look_delay and _moving_for >= move_delay
	_follow_blend = move_toward(_follow_blend, 1.0 if waited else 0.0, delta / follow_ramp)
	follow_rate = 0.0
	var flat := Vector2(character.velocity.x, character.velocity.z)
	if flat.length() < character.speed * 0.25:
		return
	var gap := angle_difference(yaw, atan2(-flat.x, -flat.y))
	follow_gap = gap
	var forwardness := clampf((backpedal_angle - absf(gap)) / backpedal_fade, 0.0, 1.0)
	var gain: float = FOLLOW_LEVELS[follow_level][1] * forwardness * _follow_blend
	if character.riding() and _camera_touches.is_empty():
		gain = maxf(gain, cart_follow)
	follow_rate = gap * gain
	yaw += gap * (1.0 - exp(-gain * delta))


func _hold_follow() -> void:
	_since_look = 0.0
	_follow_blend = 0.0


func _act(action: StringName) -> void:
	if multiplayer.is_server():
		_perform(action)
	else:
		_request_action.rpc_id(1, action)


func task_step(station_id: String) -> void:
	if multiplayer.is_server():
		_step_task(station_id)
	else:
		_request_task_step.rpc_id(1, station_id)


func task_score(station_id: String, value: int) -> void:
	if multiplayer.is_server():
		_score_task(station_id, value)
	else:
		_request_task_score.rpc_id(1, station_id, value)


@rpc("any_peer", "call_remote", "reliable")
func _request_task_score(station_id: String, value: int) -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_score_task(station_id, value)


func _score_task(station_id: String, value: int) -> void:
	var board := get_tree().get_first_node_in_group(TaskBoard.GROUP) as TaskBoard
	if board:
		board.score(character, station_id, value)


func door_toggle() -> void:
	if multiplayer.is_server():
		_toggle_door()
	else:
		_request_door_toggle.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_door_toggle() -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_toggle_door()


func _toggle_door() -> void:
	if character.form != Character.Form.HUMAN:
		return
	var door := HouseDoor.nearest(get_tree(), character)
	if door:
		door.toggle()
		ActionFeedback.send(get_tree(), &"door_close" if door.closed else &"door_open", character)


func search() -> void:
	if multiplayer.is_server():
		_search()
	else:
		_request_search.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_search() -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_search()


func _search() -> void:
	var board := get_tree().get_first_node_in_group(ItemBoard.GROUP) as ItemBoard
	if board:
		board.start_search(character)


func use_item(id: String) -> void:
	if multiplayer.is_server():
		_use_item(id)
	else:
		_request_use_item.rpc_id(1, id)


@rpc("any_peer", "call_remote", "reliable")
func _request_use_item(id: String) -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_use_item(id)


func _use_item(id: String) -> void:
	var board := get_tree().get_first_node_in_group(ItemBoard.GROUP) as ItemBoard
	if board:
		board.use_item(character, StringName(id))


func mission_step() -> void:
	if multiplayer.is_server():
		_step_mission()
	else:
		_request_mission_step.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_mission_step() -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_step_mission()


func _step_mission() -> void:
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	if board:
		board.step(character)


func reveal_mission() -> void:
	if multiplayer.is_server():
		_reveal_mission()
	else:
		_request_reveal_mission.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _request_reveal_mission() -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_reveal_mission()


func _reveal_mission() -> void:
	var council := get_tree().get_first_node_in_group(Council.GROUP) as Council
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	if council and board and council.is_running():
		board.reveal(character)


@rpc("any_peer", "call_remote", "reliable")
func _request_task_step(station_id: String) -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_step_task(station_id)


func _step_task(station_id: String) -> void:
	var board := get_tree().get_first_node_in_group(TaskBoard.GROUP) as TaskBoard
	if board:
		board.step(character, station_id)


func choose_upgrade(id: String) -> void:
	if multiplayer.is_server():
		_choose_upgrade(id)
	else:
		_request_upgrade.rpc_id(1, id)


@rpc("any_peer", "call_remote", "reliable")
func _request_upgrade(id: String) -> void:
	if multiplayer.get_remote_sender_id() == get_multiplayer_authority():
		_choose_upgrade(id)


func _choose_upgrade(id: String) -> void:
	var board := get_tree().get_first_node_in_group(UpgradeBoard.GROUP) as UpgradeBoard
	if board:
		board.choose(character, StringName(id))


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
		&"bite":
			if carrier:
				carrier.bite()
		&"erase":
			get_tree().call_group(ClueBoard.GROUP, &"start_erase", character)
		&"scream":
			if carrier:
				carrier.scream()
		&"power":
			if role:
				role.use_power()
		&"alarm":
			get_tree().call_group(&"council", &"raise_alarm", character)
