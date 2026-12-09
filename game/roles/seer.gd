class_name Seer
extends Role

const GROUP := &"seer"
const OMEN_TEXT := "Vous frissonnez : quelqu'un vient de muer tout près."
const PROBING_TEXT := "Vous sondez %s : restez près de lui %d s."
const BROKEN_TEXT := "Sondage interrompu : vous vous êtes trop éloigné."

@export var probe_range := 4.0
@export var far_probe_range := 8.0
@export var probe_angle_degrees := 90.0
@export var hear_dead_seconds := 15.0
@export var probe_seconds := 3.0
@export var probe_slack := 1.5

var knowledge := {}
var probed_tonight := false
var probes_tonight := 0
var hear_dead_left := 0.0
var omens := 0
var probe_left := 0.0
var probing: Character = null


func _ready() -> void:
	add_to_group(GROUP)


func _process(delta: float) -> void:
	hear_dead_left = maxf(0.0, hear_dead_left - delta)


func _physics_process(delta: float) -> void:
	if probing == null:
		return
	if not (night and character.alive and _still_in_reach(probing)):
		probing = null
		revealed.emit(BROKEN_TEXT)
		return
	probe_left -= delta
	if probe_left <= 0.0:
		var target := probing
		probing = null
		_finish_probe(target)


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
	probing = null


func refill() -> void:
	super()
	probed_tonight = false
	probes_tonight = 0


func can_use_power() -> bool:
	return (
		charged
		and night
		and character.alive
		and probing == null
		and not probed_tonight
		and not _target().is_empty()
	)


func use_power() -> bool:
	if not can_use_power():
		return false
	var target: Character = _target()[0]
	if character.has_upgrade(&"seer_quick"):
		_finish_probe(target)
		return true
	probing = target
	probe_left = probe_seconds
	revealed.emit(PROBING_TEXT % [target.display_name, ceili(probe_seconds)])
	return true


func _finish_probe(target: Character) -> void:
	var found := _sense(target)
	knowledge[String(target.name)] = found
	probes_tonight += 1
	ActionFeedback.send(character.get_tree(), &"probe", character, target)
	probed_tonight = probes_tonight >= _probes_per_night()
	revealed.emit(_verdict(target, found))
	if character.has_upgrade(&"seer_hear_dead"):
		listen_to_dead()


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
			"probing": String(probing.name) if probing else "",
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


func _still_in_reach(target: Character) -> bool:
	return (
		target.alive
		and target.form == Character.Form.HUMAN
		and target.global_position.distance_to(character.global_position) <= _reach() + probe_slack
	)


func _reach() -> float:
	return far_probe_range if character.has_upgrade(&"seer_far") else probe_range


func _probes_per_night() -> int:
	return 2 if character.has_upgrade(&"seer_double") else 1


func _target() -> Array[Character]:
	return targets_in_view(_reach(), probe_angle_degrees).filter(
		func(c: Character) -> bool: return c.form == Character.Form.HUMAN
	)
