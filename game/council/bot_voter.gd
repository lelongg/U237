class_name BotVoter
extends Node

@export var council: Council
@export var roster: Roster
@export var min_delay := 1.0
@export var max_delay := 6.0
@export_range(0.0, 1.0) var abstain_chance := 0.1
@export_range(0.0, 1.0) var follow_chance := 0.6
@export var rng_seed := 9

var rng := RandomNumberGenerator.new()

var _pending := {}


func _ready() -> void:
	rng.seed = rng_seed
	if multiplayer.is_server():
		council.stage_changed.connect(_on_stage_changed)
	set_process(false)


func _process(delta: float) -> void:
	for id: StringName in _pending.keys():
		_pending[id] -= delta
		if _pending[id] <= 0.0:
			_pending.erase(id)
			council.cast_vote(id, choose_target(id))
	set_process(not _pending.is_empty())


func choose_target(voter: StringName) -> StringName:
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
	var leader := _leading_target()
	if leader in suspects and rng.randf() < follow_chance:
		return leader
	return suspects[rng.randi() % suspects.size()]


func _leading_target() -> StringName:
	var counts := {}
	for target: StringName in council.ballots.values():
		if target != Council.NOBODY:
			counts[target] = counts.get(target, 0) + 1
	var leader := Council.NOBODY
	for target: StringName in counts:
		if leader == Council.NOBODY or counts[target] > counts[leader]:
			leader = target
	return leader


func _on_stage_changed(stage: Council.Stage) -> void:
	_pending.clear()
	if stage == Council.Stage.VOTE:
		for id in roster.alive_ids():
			if roster.is_bot(id):
				_pending[id] = rng.randf_range(min_delay, max_delay)
	set_process(not _pending.is_empty())
