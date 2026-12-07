class_name Seer
extends Role

@export var probe_range := 4.0
@export var probe_angle_degrees := 90.0

var knowledge := {}
var probed_tonight := false


func power_label() -> String:
	return "Sonder (R)"


func set_night(value: bool) -> void:
	super(value)
	probed_tonight = false


func can_use_power() -> bool:
	return charged and night and character.alive and not probed_tonight and not _target().is_empty()


func use_power() -> bool:
	if not can_use_power():
		return false
	var target: Character = _target()[0]
	var found := _sense(target)
	knowledge[String(target.name)] = found
	probed_tonight = true
	revealed.emit(_verdict(target, found))
	return true


func think_as_bot() -> void:
	if can_use_power():
		use_power()


func dump_extra() -> Dictionary:
	return {"seer": {"knowledge": knowledge, "probed_tonight": probed_tonight}}


func _sense(target: Character) -> bool:
	return target.get_node_or_null("Carrier") != null


func _verdict(target: Character, found: bool) -> String:
	if found:
		return "%s porte la Mue !" % target.display_name
	return "%s ne porte pas la Mue." % target.display_name


func _target() -> Array[Character]:
	return targets_in_view(probe_range, probe_angle_degrees).filter(
		func(c: Character) -> bool: return c.form == Character.Form.HUMAN
	)
