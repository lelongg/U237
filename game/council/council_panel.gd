class_name CouncilPanel
extends CanvasLayer

signal vote_requested(target: StringName)
signal accuse_requested(target: StringName)
signal message_submitted(text: String)

const STAGE_TEXT := {
	Council.Stage.GATHERING: "La cloche du beffroi sonne : le conseil se réunit.",
	Council.Stage.DEBATE: "Débat : qui porte la Mue ? Touchez un nom pour l'accuser.",
	Council.Stage.VOTE: "Votez : qui monte au bûcher ?",
}
const VOTED_TEXT := "Vous avez voté. Les autres délibèrent..."
const DEAD_TEXT := "Vous êtes mort : vous assistez au conseil."
const NOBODY_LABEL := "Personne"
const VOTED_MARK := "✓ "
const DEAD_COLOR := "#9a9a9a"
const NAME_COLOR := "#e8c87a"

@export var button_min_size := Vector2(150, 48)
@export var emote_min_size := Vector2(0, 36)

var council: Council
var chat: CouncilChat
var roster: Roster
var local_id: StringName

var _buttons := {}

@onready var root: Control = %Root
@onready var status_label: Label = %StatusLabel
@onready var button_row: HFlowContainer = %ButtonRow
@onready var message_edit: LineEdit = %MessageEdit
@onready var send_button: Button = %SendButton
@onready var emote_row: HFlowContainer = %EmoteRow
@onready var chat_log: RichTextLabel = %Log


func _ready() -> void:
	root.hide()
	message_edit.text_submitted.connect(_submit)
	send_button.pressed.connect(func() -> void: _submit(message_edit.text))
	for label: String in CouncilChat.EMOTES:
		var button := Button.new()
		button.custom_minimum_size = emote_min_size
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_size_override("font_size", 15)
		button.text = label
		button.pressed.connect(message_submitted.emit.bind(CouncilChat.EMOTES[label]))
		emote_row.add_child(button)


func bind(
	target_council: Council, target_roster: Roster, local: StringName, target_chat: CouncilChat
) -> void:
	council = target_council
	roster = target_roster
	local_id = local
	chat = target_chat
	chat.message_received.connect(_on_message_received)
	council.stage_changed.connect(_on_stage_changed)
	council.ballot_cast.connect(_on_ballot_cast)
	council.verdict_reached.connect(_on_verdict_reached)


func _on_stage_changed(stage: Council.Stage) -> void:
	if stage == Council.Stage.IDLE:
		root.hide()
		return
	if stage == Council.Stage.GATHERING:
		_build_buttons()
		chat_log.clear()
	root.show()
	if STAGE_TEXT.has(stage):
		status_label.text = STAGE_TEXT[stage]
	if stage == Council.Stage.GATHERING and not council.summons.is_empty():
		status_label.text = council.summons
	if not roster.is_alive(local_id):
		status_label.text += "\n" + DEAD_TEXT
	_set_buttons_enabled(council.can_vote(local_id) or _can_accuse())


func _on_message_received(sender: String, text: String, dead: bool) -> void:
	var color := DEAD_COLOR if dead else NAME_COLOR
	var who := sender + (" (mort)" if dead else "")
	chat_log.append_text("[color=%s]%s[/color] : " % [color, who])
	chat_log.add_text(text)
	chat_log.newline()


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
		button.pressed.connect(_on_name_pressed.bind(target))
		button_row.add_child(button)
		_buttons[target] = button


func _on_name_pressed(target: StringName) -> void:
	if council.stage == Council.Stage.VOTE:
		vote_requested.emit(target)
	elif _can_accuse() and target != Council.NOBODY:
		accuse_requested.emit(target)


func _can_accuse() -> bool:
	return council.stage == Council.Stage.DEBATE and roster.is_alive(local_id)


func _submit(text: String) -> void:
	message_edit.clear()
	message_edit.release_focus()
	if not text.strip_edges().is_empty():
		message_submitted.emit(text)


func _label_for(target: StringName) -> String:
	if target == Council.NOBODY:
		return NOBODY_LABEL
	return roster.display_name_of(target)


func _set_buttons_enabled(enabled: bool) -> void:
	for target: StringName in _buttons:
		var button: Button = _buttons[target]
		button.disabled = (
			not enabled
			or target == local_id
			or (target == Council.NOBODY and council.stage != Council.Stage.VOTE)
		)
