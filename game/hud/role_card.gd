class_name RoleCard
extends Control

signal how_to_play_requested

const MUE_COLOR := Color(0.85, 0.3, 0.25)
const VILLAGE_COLOR := Color(0.96, 0.72, 0.38)

var _card := {}

@onready var title_label: Label = %RoleTitle
@onready var team_label: Label = %TeamLabel
@onready var power_label: Label = %PowerLabel
@onready var goal_label: Label = %GoalLabel
@onready var close_button: Button = %CloseButton
@onready var how_to_play_button: Button = %HowToPlayButton


func _ready() -> void:
	add_to_group("dumpable")
	close_button.pressed.connect(hide)
	how_to_play_button.pressed.connect(_on_how_to_play_pressed)
	hide()


func set_card(card: Dictionary) -> void:
	if card == _card:
		return
	var first: bool = _card.is_empty() or card.get("title") != _card.get("title")
	_card = card.duplicate()
	if card.is_empty():
		hide()
		return
	refresh()
	if first and Harness.onboarding:
		show()


func refresh() -> void:
	if _card.is_empty():
		return
	var card := _card
	title_label.text = card["title"]
	team_label.text = "Camp : %s" % card["team"]
	team_label.add_theme_color_override(
		"font_color", MUE_COLOR if card.get("mue", false) else VILLAGE_COLOR
	)
	power_label.text = KeyHints.text(card["power"])
	goal_label.text = "Pour gagner : %s" % card["goal"]


func has_card() -> bool:
	return not _card.is_empty()


func dump_state() -> Dictionary:
	return {
		"visible": visible,
		"title": _card.get("title", ""),
		"team": _card.get("team", ""),
	}


func _on_how_to_play_pressed() -> void:
	hide()
	how_to_play_requested.emit()
