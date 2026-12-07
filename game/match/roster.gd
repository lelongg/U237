class_name Roster
extends Node

signal player_eliminated(id: StringName, cause: StringName)

enum Team { VILLAGE, MUE }

const TEAM_NAMES := {Team.VILLAGE: "village", Team.MUE: "mue"}

var _players := {}


func _ready() -> void:
	add_to_group("dumpable")
	if multiplayer.is_server():
		return
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_request_snapshot.rpc_id(1)
	else:
		multiplayer.connected_to_server.connect(_request_snapshot.rpc_id.bind(1))


func add_player(id: StringName, display_name: String, team: Team, is_bot: bool) -> void:
	_players[id] = {"display_name": display_name, "team": team, "is_bot": is_bot, "alive": true}
	_broadcast()


func set_team(id: StringName, team: Team) -> void:
	_players[id]["team"] = team


func set_role(id: StringName, role_title: String) -> void:
	_players[id]["role"] = role_title
	_broadcast()


func reveal_teams(teams: Dictionary) -> void:
	for id: StringName in teams:
		if _players.has(id):
			_players[id]["team"] = teams[id]


func teams() -> Dictionary:
	var result := {}
	for id: StringName in _players:
		result[id] = _players[id]["team"]
	return result


func role_of(id: StringName) -> String:
	return _players[id].get("role", "")


func eliminate(id: StringName, cause: StringName) -> void:
	if not is_alive(id):
		return
	_players[id]["alive"] = false
	player_eliminated.emit(id, cause)
	_broadcast()


func restore(id: StringName) -> void:
	if not has_player(id) or is_alive(id):
		return
	_players[id]["alive"] = true
	_broadcast()


func has_player(id: StringName) -> bool:
	return _players.has(id)


func is_alive(id: StringName) -> bool:
	return _players.has(id) and _players[id]["alive"]


func is_bot(id: StringName) -> bool:
	return _players[id]["is_bot"]


func team_of(id: StringName) -> Team:
	return _players[id]["team"]


func display_name_of(id: StringName) -> String:
	return _players[id]["display_name"]


func ids() -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(_players.keys())
	return result


func alive_ids() -> Array[StringName]:
	return ids().filter(is_alive)


func count_alive(team: Team) -> int:
	return alive_ids().filter(func(id: StringName) -> bool: return team_of(id) == team).size()


func dump_state() -> Dictionary:
	var state := {
		"alive_village": count_alive(Team.VILLAGE),
		"alive_mue": count_alive(Team.MUE),
	}
	for id in _players:
		var p: Dictionary = _players[id]
		state[id] = {"team": TEAM_NAMES[p["team"]], "alive": p["alive"], "role": p.get("role", "")}
	return state


func _broadcast(peer := 0) -> void:
	if not multiplayer.is_server() or multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	var public := {}
	for id: StringName in _players:
		var p: Dictionary = _players[id]
		public[id] = {
			"display_name": p["display_name"], "alive": p["alive"], "role": p.get("role", "")
		}
	var targets: Array = multiplayer.get_peers() if peer == 0 else [peer]
	for target: int in targets:
		if _is_open(target):
			_apply_snapshot.rpc_id(target, public)


func _is_open(peer: int) -> bool:
	var ws := multiplayer.multiplayer_peer as WebSocketMultiplayerPeer
	if ws == null:
		return true
	if not peer in multiplayer.get_peers():
		return false
	return ws.get_peer(peer).get_ready_state() == WebSocketPeer.STATE_OPEN


@rpc("any_peer", "call_remote", "reliable")
func _request_snapshot() -> void:
	if multiplayer.is_server():
		_broadcast(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _apply_snapshot(public: Dictionary) -> void:
	for id: StringName in public:
		var team: Team = _players[id]["team"] if _players.has(id) else Team.VILLAGE
		_players[id] = public[id].duplicate()
		_players[id]["team"] = team
		_players[id]["is_bot"] = false
