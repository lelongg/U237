class_name FullscreenButton
extends Button

const ENTER_TEXT := "Plein écran"
const EXIT_TEXT := "Quitter le plein écran"

@export var only_when_windowed := false

var _on_change: JavaScriptObject


func _ready() -> void:
	add_to_group("dumpable")
	pressed.connect(_on_pressed)
	get_viewport().size_changed.connect(refresh)
	if not only_when_windowed:
		visibility_changed.connect(refresh)
	if OS.has_feature("web"):
		_on_change = JavaScriptBridge.create_callback(func(_args: Array) -> void: refresh())
		var document := JavaScriptBridge.get_interface("document")
		document.addEventListener("fullscreenchange", _on_change)
		document.addEventListener("webkitfullscreenchange", _on_change)
	refresh()


func refresh() -> void:
	var current := Fullscreen.state()
	if only_when_windowed:
		visible = OS.has_feature("web") and current == Fullscreen.State.WINDOWED
		return
	if current == Fullscreen.State.INSTALLED:
		hide()
		return
	text = EXIT_TEXT if current == Fullscreen.State.ACTIVE else ENTER_TEXT


func _on_pressed() -> void:
	Fullscreen.toggle()
	refresh.call_deferred()


func dump_state() -> Dictionary:
	return {"text": text, "visible": is_visible_in_tree(), "state": Fullscreen.state()}
