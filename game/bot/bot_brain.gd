class_name BotBrain
extends Node

@export var min_pause := 0.5
@export var max_pause := 3.0
@export var arrive_distance := 0.6
@export var night_gather_radius := 2.0
@export var task_patience := 10.0
@export var help_radius := 15.0
@export var mission_skip_chance := 0.25
@export var leave_home_radius := 1.9
@export var last_steps_radius := 4.0
@export_range(0.0, 1.0) var bite_chance := 0.3

var waypoints: Array = []
var night_waypoints: Array = []
var night := false
var rng := RandomNumberGenerator.new()
var travelled := 0.0
var carrier: Carrier

var _pause := 0.0
var _fed := false
var _will_bite := false
var _task_index := 0
var _task_wait := 0.0
var _skip_mission := false
var _opened_door: HouseDoor

@onready var character: Character = get_parent()
@onready var agent: NavigationAgent3D = character.get_node("NavigationAgent3D")


func _ready() -> void:
	agent.target_desired_distance = arrive_distance
	set_physics_process(multiplayer.is_server())
	_pause = rng.randf_range(min_pause, max_pause)


func _physics_process(delta: float) -> void:
	if not character.alive:
		character.move_direction = Vector3.ZERO
		return
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return
	var role := character.get_node_or_null("Role") as Role
	if role:
		role.think_as_bot()
	_open_doors()
	if night and _leave_home():
		return
	if carrier and _think_as_carrier():
		_follow_path(delta)
		return
	if _think_about_mission(delta) if night else _think_about_tasks(delta):
		return
	if agent.is_navigation_finished():
		character.move_direction = Vector3.ZERO
		_pause -= delta
		if _pause <= 0.0:
			_pick_destination()
		return
	_follow_path(delta)


func hold() -> void:
	set_physics_process(false)
	character.move_direction = Vector3.ZERO


func set_night(value: bool) -> void:
	night = value
	_fed = false
	_skip_mission = rng.randf() < mission_skip_chance
	_will_bite = value and rng.randf() < bite_chance
	_pick_destination()


func dump_extra() -> Dictionary:
	return {
		"target": Character.vec_to_array(agent.target_position),
		"travelled": snappedf(travelled, 0.1),
	}


func _think_as_carrier() -> bool:
	match carrier.state:
		Carrier.State.HUMAN:
			if carrier.can_mutate() and not _fed and carrier.observers().is_empty():
				carrier.start_mutation()
		Carrier.State.MONSTER:
			if _fed:
				if carrier.observers().is_empty():
					carrier.start_revert()
				return false
			if (_will_bite and carrier.bite()) or carrier.attack():
				_fed = true
				_pick_destination()
				return false
			var prey := _nearest_prey()
			if prey:
				agent.target_position = prey.global_position
				return true
	return false


func _think_about_tasks(delta: float) -> bool:
	var board := get_tree().get_first_node_in_group(TaskBoard.GROUP) as TaskBoard
	if board == null or not board.day:
		return false
	var wanted := board.help_wanted(character)
	if not wanted.is_empty():
		var spot := board.station_position(wanted)
		if spot.distance_to(character.global_position) <= help_radius:
			if board.work(character):
				character.move_direction = Vector3.ZERO
				return true
			agent.target_position = spot
			_follow_path(delta)
			return true
	var todo := board.pending(character)
	if todo.is_empty():
		return false
	if not board.station_in_reach(character).is_empty() and board.work(character):
		character.move_direction = Vector3.ZERO
		_task_wait += delta
		if _task_wait > task_patience:
			_task_wait = 0.0
			_task_index += 1
		return true
	agent.target_position = board.station_position(todo[_task_index % todo.size()])
	_follow_path(delta)
	return true


func _think_about_mission(delta: float) -> bool:
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	if board == null or _skip_mission or character.form != Character.Form.HUMAN:
		return false
	var mission := board.mission_of(character)
	if mission.is_empty() or mission["done"]:
		return false
	if board.in_reach(character):
		character.move_direction = Vector3.ZERO
		if board.step(character) and board.mission_of(character)["done"]:
			_pick_destination()
		return true
	agent.target_position = mission["at"]
	if agent.is_navigation_finished() and _flat_distance(mission["at"]) < last_steps_radius:
		var last := (mission["at"] as Vector3) - character.global_position
		last.y = 0
		character.move_direction = last.normalized()
		return true
	_follow_path(delta)
	return true


func _open_doors() -> void:
	_close_behind()
	if character.form != Character.Form.HUMAN or character.move_direction == Vector3.ZERO:
		return
	var door := HouseDoor.nearest(get_tree(), character)
	if door and door.closed:
		door.toggle()
		_opened_door = door
		ActionFeedback.send(get_tree(), &"door_open", character)


func _close_behind() -> void:
	if _opened_door == null or _opened_door.in_reach(character):
		return
	var door := _opened_door
	_opened_door = null
	if not night or door.closed or door.broken or character.form != Character.Form.HUMAN:
		return
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		if node != character and door.in_reach(node as Character):
			return
	door.toggle()
	ActionFeedback.send(get_tree(), &"door_close", character)


func _leave_home() -> bool:
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	if board == null or not board.homes.has(character):
		return false
	if _flat_distance(board.home_of(character)) >= leave_home_radius:
		return false
	var mission := board.mission_of(character)
	var errand: bool = not _skip_mission and not mission.is_empty() and not mission["done"]
	if carrier == null and not errand:
		return false
	var out := board.door_of(character) - character.global_position
	out.y = 0
	character.move_direction = out.normalized()
	return true


func _flat_distance(spot: Vector3) -> float:
	return Vector2(spot.x, spot.z).distance_to(
		Vector2(character.global_position.x, character.global_position.z)
	)


func _nearest_prey() -> Character:
	var best: Character = null
	var best_distance := INF
	for other in get_tree().get_nodes_in_group(Character.GROUP):
		var c := other as Character
		if c == character or not c.alive or c.hiding:
			continue
		var d := c.global_position.distance_to(character.global_position)
		if d < best_distance:
			best = c
			best_distance = d
	return best


func _pick_destination() -> void:
	var is_villager_at_night := night and carrier == null
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	if is_villager_at_night and board and board.homes.has(character):
		agent.target_position = board.home_of(character)
		_pause = rng.randf_range(min_pause, max_pause)
		return
	var pool := (
		night_waypoints if is_villager_at_night and not night_waypoints.is_empty() else waypoints
	)
	if pool.is_empty():
		return
	var target: Vector3 = pool[rng.randi() % pool.size()]
	if is_villager_at_night:
		var angle := rng.randf() * TAU
		target += Vector3(cos(angle), 0, sin(angle)) * night_gather_radius
	agent.target_position = target
	_pause = rng.randf_range(min_pause, max_pause)


func _follow_path(delta: float) -> void:
	if agent.is_navigation_finished():
		character.move_direction = Vector3.ZERO
		return
	travelled += Vector2(character.velocity.x, character.velocity.z).length() * delta
	var to_next := agent.get_next_path_position() - character.global_position
	to_next.y = 0
	character.move_direction = to_next.normalized()
