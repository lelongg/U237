class_name PlayerInput
extends Node3D

@export var key_turn_speed := 2.5
@export var mouse_sensitivity := 0.005
@export var touch_sensitivity := 0.008
@export var min_pitch := -1.1
@export var max_pitch := 0.3
@export var zoom_out_speed := 4.0

var direction := Vector3.ZERO
var gaze := Vector3.FORWARD
var yaw := 0.0
var pitch := -0.47

var _offset := Vector3.ZERO
var _distance := 0.0
var _camera_touches := {}

@onready var character: Character = get_parent()
@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_offset = position
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	spring_arm.add_excluded_object(character.get_rid())
	_distance = spring_arm.spring_length
	_apply_rotation()
	_follow(0.0)
	if is_multiplayer_authority():
		camera.make_current()
	else:
		camera.clear_current(false)
		set_process(false)
		set_process_unhandled_input(false)


func _process(delta: float) -> void:
	_follow(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var half := get_viewport().get_visible_rect().size.x * 0.5
		if event.pressed and event.position.x > half:
			_camera_touches[event.index] = true
		elif not event.pressed:
			_camera_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		if _camera_touches.has(event.index):
			_orbit(event.relative * touch_sensitivity)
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
	character.move_direction = direction
	character.gaze = gaze


func set_yaw(value: float) -> void:
	yaw = value
	_apply_rotation()


func dump_extra() -> Dictionary:
	var head := global_position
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
			"view_blocked": not hit.is_empty(),
			"blocked_by": str(hit.get("collider").name) if not hit.is_empty() else "",
			"inside_geometry": not inside.is_empty(),
			"body_visible": character.visibility_from(camera.global_position),
			"distance_to_head": snappedf(camera.global_position.distance_to(head), 0.01),
		},
	}


func _orbit(delta: Vector2) -> void:
	yaw -= delta.x
	pitch = clampf(pitch - delta.y, min_pitch, max_pitch)
	_apply_rotation()


func _follow(delta: float) -> void:
	global_position = character.get_global_transform_interpolated().origin + _offset
	var hit := spring_arm.get_hit_length()
	if hit <= 0.0:
		hit = spring_arm.spring_length
	if hit < _distance or delta == 0.0:
		_distance = hit
	else:
		_distance = lerpf(_distance, hit, 1.0 - exp(-zoom_out_speed * delta))
	camera.global_transform = spring_arm.global_transform.translated_local(Vector3(0, 0, _distance))


func _apply_rotation() -> void:
	rotation = Vector3(0, yaw, 0)
	spring_arm.rotation = Vector3(pitch, 0, 0)


func _read_input(delta: float) -> void:
	var turn := Input.get_axis("camera_left", "camera_right")
	if turn != 0.0:
		yaw -= turn * key_turn_speed * delta
		_apply_rotation()
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var view := Basis(Vector3.UP, yaw)
	direction = view * Vector3(input.x, 0, input.y)
	gaze = view * Vector3.FORWARD
	var carrier := character.get_node_or_null("Carrier") as Carrier
	if carrier:
		if Input.is_action_just_pressed("mutate"):
			carrier.toggle_form()
		if Input.is_action_just_pressed("attack"):
			carrier.attack()
	var role := character.get_node_or_null("Role") as Role
	if role and Input.is_action_just_pressed("power"):
		role.use_power()
