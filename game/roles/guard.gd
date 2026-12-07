class_name Guard
extends Role

const SETTINGS := preload("res://roles/guard_settings.tres")


func _physics_process(_delta: float) -> void:
	var lit := night and charged and character.alive
	if character.lantern != lit:
		character.lantern = lit


func dump_extra() -> Dictionary:
	return {"guard": {"lantern": character.lantern}}


static func shields(target: Character) -> bool:
	for node in target.get_tree().get_nodes_in_group(Character.GROUP):
		var holder := node as Character
		if holder == target or not holder.lantern or not holder.alive:
			continue
		if holder.global_position.distance_to(target.global_position) <= SETTINGS.halo_radius:
			return true
	return false
