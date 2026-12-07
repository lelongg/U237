class_name Bellringer
extends Role

signal watched(torches: Array[Vector2])

@export var belfry_radius := 6.0

var last_count := -1


func power_label() -> String:
	return "Guetter (R)"


func can_use_power() -> bool:
	return charged and night and character.alive and _at_belfry()


func use_power() -> bool:
	if not can_use_power():
		return false
	var torches: Array[Vector2] = []
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c == character or not c.alive or c.hiding or c.form != Character.Form.HUMAN:
			continue
		if _outdoors(c):
			torches.append(Vector2(c.global_position.x, c.global_position.z))
	last_count = torches.size()
	watched.emit(torches)
	revealed.emit("Du haut du beffroi, vous comptez %d torches dehors." % torches.size())
	return true


func dump_extra() -> Dictionary:
	return {"bellringer": {"last_count": last_count}}


func _outdoors(c: Character) -> bool:
	for area in character.get_tree().get_nodes_in_group(District.INDOOR_GROUP):
		if (area as Area3D).overlaps_body(c):
			return false
	return true


func _at_belfry() -> bool:
	var pos := character.global_position
	return Vector2(pos.x, pos.z).length() <= belfry_radius
