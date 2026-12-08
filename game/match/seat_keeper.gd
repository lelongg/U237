class_name SeatKeeper
extends Node

signal release_requested(character: Character)

const HOLD_SECONDS := 120.0
const HELD_OWNER := 1
const LOBBY_GROUP := &"lobby"
const AGENT_PATH_DISTANCE := 0.5
const AGENT_RADIUS := 0.4
const AGENT_HEIGHT := 1.8

var game_match: Match
var keys := {}
var held := {}
var reclaimed := 0


func _process(delta: float) -> void:
	if not multiplayer.is_server():
		return
	for seat: String in held.keys():
		held[seat] -= delta
		if held[seat] > 0.0:
			continue
		held.erase(seat)
		var character := game_match.characters.get_node_or_null(seat) as Character
		if character:
			print("seats: %s did not come back, leaving" % seat)
			_drop_stand_in(character)
			release_requested.emit(character)


func on_peer_left(peer: int) -> void:
	var character := _character_of(peer)
	if character == null:
		return
	if Network.is_online() and keys.get(character.name, "") and _lobby():
		_hold(character)
	else:
		release_requested.emit(character)


func reclaim(key: String, peer: int) -> bool:
	if key.is_empty():
		return false
	for seat: String in held.keys():
		if keys.get(seat, "") != key:
			continue
		var character := game_match.characters.get_node_or_null(seat) as Character
		held.erase(seat)
		if character == null:
			return false
		_drop_stand_in(character)
		_set_owner(character, peer)
		reclaimed += 1
		print("seats: peer %d took %s back" % [peer, seat])
		return true
	return false


func owner_override(seat: String) -> int:
	var lobby := _lobby()
	if lobby == null:
		return -1
	return int(lobby.owners.get(seat, -1))


func apply_owners(owners: Dictionary) -> void:
	for seat: String in owners:
		var character := game_match.characters.get_node_or_null(seat) as Character
		if character:
			apply_owner(character, int(owners[seat]))


func apply_owner(character: Character, peer: int) -> void:
	var input := character.get_node_or_null("PlayerInput") as PlayerInput
	if input == null or input.get_multiplayer_authority() == peer:
		return
	input.set_multiplayer_authority(peer)
	var rollback := character.get_node_or_null("RollbackSynchronizer") as RollbackSynchronizer
	if rollback:
		rollback.process_authority()
	if peer == multiplayer.get_unique_id() and not input.autopilot:
		character.display_name = Match.LOCAL_LABEL
		game_match.player = character
		input.take_control()


func state() -> Dictionary:
	return {"held": held.keys(), "held_count": held.size(), "reclaimed": reclaimed}


func _hold(character: Character) -> void:
	var input := character.get_node("PlayerInput") as PlayerInput
	input.autopilot = true
	input.direction = Vector3.ZERO
	held[character.name] = HOLD_SECONDS
	_set_owner(character, HELD_OWNER)
	var agent := NavigationAgent3D.new()
	agent.name = "NavigationAgent3D"
	agent.path_desired_distance = AGENT_PATH_DISTANCE
	agent.radius = AGENT_RADIUS
	agent.height = AGENT_HEIGHT
	character.add_child(agent)
	var brain := BotBrain.new()
	brain.name = "BotBrain"
	brain.rng.seed = hash(character.name)
	brain.waypoints = game_match.district.waypoints
	brain.night_waypoints = Match.NIGHT_GATHER_POINTS
	brain.carrier = game_match.carrier_of(character)
	character.add_child(brain)
	print("seats: holding %s for %d s" % [character.name, HOLD_SECONDS])


func _drop_stand_in(character: Character) -> void:
	for part in ["BotBrain", "NavigationAgent3D"]:
		var node := character.get_node_or_null(part)
		if node:
			character.remove_child(node)
			node.queue_free()
	var input := character.get_node_or_null("PlayerInput") as PlayerInput
	if input:
		input.autopilot = false
		input.direction = Vector3.ZERO
	character.move_direction = Vector3.ZERO


func _set_owner(character: Character, peer: int) -> void:
	apply_owner(character, peer)
	var lobby := _lobby()
	if lobby:
		lobby.hand_seat(character.name, peer)


func _character_of(peer: int) -> Character:
	for character in game_match.humans():
		if game_match.human_peer(character) == peer:
			return character
	return null


func _lobby() -> Lobby:
	return get_tree().get_first_node_in_group(LOBBY_GROUP) as Lobby
