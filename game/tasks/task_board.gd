class_name TaskBoard
extends Node3D

signal character_notice(character: Character, text: String)

const GROUP := &"task_board"
const STATIONS := {
	"seer": ["Lire les cendres", Vector3(-25.5, 0, 2), 1],
	"hunter": ["Graisser l'arbalète", Vector3(28.5, 0, -12), 1],
	"little_girl": ["Écouter aux portes", Vector3(-12, 0, 21.5), 1],
	"apothecary": ["Distiller la Lueur", Vector3(22, 0, 14), 1],
	"bellringer": ["Huiler la cloche", Vector3(2.6, 0, -3.4), 1],
	"guard": ["Faire la ronde", Vector3(14, 0, 30), 1],
	"miner": ["Trier le minerai", Vector3(-13, 0, -37), 1],
	"villager": ["Balayer la place", Vector3(-5, 0, 0), 1],
	"cart": ["Décharger la charrette", Vector3(18, 0, 4.5), 2],
	"well": ["Remonter le puits", Vector3(-17.8, 0, 11.6), 2],
	"woodpile": ["Fendre le bois", Vector3(4, 0, -19.8), 2],
}
const SHARED_STATIONS := ["cart", "well", "woodpile"]
const LUEUR_STATIONS := ["miner", "apothecary", "cart"]
const MINIGAME_STEPS := {
	"miner": 6,
	"apothecary": 6,
	"villager": 5,
	"seer": 3,
	"little_girl": 3,
	"guard": 5,
	"bellringer": 4,
	"hunter": 3,
	"well": 4,
	"woodpile": 4,
	"cart": 5,
}

@export var work_seconds := 6.0
@export var shared_work_seconds := 5.0
@export var work_radius := 1.8
@export var min_step_seconds := 0.2
@export var step_burst := 3.0

var day := false
var highlighted: Array[String] = []

var _stations := {}
var _tasks := {}
var _working := {}
var _lueur: Array[Character] = []
var _last_step := {}
var _step_tokens := {}
var _crews := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	process_physics_priority = 100
	for id in STATIONS:
		var data: Array = STATIONS[id]
		var station := TaskStation.new()
		add_child(station)
		station.setup(id, data[0], data[2])
		station.position = data[1]
		_stations[id] = station


func _physics_process(delta: float) -> void:
	for gone in _tasks.keys().filter(func(c: Variant) -> bool: return not is_instance_valid(c)):
		_tasks.erase(gone)
	for character: Character in _tasks:
		var waiting := station_in_reach(character)
		if (
			waiting in SHARED_STATIONS
			and has_minigame(waiting)
			and character.has_node("PlayerInput")
		):
			_working[character] = waiting
	var by_station := {}
	for character: Character in _working:
		var id: String = _working[character]
		by_station[id] = by_station.get(id, []) + [character]
	_working.clear()
	_crews = by_station
	for id: String in by_station:
		var station: TaskStation = _stations[id]
		var workers: Array = by_station[id]
		if workers.size() < station.workers_needed:
			continue
		for character: Character in workers:
			if id in pending(character) and not _plays_minigame(character, id):
				_advance(character, id, delta)
	_refresh_highlights()


func deal(characters: Array[Character], seed_value: int) -> void:
	_rng.seed = seed_value
	_tasks.clear()
	_lueur.clear()
	var living := characters.filter(func(c: Character) -> bool: return c.alive)
	for c: Character in living:
		var role := c.get_node_or_null("Role") as Role
		var own := role.role_id if role and STATIONS.has(role.role_id) else "villager"
		_tasks[c] = {own: 0.0}
		if role:
			role.charged = false
	for c: Character in living:
		_tasks[c][SHARED_STATIONS[_rng.randi() % SHARED_STATIONS.size()]] = 0.0


func set_day(value: bool) -> void:
	day = value
	_working.clear()


func work(character: Character) -> bool:
	var id := station_in_reach(character)
	if id.is_empty():
		id = shared_in_reach(character)
	if id.is_empty() or _plays_minigame(character, id):
		return false
	_working[character] = id
	return true


func step(character: Character, id: String) -> bool:
	if not has_minigame(id) or not _in_reach(character, id) or id not in pending(character):
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if _stations[id].workers_needed > 1 and not _has_partner(character, id):
		return false
	var since: float = now - _last_step.get(character, -INF)
	var tokens := minf(
		step_burst, _step_tokens.get(character, step_burst) + since / min_step_seconds
	)
	_last_step[character] = now
	if tokens < 1.0:
		_step_tokens[character] = tokens
		return false
	_step_tokens[character] = tokens - 1.0
	_advance(character, id, _duration(id) / MINIGAME_STEPS[id] + 0.001)
	return true


func has_minigame(id: String) -> bool:
	return MINIGAME_STEPS.has(id)


func minigame_state(character: Character) -> Dictionary:
	var id := station_in_reach(character)
	if not has_minigame(id):
		return {}
	return {
		"station": id,
		"steps": [_steps_done(character, id), MINIGAME_STEPS[id]],
		"alone": _stations[id].workers_needed > 1 and not _has_partner(character, id),
	}


func has_lueur(character: Character) -> bool:
	return character in _lueur


func station_in_reach(character: Character) -> String:
	if not day or not character.alive:
		return ""
	for id in pending(character):
		if _in_reach(character, id):
			return id
	return ""


func shared_in_reach(character: Character) -> String:
	for id: String in SHARED_STATIONS:
		if _in_reach(character, id):
			return id
	return ""


func help_wanted(helper: Character) -> String:
	for id: String in _crews:
		var others: Array = _crews[id].filter(func(c: Character) -> bool: return c != helper)
		if others.is_empty() or others.size() >= _stations[id].workers_needed:
			continue
		if others.any(func(c: Character) -> bool: return id in pending(c)):
			return id
	return ""


func pending(character: Character) -> Array[String]:
	var result: Array[String] = []
	var tasks: Dictionary = _tasks.get(character, {})
	for id: String in tasks:
		if tasks[id] < _duration(id):
			result.append(id)
	return result


func station_position(id: String) -> Vector3:
	return (_stations[id] as TaskStation).global_position


func progress(character: Character, id: String) -> float:
	return clampf(_tasks.get(character, {}).get(id, 0.0) / _duration(id), 0.0, 1.0)


func summary(character: Character) -> String:
	var tasks: Dictionary = _tasks.get(character, {})
	if tasks.is_empty():
		return ""
	var lines: PackedStringArray = ["Tâches du jour"]
	for id: String in tasks:
		var done: bool = tasks[id] >= _duration(id)
		var line := "%s %s" % ["✓" if done else "○", _stations[id].title]
		if _stations[id].workers_needed > 1:
			line += " (à deux)"
		if not done and tasks[id] > 0.0:
			line += " %d %%" % roundi(progress(character, id) * 100)
		lines.append(line)
	if pending(character).is_empty():
		lines.append("Pouvoir chargé pour la nuit")
	return "\n".join(lines)


func complete_all(character_name: String) -> void:
	for character: Character in _tasks:
		if String(character.name) == character_name:
			for id: String in _tasks[character]:
				_tasks[character][id] = _duration(id)
				_touch_lueur(character, id)
			_charge(character)


func move_to_task(character_name: String, index: int, with_partner := false) -> void:
	for character: Character in _tasks:
		if String(character.name) != character_name:
			continue
		var id: String = _tasks[character].keys()[index]
		var spot := station_position(id) + Vector3(1, 1, 0)
		character.teleport(spot.x, spot.y, spot.z)
		var partner := _helper_for(character)
		if with_partner and partner:
			partner.teleport(spot.x - 2, spot.y, spot.z)


func assign_tasks(character_name: String, ids: Array) -> void:
	for character: Character in _tasks:
		if String(character.name) == character_name:
			_tasks[character] = {}
			for id: String in ids:
				_tasks[character][id] = 0.0


func assign_human_tasks(ids: Array) -> void:
	for character: Character in _tasks:
		if character.has_node("PlayerInput"):
			assign_tasks(String(character.name), ids)
			return


func move_human_to_task(index: int) -> void:
	for character: Character in _tasks:
		if character.has_node("PlayerInput"):
			move_to_task(String(character.name), index)
			return


func dump_state() -> Dictionary:
	var state := {"day": day, "stations": _stations.size()}
	for key: Variant in _tasks:
		if not is_instance_valid(key):
			continue
		var character := key as Character
		var role := character.get_node_or_null("Role") as Role
		state[String(character.name)] = {
			"pending": pending(character),
			"done": _tasks[character].size() - pending(character).size(),
			"charged": role != null and role.charged,
			"lueur": has_lueur(character),
		}
	return state


func _advance(character: Character, id: String, delta: float) -> void:
	var tasks: Dictionary = _tasks[character]
	if tasks[id] >= _duration(id):
		return
	_touch_lueur(character, id)
	tasks[id] += delta
	if tasks[id] < _duration(id):
		return
	character_notice.emit(character, "Tâche terminée : %s" % _stations[id].title)
	if pending(character).is_empty():
		_charge(character)


func _steps_done(character: Character, id: String) -> int:
	return mini(floori(progress(character, id) * MINIGAME_STEPS[id] + 0.01), MINIGAME_STEPS[id])


func _plays_minigame(character: Character, id: String) -> bool:
	return has_minigame(id) and character.has_node("PlayerInput")


func _has_partner(character: Character, id: String) -> bool:
	for other in get_tree().get_nodes_in_group(Character.GROUP):
		if other != character and _in_reach(other as Character, id):
			return true
	return false


func _helper_for(character: Character) -> Character:
	for other: Variant in _tasks:
		if is_instance_valid(other) and other != character and other.alive:
			return other
	return null


func _in_reach(character: Character, id: String) -> bool:
	if not day or not character.alive:
		return false
	var offset := station_position(id) - character.global_position
	offset.y = 0
	return offset.length() <= work_radius


func _touch_lueur(character: Character, id: String) -> void:
	if id in LUEUR_STATIONS and character not in _lueur:
		_lueur.append(character)


func _charge(character: Character) -> void:
	var role := character.get_node_or_null("Role") as Role
	if role:
		role.charged = true
	character_notice.emit(character, "Tâches finies : votre pouvoir est chargé pour la nuit.")


func _duration(id: String) -> float:
	return shared_work_seconds if _stations[id].workers_needed > 1 else work_seconds


func _refresh_highlights() -> void:
	for id: String in _stations:
		_stations[id].highlight(day and id in highlighted)
