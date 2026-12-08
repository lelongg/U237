class_name HintPanel
extends PanelContainer

const SAVE_PATH := "user://onboarding.cfg"
const SECTION := "hints_seen"

@export var visible_seconds := 12.0

var paused := false:
	set(value):
		paused = value
		if _left > 0.0:
			visible = not paused

var _seen := {}
var _left := 0.0
var _key := ""

@onready var text_label: Label = %HintText
@onready var ok_button: Button = %HintOkButton


func _ready() -> void:
	add_to_group("dumpable")
	ok_button.pressed.connect(_close)
	hide()
	if Harness.is_running():
		return
	var config := ConfigFile.new()
	if config.load(SAVE_PATH) == OK and config.has_section(SECTION):
		for key in config.get_section_keys(SECTION):
			_seen[key] = true


func _process(delta: float) -> void:
	if _left <= 0.0 or paused:
		return
	_left -= delta
	if _left <= 0.0:
		hide()


func offer(key: String, text: String) -> void:
	if not Harness.onboarding or _seen.has(key):
		return
	_seen[key] = true
	_key = key
	text_label.text = KeyHints.text(text)
	_left = visible_seconds
	visible = not paused
	if Harness.is_running():
		return
	var config := ConfigFile.new()
	config.load(SAVE_PATH)
	config.set_value(SECTION, key, true)
	config.save(SAVE_PATH)


func dump_state() -> Dictionary:
	return {"visible": visible, "key": _key, "seen": _seen.keys(), "paused": paused}


func _close() -> void:
	_left = 0.0
	hide()
