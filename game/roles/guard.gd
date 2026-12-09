class_name Guard
extends Role

signal arrested(target: Character)

const SETTINGS := preload("res://roles/guard_settings.tres")

var arrested_tonight := false
var arrests_tonight := 0
var last_arrest := ""
var _prisoner: Character
var _prisoner_seconds := 0.0


func power_label() -> String:
	return "Arrêter (R)"


func set_night(value: bool) -> void:
	super(value)
	arrested_tonight = false
	arrests_tonight = 0


func refill() -> void:
	super()
	arrested_tonight = false
	arrests_tonight = 0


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
	arrests_tonight += 1
	arrested_tonight = arrests_tonight >= _arrests_per_night()
	last_arrest = String(target.name)
	_prisoner = target
	_prisoner_seconds = arrest_duration(target)
	target.chain(Character.Chain.ARRESTED, _prisoner_seconds)
	Sfx.broadcast_at(&"chain", target.global_position)
	arrested.emit(target)
	if character.has_upgrade(&"guard_search"):
		character.get_tree().call_group(ItemBoard.GROUP, &"frisk", character, target)
	return true


func power_timer() -> Dictionary:
	if not is_instance_valid(_prisoner) or _prisoner.chained != Character.Chain.ARRESTED:
		return {}
	return {
		"label": "Arrestation",
		"left": _prisoner.chain_left,
		"total": _prisoner_seconds,
		"active": true,
	}


func think_as_bot() -> void:
	var target := _target()
	if target and target.form == Character.Form.MONSTER and can_use_power():
		use_power()


func dump_extra() -> Dictionary:
	return {
		"guard":
		{
			"arrested_tonight": arrested_tonight,
			"last_arrest": last_arrest,
			"arrest_seconds": arrest_duration(),
			"range": _reach(),
		}
	}


func arrest_duration(target: Character = null) -> float:
	var seconds := SETTINGS.arrest_seconds
	if character.has_upgrade(&"guard_two_arrests"):
		seconds = SETTINGS.short_arrest_seconds
	elif character.has_upgrade(&"guard_long_arrest"):
		seconds = SETTINGS.long_arrest_seconds
	var monster := target != null and target.form == Character.Form.MONSTER
	if monster and character.has_upgrade(&"guard_red_handed"):
		seconds *= SETTINGS.red_handed_factor
	return seconds


func _arrests_per_night() -> int:
	return 2 if character.has_upgrade(&"guard_two_arrests") else 1


func _reach() -> float:
	if character.has_upgrade(&"guard_reach"):
		return SETTINGS.arrest_range * SETTINGS.reach_factor
	return SETTINGS.arrest_range


func _target() -> Character:
	for c in targets_in_view(_reach(), SETTINGS.arrest_angle_degrees):
		if c.chained == Character.Chain.NONE:
			return c
	return null
