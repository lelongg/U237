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


static func enabled() -> bool:
	return OS.is_debug_build() or OS.has_feature(PLAYTEST_FEATURE)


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


func _toggle_carrier(character: Character) -> void:
	if character == null:
		return
	var current := game_match.carrier_of(character)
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
