class_name BotChatter
extends Node

const OPENERS := [
	"Je n'ai rien vu cette nuit.",
	"J'étais à ma tâche, demandez à qui voulez.",
	"Quelqu'un a vu quelque chose ?",
	"Je suis innocent !",
	"Il faut voter, on n'a pas le temps.",
	"Méfiez-vous de ceux qui se taisent.",
]

@export var chat: CouncilChat
@export var council: Council
@export var roster: Roster
@export var min_delay := 2.0
@export var max_delay := 20.0
@export_range(0.0, 1.0) var speak_chance := 0.7
@export_range(0.0, 1.0) var accuse_chance := 0.4
@export var rng_seed := 17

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
			if roster.is_alive(id):
				chat.send_as(id, line_for(id))
	set_process(not _pending.is_empty())


func line_for(speaker: StringName) -> String:
	if rng.randf() < accuse_chance:
		var own_team := roster.team_of(speaker)
		var suspects := roster.alive_ids().filter(
			func(id: StringName) -> bool:
				return (
					id != speaker
					and not (own_team == Roster.Team.MUE and roster.team_of(id) == own_team)
				)
		)
		if not suspects.is_empty():
			return (
				CouncilChat.ACCUSE_FORMAT
				% roster.display_name_of(suspects[rng.randi() % suspects.size()])
			)
	return OPENERS[rng.randi() % OPENERS.size()]


func _on_stage_changed(stage: Council.Stage) -> void:
	_pending.clear()
	if stage == Council.Stage.DEBATE:
		for id in roster.alive_ids():
			if roster.is_bot(id) and rng.randf() < speak_chance:
				_pending[id] = rng.randf_range(min_delay, max_delay)
	set_process(not _pending.is_empty())
