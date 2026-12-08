class_name UpgradePanel
extends Control

signal chosen(id: String)

const FRAME_SIZE := Vector2(820, 410)
const CARD_SIZE := Vector2(240, 260)
const BACKDROP := Color(0, 0, 0, 0.6)
const MUE_COLOR := Color(0.85, 0.3, 0.25)
const ROLE_COLOR := Color(0.96, 0.72, 0.38)
const SEAL_BUTTON_SIZE := Vector2(170, 64)
const SEAL_BUTTON_OFFSET := Vector2(-190, 160)
const TITLE := "Sceau : gardez une amélioration"
const SUBTITLE := "Secrète, elle agit tout de suite. Rien ne presse : le sceau vous attend."
const SEAL_LABEL := "Améliorer (%d)"
const PICK_LABEL := "Choisir"
const CARD_MARGIN := 12.0
const TAKEN_LABEL := "Acquises : %s"
const MUE_TAG := "Mue"
const LATER_LABEL := "Plus tard"

var cards: Array[Dictionary] = []

var _overlay: Control
var _row: HBoxContainer
var _taken: Label
var _seal_button: Button


func _ready() -> void:
	add_to_group("dumpable")
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_seal_button = Button.new()
	_seal_button.custom_minimum_size = SEAL_BUTTON_SIZE
	_seal_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_seal_button.offset_left = SEAL_BUTTON_OFFSET.x
	_seal_button.offset_top = SEAL_BUTTON_OFFSET.y
	_seal_button.offset_right = SEAL_BUTTON_OFFSET.x + SEAL_BUTTON_SIZE.x
	_seal_button.offset_bottom = SEAL_BUTTON_OFFSET.y + SEAL_BUTTON_SIZE.y
	_seal_button.pressed.connect(open)
	_seal_button.hide()
	add_child(_seal_button)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.hide()
	add_child(_overlay)
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(backdrop)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = FRAME_SIZE
	center.add_child(frame)
	var column := VBoxContainer.new()
	frame.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.theme_type_variation = &"HeaderLabel"
	title.text = TITLE
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var later := Button.new()
	later.text = LATER_LABEL
	later.pressed.connect(close)
	header.add_child(later)
	var subtitle := Label.new()
	subtitle.text = SUBTITLE
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(subtitle)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_row)
	_taken = Label.new()
	_taken.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_taken)


func sync(state: Dictionary) -> void:
	var offered: Array[Dictionary] = []
	offered.assign(state.get("cards", []))
	var taken: Array = state.get("taken", [])
	_taken.text = TAKEN_LABEL % ", ".join(taken) if not taken.is_empty() else ""
	_seal_button.text = SEAL_LABEL % state.get("seals", 0)
	_seal_button.visible = not offered.is_empty() and not _overlay.visible
	if offered == cards:
		return
	var fresh := cards.is_empty() and not offered.is_empty()
	cards = offered
	_build_cards()
	if cards.is_empty():
		close()
	elif fresh:
		open()


func set_right_inset(pixels: float) -> void:
	_seal_button.offset_left = SEAL_BUTTON_OFFSET.x - pixels
	_seal_button.offset_right = SEAL_BUTTON_OFFSET.x + SEAL_BUTTON_SIZE.x - pixels


func is_open() -> bool:
	return _overlay.visible


func open() -> void:
	if cards.is_empty():
		return
	_overlay.show()
	_seal_button.hide()


func close() -> void:
	_overlay.hide()
	_seal_button.visible = not cards.is_empty()


func choose_index(index: int) -> void:
	if index >= 0 and index < cards.size():
		chosen.emit(cards[index]["id"])


func dump_state() -> Dictionary:
	return {
		"open": _overlay.visible,
		"cards": cards.size(),
		"seal_button": _seal_button.visible,
		"seal_right": snappedf(_seal_button.get_global_rect().end.x, 1.0),
		"titles": cards.map(func(c: Dictionary) -> String: return c["title"]),
	}


func _build_cards() -> void:
	for child in _row.get_children():
		child.queue_free()
	for i in cards.size():
		_row.add_child(_card(cards[i], i))


func _card(card: Dictionary, index: int) -> Button:
	var button := Button.new()
	button.custom_minimum_size = CARD_SIZE
	button.pressed.connect(_on_card_pressed.bind(index))
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = CARD_MARGIN
	column.offset_top = CARD_MARGIN
	column.offset_right = -CARD_MARGIN
	column.offset_bottom = -CARD_MARGIN
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(column)
	if card.get("mue", false):
		var tag := Label.new()
		tag.text = MUE_TAG
		tag.add_theme_color_override("font_color", MUE_COLOR)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(tag)
	var title := Label.new()
	title.theme_type_variation = &"HeaderLabel"
	title.text = card["title"]
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_color_override(
		"font_color", MUE_COLOR if card.get("mue", false) else ROLE_COLOR
	)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(title)
	var text := Label.new()
	text.text = card["text"]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(text)
	var pick := Label.new()
	pick.text = PICK_LABEL
	pick.theme_type_variation = &"HeaderLabel"
	pick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pick.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(pick)
	return button


func _on_card_pressed(index: int) -> void:
	Sfx.play(&"ui_click")
	choose_index(index)
