class_name Ladder
extends Node3D

const GROUP := &"ladders"
const HUG := 0.52
const TOP := 0.35
const EXIT_HEIGHT := 0.6
const STEER := 8.0
const DEAD_ZONE := 0.3
const STEP_OFF := 0.2
const RUNG_CLEARANCE := 0.1
const VIEW_MARGIN := 0.4
const VIEW_REACH := 1.6
const VIEW_HEIGHT := 2.3
const VIEW_TOP := 1.3
const VIEW_BACK := 0.2

@export var width := 1.4
@export var depth := 1.4
@export var drop := 3.0
@export var climb_speed := 1.2


func _ready() -> void:
	add_to_group(GROUP)


static func holding(character: Character) -> Ladder:
	if not character.is_inside_tree():
		return null
	var feet := character.feet_position()
	for node in character.get_tree().get_nodes_in_group(GROUP):
		var ladder := node as Ladder
		if ladder.grips(feet, character.is_on_floor()):
			return ladder
	return null


static func around(character: Character) -> Ladder:
	if not character.is_inside_tree():
		return null
	var feet := character.feet_position()
	for node in character.get_tree().get_nodes_in_group(GROUP):
		var ladder := node as Ladder
		if ladder.grips(feet, false):
			return ladder
	return null


static func viewing(character: Character) -> Ladder:
	if not character.is_inside_tree():
		return null
	var feet := character.feet_position()
	for node in character.get_tree().get_nodes_in_group(GROUP):
		var ladder := node as Ladder
		var p := ladder.to_local(feet)
		var across := absf(p.x) <= ladder.width / 2 + VIEW_MARGIN
		var along := p.z >= 0.0 and p.z <= ladder.depth + VIEW_REACH
		if across and along and p.y < TOP and p.y > -ladder.drop - 0.5:
			return ladder
	return null


func view_position(feet: Vector3) -> Vector3:
	var p := to_local(feet)
	var height := clampf(p.y + VIEW_HEIGHT, -drop + VIEW_HEIGHT - 0.5, VIEW_TOP)
	return to_global(Vector3(0, height, depth - VIEW_BACK))


func grips(feet: Vector3, on_floor: bool) -> bool:
	var p := to_local(feet)
	if absf(p.x) > width / 2 or p.z < 0.0 or p.z > depth:
		return false
	if p.y > TOP or p.y < -drop - 0.5:
		return false
	return not (on_floor and p.y > -STEP_OFF)


func on_rungs(feet: Vector3) -> bool:
	return to_local(feet).y > -drop + RUNG_CLEARANCE


func facing() -> float:
	var into := global_basis.z
	return atan2(into.x, into.z)


func climb_velocity(feet: Vector3, on_floor: bool, wanted: Vector3, speed: float) -> Vector3:
	var p := to_local(feet)
	var into := global_basis.z
	var along := wanted.dot(into)
	if on_floor and along > -DEAD_ZONE:
		return Vector3(wanted.x * speed, 0, wanted.z * speed)
	var exiting := along < -DEAD_ZONE and p.y > -EXIT_HEIGHT
	var target := Vector3(0, p.y, p.z if exiting else HUG)
	var steer := global_basis * (target - p) * STEER
	steer.y = 0
	var velocity := steer.limit_length(speed)
	if along < -DEAD_ZONE:
		velocity.y = climb_speed
		if exiting:
			velocity += into * along * speed
	elif along > DEAD_ZONE:
		velocity.y = -climb_speed
	return velocity
