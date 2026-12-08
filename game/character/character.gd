class_name Character
extends CharacterBody3D

signal died

enum Form { HUMAN, MONSTER }
enum Chain { NONE, ARRESTED, TRAPPED }

const GROUP := &"characters"
const BODY_SAMPLES := [-0.7, 0.0, 0.7]
const GRAVITY := 9.8
const FEET_OFFSET := 0.9
const LEVEL_HEIGHT := 1.5
const EYE_HEIGHT := 0.6
const CORPSE_COLOR := Color(0.25, 0.22, 0.2)
const SIGHT_MASK := 5
const IRON_COLOR := Color(0.42, 0.4, 0.37)
const IRON_GLOW := Color(0.3, 0.22, 0.12)
const LABEL_HEIGHT := 1.1
const GHOST_HOVER := 0.3
const GHOST_LIFT := 4.0
const GHOST_STEP := 1.0
const GHOST_PROBE := 30.0
const FLOOR_MASK := 1
const TUNNEL_FEET_Y := -1.5
const TUNNEL_RUN_FACTOR := 2.0
const TUNNEL_CART_FACTOR := 1.5
const MINECART_SCENE := preload("res://assets/prop_minecart.gltf")

static var ghosts_seen := false

@export var speed := 4.0
@export var monster_speed := 6.5
@export var turn_speed := 12.0
@export_range(10.0, 360.0) var view_angle_degrees := 140.0
@export var awareness_radius := 3.0
@export var ghost_speed := 4.5

var move_direction := Vector3.ZERO
var facing := 0.0:
	set(value):
		facing = value
		if is_node_ready():
			(ghost if ghost else visual).rotation.y = value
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
			if chained != Chain.NONE:
				_show_chains()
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
			if ghost:
				ghost.show_role(role_title)
var hiding := false:
	set(value):
		hiding = value
		if is_node_ready():
			_show_form()
var smoked := false
var first_person := false
var hide_label := false:
	set(value):
		if value == hide_label:
			return
		hide_label = value
		if is_node_ready():
			_show_form()
var chained := Chain.NONE:
	set(value):
		chained = value
		if is_node_ready():
			_show_chains()
var thermal: Material = null:
	set(value):
		if value == thermal:
			return
		thermal = value
		if is_node_ready():
			_show_thermal()

var death_cause := &""
var died_frame := 0
var upgrades: Array[StringName] = []
var ghost: Ghost
var headlamp := Headlamp.new()
var corpse_position := Vector3.ZERO:
	set(value):
		corpse_position = value
		if is_node_ready() and visual.top_level:
			visual.global_position = value
var chain_left: float:
	get:
		if chained == Chain.NONE or _chain_timer == null:
			return 0.0
		return _chain_timer.time_left

var _living_color := Color.WHITE
var _living_layer := 0
var _living_mask := 0
var _chains: Node3D
var _chain_token := 0
var _chain_timer: SceneTreeTimer
var _pose_tick := -1
var _pose_applied_tick := -1
var _pose_position := Vector3.ZERO
var _pose_facing := 0.0
var _cart: Node3D

@onready var visual: Node3D = $Visual
@onready var human_visual: HumanVisual = $Visual/Human
@onready var monster_visual: Node3D = $Visual/Monster
@onready var name_label: Label3D = $NameLabel
@onready var input: PlayerInput = get_node_or_null("PlayerInput")


func _ready() -> void:
	add_to_group("dumpable")
	add_to_group(GROUP)
	_living_layer = collision_layer
	_living_mask = collision_mask
	_update_label()
	human_visual.show_role(role_title)
	headlamp.name = "HeadLamp"
	visual.add_child(headlamp)
	_show_form()
	if not alive:
		_show_corpse()
	_apply_color()
	_show_chains()
	if Network.is_online():
		_setup_netcode()
	set_physics_process(multiplayer.is_server() and not (Network.is_online() and input))


func _show_ghost() -> void:
	if ghost == null:
		return
	ghost.visible = ghosts_seen and not first_person
	var anchor := global_position if ghosts_seen else corpse_position
	name_label.global_position = anchor + Vector3.UP * LABEL_HEIGHT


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
	if not alive:
		_drift(wanted, delta, time_factor)
		return
	var dir := Vector3.ZERO
	if alive and not frozen and chained == Chain.NONE:
		dir = Vector3(wanted.x, 0, wanted.z).limit_length(1.0)
	var current_speed := monster_speed if form == Form.MONSTER else speed
	var ladder := Ladder.holding(self) if alive else null
	var cart := not ladder and riding()
	if ladder:
		velocity = ladder.climb_velocity(feet_position(), is_on_floor(), dir, current_speed)
	elif cart:
		var ride := MineRails.ride_velocity(
			feet_position(),
			Basis(Vector3.UP, facing) * dir,
			velocity,
			delta,
			TUNNEL_CART_FACTOR if _knows_tunnels() else 1.0
		)
		velocity.x = ride.x
		velocity.z = ride.z
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		dir = Vector3(ride.x, 0, ride.z).normalized()
	else:
		if form == Form.HUMAN and _knows_tunnels() and feet_position().y < TUNNEL_FEET_Y:
			current_speed *= TUNNEL_RUN_FACTOR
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


func _drift(wanted: Vector3, delta: float, time_factor: float) -> void:
	var dir := Vector3(wanted.x, 0, wanted.z).limit_length(1.0)
	velocity = dir * ghost_speed
	velocity.y = (_hover_height() - global_position.y) * GHOST_LIFT
	velocity *= time_factor
	move_and_slide()
	velocity /= time_factor
	if dir.length_squared() > 0.01:
		var target := atan2(-dir.x, -dir.z)
		facing += angle_difference(facing, target) * minf(1.0, turn_speed * delta)


func _hover_height() -> float:
	var from := global_position + Vector3.UP * GHOST_STEP
	var ray := PhysicsRayQueryParameters3D.create(
		from, from + Vector3.DOWN * GHOST_PROBE, FLOOR_MASK
	)
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return global_position.y
	return hit["position"].y + FEET_OFFSET + GHOST_HOVER


func riding() -> bool:
	return (
		alive
		and form == Form.HUMAN
		and role_title == Match.ROLES["miner"]["title"]
		and MineRails.on_rails(feet_position())
		and Ladder.around(self) == null
	)


func _process(_delta: float) -> void:
	_show_ghost()
	var cart := riding()
	if cart and _cart == null:
		_cart = MINECART_SCENE.instantiate()
		_cart.name = "Minecart"
		_cart.position.y = -FEET_OFFSET
		visual.add_child(_cart)
	if _cart:
		_cart.visible = cart
	headlamp.visible = headlamp.wanted(self)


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
	move_direction = Vector3.ZERO
	alive = false
	died.emit()


func chain(kind: Chain, seconds: float) -> void:
	chained = kind
	_chain_token += 1
	var token := _chain_token
	_chain_timer = get_tree().create_timer(seconds, false, true)
	_chain_timer.timeout.connect(_unchain.bind(token))


func _unchain(token: int) -> void:
	if token == _chain_token:
		chained = Chain.NONE


func chain_name() -> String:
	return ["", "arrested", "trapped"][chained]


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


static func same_level(a: Vector3, b: Vector3) -> bool:
	return absf(a.y - b.y) <= LEVEL_HEIGHT


func on_level_of(point: Vector3) -> bool:
	return same_level(feet_position(), point)


func body_position() -> Vector3:
	return global_position if alive else corpse_position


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


func visibility_from(from: Vector3, ignore: Array[RID] = []) -> float:
	if hiding:
		return 0.0
	var space := get_world_3d().direct_space_state
	var exclude: Array[RID] = [get_rid()]
	exclude.append_array(ignore)
	var seen := 0
	for h in BODY_SAMPLES:
		var ray := PhysicsRayQueryParameters3D.create(
			from, global_position + Vector3(0, h, 0), SIGHT_MASK, exclude
		)
		if space.intersect_ray(ray).is_empty():
			seen += 1
	return seen / float(BODY_SAMPLES.size())


func has_upgrade(id: StringName) -> bool:
	return upgrades.has(id)


func _knows_tunnels() -> bool:
	return has_upgrade(&"miner_tunnels") and role_title == Match.ROLES["miner"]["title"]


func dump_state() -> Dictionary:
	var state := {
		"position": vec_to_array(global_position),
		"velocity": vec_to_array(velocity),
		"on_floor": is_on_floor(),
		"ladder": Ladder.around(self) != null,
		"riding": riding(),
		"headlamp": headlamp.visible,
		"facing": snappedf(wrapf(facing, -PI, PI), 0.01),
		"alive": alive,
		"name_label": name_label.visible,
		"ghost": ghost != null,
		"ghost_visible": ghost != null and ghost.is_visible_in_tree(),
		"ghost_animation": ghost.current_animation() if ghost else "",
		"corpse": vec_to_array(corpse_position),
		"form": "monster" if form == Form.MONSTER else "human",
		"model": human_visual.model_title,
		"animation": human_visual.current_animation(),
		"anim_switches": human_visual.switches,
		"action": String(human_visual.last_action),
		"actions_played": human_visual.actions_played,
		"upper_action": human_visual.upper_action(),
		"turn": absf(human_visual.rotation.y),
		"monster_action": String(monster_visual.get("last_action")),
		"chained": chain_name(),
		"thermal": thermal != null,
		"smoked": smoked,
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
	visual.visible = not hiding and (not first_person or not alive)
	human_visual.visible = form == Form.HUMAN
	monster_visual.visible = form == Form.MONSTER
	name_label.visible = (
		form == Form.HUMAN
		and not hiding
		and not first_person
		and not hide_label
		and thermal == null
	)


func _show_corpse() -> void:
	form = Form.HUMAN
	_living_color = color
	set_color(CORPSE_COLOR)
	human_visual.play_death()
	collision_layer = 0
	collision_mask = 0
	visual.top_level = true
	if multiplayer.is_server():
		corpse_position = global_position
	visual.global_position = corpse_position
	_show_form()
	ghost = Ghost.new()
	ghost.name = "Ghost"
	ghost.set_color(_living_color)
	ghost.title_at_start = role_title
	ghost.rotation.y = facing
	add_child(ghost)


func _show_revived() -> void:
	set_color(_living_color)
	human_visual.play_revive()
	collision_layer = _living_layer
	collision_mask = _living_mask
	if ghost:
		ghost.queue_free()
		ghost = null
	visual.top_level = false
	visual.transform = Transform3D(Basis(Vector3.UP, facing), Vector3.ZERO)
	name_label.position = Vector3.UP * LABEL_HEIGHT
	if multiplayer.is_server():
		teleport(corpse_position.x, corpse_position.y, corpse_position.z)


func _show_chains() -> void:
	if chained == Chain.NONE:
		if _chains:
			_chains.queue_free()
			_chains = null
		return
	if _chains:
		_chains.queue_free()
	_chains = Node3D.new()
	_chains.name = "Chains"
	add_child(_chains)
	var iron := iron_material()
	var heights := [0.12 - FEET_OFFSET]
	if chained == Chain.ARRESTED:
		heights.append(0.15)
	var radius := 0.62 if form == Form.MONSTER else 0.38
	for h: float in heights:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.inner_radius = radius - 0.08
		torus.outer_radius = radius
		torus.rings = 24
		torus.ring_segments = 6
		torus.material = iron
		ring.mesh = torus
		ring.position.y = h
		_chains.add_child(ring)
	if chained == Chain.ARRESTED:
		var links := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = 0.035
		cylinder.bottom_radius = 0.035
		cylinder.height = heights[1] - heights[0]
		cylinder.radial_segments = 6
		cylinder.material = iron
		links.mesh = cylinder
		links.position = Vector3(radius - 0.03, (heights[0] + heights[1]) / 2, 0)
		_chains.add_child(links)
		var ball := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.16
		sphere.height = 0.32
		sphere.radial_segments = 12
		sphere.rings = 6
		sphere.material = iron
		ball.mesh = sphere
		ball.position = Vector3(radius + 0.35, 0.16 - FEET_OFFSET, 0.1)
		_chains.add_child(ball)
	else:
		_chains.add_child(MinerTrap.make_jaws(true, radius + 0.08))


static func iron_material() -> StandardMaterial3D:
	var iron := StandardMaterial3D.new()
	iron.albedo_color = IRON_COLOR
	iron.metallic = 0.7
	iron.roughness = 0.35
	iron.emission_enabled = true
	iron.emission = IRON_GLOW
	return iron


func _show_thermal() -> void:
	for mesh in visual.find_children("*", "GeometryInstance3D", true, false):
		(mesh as GeometryInstance3D).material_overlay = thermal
	_show_form()


func _apply_color() -> void:
	human_visual.set_color(color)


func _update_label() -> void:
	var shown := display_name if display_name else String(name)
	name_label.text = "%s\n%s" % [shown, role_title] if role_title else shown
