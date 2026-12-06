class_name Match
extends Node

signal notice(text: String)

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
const BOT_NAMES := [
	"Agnès", "Bastien", "Clémence", "Dimitri", "Eudes", "Fanny", "Gaspard", "Hortense", "Isaure"
]
const NIGHT_GATHER_POINTS := [Vector3(0, 0, 5), Vector3(-10, 0, 10), Vector3(10, 0, -10)]

@export var bot_count := 5
@export var rng_seed := 237
@export var characters: Node3D
@export var district: District
@export var roster: Roster

var rng := RandomNumberGenerator.new()
var carrier: Carrier
var player: Character


func _ready() -> void:
	add_to_group("dumpable")
	rng.seed = rng_seed
	player = characters.get_node("Player") as Character
	player.set_color(PALETTE[0])
	player.display_name = "Vous"
	player.died.connect(_on_player_died)
	for i in bot_count:
		var bot := BOT_SCENE.instantiate() as Character
		bot.name = "Bot%d" % (i + 1)
		var angle := TAU * (i + 1) / (bot_count + 1)
		bot.position = Vector3(sin(angle), 0, cos(angle)) * SPAWN_RADIUS + Vector3.UP
		characters.add_child(bot)
		bot.set_color(PALETTE[(i + 1) % PALETTE.size()])
		bot.display_name = BOT_NAMES[i % BOT_NAMES.size()]
		var brain := bot.get_node("BotBrain") as BotBrain
		brain.rng.seed = rng.randi()
		brain.waypoints = district.WAYPOINTS
		brain.night_waypoints = NIGHT_GATHER_POINTS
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
	return player.get_node_or_null("Role") as Role


func set_phase(phase: DayNightCycle.Phase) -> void:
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
	var alive := _characters().filter(func(c: Character) -> bool: return c.alive)
	var roles := {}
	for c in _characters():
		var role := c.get_node_or_null("Role") as Role
		if role:
			roles[String(c.name)] = role.role_name()
	return {
		"carrier": String(carrier.character.name),
		"alive_count": alive.size(),
		"roles": roles,
		"traces": get_tree().get_nodes_in_group(Carrier.TRACE_GROUP).size(),
		"traces_visible": Carrier.traces_visible,
	}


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
