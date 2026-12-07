class_name CouncilPanel
extends CanvasLayer

signal vote_requested(target: StringName)

const STAGE_TEXT := {
	Council.Stage.GATHERING: "La cloche du beffroi sonne : le conseil se réunit.",
	Council.Stage.DEBATE: "Débat : qui porte la Mue ?",
	Council.Stage.VOTE: "Votez : qui monte au bûcher ?",
}
const VOTED_TEXT := "Vous avez voté. Les autres délibèrent..."
const DEAD_TEXT := "Vous êtes mort : vous assistez au conseil."
const NOBODY_LABEL := "Personne"
const VOTED_MARK := "✓ "

@export var button_min_size := Vector2(150, 48)

var council: Council
var roster: Roster
var local_id: StringName

var _buttons := {}

@onready var root: Control = %Root
@onready var status_label: Label = %StatusLabel
@onready var button_row: HFlowContainer = %ButtonRow


func _ready() -> void:
	root.hide()


func bind(target_council: Council, target_roster: Roster, local: StringName) -> void:
	council = target_council
	roster = target_roster
	local_id = local
	council.stage_changed.connect(_on_stage_changed)
	council.ballot_cast.connect(_on_ballot_cast)
	council.verdict_reached.connect(_on_verdict_reached)


func _on_stage_changed(stage: Council.Stage) -> void:
	if stage == Council.Stage.IDLE:
		root.hide()
		return
	if stage == Council.Stage.GATHERING:
		_build_buttons()
	root.show()
	if STAGE_TEXT.has(stage):
		status_label.text = STAGE_TEXT[stage]
	if stage == Council.Stage.GATHERING and not council.summons.is_empty():
		status_label.text = council.summons
	if not roster.is_alive(local_id):
		status_label.text += "\n" + DEAD_TEXT
	_set_buttons_enabled(council.can_vote(local_id))


func _on_ballot_cast(voter: StringName) -> void:
	if _buttons.has(voter):
		var button: Button = _buttons[voter]
		button.text = VOTED_MARK + button.text
	if voter == local_id:
		status_label.text = VOTED_TEXT
		_set_buttons_enabled(false)


func _on_verdict_reached(condemned: StringName, tally: Dictionary) -> void:
	_set_buttons_enabled(false)
	for target: StringName in _buttons:
		var button: Button = _buttons[target]
		button.text = "%s (%d)" % [_label_for(target), tally.get(target, 0)]
	if condemned == Council.NOBODY:
		status_label.text = "Pas de majorité : personne ne monte au bûcher."
		return
	var role := (
		"portait la Mue"
		if roster.team_of(condemned) == Roster.Team.MUE
		else "ne portait pas la Mue"
	)
	status_label.text = "%s monte au bûcher... et %s." % [roster.display_name_of(condemned), role]


func _build_buttons() -> void:
	for child in button_row.get_children():
		child.queue_free()
	_buttons.clear()
	var targets: Array[StringName] = roster.alive_ids()
	targets.append(Council.NOBODY)
	for target in targets:
		var button := Button.new()
		button.custom_minimum_size = button_min_size
		button.text = _label_for(target)
		button.disabled = target == local_id
		button.pressed.connect(vote_requested.emit.bind(target))
		button_row.add_child(button)
		_buttons[target] = button


func _label_for(target: StringName) -> String:
	if target == Council.NOBODY:
		return NOBODY_LABEL
	return roster.display_name_of(target)


func _set_buttons_enabled(enabled: bool) -> void:
	for target: StringName in _buttons:
		var button: Button = _buttons[target]
		button.disabled = not enabled or target == local_id
