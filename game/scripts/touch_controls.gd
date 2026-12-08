extends CanvasLayer

const STICK_ACTIONS: Array[StringName] = [
	&"move_left", &"move_right", &"move_forward", &"move_back"
]

var _touch := DisplayServer.is_touchscreen_available() or "--touch-ui" in OS.get_cmdline_user_args()
var _stick_template: Node

@onready var _stick: Node = $MoveStick


func _ready() -> void:
	add_to_group("dumpable")
	visible = _touch
	_stick_template = _stick.duplicate()


func set_blocked(blocked: bool) -> void:
	var shown := _touch and not blocked
	if shown == visible:
		return
	visible = shown
	if shown:
		_stick = _stick_template.duplicate()
		add_child(_stick)
		return
	remove_child(_stick)
	_stick.queue_free()
	for action in STICK_ACTIONS:
		Input.action_release(action)


func dump_state() -> Dictionary:
	var held := STICK_ACTIONS.filter(
		func(action: StringName) -> bool: return Input.is_action_pressed(action)
	)
	return {"visible": visible, "held": held.size()}


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_stick_template):
		_stick_template.free()
