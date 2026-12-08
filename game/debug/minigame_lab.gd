class_name MinigameLab
extends CanvasLayer

const PATH := "user://minigame_lab.cfg"
const SECTION := "best"
const LAYER := 50
const DUO_SUFFIX := " (à deux)"
const GAME_BUTTON_SIZE := Vector2(0, 64)
const BACKDROP := Color(0.05, 0.04, 0.035)
const MARGIN := 16

var game_id := ""
var records: Dictionary[String, int] = {}

var _game: TaskMinigame
var _finished := false
var _list: Control
var _play: Control
var _buttons: Dictionary[String, Button] = {}
var _title: Label
var _instruction: Label
var _status: Label
var _content: Control


static func enabled() -> bool:
	return DebugCommands.enabled()


func _ready() -> void:
	name = "MinigameLab"
	layer = LAYER
	add_to_group("dumpable")
	_load()
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	_list = _build_list()
	add_child(_list)
	_play = _build_play()
	add_child(_play)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if _game:
			show_list()
		else:
			close()


func _process(_delta: float) -> void:
	if not visible or _game == null or not _game is ScoreMinigame:
		return
	var best := (_game as ScoreMinigame).best
	if best > records.get(game_id, 0):
		records[game_id] = best
		_save()
	_refresh_status()


func open() -> void:
	visible = true
	show_list()


func close() -> void:
	_stop()
	visible = false


func show_list() -> void:
	_stop()
	for id: String in _buttons:
		_buttons[id].text = _button_text(id)
	_play.hide()
	_list.show()


func play(id: String) -> void:
	if not MinigameCatalog.has_game(id):
		return
	_stop()
	visible = true
	game_id = id
	_finished = false
	_title.text = MinigameCatalog.title(id)
	_game = MinigameCatalog.create(id)
	_game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content.add_child(_game)
	_game.finished.connect(_on_finished)
	_game.stepped.connect(func() -> void: Sfx.play(_game.step_sound if _game else &"task_hit"))
	if _game is ScoreMinigame:
		(_game as ScoreMinigame).setup(id, 0)
	var steps := MinigameCatalog.steps(id)
	_game.begin(steps, steps)
	_instruction.text = _game.instruction
	_list.hide()
	_play.show()
	_refresh_status()


func replay() -> void:
	if not game_id.is_empty():
		play(game_id)


func dump_state() -> Dictionary:
	return {
		"open": visible,
		"playing": _game != null,
		"game_id": game_id,
		"finished": _finished,
		"games": _buttons.size(),
		"records": records.duplicate(),
		"status": _status.text,
		"game": _game.dump_state() if _game else {},
	}


func _build_list() -> Control:
	var margin := _margin()
	var column := VBoxContainer.new()
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "Mini-jeux"
	title.theme_type_variation = &"TitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var hint := Label.new()
	hint.text = "Entraînement libre : ni village, ni horloge."
	hint.theme_type_variation = &"SmallLabel"
	hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(hint)
	header.add_child(_button("Retour", "BackButton", close))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var stations := VBoxContainer.new()
	stations.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stations)
	for station: String in TaskBoard.STATIONS:
		var label := Label.new()
		label.text = _station_name(station)
		label.theme_type_variation = &"HeaderLabel"
		stations.add_child(label)
		var grid := GridContainer.new()
		grid.columns = 3
		stations.add_child(grid)
		for id: String in MinigameCatalog.pool(station):
			var button := Button.new()
			button.name = "Game_" + id
			button.theme_type_variation = &"SmallButton"
			button.focus_mode = Control.FOCUS_NONE
			button.custom_minimum_size = GAME_BUTTON_SIZE
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.text = _button_text(id)
			button.pressed.connect(play.bind(id))
			grid.add_child(button)
			_buttons[id] = button
	return margin


func _build_play() -> Control:
	var margin := _margin()
	var column := VBoxContainer.new()
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	_title = Label.new()
	_title.theme_type_variation = &"HeaderLabel"
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title)
	_status = Label.new()
	_status.theme_type_variation = &"SmallLabel"
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_status)
	header.add_child(_button("Rejouer", "ReplayButton", replay))
	header.add_child(_button("Liste", "ListButton", show_list))
	_instruction = Label.new()
	_instruction.theme_type_variation = &"SmallLabel"
	_instruction.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(_instruction)
	_content = Control.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.clip_contents = true
	column.add_child(_content)
	margin.hide()
	return margin


func _margin() -> MarginContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, MARGIN)
	return margin


func _button(text: String, node_name: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(120, 48)
	button.pressed.connect(action)
	return button


func _station_name(station: String) -> String:
	var data: Array = TaskBoard.STATIONS[station]
	return data[0] + (DUO_SUFFIX if station in TaskBoard.SHARED_STATIONS else "")


func _button_text(id: String) -> String:
	var title := MinigameCatalog.title(id)
	if not MinigameCatalog.is_score(id):
		return title + "\nà étapes"
	var best: int = records.get(id, 0)
	if best == 0:
		return title + "\npas encore joué"
	var medal := MinigameCatalog.medal_name(MinigameCatalog.medal_of(id, best))
	return title + "\nrecord %d%s" % [best, " · " + medal if medal else ""]


func _refresh_status() -> void:
	if not MinigameCatalog.is_score(game_id):
		_status.text = "Fait !" if _finished else ""
		return
	var bronze: int = MinigameCatalog.medals(game_id)[0]
	var best: int = records.get(game_id, 0)
	var text := "Record %d · bronze à %d" % [best, bronze]
	if _finished:
		text = "Or ! " + text
	_status.text = text


func _on_finished() -> void:
	_finished = true
	Sfx.play(&"ui_notice")
	_refresh_status()


func _stop() -> void:
	if _game:
		_game.queue_free()
		_game = null
	_finished = false


func _load() -> void:
	if Harness.is_running():
		return
	var config := ConfigFile.new()
	if config.load(PATH) != OK or not config.has_section(SECTION):
		return
	for id in config.get_section_keys(SECTION):
		records[id] = int(config.get_value(SECTION, id, 0))


func _save() -> void:
	if Harness.is_running():
		return
	var config := ConfigFile.new()
	for id: String in records:
		config.set_value(SECTION, id, records[id])
	config.save(PATH)
