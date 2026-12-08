class_name DebugPanel
extends CanvasLayer

signal command_requested(command: StringName, arg: String)
signal minigame_requested(game_id: String)

const PHASES := [["Jour", "day"], ["Nuit", "night"], ["Conseil", "council"], ["Suivante", "next"]]
const TASKS_LABEL := "Tâches faites"
const FPS_LABELS := ["FPS : non", "FPS : court", "FPS : détail"]

@export var hot_zone_size := Vector2(200, 80)
@export var long_press_seconds := 1.0
@export var press_tolerance_px := 24.0

var _press_index := -1
var _press_start := Vector2.ZERO
var _press_time := 0.0

@onready var panel: PanelContainer = %Panel
@onready var phase_buttons: HBoxContainer = %PhaseButtons
@onready var role_buttons: GridContainer = %RoleButtons
@onready var fps_button: Button = %FpsButton
@onready var carrier_button: Button = %CarrierButton
@onready var seal_button: Button = %SealButton
@onready var refill_button: Button = %RefillButton
@onready var follow_button: Button = %FollowButton
@onready var close_button: Button = %CloseButton
@onready var minigame_picker: OptionButton = %MinigamePicker
@onready var minigame_button: Button = %MinigameButton


func _ready() -> void:
	add_to_group("dumpable")
	panel.visible = false
	if not DebugCommands.enabled():
		set_process(false)
		set_process_input(false)
		return
	for entry in PHASES:
		_add_button(phase_buttons, entry[0], &"phase", entry[1])
	_add_button(role_buttons, Match.VILLAGER_TITLE, &"role", Match.VILLAGER_ROLE)
	for id: String in Match.ROLES:
		_add_button(role_buttons, Match.ROLES[id]["title"], &"role", id)
	_add_button(role_buttons, TASKS_LABEL, &"tasks", "")
	carrier_button.pressed.connect(command_requested.emit.bind(&"carrier", ""))
	seal_button.pressed.connect(command_requested.emit.bind(&"seal", ""))
	refill_button.pressed.connect(command_requested.emit.bind(&"refill", ""))
	fps_button.pressed.connect(_cycle_fps)
	follow_button.pressed.connect(_cycle_follow)
	close_button.pressed.connect(toggle)
	for game_id: String in MinigameCatalog.GAMES:
		minigame_picker.add_item(MinigameCatalog.title(game_id))
		minigame_picker.set_item_metadata(minigame_picker.item_count - 1, game_id)
	minigame_button.pressed.connect(_on_minigame_pressed)
	_update_fps_label()


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_debug"):
		toggle()
		return
	var index := -1
	var pressed := false
	if event is InputEventScreenTouch:
		index = event.index
		pressed = event.pressed
	elif event is InputEventScreenDrag:
		if (
			event.index == _press_index
			and event.position.distance_to(_press_start) > press_tolerance_px
		):
			_press_index = -1
		return
	else:
		return
	if pressed and _press_index < 0 and _in_hot_zone(event.position):
		_press_index = index
		_press_start = event.position
		_press_time = 0.0
	elif not pressed and index == _press_index:
		_press_index = -1


func _process(delta: float) -> void:
	if _press_index < 0:
		return
	_press_time += delta
	if _press_time >= long_press_seconds:
		_press_index = -1
		toggle()


func toggle() -> void:
	panel.visible = not panel.visible
	_update_fps_label()
	_update_follow_label()


func request_minigame(game_id: String) -> void:
	panel.visible = false
	minigame_requested.emit(game_id)


func dump_state() -> Dictionary:
	return {
		"enabled": DebugCommands.enabled(),
		"open": panel.visible,
		"fps_style": DebugMenu.style,
	}


func _in_hot_zone(pos: Vector2) -> bool:
	var width := get_viewport().get_visible_rect().size.x
	return absf(pos.x - width / 2.0) <= hot_zone_size.x / 2.0 and pos.y <= hot_zone_size.y


func _add_button(parent: Container, text: String, command: StringName, arg: String) -> void:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, close_button.custom_minimum_size.y)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(command_requested.emit.bind(command, arg))
	parent.add_child(button)


func _on_minigame_pressed() -> void:
	if minigame_picker.selected >= 0:
		request_minigame(minigame_picker.get_item_metadata(minigame_picker.selected))


func _cycle_fps() -> void:
	DebugMenu.style = wrapi(DebugMenu.style + 1, 0, DebugMenu.Style.MAX)
	_update_fps_label()


func _local_input() -> PlayerInput:
	return get_tree().get_first_node_in_group(PlayerInput.LOCAL_GROUP) as PlayerInput


func _cycle_follow() -> void:
	var input := _local_input()
	if input == null:
		return
	input.set_follow_level(wrapi(input.follow_level + 1, 0, PlayerInput.FOLLOW_LEVELS.size()))
	input.save_follow_level()
	_update_follow_label()


func _update_follow_label() -> void:
	var input := _local_input()
	follow_button.visible = input != null
	if input:
		follow_button.text = "Caméra auto : %s" % input.follow_label()


func _update_fps_label() -> void:
	fps_button.text = FPS_LABELS[DebugMenu.style]
