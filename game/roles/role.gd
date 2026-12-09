class_name Role
extends Node

signal revealed(text: String)

var night := false
var role_id := "villager"
var title := "Villageois"
var charged := false

@onready var character: Character = get_parent()


func role_name() -> String:
	return title


func power_label() -> String:
	return ""


func can_use_power() -> bool:
	return false


func use_power() -> bool:
	return false


func power_timer() -> Dictionary:
	return {}


func set_night(value: bool) -> void:
	night = value


func refill() -> void:
	charged = true


func think_as_bot() -> void:
	pass


func targets_in_view(max_range: float, max_angle_degrees: float) -> Array[Character]:
	var found: Array[Character] = []
	var look := character.look_direction()
	for other in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := other as Character
		if c == character or not c.alive:
			continue
		var to_target := c.global_position - character.global_position
		to_target.y = 0
		if to_target.length() > max_range:
			continue
		if rad_to_deg(look.angle_to(to_target.normalized())) > max_angle_degrees / 2:
			continue
		if c.visibility_from(character.eye_position()) > 0.0:
			found.append(c)
	found.sort_custom(
		func(a: Character, b: Character) -> bool:
			return (
				a.global_position.distance_to(character.global_position)
				< b.global_position.distance_to(character.global_position)
			)
	)
	return found
