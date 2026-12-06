class_name Roster
extends Node

signal player_eliminated(id: StringName, cause: StringName)

enum Team { VILLAGE, MUE }

const TEAM_NAMES := {Team.VILLAGE: "village", Team.MUE: "mue"}

var _players := {}


func _ready() -> void:
	add_to_group("dumpable")


func add_player(id: StringName, display_name: String, team: Team, is_bot: bool) -> void:
	_players[id] = {"display_name": display_name, "team": team, "is_bot": is_bot, "alive": true}


func set_team(id: StringName, team: Team) -> void:
	_players[id]["team"] = team


func set_role(id: StringName, role_title: String) -> void:
	_players[id]["role"] = role_title


func role_of(id: StringName) -> String:
	return _players[id].get("role", "")


func eliminate(id: StringName, cause: StringName) -> void:
	if not is_alive(id):
		return
	_players[id]["alive"] = false
	player_eliminated.emit(id, cause)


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
