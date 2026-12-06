extends CanvasLayer


func _ready() -> void:
	visible = DisplayServer.is_touchscreen_available() or "--touch-ui" in OS.get_cmdline_user_args()
