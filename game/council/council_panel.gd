class_name CouncilPanel
extends CanvasLayer

signal vote_requested(target: StringName, examine: bool)
signal accuse_requested(target: StringName)
signal message_submitted(text: String)
signal mission_reveal_requested

const STAGE_TEXT := {
	Council.Stage.GATHERING: "La cloche du beffroi sonne : le conseil se réunit.",
	Council.Stage.DEBATE:
	"Choisissez Brûler ou Examiner, puis touchez un nom : votre vote reste secret.",
	Council.Stage.VOTE: "Derniers instants : touchez un nom pour voter.",
}
const CHOICE_TEXT := "Vous votez : %s. Touchez un autre nom pour changer."
const BURN_LABEL := "Brûler"
const EXAMINE_LABEL := "Examiner"
const VERB := {false: "brûler", true: "examiner"}
const EXAM_TEXT := "Examen de %s devant tous : %s Personne ne monte au bûcher aujourd'hui."
const MARK_TEXT := {true: "une marque de morsure !", false: "aucune marque de morsure."}
const COUNT_TEXT := "Votes : %d / %d. Le débat s'achève quand tous ont voté."
const ACCUSE_LABEL := "J'accuse !"
const REVEAL_LABEL := "Ma mission"
const DEAD_TEXT := "Vous êtes mort : vous assistez au conseil."
const NOBODY_LABEL := "Personne"
const BURN_YOU_TEXT := {
	true: "Vous montez au bûcher... et vous portiez la Mue.",
	false: "Vous montez au bûcher... et vous ne portiez pas la Mue.",
}
const VOTED_MARK := "✓ "
const DEAD_COLOR := "#9a9a9a"
const NAME_COLOR := "#e8c87a"

@export var button_min_size := Vector2(0, 48)
@export var emote_min_size := Vector2(0, 48)
@export var wide_grid_from := 9

var council: Council
var chat: CouncilChat
var roster: Roster
var local_id: StringName

var choice := Council.NOBODY
var has_choice := false
var examine := false

var _buttons := {}
var _accuse_button: Button
var _burn_button: Button
var _exam_button: Button
var _reveal_button: Button

@onready var root: Control = %Root
@onready var tabs: TabContainer = %Tabs
@onready var status_label: Label = %StatusLabel
@onready var info_label: Label = %InfoLabel
@onready var button_row: GridContainer = %ButtonRow
@onready var verdict_row: HBoxContainer = %VerdictRow
@onready var message_edit: LineEdit = %MessageEdit
@onready var send_button: Button = %SendButton
@onready var emote_row: HFlowContainer = %EmoteRow
@onready var chat_log: RichTextLabel = %Log


func _ready() -> void:
	root.hide()
	add_to_group("dumpable")
	message_edit.text_submitted.connect(_submit)
	send_button.pressed.connect(func() -> void: _submit(message_edit.text))
	for label: String in CouncilChat.EMOTES:
		var button := Button.new()
		button.custom_minimum_size = emote_min_size
		button.focus_mode = Control.FOCUS_NONE
		button.theme_type_variation = &"SmallButton"
		button.text = label
		button.pressed.connect(message_submitted.emit.bind(CouncilChat.EMOTES[label]))
		emote_row.add_child(button)
	_reveal_button = Button.new()
	_reveal_button.custom_minimum_size = emote_min_size
	_reveal_button.focus_mode = Control.FOCUS_NONE
	_reveal_button.theme_type_variation = &"SmallButton"
	_reveal_button.text = REVEAL_LABEL
	_reveal_button.pressed.connect(_on_reveal_pressed)
	emote_row.add_child(_reveal_button)
	_accuse_button = Button.new()
	_accuse_button.custom_minimum_size = emote_min_size
	_accuse_button.focus_mode = Control.FOCUS_NONE
	_accuse_button.text = ACCUSE_LABEL
	_accuse_button.pressed.connect(func() -> void: accuse_requested.emit(choice))
	_accuse_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_accuse_button.theme_type_variation = &"SmallButton"
	button_row.add_child(_accuse_button)
	var modes := ButtonGroup.new()
	_burn_button = _verdict_button(BURN_LABEL, modes, false)
	_exam_button = _verdict_button(EXAMINE_LABEL, modes, true)
	_burn_button.set_pressed_no_signal(true)


func _verdict_button(label: String, group: ButtonGroup, exam: bool) -> Button:
	var button := Button.new()
	button.custom_minimum_size = button_min_size
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.focus_mode = Control.FOCUS_NONE
	button.toggle_mode = true
	button.button_group = group
	button.text = label
	button.pressed.connect(_on_mode_pressed.bind(exam))
	verdict_row.add_child(button)
	return button


func _on_mode_pressed(exam: bool) -> void:
	examine = exam
	if has_choice and council.can_vote(local_id):
		vote_requested.emit(choice, examine)
	_refresh()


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
		choice = Council.NOBODY
		has_choice = false
		examine = false
		_burn_button.set_pressed_no_signal(true)
		_exam_button.set_pressed_no_signal(false)
		_build_buttons()
		chat_log.clear()
		tabs.current_tab = 0
		_reveal_button.disabled = false
	root.show()
	if stage != Council.Stage.VERDICT:
		_refresh()


func _on_message_received(sender: String, text: String, dead: bool) -> void:
	var color := DEAD_COLOR if dead else NAME_COLOR
	var who := sender + (" (mort)" if dead else "")
	chat_log.append_text("[color=%s]%s[/color] : " % [color, who])
	chat_log.add_text(text)
	chat_log.newline()


func _on_ballot_cast(_voter: StringName) -> void:
	_refresh()


func _on_verdict_reached(condemned: StringName, tally: Dictionary) -> void:
	_set_buttons_enabled(false)
	_accuse_button.disabled = true
	_burn_button.disabled = true
	_exam_button.disabled = true
	for target: StringName in _buttons:
		var button: Button = _buttons[target]
		button.text = "%s (%d)" % [_label_for(target), tally.get(target, 0)]
	if council.examined != Council.NOBODY:
		var who := (
			"vous" if council.examined == local_id else roster.display_name_of(council.examined)
		)
		_show_verdict(EXAM_TEXT % [who, MARK_TEXT[council.examined_marked]])
		return
	if condemned == Council.NOBODY:
		_show_verdict("Pas de majorité : personne ne monte au bûcher.")
		return
	var mue := roster.team_of(condemned) == Roster.Team.MUE
	if condemned == local_id:
		_show_verdict(BURN_YOU_TEXT[mue])
		return
	var role := "portait la Mue" if mue else "ne portait pas la Mue"
	_show_verdict("%s monte au bûcher... et %s." % [roster.display_name_of(condemned), role])


func _show_verdict(text: String) -> void:
	info_label.text = text
	status_label.text = ""


func _build_buttons() -> void:
	for button: Button in _buttons.values():
		button.queue_free()
	_buttons.clear()
	var targets: Array[StringName] = roster.alive_ids()
	targets.append(Council.NOBODY)
	button_row.columns = 3 if targets.size() >= wide_grid_from else 2
	for target in targets:
		var button := Button.new()
		button.custom_minimum_size = button_min_size
		button.toggle_mode = true
		button.theme_type_variation = &"SmallButton"
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.clip_text = true
		button.text = _label_for(target)
		button.disabled = target == local_id
		button.pressed.connect(_on_name_pressed.bind(target))
		button_row.add_child(button)
		_buttons[target] = button
	button_row.move_child(_accuse_button, -1)


func _on_reveal_pressed() -> void:
	_reveal_button.disabled = true
	mission_reveal_requested.emit()


func _on_name_pressed(target: StringName) -> void:
	if not council.can_vote(local_id):
		_refresh()
		return
	choice = target
	has_choice = true
	vote_requested.emit(target, examine)
	_refresh()


func side_width() -> float:
	return ($Root/Side as Control).size.x + 12.0


func dump_state() -> Dictionary:
	return {
		"visible": root.visible,
		"status": " ".join([info_label.text, status_label.text]).strip_edges(),
		"choice": String(choice) if has_choice else "-",
		"examine": examine,
		"marked":
		(
			_buttons
			. keys()
			. filter(func(id: StringName) -> bool: return _buttons[id].text.begins_with(VOTED_MARK))
			. size()
		),
		"accuse_enabled": not _accuse_button.disabled,
		"reveal_enabled": not _reveal_button.disabled,
		"tab": String(tabs.get_current_tab_control().name),
	}


func _refresh() -> void:
	if council == null or not council.is_running() or council.stage == Council.Stage.VERDICT:
		return
	for target: StringName in _buttons:
		var button: Button = _buttons[target]
		var voted := target != Council.NOBODY and council.ballots.has(target)
		button.text = (VOTED_MARK if voted else "") + _label_for(target)
		button.set_pressed_no_signal(has_choice and target == choice)
	var info: String = STAGE_TEXT.get(council.stage, "")
	if council.stage == Council.Stage.GATHERING and not council.summons.is_empty():
		info = council.summons
	var lines: Array[String] = []
	if council.is_voting():
		if has_choice and choice == Council.NOBODY:
			info = CHOICE_TEXT % NOBODY_LABEL
		elif has_choice:
			info = CHOICE_TEXT % (VERB[examine] + " " + _label_for(choice))
		lines.append(COUNT_TEXT % [council.voted_count(), roster.alive_ids().size()])
	if not roster.is_alive(local_id):
		lines.append(DEAD_TEXT)
		_reveal_button.disabled = true
	info_label.text = info
	status_label.text = "\n".join(lines)
	_set_buttons_enabled(council.can_vote(local_id))
	_burn_button.disabled = not council.can_vote(local_id)
	_exam_button.disabled = _burn_button.disabled
	_accuse_button.disabled = not (
		council.is_voting()
		and has_choice
		and choice != Council.NOBODY
		and roster.is_alive(local_id)
	)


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
		button.disabled = not enabled or target == local_id
