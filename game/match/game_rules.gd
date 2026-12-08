class_name GameRules
extends Node

signal game_over(winner: Roster.Team, reason: String)

@export var roster: Roster
@export var cycle: DayNightCycle

var over := false
var suspended := false
var winner := Roster.Team.VILLAGE
var reason := ""


func _ready() -> void:
	add_to_group("dumpable")
	if not multiplayer.is_server():
		return
	roster.player_eliminated.connect(_on_player_eliminated)
	cycle.phase_changed.connect(_on_phase_changed)


func dump_state() -> Dictionary:
	return {
		"over": over,
		"winner": Roster.TEAM_NAMES[winner] if over else "",
		"reason": reason,
	}


func _on_player_eliminated(_id: StringName, _cause: StringName) -> void:
	check_balance()


func check_balance() -> void:
	if not multiplayer.is_server():
		return
	if roster.count_alive(Roster.Team.MUE) == 0:
		_end(Roster.Team.VILLAGE, "Tous les porteurs de la Mue ont été brûlés.")
	elif roster.count_alive(Roster.Team.MUE) >= roster.count_alive(Roster.Team.VILLAGE):
		_end(Roster.Team.MUE, "La Mue est aussi nombreuse que les vivants.")


func _on_phase_changed(phase: DayNightCycle.Phase, day: int) -> void:
	if phase == DayNightCycle.Phase.DAY and day > cycle.settings.day_count:
		_end(Roster.Team.VILLAGE, "Les survivants ont tenu %d nuits." % cycle.settings.day_count)


func show_end(team: Roster.Team, why: String) -> void:
	_end(team, why)


func _end(team: Roster.Team, why: String) -> void:
	if over or suspended:
		return
	over = true
	winner = team
	reason = why
	game_over.emit(team, why)
