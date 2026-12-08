class_name RotatePrompt
extends ColorRect

const TEXT := "Tournez votre téléphone\npour jouer en paysage."
const LOCK_JS := """
(function () {
	var lock = function () {
		if (screen.orientation && screen.orientation.lock) {
			screen.orientation.lock('landscape').catch(function () {});
		}
	};
	var root = document.documentElement;
	if (!document.fullscreenElement && root.requestFullscreen) {
		root.requestFullscreen({navigationUI: 'hide'}).then(lock).catch(lock);
	} else {
		lock();
	}
})();
"""

static var _lock_asked := false


func _ready() -> void:
	add_to_group("dumpable")
	color = Color(0.04, 0.03, 0.03, 0.96)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var label := Label.new()
	label.text = TEXT
	label.theme_type_variation = &"HeaderLabel"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.set_anchors_and_offsets_preset(
		Control.PRESET_FULL_RECT, Control.PRESET_MODE_KEEP_SIZE, 24
	)
	add_child(label)
	hide()


func _process(_delta: float) -> void:
	var view := get_viewport_rect().size
	visible = KeyHints.touch and view.x < view.y


func _input(event: InputEvent) -> void:
	if _lock_asked or not event is InputEventScreenTouch or not OS.has_feature("web"):
		return
	if not (OS.has_feature("web_android") or OS.has_feature("web_ios")):
		return
	_lock_asked = true
	JavaScriptBridge.eval(LOCK_JS)


func dump_state() -> Dictionary:
	return {"visible": visible}
