class_name Apothecary
extends Role

signal healed(target: Character)
signal poisoned(target: Character)
signal cured(target: Character)

const GROUP := &"apothecary"
const CAUSES := {
	&"rongeur": "dévoré par le Rongeur",
	&"poison": "empoisonné",
	&"shot": "abattu d'un carreau",
}
const UNKNOWN_CAUSE := "mort d'une cause inconnue"

@export var reach := 2.5
@export var poison_angle_degrees := 90.0
@export var revive_window_seconds := 10.0
@export var strong_revive_window_seconds := 20.0
@export var slow_poison_seconds := 30.0

var potions_used := 0
var has_potion: bool:
	get:
		return potions_used < (2 if character.has_upgrade(&"apothecary_second_cure") else 1)
var has_poison := true
var has_antidote := true
var diagnosed: Array[StringName] = []


func _ready() -> void:
	add_to_group(GROUP)


func refill() -> void:
	super()
	potions_used = 0
	has_poison = true
	has_antidote = true


func power_label() -> String:
	if _downed() != null:
		return "Soigner (R)"
	if _bitten() != null:
		return "Antidote (R)"
	if _poison_target() != null:
		return "Empoisonner (R)"
	if _corpse() != null:
		return "Examiner (R)"
	return ""


func can_use_power() -> bool:
	return not power_label().is_empty()


func use_power() -> bool:
	var downed := _downed()
	if downed:
		potions_used += 1
		downed.revive()
		healed.emit(downed)
		revealed.emit("Vous avez ramené %s à la vie." % downed.display_name)
		return true
	var bitten := _bitten()
	if bitten:
		has_antidote = false
		_marks().cure(bitten.name)
		cured.emit(bitten)
		revealed.emit(
			"Vous avez soigné la morsure de %s : la Mue ne prendra pas." % bitten.display_name
		)
		return true
	var target := _poison_target()
	if target == null:
		return _diagnose()
	has_poison = false
	ActionFeedback.send(character.get_tree(), &"poison", character)
	if character.has_upgrade(&"apothecary_slow_poison"):
		_poison_later(target)
	else:
		target.die(&"poison")
		poisoned.emit(target)
	revealed.emit("Vous avez empoisonné %s." % target.display_name)
	return true


func think_as_bot() -> void:
	if _downed() != null:
		use_power()


func dump_extra() -> Dictionary:
	return {
		"apothecary":
		{
			"charged": charged,
			"has_potion": has_potion,
			"has_poison": has_poison,
			"has_antidote": has_antidote,
			"revive_window": _revive_window(),
			"potions_used": potions_used,
			"diagnosed": diagnosed.size(),
		}
	}


func _diagnose() -> bool:
	var body := _corpse()
	if body == null:
		return false
	diagnosed.append(body.name)
	revealed.emit("%s : %s." % [body.display_name, CAUSES.get(body.death_cause, UNKNOWN_CAUSE)])
	return true


func _corpse() -> Character:
	if not (character.alive and character.has_upgrade(&"apothecary_diagnosis")):
		return null
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c.alive or not c.visible or diagnosed.has(c.name):
			continue
		if c.global_position.distance_to(character.global_position) <= reach:
			return c
	return null


func _revive_window() -> float:
	if character.has_upgrade(&"apothecary_strong"):
		return strong_revive_window_seconds
	return revive_window_seconds


func _poison_later(target: Character) -> void:
	await character.get_tree().create_timer(slow_poison_seconds, false).timeout
	if is_instance_valid(target) and target.alive:
		target.die(&"poison")
		poisoned.emit(target)


func _downed() -> Character:
	if not (charged and has_potion and character.alive):
		return null
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c.alive or c.death_cause != &"rongeur":
			continue
		if c.seconds_dead() > _revive_window():
			continue
		if c.body_position().distance_to(character.global_position) <= reach:
			return c
	return null


func _bitten() -> Character:
	var marks := _marks()
	if not (has_antidote and character.alive and character.has_upgrade(&"apothecary_antidote")):
		return null
	if marks == null:
		return null
	for node in character.get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c == character or not c.alive or not marks.is_waiting(c.name):
			continue
		if c.global_position.distance_to(character.global_position) <= reach:
			return c
	return null


func _marks() -> BiteMarks:
	return character.get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks


func _poison_target() -> Character:
	if not (charged and has_poison and night and character.alive):
		return null
	for c in targets_in_view(reach, poison_angle_degrees):
		if c.form == Character.Form.HUMAN:
			return c
	return null
