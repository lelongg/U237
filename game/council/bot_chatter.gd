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
@export_range(0.0, 1.0) var reveal_chance := 0.6
@export var min_reveal_delay := 1.5
@export var max_reveal_delay := 4.0

var rng := RandomNumberGenerator.new()

var _pending := {}
var _reveals := {}
var _reveal_rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = rng_seed
	_reveal_rng.seed = rng_seed + 1
	if multiplayer.is_server():
		council.stage_changed.connect(_on_stage_changed)
		chat.message_received.connect(_on_message_received)
	set_process(false)


func _process(delta: float) -> void:
	for id: StringName in _pending.keys():
		_pending[id] -= delta
		if _pending[id] <= 0.0:
			_pending.erase(id)
			if roster.is_alive(id):
				chat.send_as(id, line_for(id))
	for id: StringName in _reveals.keys():
		_reveals[id] -= delta
		if _reveals[id] <= 0.0:
			_reveals.erase(id)
			_reveal(id)
	set_process(not (_pending.is_empty() and _reveals.is_empty()))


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


func _on_message_received(_sender: String, text: String, dead: bool) -> void:
	if dead or not council.is_running():
		return
	for id in roster.alive_ids():
		if not roster.is_bot(id) or _reveals.has(id):
			continue
		if text != CouncilChat.ACCUSE_FORMAT % roster.display_name_of(id):
			continue
		if _reveal_rng.randf() < reveal_chance:
			_reveals[id] = _reveal_rng.randf_range(min_reveal_delay, max_reveal_delay)
			set_process(true)


func _reveal(id: StringName) -> void:
	var board := get_tree().get_first_node_in_group(MissionBoard.GROUP) as MissionBoard
	if board == null or not council.is_running() or not roster.is_alive(id):
		return
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		if node.name == id:
			board.reveal(node as Character, true)
			return


func _on_stage_changed(stage: Council.Stage) -> void:
	_pending.clear()
	if stage == Council.Stage.GATHERING or stage == Council.Stage.IDLE:
		_reveals.clear()
	if stage == Council.Stage.DEBATE:
		for id in roster.alive_ids():
			if roster.is_bot(id) and rng.randf() < speak_chance:
				_pending[id] = rng.randf_range(min_delay, max_delay)
	set_process(not (_pending.is_empty() and _reveals.is_empty()))
