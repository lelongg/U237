class_name Council
extends Node

signal stage_changed(stage: Stage)
signal ballot_cast(voter: StringName)
signal verdict_reached(condemned: StringName, tally: Dictionary)
signal finished

enum Stage { IDLE, GATHERING, DEBATE, VOTE, VERDICT }

const STAGE_NAMES := {
	Stage.IDLE: "idle",
	Stage.GATHERING: "gathering",
	Stage.DEBATE: "debate",
	Stage.VOTE: "vote",
	Stage.VERDICT: "verdict",
}
const NOBODY := &""
const PYRE_SCENE := preload("res://council/pyre.tscn")

@export var settings: CouncilSettings
@export var roster: Roster
@export var characters: Node3D
@export var seat_center := Vector3(0, 0, 7)
@export var seat_radius := 3.0
@export var pyre_offset := Vector3(0, 0, -3.8)
@export_range(0.0, 180.0) var pyre_gap_degrees := 100.0

var stage := Stage.IDLE
var time_left := 0.0
var ballots := {}
var tally := {}
var condemned := NOBODY

var _pyre: Node3D


func _ready() -> void:
	add_to_group("dumpable")
	set_process(false)


func _process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		skip_stage()


func start() -> void:
	ballots.clear()
	tally.clear()
	condemned = NOBODY
	_seat_characters()
	_enter(Stage.GATHERING)


func abort() -> void:
	if stage == Stage.IDLE:
		return
	_release_characters()
	_enter(Stage.IDLE)


func is_running() -> bool:
	return stage != Stage.IDLE


func skip_stage() -> void:
	match stage:
		Stage.GATHERING:
			_enter(Stage.DEBATE)
		Stage.DEBATE:
			_enter(Stage.VOTE)
		Stage.VOTE:
			_resolve()
		Stage.VERDICT:
			_release_characters()
			_enter(Stage.IDLE)
			if condemned != NOBODY:
				roster.eliminate(condemned, &"pyre")
			finished.emit()


func can_vote(voter: StringName) -> bool:
	return stage == Stage.VOTE and roster.is_alive(voter) and not ballots.has(voter)


func cast_vote(voter: StringName, target: StringName) -> bool:
	if not can_vote(voter) or target == voter or (target != NOBODY and not roster.is_alive(target)):
		return false
	ballots[voter] = target
	ballot_cast.emit(voter)
	if ballots.size() >= roster.alive_ids().size():
		_resolve()
	return true


func stage_name() -> String:
	return STAGE_NAMES[stage]


func dump_state() -> Dictionary:
	return {
		"stage": stage_name(),
		"time_left": snappedf(time_left, 0.1),
		"ballots": ballots.size(),
		"votes": ballots.duplicate(),
		"tally": tally.duplicate(),
		"condemned": String(condemned),
	}


func _enter(next: Stage) -> void:
	stage = next
	time_left = _duration(next)
	set_process(next != Stage.IDLE)
	stage_changed.emit(next)


func _resolve() -> void:
	tally.clear()
	for target in ballots.values():
		tally[target] = tally.get(target, 0) + 1
	var best := 0
	var leaders: Array[StringName] = []
	for target: StringName in tally:
		if tally[target] > best:
			best = tally[target]
			leaders = [target]
		elif tally[target] == best:
			leaders.append(target)
	condemned = leaders[0] if leaders.size() == 1 else NOBODY
	if condemned != NOBODY:
		_raise_pyre(condemned)
	_enter(Stage.VERDICT)
	verdict_reached.emit(condemned, tally.duplicate())


func _seat_characters() -> void:
	var seated := roster.alive_ids()
	var arc := TAU - deg_to_rad(pyre_gap_degrees)
	var step := arc / maxi(1, seated.size() - 1)
	for i in seated.size():
		var side := 1 if i % 2 == 1 else -1
		var angle := side * ceili(i / 2.0) * step
		if seated.size() % 2 == 0:
			angle -= step / 2
		var body := characters.get_node(NodePath(seated[i])) as Character
		body.global_position = seat_center + Vector3(sin(angle), 0, cos(angle)) * seat_radius
		body.global_position.y = 1.0
		body.velocity = Vector3.ZERO
		body.face(seat_center)
		body.frozen = true


func _release_characters() -> void:
	for body: Character in characters.get_children():
		body.frozen = false
	if _pyre:
		_pyre.queue_free()
		_pyre = null


func _raise_pyre(id: StringName) -> void:
	var body := characters.get_node(NodePath(id)) as Character
	var spot := seat_center + pyre_offset
	body.global_position = spot + Vector3.UP * 1.4
	body.face(seat_center)
	_pyre = PYRE_SCENE.instantiate()
	_pyre.position = spot
	characters.get_parent().add_child(_pyre)


func _duration(s: Stage) -> float:
	match s:
		Stage.GATHERING:
			return settings.gather_seconds
		Stage.DEBATE:
			return settings.debate_seconds
		Stage.VOTE:
			return settings.vote_seconds
		Stage.VERDICT:
			return settings.verdict_seconds
	return 0.0
