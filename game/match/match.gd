class_name Match
extends Node

signal notice(text: String)

const PLAYER_SCENE := preload("res://player/player.tscn")
const BOT_SCENE := preload("res://bot/bot.tscn")
const CARRIER_SCRIPT := preload("res://roles/carrier.gd")
const ROLE_SCRIPTS := {
	"seer": preload("res://roles/seer.gd"),
	"hunter": preload("res://roles/hunter.gd"),
}
const ROLE_INTROS := {
	"seer":
	"Vous êtes la Voyante. Une fois par nuit, approchez-vous de quelqu'un et sondez-le (R).",
	"hunter":
	"Vous êtes le Chasseur. Vous voyez les traces rouges du Rongeur et pouvez l'abattre d'un tir (R).",
}
const PALETTE := [
	Color(0.9, 0.3, 0.2),
	Color(0.25, 0.45, 0.85),
	Color(0.95, 0.8, 0.25),
	Color(0.3, 0.7, 0.35),
	Color(0.7, 0.35, 0.75),
	Color(0.95, 0.95, 0.9),
	Color(0.3, 0.75, 0.8),
	Color(0.95, 0.55, 0.2),
	Color(0.55, 0.35, 0.2),
	Color(0.9, 0.5, 0.65),
]
const SPAWN_RADIUS := 6.0
const PLAYER_SPAWN := Vector3(0, 1, 6)
const PLAYER_SPACING := 1.1
const HOST_PEER := 1
const LOCAL_LABEL := "Vous"
const BOT_NAMES := [
	"Agnès", "Bastien", "Clémence", "Dimitri", "Eudes", "Fanny", "Gaspard", "Hortense", "Isaure"
]
const NIGHT_GATHER_POINTS := [Vector3(0, 0, 5), Vector3(-10, 0, 10), Vector3(10, 0, -10)]

@export var bot_count := 5
@export var rng_seed := 237
@export var characters: Node3D
@export var district: District
@export var spawner: MultiplayerSpawner
@export var roster: Roster

var rng := RandomNumberGenerator.new()
var carrier: Carrier
var player: Character

var _player_slots := {}
var _spawn_points := {}


func _ready() -> void:
	add_to_group("dumpable")
	rng.seed = rng_seed
	spawner.spawn_function = _spawn_character
	if not multiplayer.is_server():
		return
	multiplayer.peer_connected.connect(_add_player)
	multiplayer.peer_disconnected.connect(_remove_player)
	if Network.has_local_player():
		_add_player(HOST_PEER)
	for i in bot_count:
		_add_bot(i)
	var all := _characters()
	for c in all:
		roster.add_player(c.name, c.display_name, Roster.Team.VILLAGE, c != player)
		c.died.connect(roster.eliminate.bind(c.name, &"attack"))
	roster.player_eliminated.connect(_on_player_eliminated)
	_assign_carrier(all[rng.randi() % all.size()])
	var others := all.filter(func(c: Character) -> bool: return c != carrier.character)
	for role_id in ROLE_SCRIPTS:
		var pick: Character = others.pop_at(rng.randi() % others.size())
		_assign_role(pick, role_id)
	if not is_player_carrier() and player_role() == null:
		_announce("Vous êtes villageois. Survivez et démasquez le porteur de la Mue.")


func force_carrier(character_name: String) -> void:
	_assign_carrier(characters.get_node(character_name) as Character)


func force_role(character_name: String, role_id: String) -> void:
	var target := characters.get_node(character_name) as Character
	for c in _characters():
		var existing := c.get_node_or_null("Role") as Role
		if existing and existing.get_script() == ROLE_SCRIPTS.get(role_id):
			_remove_role(c)
	_assign_role(target, role_id)


func player_role() -> Role:
	return player.get_node_or_null("Role") as Role if player else null


func set_phase(phase: DayNightCycle.Phase) -> void:
	if carrier == null:
		return
	var night := phase == DayNightCycle.Phase.NIGHT
	if night:
		carrier.night = true
	elif carrier.night:
		carrier.end_night()
		if carrier.exposed_at_dawn and is_player_carrier():
			_announce("L'aube vous a surpris en Rongeur !")
		elif carrier.exposed_at_dawn:
			_announce("L'aube a surpris %s en Rongeur !" % carrier.character.display_name)
	for c in _characters():
		var brain := c.get_node_or_null("BotBrain") as BotBrain
		if brain:
			brain.set_night(night)
		var role := c.get_node_or_null("Role") as Role
		if role:
			role.set_night(night)
	if night and is_player_carrier():
		_announce("La nuit tombe. Cachez-vous pour muer (F).")


func is_player_carrier() -> bool:
	return carrier != null and carrier.character == player


func dump_state() -> Dictionary:
	var all := _characters()
	var alive := all.filter(func(c: Character) -> bool: return c.alive)
	var humans := all.filter(func(c: Character) -> bool: return c.has_node("PlayerInput"))
	var roles := {}
	for c in all:
		var role := c.get_node_or_null("Role") as Role
		if role:
			roles[String(c.name)] = role.role_name()
	var others_moved := 0.0
	for c: Character in humans:
		if c == player:
			continue
		var start: Vector3 = _spawn_points.get(c.name, c.position)
		others_moved = maxf(
			others_moved, Vector2(c.position.x - start.x, c.position.z - start.z).length()
		)
	return {
		"carrier": String(carrier.character.name) if carrier else "",
		"alive_count": alive.size(),
		"humans": humans.size(),
		"characters": all.size(),
		"others_moved": snappedf(others_moved, 0.01),
		"roles": roles,
		"traces": get_tree().get_nodes_in_group(Carrier.TRACE_GROUP).size(),
		"traces_visible": Carrier.traces_visible,
		"local_motion": player.get_node("PlayerInput").motion_stats() if player else {},
	}


func _add_player(peer: int) -> void:
	if _player_slots.size() >= Network.SETTINGS.max_players:
		push_warning("match: full, refusing peer %d" % peer)
		multiplayer.multiplayer_peer.disconnect_peer(peer)
		return
	var slot := _free_slot()
	_player_slots[peer] = slot
	var side := 1 if slot % 2 else -1
	var pos := PLAYER_SPAWN + Vector3.RIGHT * side * ceili(slot / 2.0) * PLAYER_SPACING
	(
		spawner
		. spawn(
			{
				"bot": false,
				"name": "Player" if peer == HOST_PEER else "Player%d" % peer,
				"peer": peer,
				"label": "Joueur %d" % (slot + 1),
				"color": PALETTE[slot % PALETTE.size()],
				"position": pos,
			}
		)
	)


func _remove_player(peer: int) -> void:
	_player_slots.erase(peer)
	var node := characters.get_node_or_null("Player%d" % peer) as Character
	if node == null:
		return
	if carrier:
		carrier.witnesses.erase(node)
		if carrier.character == node:
			var others := _characters().filter(func(c: Character) -> bool: return c != node)
			_assign_carrier(others[rng.randi() % others.size()])
	roster.eliminate(node.name, &"left")
	node.queue_free()


func _add_bot(i: int) -> void:
	var angle := TAU * (i + 1) / (bot_count + 1)
	var bot := (
		spawner
		. spawn(
			{
				"bot": true,
				"name": "Bot%d" % (i + 1),
				"peer": HOST_PEER,
				"label": BOT_NAMES[i % BOT_NAMES.size()],
				"color": PALETTE[(i + 1) % PALETTE.size()],
				"position": Vector3(sin(angle), 0, cos(angle)) * SPAWN_RADIUS + Vector3.UP,
			}
		)
	)
	var brain := bot.get_node("BotBrain") as BotBrain
	brain.rng.seed = rng.randi()
	brain.waypoints = district.WAYPOINTS
	brain.night_waypoints = NIGHT_GATHER_POINTS


func _spawn_character(data: Dictionary) -> Node:
	var scene := BOT_SCENE if data["bot"] else PLAYER_SCENE
	var character := scene.instantiate() as Character
	character.name = data["name"]
	character.position = data["position"]
	character.display_name = data["label"]
	character.color = data["color"]
	if not data["bot"]:
		character.get_node("PlayerInput").set_multiplayer_authority(data["peer"])
		if data["peer"] == multiplayer.get_unique_id():
			character.display_name = LOCAL_LABEL
			player = character
			player.died.connect(_on_player_died)
	_spawn_points[character.name] = character.position
	return character


func _free_slot() -> int:
	var taken := _player_slots.values()
	var slot := 0
	while slot in taken:
		slot += 1
	return slot


func _assign_carrier(character: Character) -> void:
	_remove_role(character)
	if carrier:
		var old_brain := carrier.character.get_node_or_null("BotBrain") as BotBrain
		if old_brain:
			old_brain.carrier = null
		roster.set_team(carrier.character.name, Roster.Team.VILLAGE)
		carrier.queue_free()
		carrier.get_parent().remove_child(carrier)
	carrier = CARRIER_SCRIPT.new()
	carrier.name = "Carrier"
	character.add_child(carrier)
	var brain := character.get_node_or_null("BotBrain") as BotBrain
	if brain:
		brain.carrier = carrier
	roster.set_team(character.name, Roster.Team.MUE)
	carrier.witnessed.connect(_on_carrier_witnessed)
	carrier.killed.connect(_on_carrier_killed)
	if is_player_carrier():
		_announce("Vous portez la Mue. La nuit, cachez-vous pour muer, puis chassez.")


func _assign_role(character: Character, role_id: String) -> void:
	_remove_role(character)
	var role: Role = ROLE_SCRIPTS[role_id].new()
	role.name = "Role"
	character.add_child(role)
	role.revealed.connect(_on_role_revealed.bind(character))
	if role is Hunter:
		(role as Hunter).shot.connect(_on_hunter_shot)
	if character == player:
		_announce(ROLE_INTROS[role_id])
	Carrier.traces_visible = player_role() is Hunter
	for trace in get_tree().get_nodes_in_group(Carrier.TRACE_GROUP):
		trace.visible = Carrier.traces_visible


func _remove_role(character: Character) -> void:
	var role := character.get_node_or_null("Role")
	if role:
		character.remove_child(role)
		role.queue_free()
	Carrier.traces_visible = player_role() is Hunter


func _characters() -> Array[Character]:
	var result: Array[Character] = []
	for c in characters.get_children():
		if c is Character:
			result.append(c)
	return result


func _on_carrier_witnessed(witness: Character) -> void:
	if witness == player:
		_announce("Vous avez vu %s muer !" % carrier.character.display_name)
	elif is_player_carrier():
		_announce("%s vous a vu muer !" % witness.display_name)


func _on_carrier_killed(victim: Character) -> void:
	if is_player_carrier():
		_announce("Vous avez tué %s." % victim.display_name)


func _on_role_revealed(text: String, holder: Character) -> void:
	if holder == player:
		_announce(text)


func _on_hunter_shot(target: Character) -> void:
	_announce("Un coup de feu ! Le Rongeur est abattu : c'était %s." % target.display_name)


func _on_player_died() -> void:
	_announce("Le Rongeur vous a tué.")


func _announce(text: String) -> void:
	notice.emit.call_deferred(text)


func _on_player_eliminated(id: StringName, cause: StringName) -> void:
	var body := characters.get_node(NodePath(id)) as Character
	body.die()
	if cause == &"pyre":
		body.hide()
