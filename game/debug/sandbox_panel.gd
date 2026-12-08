class_name SandboxPanel
extends CanvasLayer

signal launched(config: Dictionary)

const LAYER := 50
const BACKDROP := Color(0.05, 0.04, 0.035)
const MARGIN := 16
const BUTTON_HEIGHT := 44.0
const HEADER_BUTTON_WIDTH := 160.0
const CATALOG: UpgradeCatalog = preload("res://upgrades/upgrade_catalog.tres")
const PHASES := [["Jour", "day"], ["Nuit", "night"]]
const BOTS := [["Immobiles", false], ["Mobiles", true]]
const REFILLS := [["Recharge instantanée", true], ["Recharge à la demande", false]]
const NO_UPGRADE_TEXT := "Aucune amélioration pour ce rôle."
const HINT_TEXT := "Temps figé, pas de fin de partie. Panneau debug : Recharger, phase, rôle."

var config := {}

var _choices := {}
var _upgrade_grid: GridContainer
var _no_upgrade: Label
var _carrier_button: Button


func _ready() -> void:
	name = "SandboxPanel"
	layer = LAYER
	add_to_group("dumpable")
	config = Sandbox.DEFAULTS.duplicate(true) if Harness.is_running() else Sandbox.load_saved()
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	add_child(_build())
	_refresh()
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


func open() -> void:
	visible = true
	_refresh()


func close() -> void:
	visible = false


func choose(key: String, value: Variant) -> void:
	config[key] = value
	if key == "role" or key == "carrier":
		var allowed := _allowed_upgrades()
		config["upgrades"] = config["upgrades"].filter(
			func(id: String) -> bool: return id in allowed
		)
	_refresh()


func toggle_upgrade(id: String) -> void:
	var picked: Array = config["upgrades"]
	if id in picked:
		picked.erase(id)
	elif id in _allowed_upgrades():
		picked.append(id)
	_refresh()


func launch() -> void:
	visible = false
	launched.emit(config.duplicate(true))


func dump_state() -> Dictionary:
	return {"open": visible, "config": config.duplicate(true)}


func _allowed_upgrades() -> Array[String]:
	var ids: Array[String] = []
	for tree in Sandbox.upgrade_trees(config):
		for u in CATALOG.of_tree(tree):
			if u.implemented:
				ids.append(String(u.id))
	return ids


func _build() -> Control:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, MARGIN)
	var column := VBoxContainer.new()
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "Bac à sable"
	title.theme_type_variation = &"TitleLabel"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	for button in [
		_button("Retour", "BackButton", close), _button("Lancer", "LaunchButton", launch)
	]:
		button.size_flags_horizontal = Control.SIZE_SHRINK_END
		button.custom_minimum_size.x = HEADER_BUTTON_WIDTH
		header.add_child(button)
	var hint := Label.new()
	hint.text = HINT_TEXT
	hint.theme_type_variation = &"SmallLabel"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	var row := HBoxContainer.new()
	body.add_child(row)
	row.add_child(_section("Moment", "phase", PHASES, 2))
	row.add_child(_section("Autres personnages", "bots_move", BOTS, 2))
	row.add_child(_section("Pouvoirs", "instant", REFILLS, 2))
	var roles: Array = [[Match.VILLAGER_TITLE, Match.VILLAGER_ROLE]]
	for id: String in Match.ROLES:
		roles.append([Match.ROLES[id]["title"], id])
	body.add_child(_section("Votre rôle", "role", roles, 4))
	_carrier_button = _button(
		"Porteur de la Mue", "Carrier", func() -> void: choose("carrier", not config["carrier"])
	)
	_carrier_button.toggle_mode = true
	body.add_child(_carrier_button)
	body.add_child(_label("Améliorations"))
	_no_upgrade = Label.new()
	_no_upgrade.text = NO_UPGRADE_TEXT
	_no_upgrade.theme_type_variation = &"SmallLabel"
	body.add_child(_no_upgrade)
	_upgrade_grid = GridContainer.new()
	_upgrade_grid.columns = 4
	body.add_child(_upgrade_grid)
	for u in CATALOG.upgrades:
		if not u.implemented:
			continue
		var id := String(u.id)
		var button := _button(u.title, "Upgrade_" + id, toggle_upgrade.bind(id))
		button.toggle_mode = true
		button.tooltip_text = u.text
		button.set_meta(&"tree", u.tree)
		_upgrade_grid.add_child(button)
	return margin


func _section(text: String, key: String, entries: Array, columns: int) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_label(text))
	var grid := GridContainer.new()
	grid.columns = columns
	box.add_child(grid)
	var group := ButtonGroup.new()
	for entry: Array in entries:
		var button := _button(entry[0], "%s_%s" % [key, entry[1]], choose.bind(key, entry[1]))
		button.toggle_mode = true
		button.button_group = group
		grid.add_child(button)
		_choices[button] = [key, entry[1]]
	return box


func _label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"HeaderLabel"
	return label


func _button(text: String, node_name: String, action: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.theme_type_variation = &"SmallButton"
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(120, BUTTON_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(action)
	return button


func _refresh() -> void:
	for button: Button in _choices:
		var choice: Array = _choices[button]
		button.set_pressed_no_signal(config.get(choice[0]) == choice[1])
	_carrier_button.set_pressed_no_signal(config["carrier"])
	var trees := Sandbox.upgrade_trees(config)
	var shown := 0
	for child in _upgrade_grid.get_children():
		var button := child as Button
		button.visible = button.get_meta(&"tree") in trees
		button.set_pressed_no_signal(button.name.trim_prefix("Upgrade_") in config["upgrades"])
		shown += int(button.visible)
	_no_upgrade.visible = shown == 0
