class_name Seer
extends Role

const GROUP := &"seer"
const OMEN_TEXT := "Vous frissonnez : quelqu'un vient de muer tout près."

@export var probe_range := 4.0
@export var far_probe_range := 8.0
@export var probe_angle_degrees := 90.0
@export var hear_dead_seconds := 15.0

var knowledge := {}
var probed_tonight := false
var probes_tonight := 0
var hear_dead_left := 0.0
var omens := 0


func _ready() -> void:
	add_to_group(GROUP)


func _process(delta: float) -> void:
	hear_dead_left = maxf(0.0, hear_dead_left - delta)


func sense_omen() -> void:
	if character.alive and character.has_upgrade(&"seer_omen"):
		omens += 1
		revealed.emit(OMEN_TEXT)


func power_label() -> String:
	return "Sonder (R)"


func set_night(value: bool) -> void:
	super(value)
	probed_tonight = false
	probes_tonight = 0


func can_use_power() -> bool:
	return charged and night and character.alive and not probed_tonight and not _target().is_empty()


func use_power() -> bool:
	if not can_use_power():
		return false
	var target: Character = _target()[0]
	var found := _sense(target)
	knowledge[String(target.name)] = found
	probes_tonight += 1
	ActionFeedback.send(character.get_tree(), &"probe", character, target)
	probed_tonight = probes_tonight >= _probes_per_night()
	revealed.emit(_verdict(target, found))
	if character.has_upgrade(&"seer_hear_dead"):
		listen_to_dead()
	return true


func power_timer() -> Dictionary:
	if hear_dead_left <= 0.0 or not character.alive:
		return {}
	return {
		"label": "Écoute des morts",
		"left": hear_dead_left,
		"total": hear_dead_seconds,
		"active": true
	}


func listen_to_dead() -> void:
	hear_dead_left = hear_dead_seconds


func hears_dead() -> bool:
	return hear_dead_left > 0.0


func think_as_bot() -> void:
	if can_use_power():
		use_power()


func dump_extra() -> Dictionary:
	return {
		"seer":
		{
			"knowledge": knowledge,
			"probed_tonight": probed_tonight,
			"range": _reach(),
			"probes_per_night": _probes_per_night(),
			"hear_dead_left": snappedf(hear_dead_left, 0.1),
			"omens": omens,
		}
	}


func _sense(target: Character) -> bool:
	var marks := character.get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks
	return marks != null and marks.has_mark(target.name)


func _verdict(target: Character, found: bool) -> String:
	var who := target.display_name
	if not character.has_upgrade(&"seer_detect_mue"):
		if found:
			return "%s porte une marque de morsure !" % who
		return "%s n'a aucune marque de morsure." % who
	var mue := target.get_node_or_null("Carrier") != null
	if mue:
		return "%s porte la marque et la Mue !" % who
	if found:
		return "%s porte une marque de morsure, mais pas la Mue." % who
	return "%s n'a ni marque ni Mue." % who


func _reach() -> float:
	return far_probe_range if character.has_upgrade(&"seer_far") else probe_range


func _probes_per_night() -> int:
	return 2 if character.has_upgrade(&"seer_double") else 1


func _target() -> Array[Character]:
	return targets_in_view(_reach(), probe_angle_degrees).filter(
		func(c: Character) -> bool: return c.form == Character.Form.HUMAN
	)
