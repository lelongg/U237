class_name SettingsPanel
extends CanvasLayer

const PREVIEW_CUES: Dictionary[StringName, StringName] = {
	&"effects": &"task_ring",
	&"ambience": &"crow",
}
const PREVIEW_INTERVAL_MS := 350
const LEVEL_TITLES := {GraphicsQuality.Level.LOW: "Bas", GraphicsQuality.Level.HIGH: "Haut"}
const QUALITY_HINT := "Auto choisit selon l'appareil (ici : %s). Bas est plus fluide sur téléphone."

var _last_preview_ms := -PREVIEW_INTERVAL_MS
var _previews: Array[StringName] = []

@onready var _quality_buttons: Dictionary[String, Button] = {
	"auto": %AutoButton,
	"low": %LowButton,
	"high": %HighButton,
}
@onready var _sliders: Dictionary[StringName, HSlider] = {
	&"voice": %VoiceSlider,
	&"effects": %EffectsSlider,
	&"ambience": %AmbienceSlider,
}
@onready var _values: Dictionary[StringName, Label] = {
	&"voice": %VoiceValue,
	&"effects": %EffectsValue,
	&"ambience": %AmbienceValue,
}
@onready var _quality_hint: Label = %QualityHint
@onready var _voice_hint: Label = %VoiceHint
@onready var _close_button: Button = %CloseButton


func _ready() -> void:
	add_to_group("dumpable")
	hide()
	var group := ButtonGroup.new()
	for quality in _quality_buttons:
		var button := _quality_buttons[quality]
		button.button_group = group
		button.pressed.connect(_on_quality_pressed.bind(quality))
	for key in _sliders:
		_sliders[key].value_changed.connect(_on_volume_changed.bind(key))
	_close_button.pressed.connect(close)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


func open() -> void:
	_refresh()
	show()


func close() -> void:
	hide()


func dump_state() -> Dictionary:
	var values := {}
	for key in _values:
		values[String(key)] = _values[key].text
	return {"visible": visible, "values": values, "previews": _previews.duplicate()}


func _refresh() -> void:
	_quality_buttons[Settings.quality].set_pressed_no_signal(true)
	_quality_hint.text = QUALITY_HINT % LEVEL_TITLES[GraphicsQuality.device_level()]
	_voice_hint.visible = not Voice.is_available()
	for key in _sliders:
		_sliders[key].set_value_no_signal(roundf(Settings.volumes[key] * 100.0))
		_show_value(key)


func _show_value(key: StringName) -> void:
	_values[key].text = "%d %%" % int(_sliders[key].value)


func _on_quality_pressed(quality: String) -> void:
	Sfx.play(&"ui_click")
	Settings.set_quality(quality)


func _on_volume_changed(value: float, key: StringName) -> void:
	Settings.set_volume(key, value / 100.0)
	_show_value(key)
	if not PREVIEW_CUES.has(key) or value <= 0.0:
		return
	var now := Time.get_ticks_msec()
	if now - _last_preview_ms < PREVIEW_INTERVAL_MS:
		return
	_last_preview_ms = now
	_previews.append(PREVIEW_CUES[key])
	Sfx.play(PREVIEW_CUES[key])
