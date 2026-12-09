class_name TaskBoard
extends Node3D

signal character_notice(character: Character, text: String)
signal gold_won(character: Character)

const GROUP := &"task_board"
const STATIONS := {
	"seer": ["Chaire du Prêcheur", Vector3(-25.5, 0, 2), 1],
	"hunter": ["Établi du Chasseur", Vector3(28.5, 0, -12), 1],
	"little_girl": ["Ruelle du Roublard", Vector3(-12, 0, 21.5), 1],
	"apothecary": ["Officine de l'Apothicaire", Vector3(22, 0, 14), 1],
	"bellringer": ["Pied du beffroi", Vector3(8.0, 0, 0), 1],
	"guard": ["Corps de garde", Vector3(14, 0, 30), 1],
	"miner": ["Carreau de la mine", Vector3(-15.5, 0, -30.5), 1],
	"villager": ["Place du marché", Vector3(-8.0, 0, 0), 1],
	"cart": ["Charrette", Vector3(18, 0, 4.5), 2],
	"well": ["Puits", Vector3(-17.8, 0, 11.6), 2],
	"woodpile": ["Tas de bois", Vector3(4, 0, -19.8), 2],
}
const SHARED_STATIONS := ["cart", "well", "woodpile"]
const MEDALS_SENDER := "Médailles du jour"
const MEDAL_NOTICE := "Médaille %s : %s (%d)"
const POWER_POINTS := 2
const MEDAL_POINTS := [0, 1, 2, 2]

@export var work_seconds := 6.0
@export var shared_work_seconds := 5.0
@export var work_radius := 1.8
@export var min_step_seconds := 0.2
@export var step_burst := 3.0

var day := false
var highlighted: Array[String] = []
var medals := TaskMedals.new()

var _stations := {}
var _tasks := {}
var _working := {}
var _last_step := {}
var _step_tokens := {}
var _games := {}
var _game_rng := RandomNumberGenerator.new()
var _crews := {}
var _arrived := {}
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
var _seed := 0
var _tables := {}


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
	for id: String in SHARED_STATIONS:
		var table := DuoTable.new()
		table.setup(id, _in_reach)
		table.scored.connect(_duo_scored)
		add_child(table)
		_tables[id] = table


func _physics_process(delta: float) -> void:
	_clock += delta
	for gone in _tasks.keys().filter(func(c: Variant) -> bool: return not is_instance_valid(c)):
		_tasks.erase(gone)
	_track_arrivals()
	for character: Character in _tasks:
		var waiting := station_in_reach(character)
		if (
			waiting in SHARED_STATIONS
			and _has_minigame(waiting)
			and character.has_node("PlayerInput")
		):
			_working[character] = waiting
	for id: String in _tables:
		for character: Character in _tables[id].joined_characters():
			_working[character] = id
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
	if multiplayer.is_server():
		for id: String in _tables:
			(_tables[id] as DuoTable).serve(delta, _game_of(id), _seed, _crews.get(id, []))
	_refresh_highlights()


func deal(characters: Array[Character], seed_value: int) -> void:
	_rng.seed = seed_value
	_seed = seed_value
	_game_rng.seed = seed_value + 1
	_tasks.clear()
	_games.clear()
	medals.clear()
	_arrived.clear()
	for id: String in MinigameCatalog.POOLS:
		var games: Array = MinigameCatalog.pool(id)
		_games[id] = games[_game_rng.randi() % games.size()]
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
	if not _has_minigame(id) or not _in_reach(character, id) or id not in pending(character):
		return false
	if MinigameCatalog.is_score(_game_of(id)):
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
	_advance(character, id, _duration(id) / _steps_total(id) + 0.001)
	if _tasks[character][id] < _duration(id):
		ActionFeedback.send(get_tree(), &"task_step", character)
	return true


func score(character: Character, id: String, value: int) -> bool:
	var game := _game_of(id)
	if not MinigameCatalog.is_score(game) or DuoCatalog.is_duo(game):
		return false
	if not _tasks.get(character, {}).has(id) or not _in_reach(character, id):
		return false
	if _stations[id].workers_needed > 1 and not _has_partner(character, id):
		return false
	var since: float = _clock - _arrived.get(character, {}).get(id, INF)
	if value > MinigameCatalog.max_rate(game) * since + 1.0 or value <= _best_score(character, id):
		return false
	_credit(character, id, game, value)
	return true


func _duo_scored(character: Character, id: String, value: int) -> void:
	var game := _game_of(id)
	if not _tasks.get(character, {}).has(id) or not character.has_node("PlayerInput"):
		return
	if value > _best_score(character, id):
		_credit(character, id, game, value)


func _credit(character: Character, id: String, game: String, value: int) -> void:
	var before := _medal(character, id)
	medals.record(character, id, game, value)
	var after := _medal(character, id)
	if after > before:
		character_notice.emit(
			character,
			MEDAL_NOTICE % [MinigameCatalog.medal_name(after), MinigameCatalog.title(game), value]
		)
		ActionFeedback.send(get_tree(), &"task_step", character)
	if after >= 1 and id in pending(character):
		_advance(character, id, _duration(id))
	_check_charge(character)
	if after >= 3 and before < 3:
		gold_won.emit(character)


func _best_score(character: Character, id: String) -> int:
	return medals.best(character, id)


func _medal(character: Character, id: String) -> int:
	return medals.medal(character, id, _game_of(id))


func _has_minigame(id: String) -> bool:
	return not MinigameCatalog.pool(id).is_empty()


func force_game(id: String, game_id: String) -> void:
	if game_id in MinigameCatalog.pool(id):
		_games[id] = game_id


func minigame_state(character: Character) -> Dictionary:
	var id := station_in_reach(character)
	if id.is_empty():
		id = _score_station_in_reach(character)
	if not _has_minigame(id):
		return {}
	return {
		"station": id,
		"game": _game_of(id),
		"best": _best_score(character, id),
		"steps": [_steps_done(character, id), _steps_total(id)],
		"alone": _stations[id].workers_needed > 1 and not _has_partner(character, id),
	}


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
		if others.any(func(c: Character) -> bool: return id in pending(c) or _joined(c, id)):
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
		var line := ("✓ " if done else TaskList.PENDING_MARK) + _task_title(id)
		if _medal(character, id) > 0:
			line += " : %s" % MinigameCatalog.medal_name(_medal(character, id))
		if _stations[id].workers_needed > 1:
			line += " (à deux)"
		if not done and tasks[id] > 0.0:
			line += " %d %%" % roundi(progress(character, id) * 100)
		lines.append(line)
	if _power_points(character) >= POWER_POINTS:
		lines.append("Pouvoir chargé pour la nuit")
	else:
		lines.append("Pouvoir de nuit : %d / %d points" % [_power_points(character), POWER_POINTS])
	return "\n".join(lines)


func _power_points(character: Character) -> int:
	var points := 0
	var tasks: Dictionary = _tasks.get(character, {})
	for id: String in tasks:
		var medal_points: int = MEDAL_POINTS[_medal(character, id)]
		var done := 1 if tasks[id] >= _duration(id) else 0
		points += maxi(medal_points, done)
	return points


func complete_all(character_name: String) -> void:
	for character: Character in _tasks:
		if String(character.name) == character_name:
			for id: String in _tasks[character]:
				_tasks[character][id] = _duration(id)
			_charge(character)


func move_to_task(character_name: String, index: int, with_partner := false, shift := 0.0) -> void:
	for character: Character in _tasks:
		if String(character.name) != character_name:
			continue
		var id: String = _tasks[character].keys()[index]
		var spot := station_position(id) + Vector3(1, 1, shift)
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


func move_human_to_task(index: int) -> void:
	var placed := 0
	for character: Character in _tasks:
		if character.has_node("PlayerInput"):
			move_to_task(String(character.name), index, false, placed * 1.1)
			placed += 1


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
			"points": _power_points(character),
			"best": medals.of(character),
		}
	return state


func _advance(character: Character, id: String, delta: float) -> void:
	var tasks: Dictionary = _tasks[character]
	if tasks[id] >= _duration(id):
		return
	tasks[id] += delta
	if tasks[id] < _duration(id):
		return
	character_notice.emit(character, "Tâche terminée : %s" % _task_title(id))
	ActionFeedback.send(get_tree(), &"task_done", character)
	_check_charge(character)


func _score_station_in_reach(character: Character) -> String:
	if not day or not character.alive:
		return ""
	for id: String in _tasks.get(character, {}):
		if MinigameCatalog.is_score(_game_of(id)) and _medal(character, id) < 3:
			if _in_reach(character, id):
				return id
	return ""


func _track_arrivals() -> void:
	for character: Character in _tasks:
		var times: Dictionary = _arrived.get(character, {})
		for id: String in _tasks[character]:
			if _in_reach(character, id):
				if not times.has(id):
					times[id] = _clock
			else:
				times.erase(id)
		_arrived[character] = times


func _steps_done(character: Character, id: String) -> int:
	return mini(floori(progress(character, id) * _steps_total(id) + 0.01), _steps_total(id))


func _plays_minigame(character: Character, id: String) -> bool:
	return _has_minigame(id) and character.has_node("PlayerInput")


func _joined(character: Character, id: String) -> bool:
	return _tables.has(id) and (_tables[id] as DuoTable).joined(character)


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
	if not character.on_level_of(station_position(id)):
		return false
	var offset := station_position(id) - character.global_position
	offset.y = 0
	return offset.length() <= work_radius


func _check_charge(character: Character) -> void:
	var role := character.get_node_or_null("Role") as Role
	if role and not role.charged and _power_points(character) >= POWER_POINTS:
		_charge(character)


func _charge(character: Character) -> void:
	var role := character.get_node_or_null("Role") as Role
	if role:
		role.charged = true
	character_notice.emit(character, "Pouvoir chargé pour la nuit.")


func _duration(id: String) -> float:
	return shared_work_seconds if _stations[id].workers_needed > 1 else work_seconds


func _refresh_highlights() -> void:
	for id: String in _stations:
		_stations[id].highlight(day and id in highlighted)


func _game_of(id: String) -> String:
	var games := MinigameCatalog.pool(id)
	return _games.get(id, games[0] if games else "")


func _task_title(id: String) -> String:
	var game := _game_of(id)
	return MinigameCatalog.title(game) if game else _stations[id].title


func _steps_total(id: String) -> int:
	return MinigameCatalog.steps(_game_of(id))
