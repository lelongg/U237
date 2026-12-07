class_name Character
extends CharacterBody3D

signal died

enum Form { HUMAN, MONSTER }

const GROUP := &"characters"
const BODY_SAMPLES := [-0.7, 0.0, 0.7]
const GRAVITY := 9.8
const FEET_OFFSET := 0.9
const EYE_HEIGHT := 0.6
const CORPSE_COLOR := Color(0.25, 0.22, 0.2)
const SIGHT_MASK := 5

@export var speed := 4.0
@export var monster_speed := 6.5
@export var turn_speed := 12.0
@export_range(10.0, 360.0) var view_angle_degrees := 140.0
@export var awareness_radius := 3.0

var move_direction := Vector3.ZERO
var facing := 0.0:
	set(value):
		facing = value
		if is_node_ready():
			visual.rotation.y = value
var gaze := Vector3.ZERO
var frozen := false
var alive := true:
	set(value):
		var changed := value != alive
		alive = value
		if is_node_ready() and changed:
			if value:
				_show_revived()
			else:
				_show_corpse()
var form := Form.HUMAN:
	set(value):
		form = value
		if is_node_ready():
			_show_form()
var color := Color.WHITE:
	set(value):
		color = value
		if is_node_ready():
			_apply_color()
var display_name := "":
	set(value):
		display_name = value
		if is_node_ready():
			_update_label()
var role_title := "":
	set(value):
		role_title = value
		if is_node_ready():
			_update_label()
			human_visual.show_role(role_title)
var hiding := false:
	set(value):
		hiding = value
		if is_node_ready():
			_show_form()
var first_person := false
var hide_label := false:
	set(value):
		if value == hide_label:
			return
		hide_label = value
		if is_node_ready():
			_show_form()
var lantern := false:
	set(value):
		lantern = value
		if is_node_ready():
			_show_lantern()

var death_cause := &""
var died_frame := 0
var upgrades: Array[StringName] = []

var _living_color := Color.WHITE
var _living_layer := 0
var _lantern_light: OmniLight3D
var _pose_tick := -1
var _pose_applied_tick := -1
var _pose_position := Vector3.ZERO
var _pose_facing := 0.0

@onready var visual: Node3D = $Visual
@onready var human_visual: HumanVisual = $Visual/Human
@onready var monster_visual: Node3D = $Visual/Monster
@onready var name_label: Label3D = $NameLabel
@onready var input: PlayerInput = get_node_or_null("PlayerInput")


func _ready() -> void:
	add_to_group("dumpable")
	add_to_group(GROUP)
	_living_layer = collision_layer
	_update_label()
	human_visual.show_role(role_title)
	_show_form()
	if not alive:
		_show_corpse()
	_apply_color()
	_show_lantern()
	if Network.is_online():
		_setup_netcode()
	set_physics_process(multiplayer.is_server() and not (Network.is_online() and input))


func _physics_process(delta: float) -> void:
	_step(move_direction, delta, 1.0)


func _rollback_tick(delta: float, tick: int, _is_fresh: bool) -> void:
	if _pose_tick >= 0 and tick >= _pose_tick and _pose_applied_tick in [-1, tick]:
		_pose_applied_tick = tick
		position = _pose_position
		facing = _pose_facing
		velocity = Vector3.ZERO
	_step(input.direction if input else move_direction, delta, NetworkTime.physics_factor)


func _step(wanted: Vector3, delta: float, time_factor: float) -> void:
	var dir := Vector3.ZERO
	if alive and not frozen:
		dir = Vector3(wanted.x, 0, wanted.z).limit_length(1.0)
	var current_speed := monster_speed if form == Form.MONSTER else speed
	var ladder := Ladder.holding(self) if alive else null
	if ladder:
		velocity = ladder.climb_velocity(feet_position(), is_on_floor(), dir, current_speed)
	else:
		velocity.x = dir.x * current_speed
		velocity.z = dir.z * current_speed
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
	velocity *= time_factor
	move_and_slide()
	velocity /= time_factor
	if ladder and not is_on_floor():
		facing += angle_difference(facing, ladder.facing()) * minf(1.0, turn_speed * delta)
	elif dir.length_squared() > 0.01:
		var target := atan2(-dir.x, -dir.z)
		facing += angle_difference(facing, target) * minf(1.0, turn_speed * delta)


func set_color(value: Color) -> void:
	color = value


func face(point: Vector3) -> void:
	var to := point - global_position
	facing = atan2(-to.x, -to.z)
	_hold_pose()


func set_form(new_form: Form) -> void:
	form = new_form


func die(cause := &"attack") -> void:
	if not alive:
		return
	death_cause = cause
	died_frame = Engine.get_physics_frames()
	alive = false
	died.emit()


func revive() -> void:
	if alive:
		return
	death_cause = &""
	alive = true


func seconds_dead() -> float:
	return (Engine.get_physics_frames() - died_frame) / float(Engine.physics_ticks_per_second)


func teleport(x: float, y: float, z: float) -> void:
	global_position = Vector3(x, y, z)
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	_hold_pose()


func feet_position() -> Vector3:
	return global_position + Vector3.DOWN * FEET_OFFSET


func eye_position() -> Vector3:
	return global_position + Vector3(0, EYE_HEIGHT, 0)


func look_direction() -> Vector3:
	var look := gaze if gaze.length_squared() > 0.01 else -visual.global_basis.z
	return Vector3(look.x, 0, look.z).normalized()


func can_see(target: Character, max_range: float) -> bool:
	if not alive or target == self:
		return false
	var to_target := target.global_position - global_position
	var distance := to_target.length()
	if distance > max_range:
		return false
	var flat := Vector3(to_target.x, 0, to_target.z).normalized()
	var in_view := rad_to_deg(look_direction().angle_to(flat)) <= view_angle_degrees / 2
	if not in_view and distance > awareness_radius:
		return false
	return target.visibility_from(eye_position()) > 0.0


func visibility_from(from: Vector3) -> float:
	if hiding:
		return 0.0
	var space := get_world_3d().direct_space_state
	var seen := 0
	for h in BODY_SAMPLES:
		var ray := PhysicsRayQueryParameters3D.create(
			from, global_position + Vector3(0, h, 0), SIGHT_MASK, [get_rid()]
		)
		if space.intersect_ray(ray).is_empty():
			seen += 1
	return seen / float(BODY_SAMPLES.size())


func has_upgrade(id: StringName) -> bool:
	return upgrades.has(id)


func dump_state() -> Dictionary:
	var state := {
		"position": vec_to_array(global_position),
		"velocity": vec_to_array(velocity),
		"on_floor": is_on_floor(),
		"ladder": Ladder.around(self) != null,
		"facing": snappedf(wrapf(facing, -PI, PI), 0.01),
		"alive": alive,
		"form": "monster" if form == Form.MONSTER else "human",
		"model": human_visual.model_title,
		"animation": human_visual.current_animation(),
		"anim_switches": human_visual.switches,
		"upgrades": upgrades,
	}
	for child in get_children():
		if child.has_method("dump_extra"):
			state.merge(child.dump_extra())
	return state


static func vec_to_array(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]


func _hold_pose() -> void:
	if Network.is_online():
		_pose_tick = NetworkTime.tick
		_pose_applied_tick = -1
		_pose_position = position
		_pose_facing = facing


func _setup_netcode() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	if input:
		var rollback := RollbackSynchronizer.new()
		rollback.name = "RollbackSynchronizer"
		rollback.root = self
		rollback.enable_input_broadcast = false
		rollback.state_properties = [":position", ":velocity", ":facing"]
		rollback.input_properties = ["PlayerInput:direction", "PlayerInput:gaze"]
		add_child(rollback)
	else:
		var sync := StateSynchronizer.new()
		sync.name = "StateSynchronizer"
		sync.root = self
		sync.properties = [":position", ":facing"]
		add_child(sync)
	var interpolator := TickInterpolator.new()
	interpolator.name = "TickInterpolator"
	interpolator.root = self
	interpolator.properties = [":position", ":facing"]
	add_child(interpolator)


func set_first_person(value: bool) -> void:
	if value == first_person:
		return
	first_person = value
	_show_form()


func _show_form() -> void:
	visual.visible = not hiding and not first_person
	human_visual.visible = form == Form.HUMAN
	monster_visual.visible = form == Form.MONSTER
	name_label.visible = form == Form.HUMAN and not hiding and not first_person and not hide_label


func _show_corpse() -> void:
	form = Form.HUMAN
	_living_color = color
	set_color(CORPSE_COLOR)
	human_visual.play_death()
	collision_layer = 0


func _show_revived() -> void:
	set_color(_living_color)
	human_visual.play_revive()
	collision_layer = _living_layer


func _show_lantern() -> void:
	if lantern and _lantern_light == null:
		var settings: GuardSettings = Guard.SETTINGS
		_lantern_light = OmniLight3D.new()
		_lantern_light.name = "Lantern"
		_lantern_light.light_color = settings.light_color
		_lantern_light.light_energy = settings.light_energy
		_lantern_light.omni_range = settings.halo_radius
		_lantern_light.position = Vector3(0, settings.light_height, 0)
		add_child(_lantern_light)
	if _lantern_light:
		_lantern_light.visible = lantern


func _apply_color() -> void:
	human_visual.set_color(color)


func _update_label() -> void:
	var shown := display_name if display_name else String(name)
	name_label.text = "%s\n%s" % [shown, role_title] if role_title else shown
