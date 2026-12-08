class_name BotVoter
extends Node

@export var council: Council
@export var roster: Roster
@export var chat: CouncilChat
@export_range(0.0, 1.0) var min_debate_share := 0.3
@export_range(0.0, 1.0) var max_debate_share := 0.9
@export var min_delay := 1.0
@export var max_delay := 6.0
@export_range(0.0, 1.0) var abstain_chance := 0.1
@export_range(0.0, 1.0) var follow_chance := 0.6
@export_range(0.0, 1.0) var examine_chance := 0.35
@export var rng_seed := 9

var rng := RandomNumberGenerator.new()

var _pending := {}
var _examine := false


func _ready() -> void:
	rng.seed = rng_seed
	if multiplayer.is_server():
		council.stage_changed.connect(_on_stage_changed)
	set_process(false)


func _process(delta: float) -> void:
	for id: StringName in _pending.keys():
		if not _pending.has(id):
			continue
		_pending[id] -= delta
		if _pending[id] <= 0.0:
			_pending.erase(id)
			var target := choose_target(id)
			council.cast_vote(id, target, _examine)
	set_process(not _pending.is_empty())


func choose_target(voter: StringName) -> StringName:
	_examine = false
	if rng.randf() < abstain_chance:
		return Council.NOBODY
	var own_team := roster.team_of(voter)
	var suspects := roster.alive_ids().filter(
		func(id: StringName) -> bool:
			return (
				id != voter and not (own_team == Roster.Team.MUE and roster.team_of(id) == own_team)
			)
	)
	if suspects.is_empty():
		return Council.NOBODY
	var leader := _most_accused(suspects)
	if leader != Council.NOBODY and rng.randf() < follow_chance:
		return leader
	_examine = rng.randf() < examine_chance
	return suspects[rng.randi() % suspects.size()]


func _most_accused(suspects: Array) -> StringName:
	var leader := Council.NOBODY
	var best := 0
	for id: StringName in suspects:
		var said := CouncilChat.ACCUSE_FORMAT % roster.display_name_of(id)
		var count := (
			chat.lines.filter(func(line: Dictionary) -> bool: return line["text"] == said).size()
		)
		if count > best:
			best = count
			leader = id
	return leader


func _on_stage_changed(stage: Council.Stage) -> void:
	_pending.clear()
	if council.is_voting():
		for id in roster.alive_ids():
			if roster.is_bot(id) and not council.ballots.has(id):
				_pending[id] = _delay(stage)
	set_process(not _pending.is_empty())


func _delay(stage: Council.Stage) -> float:
	if stage == Council.Stage.DEBATE:
		return council.time_left * rng.randf_range(min_debate_share, max_debate_share)
	return rng.randf_range(min_delay, max_delay)
