class_name BotBrain
extends Node

@export var min_pause := 0.5
@export var max_pause := 3.0
@export var arrive_distance := 0.6

var waypoints: Array = []
var rng := RandomNumberGenerator.new()

var travelled := 0.0

var _pause := 0.0

@onready var character: Character = get_parent()
@onready var agent: NavigationAgent3D = character.get_node("NavigationAgent3D")


func _ready() -> void:
	agent.target_desired_distance = arrive_distance
	_pause = rng.randf_range(min_pause, max_pause)


func _physics_process(delta: float) -> void:
	if NavigationServer3D.map_get_iteration_id(agent.get_navigation_map()) == 0:
		return
	if agent.is_navigation_finished():
		character.move_direction = Vector3.ZERO
		_pause -= delta
		if _pause <= 0.0 and not waypoints.is_empty():
			agent.target_position = waypoints[rng.randi() % waypoints.size()]
			_pause = rng.randf_range(min_pause, max_pause)
		return
	travelled += Vector2(character.velocity.x, character.velocity.z).length() * delta
	var to_next := agent.get_next_path_position() - character.global_position
	to_next.y = 0
	character.move_direction = to_next.normalized()


func dump_extra() -> Dictionary:
	return {
		"target": Character.vec_to_array(agent.target_position),
		"travelled": snappedf(travelled, 0.1),
	}
