class_name KeyHints
extends RefCounted

static var touch := (
	DisplayServer.is_touchscreen_available() or "--touch-ui" in OS.get_cmdline_user_args()
)
static var _pattern := RegEx.create_from_string(" \\([A-Z]\\)")


static func text(raw: String) -> String:
	return _pattern.sub(raw, "", true) if touch else raw


static func track(event: InputEvent) -> bool:
	var was := touch
	if event is InputEventScreenTouch:
		touch = true
	elif event is InputEventKey:
		touch = false
	return touch != was
