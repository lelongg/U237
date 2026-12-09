class_name DuoTable
extends Node

signal scored(character: Character, station_id: String, value: int)

const GROUP := &"duo_tables"
const PREFIX := "Duo_"

@export var view_interval := 0.05

var station_id := ""
var game_id := ""
var game: DuoGame
var seats: Array = [null, null]
var local_view := {}
var assist: Array[bool] = [false, false]

var _joined: Array[Character] = []
var _send_clock := 0.0
var _credited := 0
var _day_seed := 0
var _reach: Callable


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")


func setup(id: String, reach: Callable) -> void:
	station_id = id
	_reach = reach
	name = PREFIX + id


static func of(tree: SceneTree, id: String) -> DuoTable:
	for table: DuoTable in tree.get_nodes_in_group(GROUP):
		if table.station_id == id:
			return table
	return null


func request(action: String, value: Variant = null) -> void:
	if not is_inside_tree() or multiplayer == null:
		return
	if multiplayer.is_server():
		_handle(_local_character(), action, value)
	else:
		_request.rpc_id(1, action, value)


func serve(delta: float, wanted: String, seed_value: int, crew: Array) -> void:
	if wanted != game_id or game == null:
		_new_game(wanted, seed_value)
	if game == null:
		_joined.clear()
		seats = [null, null]
		local_view = {}
		return
	_refresh_seats(crew)
	var full := seats.all(func(c: Variant) -> bool: return c != null)
	if full:
		for seat in seats.size():
			if _is_bot(seats[seat]) or assist[seat]:
				game.bot(seat, delta)
		game.tick(delta)
		if game.score > _credited:
			_credited = game.score
			for character: Character in seats:
				scored.emit(character, station_id, game.score)
		if game.score == 0:
			_credited = 0
	elif seats.all(func(c: Variant) -> bool: return c == null):
		if game.round_index > 0 or game.score > 0:
			_new_game(game_id, _day_seed)
	_send_clock -= delta
	if _send_clock <= 0.0:
		_send_clock = view_interval
		_send_views(full)


func autoplay(value: bool) -> void:
	assist.assign([value, value])


func joined(character: Character) -> bool:
	return character in _joined


func joined_characters() -> Array[Character]:
	var result: Array[Character] = []
	result.assign(_joined.filter(func(c: Variant) -> bool: return is_instance_valid(c)))
	return result


func seat_of(character: Character) -> int:
	return seats.find(character)


func dump_state() -> Dictionary:
	return {
		"station": station_id,
		"game_id": game_id,
		"seats": seats.map(func(c: Variant) -> String: return c.name if c else ""),
		"joined": _joined.map(func(c: Character) -> String: return c.name),
		"humans":
		seats.filter(func(c: Variant) -> bool: return c != null and not _is_bot(c)).size(),
		"game": game.dump() if game else {},
		"local": local_view.get("role", ""),
	}


func _new_game(id: String, seed_value: int) -> void:
	game_id = id
	_day_seed = seed_value
	_credited = 0
	game = DuoCatalog.create_game(id)
	if game:
		game.start(seed_value + station_id.hash())


func _refresh_seats(crew: Array) -> void:
	_joined.assign(
		_joined.filter(
			func(c: Variant) -> bool: return is_instance_valid(c) and _reach.call(c, station_id)
		)
	)
	var candidates: Array = _joined.duplicate()
	if candidates:
		candidates.append_array(crew.filter(func(c: Character) -> bool: return _is_bot(c)))
	for seat in seats.size():
		if seats[seat] != null and seats[seat] not in candidates:
			seats[seat] = null
	var waiting: Array = candidates.filter(func(c: Character) -> bool: return c not in seats)
	for seat in seats.size():
		if seats[seat] == null and waiting:
			seats[seat] = waiting.pop_front()
	var humans: Array = waiting.filter(func(c: Character) -> bool: return not _is_bot(c))
	for seat in seats.size():
		if humans and _is_bot(seats[seat]):
			seats[seat] = humans.pop_front()


func _is_bot(character: Variant) -> bool:
	if character == null or not is_instance_valid(character):
		return false
	var input := (character as Node).get_node_or_null("PlayerInput") as PlayerInput
	return input == null or input.autopilot


func _send_views(full: bool) -> void:
	for character: Character in _joined:
		var seat := seats.find(character)
		var state := game.view(seat) if full and seat >= 0 else {"waiting": true}
		state["station"] = station_id
		state["game_id"] = game_id
		var peer := _peer_of(character)
		if peer == multiplayer.get_unique_id():
			local_view = state
		elif peer > 0:
			_receive_view.rpc_id(peer, state)
	if not _joined.any(
		func(c: Character) -> bool: return _peer_of(c) == multiplayer.get_unique_id()
	):
		local_view = {}


func _peer_of(character: Character) -> int:
	var input := character.get_node_or_null("PlayerInput") as PlayerInput
	return input.get_multiplayer_authority() if input else 0


func _local_character() -> Character:
	for character: Character in get_tree().get_nodes_in_group(Character.GROUP):
		if _peer_of(character) == multiplayer.get_unique_id():
			return character
	return null


func _character_of_peer(peer: int) -> Character:
	for character: Character in get_tree().get_nodes_in_group(Character.GROUP):
		if _peer_of(character) == peer:
			return character
	return null


func _handle(character: Character, action: String, value: Variant) -> void:
	if character == null:
		return
	match action:
		"join":
			if character not in _joined:
				_joined.append(character)
		"leave":
			_joined.erase(character)
			var seat := seats.find(character)
			if seat >= 0:
				seats[seat] = null
		_:
			var seat := seats.find(character)
			if seat >= 0 and game and seats.all(func(c: Variant) -> bool: return c != null):
				game.input(seat, action, value)


@rpc("any_peer", "call_remote", "reliable")
func _request(action: String, value: Variant) -> void:
	if multiplayer.is_server():
		_handle(_character_of_peer(multiplayer.get_remote_sender_id()), action, value)


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_view(state: Dictionary) -> void:
	local_view = state
