class_name MissionClues
extends Node

signal character_notice(character: Character, text: String)

const GROUP := &"mission_clues"
const NOTICE := "Mission réussie : un indice ! %s"
const PAIR := "Entre %s et %s, au moins un est innocent."
const PLACE := "Le Rongeur a mué cette nuit du côté %s."
const SILHOUETTE := "La dernière personne passée ici avant vous était %s."
const BITE := "Quelqu'un a été mordu cette nuit."
const NOT_KILLER := "%s n'a pas tué cette nuit."
const UNDERGROUND := "les souterrains"
const UNDERGROUND_Y := -1.5
const PLACES := [
	["la place du beffroi", Vector2(0, 0)],
	["la grand-rue", Vector2(1.5, 20)],
	["la porte du chemin de ronde", Vector2(0, 30)],
	["la rue de la mine", Vector2(-10, -18)],
	["la mine", Vector2(-13, -40)],
	["la rue du quai", Vector2(16, 3)],
	["le port", Vector2(29, -10)],
	["le port", Vector2(28.5, 18)],
	["la rue basse", Vector2(-22, 5)],
	["la ruelle du nord", Vector2(9, -18)],
	["la ruelle du sud-ouest", Vector2(-15, 18)],
	["la ruelle du sud-est", Vector2(15, 15)],
	["la ruelle de l'ouest", Vector2(-25, -10)],
]
const BUILDS := {
	"seer": "grande et mince",
	"hunter": "de taille moyenne",
	"little_girl": "toute petite",
	"apothecary": "petite et menue",
	"bellringer": "de taille moyenne",
	"guard": "grande et massive",
	"miner": "petite et trapue",
	"villager": "de taille moyenne",
}
const KINDS := {&"pair": 30, &"place": 25, &"silhouette": 20, &"bite": 15, &"not_killer": 10}
const TITLES := {
	"pair": "Deux dont un innocent",
	"place": "Lieu de la mue",
	"silhouette": "Dernier passant",
	"bite": "Morsure de la nuit",
	"not_killer": "Innocent du meurtre",
}

@export var cycle: DayNightCycle
@export var sample_seconds := 0.5
@export var cell_size := 6.0

var rng := RandomNumberGenerator.new()
var given := {}
var force_kind := &""
var enabled := true
var disabled: Array = []

var _night := false
var _sample_left := 0.0
var _visits := {}
var _forms := {}
var _alive := {}
var _mutation_place := ""
var _deaths := 0
var _bites_at_dusk := 0


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	if cycle:
		cycle.phase_changed.connect(_on_phase_changed)


func _physics_process(delta: float) -> void:
	if not _night or not multiplayer.is_server():
		return
	_sample_left -= delta
	if _sample_left > 0.0:
		return
	_sample_left = sample_seconds
	var now := Time.get_ticks_msec()
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		var key := String(c.name)
		if _alive.get(key, true) and not c.alive:
			_deaths += 1
		_alive[key] = c.alive
		if (
			_forms.get(key, Character.Form.HUMAN) == Character.Form.HUMAN
			and c.form == Character.Form.MONSTER
		):
			_mutation_place = place_name(c.global_position)
		_forms[key] = c.form
		if c.alive and c.form == Character.Form.HUMAN:
			var cell := _cell(c.global_position)
			if not _visits.has(cell):
				_visits[cell] = {}
			_visits[cell][key] = now


func give(character: Character) -> String:
	if not multiplayer.is_server() or character == null or not enabled:
		return ""
	var options := {}
	var kinds: Array = KINDS.keys().filter(
		func(k: StringName) -> bool: return String(k) not in disabled
	)
	for kind: StringName in [force_kind] if force_kind else kinds:
		var text := _make(kind, character)
		if not text.is_empty():
			options[kind] = text
	if options.is_empty():
		return ""
	var total := 0
	for kind: StringName in options:
		total += KINDS[kind]
	var roll := rng.randi_range(1, total)
	var text := ""
	for kind: StringName in options:
		roll -= KINDS[kind]
		if roll <= 0:
			text = options[kind]
			break
	var key := String(character.name)
	if not given.has(key):
		given[key] = []
	given[key].append(text)
	character_notice.emit(character, NOTICE % text)
	return text


func give_to(character_name: String, kind := "") -> String:
	force_kind = StringName(kind)
	var text := give(_character(character_name))
	force_kind = &""
	return text


func summary(character: Character) -> String:
	var texts: Array = given.get(String(character.name), [])
	if texts.is_empty():
		return ""
	var lines: PackedStringArray = ["Indices de mission"]
	if texts.size() > ClueBoard.SUMMARY_LINES:
		lines.append("… et %d plus anciens" % (texts.size() - ClueBoard.SUMMARY_LINES))
		texts = texts.slice(texts.size() - ClueBoard.SUMMARY_LINES)
	for text: String in texts:
		lines.append("• " + text)
	return "\n".join(lines)


func place_name(pos: Vector3) -> String:
	if pos.y < UNDERGROUND_Y:
		return UNDERGROUND
	var flat := Vector2(pos.x, pos.z)
	var best := ""
	var best_distance := INF
	for place: Array in PLACES:
		var distance := flat.distance_to(place[1])
		if distance < best_distance:
			best_distance = distance
			best = place[0]
	return best


func dump_state() -> Dictionary:
	return {
		"given": given,
		"counts": _counts(),
		"mutation_place": _mutation_place,
		"deaths": _deaths,
		"visited_cells": _visits.size(),
	}


func _counts() -> Dictionary:
	var counts := {}
	for key: String in given:
		counts[key] = given[key].size()
	return counts


func _make(kind: StringName, character: Character) -> String:
	match kind:
		&"pair":
			return _pair(character)
		&"place":
			return "" if _mutation_place.is_empty() else PLACE % _of(_mutation_place)
		&"silhouette":
			return _silhouette(character)
		&"bite":
			return BITE if _bites_tonight() > 0 else ""
		&"not_killer":
			return _not_killer(character)
	return ""


func _of(place: String) -> String:
	if place.begins_with("le "):
		return "du " + place.substr(3)
	if place.begins_with("les "):
		return "des " + place.substr(4)
	return "de " + place


func _pair(character: Character) -> String:
	var others := _others(character)
	if others.size() < 2:
		return ""
	for attempt in 8:
		var a: Character = others[rng.randi_range(0, others.size() - 1)]
		var b: Character = others[rng.randi_range(0, others.size() - 1)]
		if a != b and not (_is_carrier(a) and _is_carrier(b)):
			return PAIR % [a.display_name, b.display_name]
	return ""


func _silhouette(character: Character) -> String:
	var here := _cell(character.global_position)
	var key := String(character.name)
	var latest := -1
	var who := ""
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var visits: Dictionary = _visits.get(here + Vector2i(dx, dz), {})
			for other: String in visits:
				if other != key and visits[other] > latest:
					latest = visits[other]
					who = other
	var c := _character(who)
	if c == null:
		return ""
	var role := c.get_node_or_null("Role") as Role
	var build: String = BUILDS.get(role.role_id if role else "villager", BUILDS["villager"])
	return SILHOUETTE % build


func _not_killer(character: Character) -> String:
	var pool := _others(character).filter(
		func(c: Character) -> bool: return c.alive and (_deaths == 0 or not _is_carrier(c))
	)
	if pool.is_empty():
		return ""
	return NOT_KILLER % (pool[rng.randi_range(0, pool.size() - 1)] as Character).display_name


func _others(character: Character) -> Array[Character]:
	var result: Array[Character] = []
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c != character and c.alive:
			result.append(c)
	result.sort_custom(
		func(a: Character, b: Character) -> bool: return String(a.name) < String(b.name)
	)
	return result


func _bites_tonight() -> int:
	var marks := get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks
	return marks.bites_used - _bites_at_dusk if marks else 0


func _is_carrier(c: Character) -> bool:
	return c.get_node_or_null("Carrier") != null


func _cell(pos: Vector3) -> Vector2i:
	return Vector2i(floori(pos.x / cell_size), floori(pos.z / cell_size))


func _character(character_name: String) -> Character:
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		if String(node.name) == character_name:
			return node as Character
	return null


func _on_phase_changed(phase: DayNightCycle.Phase, _day: int) -> void:
	var was_night := _night
	_night = phase == DayNightCycle.Phase.NIGHT
	if _night and not was_night:
		_visits.clear()
		_forms.clear()
		_alive.clear()
		_mutation_place = ""
		_deaths = 0
		var marks := get_tree().get_first_node_in_group(BiteMarks.GROUP) as BiteMarks
		_bites_at_dusk = marks.bites_used if marks else 0
