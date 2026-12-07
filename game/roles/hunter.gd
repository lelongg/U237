class_name Hunter
extends Role

signal shot(target: Character)

@export var shot_range := 15.0
@export var long_shot_range := 22.5
@export var aim_angle_degrees := 30.0
@export var bot_awareness_degrees := 160.0

var shots_fired := 0
var has_shot: bool:
	get:
		return shots_fired < (2 if character.has_upgrade(&"hunter_second_bolt") else 1)


func power_label() -> String:
	return "Tirer (R)" if has_shot else ""


func can_use_power() -> bool:
	return charged and has_shot and character.alive and _target() != null


func use_power() -> bool:
	var target := _target()
	if not can_use_power():
		return false
	shots_fired += 1
	target.die(&"shot")
	shot.emit(target)
	return true


func think_as_bot() -> void:
	if charged and has_shot and character.alive and _target(bot_awareness_degrees) != null:
		character.gaze = _target(bot_awareness_degrees).global_position - character.global_position
		use_power()
		character.gaze = Vector3.ZERO


func dump_extra() -> Dictionary:
	return {"hunter": {"has_shot": has_shot, "range": _reach(), "shots_fired": shots_fired}}


func _reach() -> float:
	return long_shot_range if character.has_upgrade(&"hunter_long_shot") else shot_range


func _target(angle := aim_angle_degrees) -> Character:
	for c in targets_in_view(_reach(), angle):
		if c.form == Character.Form.MONSTER:
			return c
	return null
