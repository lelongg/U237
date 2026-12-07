class_name Guard
extends Role

signal arrested(target: Character)

const SETTINGS := preload("res://roles/guard_settings.tres")

var arrested_tonight := false
var last_arrest := ""


func power_label() -> String:
	return "Arrêter (R)"


func set_night(value: bool) -> void:
	super(value)
	arrested_tonight = false


func can_use_power() -> bool:
	return (
		charged
		and night
		and character.alive
		and character.chained == Character.Chain.NONE
		and not arrested_tonight
		and _target() != null
	)


func use_power() -> bool:
	if not can_use_power():
		return false
	var target := _target()
	arrested_tonight = true
	last_arrest = String(target.name)
	target.chain(Character.Chain.ARRESTED, SETTINGS.arrest_seconds)
	Sfx.broadcast_at(&"chain", target.global_position)
	arrested.emit(target)
	return true


func think_as_bot() -> void:
	var target := _target()
	if target and target.form == Character.Form.MONSTER and can_use_power():
		use_power()


func dump_extra() -> Dictionary:
	return {"guard": {"arrested_tonight": arrested_tonight, "last_arrest": last_arrest}}


func _target() -> Character:
	for c in targets_in_view(SETTINGS.arrest_range, SETTINGS.arrest_angle_degrees):
		if c.chained == Character.Chain.NONE:
			return c
	return null
