class_name TaskMinigamePanel
extends Control

signal step_done(station_id: String)

const GAMES := {
	"miner": preload("res://tasks/minigames/sort_ore.gd"),
	"apothecary": preload("res://tasks/minigames/distill_lueur.gd"),
	"villager": preload("res://tasks/minigames/sweep_square.gd"),
	"seer": preload("res://tasks/minigames/read_ashes.gd"),
	"little_girl": preload("res://tasks/minigames/listen_doors.gd"),
	"hunter": preload("res://tasks/minigames/shooting_gallery.gd"),
	"well": preload("res://tasks/minigames/crank_well.gd"),
	"woodpile": preload("res://tasks/minigames/chop_wood.gd"),
	"cart": preload("res://tasks/minigames/stack_crates.gd"),
	"guard": preload("res://tasks/minigames/relight_lanterns.gd"),
	"bellringer": preload("res://tasks/minigames/oil_bell.gd"),
}
const FRAME_SIZE := Vector2(820, 460)
const BACKDROP := Color(0, 0, 0, 0.6)

@export var finish_seconds := 0.6

var station_id := ""

var _game: TaskMinigame
var _done := 0
var _total := 1
var _title: Label
var _instruction: Label
var _bar: ProgressBar
var _content: Control
var _alone: Label


func _ready() -> void:
	add_to_group("dumpable")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = FRAME_SIZE
	center.add_child(frame)
	var column := VBoxContainer.new()
	frame.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = Label.new()
	_title.theme_type_variation = &"HeaderLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	var quit := Button.new()
	quit.text = "Quitter"
	quit.focus_mode = Control.FOCUS_NONE
	quit.custom_minimum_size = Vector2(120, 56)
	quit.pressed.connect(close)
	header.add_child(quit)
	_instruction = Label.new()
	_instruction.theme_type_variation = &"SmallLabel"
	column.add_child(_instruction)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 12)
	column.add_child(_bar)
	_content = Control.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.clip_contents = true
	column.add_child(_content)
	_alone = Label.new()
	_alone.text = "Il faut être deux : attendez que quelqu'un vienne au poste."
	_alone.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_alone.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_alone.autowrap_mode = TextServer.AUTOWRAP_WORD
	_alone.mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := StyleBoxFlat.new()
	veil.bg_color = BACKDROP
	_alone.add_theme_stylebox_override("normal", veil)
	_alone.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_alone.hide()
	_content.add_child(_alone)
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


static func has_game(id: String) -> bool:
	return GAMES.has(id)


func open(id: String, steps: Array) -> void:
	if visible or not has_game(id) or steps.size() < 2:
		return
	close()
	station_id = id
	_done = steps[0]
	_total = maxi(1, steps[1])
	_title.text = TaskBoard.STATIONS[id][0]
	_game = (GAMES[id] as GDScript).new() as TaskMinigame
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.add_child(_game)
	_game.stepped.connect(_on_stepped)
	_game.finished.connect(_on_finished)
	_game.begin(_total - _done, _total)
	_instruction.text = _game.instruction
	_refresh_bar()
	show()


func sync(id: String, steps: Array) -> void:
	if not visible:
		return
	if id != station_id:
		close()
		return
	if steps.size() >= 2:
		_done = maxi(_done, steps[0])
		_refresh_bar()


func set_alone(value: bool) -> void:
	_alone.visible = value
	if value:
		_content.move_child(_alone, -1)


func close() -> void:
	if _game:
		_game.queue_free()
		_game = null
	station_id = ""
	hide()


func dump_state() -> Dictionary:
	return {
		"open": visible,
		"station": station_id,
		"done": _done,
		"total": _total,
		"alone": _alone.visible,
		"game": _game.dump_state() if _game else {},
	}


func _on_stepped() -> void:
	_done = mini(_done + 1, _total)
	_refresh_bar()
	Sfx.play(_game.step_sound if _game else &"task_hit")
	step_done.emit(station_id)


func _on_finished() -> void:
	Sfx.play(&"ui_notice")
	var game := _game
	await get_tree().create_timer(finish_seconds).timeout
	if _game == game:
		close()


func _refresh_bar() -> void:
	_bar.max_value = _total
	_bar.value = _done
