class_name Match
extends Node

signal notice(text: String)
signal watch_shown(torches: Array[Vector2], trail: Array[Vector2])
signal mue_spread

const PLAYER_SCENE := preload("res://player/player.tscn")
const BOT_SCENE := preload("res://bot/bot.tscn")
const CARRIER_SCRIPT := preload("res://roles/carrier.gd")
const PARTY_TABLE: PartyTable = preload("res://match/party_table.tres")
const ROLE_SCRIPT := preload("res://roles/role.gd")
const ROLES := {
	"seer":
	{
		"title": "Prêcheur",
		"script": preload("res://roles/seer.gd"),
		"intro": "Une fois par nuit, approchez-vous de quelqu'un et sondez-le (R).",
	},
	"hunter":
	{
		"title": "Chasseur",
		"script": preload("res://roles/hunter.gd"),
		"intro":
		(
			"Vous voyez les traces rouges du Rongeur. Une seule fois par partie, "
			+ "abattez-le d'un tir quand il est en monstre (R)."
		),
	},
	"little_girl":
	{
		"title": "Roublard",
		"script": preload("res://roles/little_girl.gd"),
		"intro":
		(
			"La nuit, cachez-vous près d'un étal, d'un tonneau ou d'une caisse (R) : "
			+ "le Rongeur ne peut pas vous y toucher, et vous voyez à travers les murs "
			+ "les silhouettes de chaleur, le Rongeur en rouge. Au bout de 30 s, vous devez "
			+ "sortir et attendre 20 s avant de vous recacher."
		),
	},
	"apothecary":
	{
		"title": "Apothicaire",
		"script": preload("res://roles/apothecary.gd"),
		"intro":
		(
			"Une fois par partie, relevez une victime du Rongeur encore chaude, "
			+ "et une fois, empoisonnez quelqu'un la nuit (R)."
		),
	},
	"bellringer":
	{
		"title": "Sonneur",
		"script": preload("res://roles/bellringer.gd"),
		"intro":
		(
			"La nuit, en haut du beffroi, guettez (R) les torches dehors, pas les visages. "
			+ "Une fois par nuit, sonnez la cloche : le Rongeur doit redevenir humain "
			+ "et le conseil se réunit."
		),
	},
	"guard":
	{
		"title": "Garde",
		"script": preload("res://roles/guard.gd"),
		"intro":
		(
			"Une fois par nuit, approchez-vous de quelqu'un et arrêtez-le (R) : "
			+ "enchaîné 30 s, il ne peut ni bouger, ni muer, ni attaquer."
		),
	},
	"miner":
	{
		"title": "Mineur",
		"script": preload("res://roles/miner.gd"),
		"intro":
		(
			"Une fois par nuit, posez une trappe cachée (R) que vous seul voyez. "
			+ "Seul le Rongeur la déclenche : elle le retient 8 s dans un fracas de chaînes."
		),
	},
}
const GUARANTEED_ROLES := ["seer", "hunter"]
const VILLAGER_ROLE := "villager"
const HUMAN_TARGET := "@human"
const VILLAGER_TITLE := "Villageois"
const COVER_TEXT := "« %s » n'est que votre couverture : jouez-le pour ne pas être démasqué. "
const ROLE_NOTICE := "Votre rôle : %s. Touchez Rôle pour le relire."
const CARRIER_NOTICE := "Votre rôle : %s, et vous portez la Mue. Touchez Rôle pour le relire."
const CHARGE_HINT := "Votre pouvoir se charge en finissant vos tâches du jour."
const VILLAGER_POWER := "Aucun pouvoir : vos yeux et votre langue suffisent."
const BITTEN_TEXT := (
	"Le Rongeur vous a mordu ! Vous survivez, mais vous portez désormais sa marque. "
	+ "À la prochaine tombée de la nuit, la Mue prendra peut-être."
)
const BITE_TEXT := "Vous avez mordu %s. La Mue prendra peut-être à la prochaine nuit."
const BITE_CRY := "Un cri de Rongeur a retenti dans toute la ville."
const TOOK_TEXT := "La Mue a pris : vous la portez désormais. %s"
const SPARED_TEXT := "La Mue n'a pas pris : vous restez du village, mais la marque demeure."
const JOINED_TEXT := "La Mue a pris chez %s : vous la portez ensemble désormais."
const ALLIES_TEXT := "Vous la portez avec %s : épargnez-vous, gagnez ensemble."
const CARRIER_POWER := (
	"La nuit, hors de vue, muez (F) et attaquez (E), ou mordez (V) une fois par partie. "
	+ "En humain, accroupi, effacez vos empreintes de boue (G)."
)
const TEAM_TITLES := {Roster.Team.VILLAGE: "Village", Roster.Team.MUE: "Mue"}
const TEAM_GOALS := {
	Roster.Team.VILLAGE:
	"Tenez jusqu'à l'aube de la dernière nuit, ou brûlez le porteur de la Mue au conseil.",
	Roster.Team.MUE:
	"Dévorez les survivants jusqu'à être aussi nombreux qu'eux, sans être démasqué.",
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
const LOUD_TRAP_RANGE := 25.0
const TRAP_SPRUNG := "Votre trappe a pris le Rongeur %s, %s ! Il y est retenu."
const TRAP_RECAP_DELAY := 6.0
const TRAP_RECAP := "Cette nuit, votre trappe a pris le Rongeur %s, %s."
const PLAYER_SPAWN := Vector3(0, 1, 6)
const PLAYER_SPACING := 1.1
const HOST_PEER := 1
const LOCAL_LABEL := "Vous"
const BOT_NAMES := [
	"Agnès", "Bastien", "Clémence", "Dimitri", "Eudes", "Fanny", "Gaspard", "Hortense", "Isaure"
]
const NIGHT_GATHER_POINTS := [Vector3(0, 0, 5), Vector3(-19, 0, 12), Vector3(22, 0, 12)]

@export var bot_count := 5
@export var rng_seed := 237
@export var characters: Node3D
@export var district: District
@export var spawner: MultiplayerSpawner
@export var roster: Roster

var participants: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var carriers: Array[Carrier] = []
var party := PartySize.new()
var rules := MatchRules.new()
var player: Character
var marks := BiteMarks.new()
var seats := SeatKeeper.new()

var _notices := 0
var _spawn_points := {}
var _wanted_roles := {}
var _night := false
var _trap_reports := {}


func _ready() -> void:
	add_to_group("dumpable")
	rng.seed = rng_seed
	spawner.spawn_function = _spawn_character
	seats.name = "Seats"
	seats.game_match = self
	seats.release_requested.connect(_remove_character)
	add_child(seats)
	marks.name = "BiteMarks"
	marks.rng.seed = rng_seed + 1
	add_child(marks)


func begin() -> void:
	multiplayer.peer_disconnected.connect(seats.on_peer_left)
	if participants.is_empty() and Network.has_local_player():
		participants.append({"peer": HOST_PEER, "name": "Joueur 1", "slot": 0})
	for p in participants:
		_add_player(p)
	if Harness.bots >= 0:
		bot_count = Harness.bots
	for i in bot_count:
		_add_bot(i)
	var all := _characters()
	for c in all:
		roster.add_player(
			c.name, c.display_name, Roster.Team.VILLAGE, not c.has_node("PlayerInput")
		)
		c.died.connect(roster.eliminate.bind(c.name, &"attack"))
	roster.player_eliminated.connect(_on_player_eliminated)
	party = rules.apply_to_party(PARTY_TABLE.for_count(all.size()))
	marks.bites_per_game = rules.bites
	_deal_roles(all)
	var seats := all.duplicate()
	for i in mini(party.carriers, all.size() - 1):
		_add_carrier(seats.pop_at(rng.randi() % seats.size()))
	for c in _humans():
		_announce_role(c)


func force_carrier(character_name: String) -> void:
	_move_carrier(characters.get_node(character_name) as Character)
	announce_roles()


func announce_roles() -> void:
	for c in _humans():
		_announce_role(c)


func force_carrier_on_human() -> void:
	var people := _humans()
	if not people.is_empty():
		_move_carrier(people[0])
		_announce_role(people[0])


func teleport_first_human(x: float, y: float, z: float) -> void:
	var people := _humans()
	if not people.is_empty():
		people[0].teleport(x, y, z)


func set_local_yaw(value: float) -> void:
	if player:
		(player.get_node("PlayerInput") as PlayerInput).set_yaw(value)


func carrier_of(character: Character) -> Carrier:
	return character.get_node_or_null("Carrier") as Carrier if character else null


func force_role(character_name: String, role_id: String) -> void:
	var target: Character
	if character_name == HUMAN_TARGET:
		target = _humans()[0]
	else:
		target = characters.get_node(character_name) as Character
	var previous := target.get_node_or_null("Role") as Role
	var previous_id := previous.role_id if previous else VILLAGER_ROLE
	for c in _characters():
		var existing := c.get_node_or_null("Role") as Role
		if c != target and existing and existing.role_id == role_id:
			_assign_role(c, previous_id)
	_assign_role(target, role_id)
	_announce_role(target)
	if character_name == HUMAN_TARGET:
		(target.get_node("Role") as Role).charged = true


func player_role() -> Role:
	return player.get_node_or_null("Role") as Role if player else null


func set_phase(phase: DayNightCycle.Phase) -> void:
	if carriers.is_empty():
		return
	var night := phase == DayNightCycle.Phase.NIGHT
	if _night and not night and not _trap_reports.is_empty():
		_recap_traps.call_deferred(_trap_reports.duplicate())
	if night:
		_trap_reports.clear()
	_night = night
	if night:
		_spread_bites()
	for carrier in carriers:
		if night:
			carrier.night = true
		elif carrier.night:
			carrier.end_night()
			if carrier.exposed_at_dawn:
				for c in _humans():
					if c == carrier.character:
						tell(c, "L'aube vous a surpris en Rongeur !")
					else:
						tell(c, "L'aube a surpris %s en Rongeur !" % carrier.character.display_name)
	for c in _characters():
		var brain := c.get_node_or_null("BotBrain") as BotBrain
		if brain:
			brain.set_night(night)
		var role := c.get_node_or_null("Role") as Role
		if role:
			role.set_night(night)
		var peer := human_peer(c)
		if role is Miner and not night and peer and peer != multiplayer.get_unique_id():
			_clear_trap_marks.rpc_id(peer)
	if night:
		for carrier in carriers:
			tell(carrier.character, "La nuit tombe. Cachez-vous pour muer (F).")


func tell(character: Character, text: String) -> void:
	if character == null:
		return
	if character == player:
		notice.emit.call_deferred(text)
		return
	var input := character.get_node_or_null("PlayerInput")
	if input and input.get_multiplayer_authority() != multiplayer.get_unique_id():
		_show_notice.rpc_id(input.get_multiplayer_authority(), text)


func tell_everyone(text: String) -> void:
	for c in _humans():
		tell(c, text)


func human_peer(character: Character) -> int:
	var input := character.get_node_or_null("PlayerInput")
	return input.get_multiplayer_authority() if input else 0


func humans() -> Array[Character]:
	return _humans()


func all_characters() -> Array[Character]:
	return _characters()


func living_characters() -> Array[Character]:
	return _characters().filter(func(c: Character) -> bool: return c.alive)


func is_player_carrier() -> bool:
	return carrier_of(player) != null


func role_card(character: Character) -> Dictionary:
	var role := character.get_node_or_null("Role") as Role
	if role == null:
		return {}
	var team := Roster.Team.VILLAGE
	var power: String = power_text(role.role_id)
	if carrier_of(character):
		team = Roster.Team.MUE
		power = COVER_TEXT % role.title + CARRIER_POWER
		var allies := _allies_of(character)
		if not allies.is_empty():
			power += " " + ALLIES_TEXT % allies
	return {
		"title": role.title,
		"team": TEAM_TITLES[team],
		"mue": team == Roster.Team.MUE,
		"power": power,
		"goal": TEAM_GOALS[team],
	}


static func power_text(role_id: String) -> String:
	if ROLES.has(role_id):
		return ROLES[role_id]["intro"] + " " + CHARGE_HINT
	return VILLAGER_POWER


func dump_state() -> Dictionary:
	var all := _characters()
	var alive := all.filter(func(c: Character) -> bool: return c.alive)
	var humans := all.filter(func(c: Character) -> bool: return c.has_node("PlayerInput"))
	var roles := {}
	var role_ids := {}
	for c in all:
		var role := c.get_node_or_null("Role") as Role
		if role:
			roles[String(c.name)] = role.role_name()
			role_ids[role.role_id] = role_ids.get(role.role_id, 0) + 1
	var others_moved := 0.0
	for c: Character in humans:
		if c == player:
			continue
		var start: Vector3 = _spawn_points.get(c.name, c.position)
		others_moved = maxf(
			others_moved, Vector2(c.position.x - start.x, c.position.z - start.z).length()
		)
	var carrier: Carrier = carriers[0] if not carriers.is_empty() else null
	var placed := player != null and player.is_inside_tree()
	return {
		"carrier": String(carrier.character.name) if carrier else "",
		"carriers": carriers.map(func(c: Carrier) -> String: return String(c.character.name)),
		"carrier_count": carriers.size(),
		"trap_reports": _trap_reports.size(),
		"party":
		{
			"min_characters": party.min_characters,
			"day_seconds": party.day_seconds,
			"night_seconds": party.night_seconds,
			"day_count": party.day_count,
			"attack_cooldown": party.attack_cooldown,
		},
		"rules": rules.to_dict(),
		"alive_count": alive.size(),
		"humans": humans.size(),
		"characters": all.size(),
		"others_moved": snappedf(others_moved, 0.01),
		"roles": roles,
		"roles_dealt": roles.size(),
		"role_ids": role_ids,
		"carrier_has_role":
		(
			not carriers.is_empty()
			and carriers.all(func(c: Carrier) -> bool: return c.character.has_node("Role"))
		),
		"carrier_state": Carrier.STATE_NAMES[carrier.state] if carrier else "",
		"notices": _notices,
		"local":
		{
			"role": player.role_title if player else "",
			"has_role": player != null and not player.role_title.is_empty(),
			"form": "monster" if player and player.form == Character.Form.MONSTER else "human",
			"alive": player != null and player.alive,
			"ghost": player != null and player.ghost != null,
			"position": Character.vec_to_array(player.global_position) if placed else [],
			"ladder": placed and Ladder.around(player) != null,
			"riding": placed and player.riding(),
			"animation": player.human_visual.current_animation() if player else "",
			"chained": player.chain_name() if player else "",
		},
		"traces": get_tree().get_nodes_in_group(Carrier.TRACE_GROUP).size(),
		"traps": _trap_counts(),
		"traces_visible": Carrier.traces_visible,
		"trace_range": Carrier.trace_view_range,
		"local_motion": player.get_node("PlayerInput").motion_stats() if player else {},
		"local_input": player.get_node("PlayerInput").input_state() if player else {},
		"local_camera": player.get_node("PlayerInput").camera_state() if player else {},
		"local_name": String(player.name) if player else "",
		"seats": seats.state(),
	}


func _add_player(participant: Dictionary) -> void:
	var peer: int = participant["peer"]
	var slot: int = participant["slot"]
	var side := 1 if slot % 2 else -1
	var node_name := "Player" if peer == HOST_PEER else "Player%d" % peer
	_wanted_roles[node_name] = participant.get("role", "")
	seats.keys[node_name] = participant.get("key", "")
	(
		spawner
		. spawn(
			{
				"bot": false,
				"name": node_name,
				"peer": peer,
				"label": participant["name"],
				"color": PALETTE[slot % PALETTE.size()],
				"position":
				PLAYER_SPAWN + Vector3.RIGHT * side * ceili(slot / 2.0) * PLAYER_SPACING,
			}
		)
	)


func _remove_character(node: Character) -> void:
	for carrier in carriers:
		carrier.witnesses.erase(node)
	var leaving := carrier_of(node)
	if leaving:
		var others := _characters().filter(
			func(c: Character) -> bool: return c != node and c.alive and carrier_of(c) == null
		)
		_remove_carrier(leaving)
		if not others.is_empty():
			var heir: Character = others[rng.randi() % others.size()]
			_add_carrier(heir)
			_announce_role(heir)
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
	brain.waypoints = district.waypoints
	brain.night_waypoints = NIGHT_GATHER_POINTS


func _spawn_character(data: Dictionary) -> Node:
	var scene := BOT_SCENE if data["bot"] else PLAYER_SCENE
	var character := scene.instantiate() as Character
	character.name = data["name"]
	character.position = data["position"]
	character.display_name = data["label"]
	character.color = data["color"]
	if not data["bot"]:
		var owner_peer: int = data["peer"]
		var moved := seats.owner_override(data["name"])
		if moved >= 0:
			owner_peer = moved
		character.get_node("PlayerInput").set_multiplayer_authority(owner_peer)
		var held_here := moved >= 0 and multiplayer.is_server()
		if owner_peer == multiplayer.get_unique_id() and not held_here:
			character.display_name = LOCAL_LABEL
			player = character
	_spawn_points[character.name] = character.position
	return character


func transfer_carrier(from: Carrier, to: Character) -> void:
	if carrier_of(to):
		return
	if from:
		marks.unmark(from.character.name)
		_remove_carrier(from)
	_add_carrier(to)
	carrier_of(to).night = from != null and from.night


func _move_carrier(character: Character) -> void:
	transfer_carrier(carriers[0] if not carriers.is_empty() else null, character)


func _add_carrier(character: Character) -> void:
	var carrier: Carrier = CARRIER_SCRIPT.new()
	carrier.name = "Carrier"
	carrier.attack_cooldown = party.attack_cooldown
	character.add_child(carrier)
	carriers.append(carrier)
	var brain := character.get_node_or_null("BotBrain") as BotBrain
	if brain:
		brain.carrier = carrier
	roster.set_team(character.name, Roster.Team.MUE)
	carrier.witnessed.connect(_on_carrier_witnessed.bind(carrier))
	carrier.killed.connect(_on_carrier_killed.bind(carrier))
	carrier.trace_dropped.connect(_on_trace_dropped.bind(carrier))
	carrier.bit.connect(_on_carrier_bit.bind(carrier))
	marks.mark(character.name)


func _remove_carrier(carrier: Carrier) -> void:
	var brain := carrier.character.get_node_or_null("BotBrain") as BotBrain
	if brain:
		brain.carrier = null
	roster.set_team(carrier.character.name, Roster.Team.VILLAGE)
	carriers.erase(carrier)
	carrier.get_parent().remove_child(carrier)
	carrier.queue_free()


func _deal_roles(all: Array[Character]) -> void:
	var chosen := {}
	var taken: Array[String] = []
	for c in all:
		var wanted: String = _wanted_roles.get(c.name, "") if rules.role_choice else ""
		var allowed := ROLES.has(wanted) and rules.allows_role(wanted)
		if wanted == VILLAGER_ROLE or (allowed and wanted not in taken):
			chosen[c] = wanted
			if wanted != VILLAGER_ROLE:
				taken.append(wanted)
	var extra: Array = ROLES.keys().filter(
		func(id: String) -> bool:
			return id not in GUARANTEED_ROLES and id not in taken and rules.allows_role(id)
	)
	for i in range(extra.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap: String = extra[i]
		extra[i] = extra[j]
		extra[j] = swap
	var guaranteed: Array = GUARANTEED_ROLES.filter(
		func(id: String) -> bool: return id not in taken and rules.allows_role(id)
	)
	var deck: Array = (guaranteed + extra).slice(0, maxi(party.special_roles - taken.size(), 0))
	for c: Character in chosen:
		_assign_role(c, chosen[c])
	var seats := all.filter(func(c: Character) -> bool: return not chosen.has(c))
	for role_id: String in deck:
		if seats.is_empty():
			break
		_assign_role(seats.pop_at(rng.randi() % seats.size()), role_id)
	for c: Character in seats:
		_assign_role(c, VILLAGER_ROLE)


func _announce_role(character: Character) -> void:
	if character == null or not character.has_node("PlayerInput"):
		return
	var role := character.get_node_or_null("Role") as Role
	var title := role.title if role else VILLAGER_TITLE
	var text := ROLE_NOTICE % title
	if carrier_of(character):
		text = CARRIER_NOTICE % title
		var allies := _allies_of(character)
		if not allies.is_empty():
			text += " " + ALLIES_TEXT % allies
	tell(character, text)


func _allies_of(character: Character) -> String:
	var allies := carriers.filter(func(c: Carrier) -> bool: return c.character != character)
	var names := allies.map(func(c: Carrier) -> String: return c.character.display_name)
	return ", ".join(names)


func _assign_role(character: Character, role_id: String) -> void:
	_remove_role(character)
	var info: Dictionary = ROLES.get(role_id, {"title": VILLAGER_TITLE})
	var role: Role = info.get("script", ROLE_SCRIPT).new()
	role.name = "Role"
	role.role_id = role_id
	role.title = info["title"]
	character.add_child(role)
	role.set_night(_night)
	character.role_title = role.title
	if roster.has_player(character.name):
		roster.set_role(character.name, role.title)
	role.revealed.connect(_on_role_revealed.bind(character))
	if role is Hunter:
		(role as Hunter).shot.connect(_on_hunter_shot.bind(character))
	if role is Guard:
		(role as Guard).arrested.connect(_on_arrested.bind(character))
	if role is Miner:
		(role as Miner).trap_set.connect(_on_trap_set.bind(character))
		(role as Miner).trap_sprung.connect(_on_trap_sprung.bind(character))
	if role is Bellringer:
		(role as Bellringer).watched.connect(_on_watched.bind(character))
	if role is Apothecary:
		(role as Apothecary).healed.connect(_on_healed.bind(character))
		(role as Apothecary).poisoned.connect(_on_poisoned.bind(character))
		(role as Apothecary).cured.connect(_on_cured.bind(character))
	Carrier.traces_visible = player_role() is Hunter
	for trace in get_tree().get_nodes_in_group(Carrier.TRACE_GROUP):
		trace.visible = Carrier.traces_visible


func _remove_role(character: Character) -> void:
	var role := character.get_node_or_null("Role")
	if role:
		character.remove_child(role)
		role.queue_free()
	Carrier.traces_visible = player_role() is Hunter


func _trap_counts() -> Dictionary:
	var counts := {"all": 0, "shown": 0, "sprung": 0}
	for node in get_tree().get_nodes_in_group(MinerTrap.GROUP):
		var trap := node as MinerTrap
		counts["all"] += 1
		counts["shown"] += int(trap.is_visible_in_tree())
		counts["sprung"] += int(trap.is_sprung)
	return counts


func _humans() -> Array[Character]:
	return _characters().filter(func(c: Character) -> bool: return c.has_node("PlayerInput"))


func _characters() -> Array[Character]:
	var result: Array[Character] = []
	for c in characters.get_children():
		if c is Character:
			result.append(c)
	return result


func _on_carrier_witnessed(witness: Character, carrier: Carrier) -> void:
	tell(witness, "Vous avez vu %s muer !" % carrier.character.display_name)
	tell(carrier.character, "%s vous a vu muer !" % witness.display_name)


func _on_carrier_killed(victim: Character, carrier: Carrier) -> void:
	Sfx.broadcast_at(&"attack", victim.global_position)
	tell(carrier.character, "Vous avez tué %s." % victim.display_name)
	tell(victim, "Le Rongeur vous a tué.")


func _on_carrier_bit(victim: Character, carrier: Carrier) -> void:
	marks.record_bite(victim.name)
	Sfx.broadcast(&"scream")
	tell(carrier.character, BITE_TEXT % victim.display_name)
	for c in _humans():
		if c != carrier.character:
			tell(c, BITTEN_TEXT if c == victim else BITE_CRY)


func _spread_bites() -> void:
	var results := marks.resolve_nightfall()
	for id: StringName in results:
		var victim := characters.get_node_or_null(NodePath(id)) as Character
		if victim == null or not victim.alive or carrier_of(victim):
			continue
		if not results[id]:
			tell(victim, SPARED_TEXT)
			continue
		var allies := carriers.map(func(c: Carrier) -> String: return c.character.display_name)
		for carrier in carriers:
			tell(carrier.character, JOINED_TEXT % victim.display_name)
		_add_carrier(victim)
		var with_text := ALLIES_TEXT % ", ".join(allies) if not allies.is_empty() else ""
		tell(victim, TOOK_TEXT % with_text)
		mue_spread.emit()


func _on_arrested(target: Character, guard: Character) -> void:
	ActionFeedback.send(get_tree(), &"arrest", guard, target)
	var seconds := int((guard.get_node("Role") as Guard).arrest_duration(target))
	if target.form == Character.Form.MONSTER:
		tell(guard, "Vous avez enchaîné le Rongeur pour %d s !" % seconds)
	else:
		tell(guard, "Vous avez arrêté %s pour %d s." % [target.display_name, seconds])
	tell(target, "Le Garde vous a enchaîné : %d s sans bouger." % seconds)


func _recap_traps(reports: Dictionary) -> void:
	await get_tree().create_timer(TRAP_RECAP_DELAY, false).timeout
	for miner: Character in reports:
		if is_instance_valid(miner) and miner.alive:
			tell(miner, reports[miner])


func _on_trap_set(trap: MinerTrap, miner: Character) -> void:
	ActionFeedback.send(get_tree(), &"trap_set", miner)
	tell(miner, "Trappe posée. Vous seul la voyez.")
	var peer := human_peer(miner)
	if peer and peer != multiplayer.get_unique_id():
		_show_trap.rpc_id(peer, trap.global_position, miner.has_upgrade(&"miner_two_traps"))


func _on_trap_sprung(trap: MinerTrap, prey: Character, miner: Character) -> void:
	ActionFeedback.send(get_tree(), &"trap_sprung", null, prey)
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	var spot := board.describe_spot(trap.global_position) if board else PackedStringArray(["", ""])
	tell(miner, TRAP_SPRUNG % [spot[0], spot[1]])
	_trap_reports[miner] = TRAP_RECAP % [spot[0], spot[1]]
	tell(prey, "Une trappe ! Vous voilà pris pour %d s." % int(trap.hold_seconds))
	var prey_carrier := prey.get_node_or_null("Carrier") as Carrier
	if prey_carrier and miner.has_upgrade(&"miner_mark_trap"):
		prey_carrier.mark_mud()
	if miner.has_upgrade(&"miner_loud_trap"):
		for c in living_characters():
			var near := c.global_position.distance_to(trap.global_position) <= LOUD_TRAP_RANGE
			if c != miner and c != prey and near:
				tell(c, "Une clochette tinte tout près : une trappe a pris quelque chose.")
	var peer := human_peer(miner)
	if peer and peer != multiplayer.get_unique_id():
		_spring_trap.rpc_id(peer)


@rpc("authority", "call_remote", "reliable")
func _show_trap(at: Vector3, keep: bool) -> void:
	if not keep:
		_clear_trap_marks()
	var mark := MinerTrap.new()
	mark.name = "MinerTrapMark"
	mark.server_side = false
	characters.add_child(mark)
	mark.global_position = at


@rpc("authority", "call_remote", "reliable")
func _spring_trap() -> void:
	for node in get_tree().get_nodes_in_group(MinerTrap.GROUP):
		(node as MinerTrap).show_sprung()


@rpc("authority", "call_remote", "reliable")
func _clear_trap_marks() -> void:
	for node in get_tree().get_nodes_in_group(MinerTrap.GROUP):
		node.queue_free()


func _on_trace_dropped(at: Vector3, angle: float, carrier: Carrier) -> void:
	for c in _humans():
		var peer := human_peer(c)
		if c.get_node_or_null("Role") is Hunter and peer != multiplayer.get_unique_id():
			_show_trace.rpc_id(
				peer,
				at,
				angle,
				carrier.trace_seconds(),
				carrier.trace_glow(),
				carrier.fresh_trace_seconds
			)


@rpc("authority", "call_remote", "unreliable_ordered")
func _show_trace(
	at: Vector3, angle: float, lifetime: float, glow: float, glow_seconds: float
) -> void:
	Carrier.make_trace(characters, at, angle, lifetime, glow, glow_seconds)


func _on_role_revealed(text: String, holder: Character) -> void:
	tell(holder, text)


func _on_healed(target: Character, apothecary: Character) -> void:
	ActionFeedback.send(get_tree(), &"heal", apothecary, target)
	roster.restore(target.name)
	tell(target, "L'Apothicaire vous a ramené à la vie.")


func _on_cured(target: Character, apothecary: Character) -> void:
	ActionFeedback.send(get_tree(), &"cure", apothecary, target)
	tell(target, "L'Apothicaire a soigné votre morsure : la Mue ne prendra pas.")


func _on_poisoned(target: Character, _apothecary: Character) -> void:
	ActionFeedback.send(get_tree(), &"poisoned", null, target)
	tell(target, "Vous avez été empoisonné.")


func _on_watched(torches: Array[Vector2], trail: Array[Vector2], holder: Character) -> void:
	ActionFeedback.send(get_tree(), &"watch", holder)
	if holder == player:
		watch_shown.emit(torches, trail)
		return
	var peer := human_peer(holder)
	if peer != 0 and peer != multiplayer.get_unique_id():
		_show_watch.rpc_id(peer, torches, trail)


@rpc("authority", "call_remote", "reliable")
func _show_watch(torches: Array, trail: Array) -> void:
	var points: Array[Vector2] = []
	points.assign(torches)
	var past: Array[Vector2] = []
	past.assign(trail)
	watch_shown.emit(points, past)


func _on_hunter_shot(target: Character, hunter: Character) -> void:
	ActionFeedback.send(get_tree(), &"shot", hunter, target)
	Sfx.broadcast_at(&"shot", hunter.global_position)
	tell_everyone("Un coup de feu ! Le Rongeur est abattu : c'était %s." % target.display_name)


@rpc("authority", "call_remote", "reliable")
func _show_notice(text: String) -> void:
	_notices += 1
	notice.emit(text)


func _on_player_eliminated(id: StringName, cause: StringName) -> void:
	var body := characters.get_node(NodePath(id)) as Character
	body.die(cause)
	if cause == &"pyre":
		body.visual.hide()
