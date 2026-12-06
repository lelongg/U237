class_name Hunter
extends Role

signal shot(target: Character)

@export var shot_range := 15.0
@export var aim_angle_degrees := 30.0
@export var bot_awareness_degrees := 160.0

var has_shot := true


func role_name() -> String:
	return "Chasseur"


func power_label() -> String:
	return "Tirer (R)" if has_shot else ""


func set_night(value: bool) -> void:
	night = value


func can_use_power() -> bool:
	return has_shot and character.alive and _target() != null


func use_power() -> bool:
	var target := _target()
	if not has_shot or not character.alive or target == null:
		return false
	has_shot = false
	target.die()
	shot.emit(target)
	return true


func think_as_bot() -> void:
	if has_shot and character.alive and _target(bot_awareness_degrees) != null:
		character.gaze = _target(bot_awareness_degrees).global_position - character.global_position
		use_power()
		character.gaze = Vector3.ZERO


func dump_extra() -> Dictionary:
	return {"hunter": {"has_shot": has_shot}}


func _target(angle := aim_angle_degrees) -> Character:
	for c in targets_in_view(shot_range, angle):
		if c.form == Character.Form.MONSTER:
			return c
	return null
