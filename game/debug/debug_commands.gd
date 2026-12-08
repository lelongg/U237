class_name DebugCommands
extends Node

const PLAYTEST_FEATURE := "playtest"
const PHASE_NEXT := "next"
const MAX_PHASE_SKIPS := 3

@export var cycle: DayNightCycle
@export var game_match: Match
@export var upgrade_board: UpgradeBoard
@export var task_board: TaskBoard
@export var mission_board: MissionBoard
@export var rules: GameRules

var sandbox := {}


static func enabled() -> bool:
	return OS.is_debug_build() or OS.has_feature(PLAYTEST_FEATURE)


func _ready() -> void:
	add_to_group("dumpable")
	set_physics_process(false)


func _physics_process(_delta: float) -> void:
	_refill(game_match.player)


func dump_state() -> Dictionary:
	return {"sandbox": not sandbox.is_empty(), "instant": is_physics_processing()}


func start_sandbox(config: Dictionary) -> void:
	if not enabled() or not multiplayer.is_server() or game_match.player == null:
		return
	sandbox = config
	rules.suspended = true
	var spots := {}
	for c in game_match.all_characters():
		spots[c] = c.global_position
	var player := game_match.player
	game_match.force_role(String(player.name), config.get("role", Match.VILLAGER_ROLE))
	set_carrier(player, config.get("carrier", false))
	for id: String in config.get("upgrades", []):
		upgrade_board.force_upgrade(String(player.name), id)
	_go_to_phase(config.get("phase", "night"))
	cycle.frozen = true
	for c: Character in spots:
		var spot: Vector3 = spots[c]
		c.teleport(spot.x, spot.y, spot.z)
		var brain := c.get_node_or_null("BotBrain") as BotBrain
		if brain and not config.get("bots_move", false):
			brain.hold()
	_refill(player)
	set_physics_process(config.get("instant", true))


func request(command: StringName, arg: String) -> void:
	if not enabled():
		return
	if multiplayer.is_server():
		_run(game_match.player, command, arg)
	else:
		_request.rpc_id(1, command, arg)


@rpc("any_peer", "call_remote", "reliable")
func _request(command: StringName, arg: String) -> void:
	if not multiplayer.is_server() or not enabled():
		return
	var sender := multiplayer.get_remote_sender_id()
	for c in game_match.humans():
		if game_match.human_peer(c) == sender:
			_run(c, command, arg)
			return


func _run(character: Character, command: StringName, arg: String) -> void:
	match command:
		&"phase":
			_go_to_phase(arg)
		&"role":
			if character and (arg == Match.VILLAGER_ROLE or Match.ROLES.has(arg)):
				game_match.force_role(character.name, arg)
		&"carrier":
			_toggle_carrier(character)
		&"seal":
			if character:
				upgrade_board.grant_seal(character)
		&"tasks":
			_complete_tasks(character)
		&"refill":
			_refill(character)


func _go_to_phase(target: String) -> void:
	if target == PHASE_NEXT:
		cycle.skip_to_next_phase()
		return
	if target not in DayNightCycle.PHASE_NAMES.values():
		return
	for i in MAX_PHASE_SKIPS:
		if cycle.phase_name() == target:
			return
		cycle.skip_to_next_phase()


func _complete_tasks(character: Character) -> void:
	if character == null:
		return
	task_board.complete_all(String(character.name))
	var role := character.get_node_or_null("Role") as Role
	if role:
		role.charged = true
	if cycle.phase == DayNightCycle.Phase.NIGHT:
		mission_board.complete(String(character.name))


func _refill(character: Character) -> void:
	if character == null:
		return
	var role := character.get_node_or_null("Role") as Role
	if role:
		role.refill()
	var carrier := game_match.carrier_of(character)
	if carrier:
		carrier.cooldown_left = 0.0
		game_match.marks.bites_used = 0


func _toggle_carrier(character: Character) -> void:
	if character:
		set_carrier(character, game_match.carrier_of(character) == null)


func set_carrier(character: Character, value: bool) -> void:
	var current := game_match.carrier_of(character)
	if (current != null) == value:
		return
	var target := character
	if current:
		var others := game_match.living_characters().filter(
			func(c: Character) -> bool: return game_match.carrier_of(c) == null
		)
		if others.is_empty():
			return
		target = others[0]
	elif not game_match.carriers.is_empty():
		current = game_match.carriers[0]
	game_match.transfer_carrier(current, target)
	game_match.carrier_of(target).night = cycle.phase == DayNightCycle.Phase.NIGHT
	game_match.announce_roles()
