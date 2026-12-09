class_name UpgradeBoard
extends Node

signal clue_earned(character: Character)
signal upgrade_taken(character: Character, id: StringName)
signal character_notice(character: Character, text: String)

const GROUP := &"upgrade_board"
const SEAL_NOTICE := "Mission réussie : un sceau ! Choisissez une amélioration."
const GOLD_NOTICE := "Médaille d'or : un sceau ! Choisissez une amélioration."
const FULL_NOTICE := "Mission réussie, mais votre pouvoir est à son plus haut."
const TAKEN_NOTICE := "Amélioration acquise : %s."

@export var catalog: UpgradeCatalog = preload("res://upgrades/upgrade_catalog.tres")
@export var cycle: DayNightCycle
@export var rng_seed := 237

var enabled := true
var disabled: Array = []
var clues_enabled := true
var rng := RandomNumberGenerator.new()
var _offers := {}
var _seals := {}


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	rng.seed = rng_seed
	if cycle:
		cycle.phase_changed.connect(_on_phase_changed)


func reward_mission(character: Character) -> void:
	if not multiplayer.is_server() or character == null or not character.alive:
		return
	if _is_carrier(character) or rng.randf() < catalog.seal_chance or not clues_enabled:
		if grant_seal(character):
			return
		if enabled and (_is_carrier(character) or not clues_enabled):
			character_notice.emit(character, FULL_NOTICE)
			return
	if clues_enabled:
		clue_earned.emit(character)


func grant_seal(character: Character, notice := SEAL_NOTICE) -> bool:
	if not multiplayer.is_server() or character == null or not enabled:
		return false
	var key := String(character.name)
	var seals: int = _seals.get(key, 0)
	if character.upgrades.size() + seals >= catalog.max_per_game:
		return false
	if _pool(character).size() <= seals:
		return false
	_seals[key] = seals + 1
	character_notice.emit(character, notice)
	if offer(character).is_empty():
		_draw(character)
	if character.get_node_or_null("PlayerInput") == null:
		_choose_randomly(character)
	return true


func grant_seal_to(character_name: String) -> bool:
	return grant_seal(_character(character_name))


func grant_seal_to_humans() -> void:
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		if node.get_node_or_null("PlayerInput"):
			grant_seal(node as Character)


func force_upgrade(character_name: String, id: String) -> void:
	var character := _character(character_name)
	if character and catalog.find(StringName(id)) and not character.has_upgrade(StringName(id)):
		character.upgrades.append(StringName(id))


func offer(character: Character) -> Array[StringName]:
	var ids: Array[StringName] = []
	ids.assign(_offers.get(String(character.name), []))
	return ids


func seals(character: Character) -> int:
	return _seals.get(String(character.name), 0)


func choose(character: Character, id: StringName) -> bool:
	if not multiplayer.is_server() or character == null or not offer(character).has(id):
		return false
	var key := String(character.name)
	character.upgrades.append(id)
	_offers.erase(key)
	_seals[key] = seals(character) - 1
	if seals(character) > 0:
		_draw(character)
	character_notice.emit(character, TAKEN_NOTICE % catalog.find(id).title)
	upgrade_taken.emit(character, id)
	return true


func choose_for(character_name: String, index: int) -> bool:
	var character := _character(character_name)
	if character == null or index < 0 or index >= offer(character).size():
		return false
	return choose(character, offer(character)[index])


func settle_bots() -> void:
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c.get_node_or_null("PlayerInput"):
			continue
		while not offer(c).is_empty():
			_choose_randomly(c)


func hud_state(character: Character) -> Dictionary:
	if character == null:
		return {}
	var cards: Array[Dictionary] = []
	for id in offer(character):
		var u := catalog.find(id)
		cards.append({"id": String(id), "title": u.title, "text": u.text, "mue": _is_mue(u)})
	var taken: Array[String] = []
	var ids: Array[String] = []
	for id in character.upgrades:
		taken.append(catalog.find(id).title)
		ids.append(String(id))
	return {"cards": cards, "seals": seals(character), "taken": taken, "ids": ids}


func dump_state() -> Dictionary:
	var state := {}
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c.upgrades.is_empty() and offer(c).is_empty():
			continue
		state[String(c.name)] = {
			"offer": offer(c),
			"offer_size": offer(c).size(),
			"seals": seals(c),
			"trees": trees(c),
			"taken": c.upgrades,
			"taken_count": c.upgrades.size(),
			"mue_offered":
			offer(c).any(func(id: StringName) -> bool: return _is_mue(catalog.find(id))),
		}
	return state


func trees(character: Character) -> Array[StringName]:
	var result: Array[StringName] = []
	if _is_carrier(character):
		result.append(UpgradeCatalog.MUE_TREE)
	var role := character.get_node_or_null("Role") as Role
	if role:
		result.append(StringName(role.role_id))
	return result


func _pool(character: Character) -> Array[Upgrade]:
	var pool: Array[Upgrade] = []
	for tree in trees(character):
		pool.append_array(catalog.of_tree(tree))
	return pool.filter(
		func(u: Upgrade) -> bool:
			return u.implemented and u.id not in disabled and not character.upgrades.has(u.id)
	)


func _draw(character: Character) -> void:
	var pool := _pool(character)
	var ids: Array[StringName] = []
	while ids.size() < catalog.choices and not pool.is_empty():
		ids.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)).id)
	_offers[String(character.name)] = ids


func _choose_randomly(character: Character) -> void:
	var ids := offer(character)
	choose(character, ids[rng.randi_range(0, ids.size() - 1)])


func _is_carrier(character: Character) -> bool:
	return character.get_node_or_null("Carrier") != null


func _is_mue(u: Upgrade) -> bool:
	return u.tree == UpgradeCatalog.MUE_TREE


func _character(character_name: String) -> Character:
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		if character_name == Match.HUMAN_TARGET and node.has_node(^"PlayerInput"):
			return node as Character
		if String(node.name) == character_name:
			return node as Character
	return null


func _on_phase_changed(_phase: DayNightCycle.Phase, _day: int) -> void:
	settle_bots()
