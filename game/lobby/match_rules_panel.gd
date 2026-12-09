class_name MatchRulesPanel
extends Control

signal rules_changed(data: Dictionary)

const TITLE := "Règles de la partie"
const HOST_HINT := "Vos choix valent pour la prochaine partie et s'affichent chez tous."
const GUEST_HINT := "Seul l'hôte modifie les règles. Elles s'appliquent à la prochaine partie."
const CLOSE_TEXT := "Fermer"
const AUTO_TEXT := "Auto (%s)"
const SECONDS_TEXT := "%d s"
const MINUTES_TEXT := "%d min"
const MINUTES_SECONDS_TEXT := "%d min %02d"
const NIGHTS_TEXT := {1: "1 nuit"}
const NIGHTS_PLURAL := "%d nuits"
const BITES_TEXT := {0: "Aucune", 1: "1 par partie"}
const BITES_PLURAL := "%d par partie"
const CHOICE_TEXT := {true: "Au choix des joueurs", false: "Hasard imposé"}
const ITEMS_TEXT := {0: "Aucun", 1: "1 par joueur"}
const ITEMS_PLURAL := "%d par joueur"
const SUMMARY_ITEMS := {0: "aucun objet caché", 1: "1 objet caché par joueur"}
const SUMMARY_ITEMS_PLURAL := "%d objets cachés par joueur"
const START_UPGRADE_TEXT := {false: "Non", true: "Oui, pour tous"}
const SUMMARY_ITEMS_OFF := "%d objets retirés"
const SUMMARY_NO_CLUES := "sans indices"
const SUMMARY_CLUES_OFF := "%d indices retirés"
const SUMMARY_NO_UPGRADES := "sans améliorations"
const SUMMARY_UPGRADES_OFF := "%d améliorations retirées"
const SUMMARY_START_UPGRADE := "amélioration au départ"
const ROLES_HINT := "Rôles en jeu (les places restantes vont aux Villageois)"
const GAMES_HINT := "Mini-jeux proposés aux postes (au moins un par poste)"
const SUMMARY_PREFIX := "Règles : "
const SUMMARY_DAY := "jour %s"
const SUMMARY_NIGHT := "nuit %s"
const SUMMARY_BITES := {0: "aucune morsure", 1: "1 morsure"}
const SUMMARY_BITES_PLURAL := "%d morsures"
const SUMMARY_ROLES := "%d rôles en jeu"
const SUMMARY_DIFFICULTY := "mini-jeux en %s"
const SUMMARY_GAMES := "%d mini-jeux retirés"
const ROW_HEIGHT := 40.0
const LABEL_WIDTH := 300.0
const VALUE_WIDTH := 200.0
const FRAME_SIZE := Vector2(900, 500)
const STEPPER_TITLES := {
	"day_seconds": "Durée du jour",
	"night_seconds": "Durée de la nuit",
	"nights": "Nuits à tenir pour le village",
	"bites": "Morsures du Rongeur",
	"role_choice": "Choix du rôle",
	"difficulty": "Difficulté",
	"items_per_character": "Nombre d'objets",
	"clues": "Indices",
	"upgrades": "Améliorations",
	"start_upgrade": "Une dès le début",
}
const SECTION_TITLES := {
	"flow": "Déroulement",
	"roles": "Rôles",
	"games": "Mini-jeux",
	"items": "Objets cachés",
	"clues": "Indices",
	"upgrades": "Améliorations",
}
const OPEN_MARK := "▾  "
const CLOSED_MARK := "▸  "
const FLOOR_CLUES_HINT := "Traces trouvées sur place"
const MISSION_CLUES_HINT := "Indices gagnés par les missions de nuit"
const MUE_TITLE := "Mue (porteurs)"
const ON_OFF_TEXT := {true: "Oui", false: "Non"}

var editable := false

var _rules := MatchRules.new()
var _auto := PartySize.new()
var _values := {}
var _arrows: Array[Button] = []
var _toggles: Array = []
var _sections := {}
var _headers := {}
var _hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	hide()
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = FRAME_SIZE
	center.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	frame.add_child(box)
	var title := Label.new()
	title.text = TITLE
	title.theme_type_variation = &"HeaderLabel"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_hint = Label.new()
	_hint.theme_type_variation = &"SmallLabel"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	var flow := _add_section(rows, "flow", SECTION_TITLES["flow"], true)
	for key: String in ["day_seconds", "night_seconds", "nights", "bites"]:
		_add_stepper(flow, key)
	var roles := _add_section(rows, "roles", SECTION_TITLES["roles"])
	_add_stepper(roles, "role_choice")
	_add_hint(roles, ROLES_HINT)
	var role_grid := _grid(roles, 4)
	for role_id: String in Match.ROLES:
		_add_toggle(role_grid, "roles", role_id, Match.ROLES[role_id]["title"])
	var games := _add_section(rows, "games", SECTION_TITLES["games"])
	_add_stepper(games, "difficulty")
	_add_hint(games, GAMES_HINT)
	for station: String in MinigameCatalog.POOLS:
		var pool: Array = MinigameCatalog.POOLS[station]
		if pool.size() < 2:
			continue
		var row := HBoxContainer.new()
		games.add_child(row)
		var label := Label.new()
		label.text = TaskBoard.STATIONS.get(station, [station])[0]
		label.theme_type_variation = &"SmallLabel"
		label.custom_minimum_size = Vector2(220, 0)
		row.add_child(label)
		for game_id: String in pool:
			_add_toggle(row, "disabled_games", game_id, MinigameCatalog.title(game_id))
	var items := _add_section(rows, "items", SECTION_TITLES["items"])
	_add_stepper(items, "items_per_character")
	var item_grid := _grid(items, 4)
	for item_id: StringName in ItemBoard.ITEMS:
		_add_toggle(item_grid, "disabled_items", String(item_id), ItemBoard.ITEMS[item_id][0])
	var clues := _add_section(rows, "clues", SECTION_TITLES["clues"])
	_add_stepper(clues, "clues")
	_add_hint(clues, FLOOR_CLUES_HINT)
	var clue_grid := _grid(clues, 3)
	for kind: String in ClueBoard.KIND_TITLES:
		_add_toggle(clue_grid, "disabled_clues", kind, ClueBoard.KIND_TITLES[kind])
	_add_hint(clues, MISSION_CLUES_HINT)
	var mission_grid := _grid(clues, 3)
	for kind: String in MissionClues.TITLES:
		_add_toggle(mission_grid, "disabled_clues", kind, MissionClues.TITLES[kind])
	var upgrades := _add_section(rows, "upgrades", SECTION_TITLES["upgrades"])
	_add_stepper(upgrades, "upgrades")
	_add_stepper(upgrades, "start_upgrade")
	var trees := {}
	for upgrade: Upgrade in MatchRules.UPGRADES.upgrades:
		if upgrade.implemented:
			if not trees.has(upgrade.tree):
				_add_hint(upgrades, _tree_title(upgrade.tree))
				trees[upgrade.tree] = _grid(upgrades, 3)
			_add_toggle(trees[upgrade.tree], "disabled_upgrades", String(upgrade.id), upgrade.title)
	var close_button := Button.new()
	close_button.name = "CloseButton"
	close_button.text = CLOSE_TEXT
	close_button.custom_minimum_size = Vector2(200, 48)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(hide)
	box.add_child(close_button)


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()


func show_rules(rules: MatchRules, can_edit: bool, auto: PartySize) -> void:
	_rules = MatchRules.from_dict(rules.to_dict())
	_auto = auto
	editable = can_edit
	_hint.text = HOST_HINT if editable else GUEST_HINT
	for key: String in _values:
		(_values[key] as Label).text = value_text(key, _rules.to_dict()[key], _auto)
	for arrow in _arrows:
		arrow.disabled = not editable
	var data := _rules.to_dict()
	for entry: Array in _toggles:
		var button := entry[0] as Button
		var listed: bool = entry[2] in data[entry[1]]
		button.set_pressed_no_signal(listed if entry[1] == "roles" else not listed)
		button.disabled = not editable


func submit(data: Dictionary) -> void:
	rules_changed.emit(data)


func scroll_to(node_name: String) -> void:
	var target := find_child(node_name, true, false) as Control
	var scroll := find_child("Scroll", true, false) as ScrollContainer
	if target and scroll:
		scroll.ensure_control_visible(target)


func tap_points() -> Dictionary:
	var points := {}
	if not is_visible_in_tree():
		return points
	var scroll := find_child("Scroll", true, false) as Control
	var view := scroll.get_global_rect()
	for button: Button in find_children("*", "Button", true, false):
		var rect := button.get_global_rect()
		if not button.is_visible_in_tree():
			continue
		if button.name == "CloseButton" or view.encloses(rect):
			var center := rect.get_center()
			points[button.name] = [roundi(center.x), roundi(center.y)]
	return points


static func choices(key: String) -> Array:
	match key:
		"day_seconds":
			return MatchRules.DAY_CHOICES
		"night_seconds":
			return MatchRules.NIGHT_CHOICES
		"nights":
			return MatchRules.NIGHT_COUNT_CHOICES
		"bites":
			return MatchRules.BITE_CHOICES
		"role_choice":
			return [true, false]
		"difficulty":
			return MatchRules.DIFFICULTIES
		"start_upgrade":
			return [false, true]
		"items_per_character":
			return MatchRules.ITEM_CHOICES
		"clues", "upgrades":
			return [true, false]
	return []


static func value_text(key: String, value: Variant, auto: PartySize) -> String:
	match key:
		"day_seconds", "night_seconds":
			if value == MatchRules.AUTO:
				var seconds := auto.day_seconds if key == "day_seconds" else auto.night_seconds
				return AUTO_TEXT % duration_text(seconds)
			return duration_text(value)
		"nights":
			if value == MatchRules.AUTO:
				return AUTO_TEXT % nights_text(auto.day_count)
			return nights_text(value)
		"bites":
			return BITES_TEXT.get(value, BITES_PLURAL % value)
		"role_choice":
			return CHOICE_TEXT[value]
		"difficulty":
			return MatchRules.DIFFICULTY_TITLES.get(value, "")
		"start_upgrade":
			return START_UPGRADE_TEXT[value]
		"items_per_character":
			return ITEMS_TEXT.get(value, ITEMS_PLURAL % value)
		"clues", "upgrades":
			return ON_OFF_TEXT[value]
	return str(value)


static func summary(rules: MatchRules, auto: PartySize) -> String:
	var party := rules.apply_to_party(auto)
	var parts := [
		SUMMARY_DAY % duration_text(party.day_seconds),
		SUMMARY_NIGHT % duration_text(party.night_seconds),
		nights_text(party.day_count),
		SUMMARY_BITES.get(rules.bites, SUMMARY_BITES_PLURAL % rules.bites),
	]
	if not rules.role_choice:
		parts.append(CHOICE_TEXT[false].to_lower())
	if rules.roles.size() < Match.ROLES.size():
		parts.append(SUMMARY_ROLES % rules.roles.size())
	if rules.difficulty != "normal":
		parts.append(SUMMARY_DIFFICULTY % MatchRules.DIFFICULTY_TITLES[rules.difficulty].to_lower())
	if rules.start_upgrade and rules.upgrades:
		parts.append(SUMMARY_START_UPGRADE)
	if rules.items_per_character != 2:
		var count := rules.items_per_character
		parts.append(SUMMARY_ITEMS.get(count, SUMMARY_ITEMS_PLURAL % count))
	if rules.items_per_character > 0 and not rules.disabled_items.is_empty():
		parts.append(SUMMARY_ITEMS_OFF % rules.disabled_items.size())
	if not rules.clues:
		parts.append(SUMMARY_NO_CLUES)
	elif not rules.disabled_clues.is_empty():
		parts.append(SUMMARY_CLUES_OFF % rules.disabled_clues.size())
	if not rules.upgrades:
		parts.append(SUMMARY_NO_UPGRADES)
	elif not rules.disabled_upgrades.is_empty():
		parts.append(SUMMARY_UPGRADES_OFF % rules.disabled_upgrades.size())
	if not rules.disabled_games.is_empty():
		parts.append(SUMMARY_GAMES % rules.disabled_games.size())
	return SUMMARY_PREFIX + " · ".join(parts)


static func duration_text(seconds: float) -> String:
	var total := roundi(seconds)
	if total < 60:
		return SECONDS_TEXT % total
	if total % 60 == 0:
		return MINUTES_TEXT % (total / 60)
	return MINUTES_SECONDS_TEXT % [total / 60, total % 60]


static func nights_text(count: int) -> String:
	return NIGHTS_TEXT.get(count, NIGHTS_PLURAL % count)


func open_section(key: String) -> void:
	var content := find_child("Content_" + key, true, false) as Control
	if content:
		_set_open(key, true)


func _add_section(rows: VBoxContainer, key: String, title: String, open := false) -> VBoxContainer:
	var header := Button.new()
	header.name = "Section_" + key
	header.flat = true
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.focus_mode = Control.FOCUS_NONE
	header.theme_type_variation = &"SmallButton"
	header.set_meta(&"title", title)
	header.pressed.connect(func() -> void: _set_open(key, not _sections[key].visible))
	rows.add_child(header)
	var content := VBoxContainer.new()
	content.name = "Content_" + key
	content.add_theme_constant_override("separation", 6)
	rows.add_child(content)
	_sections[key] = content
	_headers[key] = header
	_set_open(key, open)
	return content


func _set_open(key: String, open: bool) -> void:
	_sections[key].visible = open
	var header := _headers[key] as Button
	header.text = (OPEN_MARK if open else CLOSED_MARK) + str(header.get_meta(&"title"))


func _grid(parent: Control, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	parent.add_child(grid)
	return grid


func _add_hint(parent: Control, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SmallLabel"
	parent.add_child(label)


func _tree_title(tree: StringName) -> String:
	if tree == UpgradeCatalog.MUE_TREE:
		return MUE_TITLE
	return Match.ROLES.get(String(tree), {}).get("title", String(tree))


func _add_stepper(rows: VBoxContainer, key: String) -> void:
	var row := HBoxContainer.new()
	row.name = "Row_" + key
	rows.add_child(row)
	var label := Label.new()
	label.text = STEPPER_TITLES[key]
	label.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var less := _arrow("‹", key, -1)
	less.name = "Less_" + key
	row.add_child(less)
	var value := Label.new()
	value.name = "Value_" + key
	value.custom_minimum_size = Vector2(VALUE_WIDTH, 0)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	_values[key] = value
	var more := _arrow("›", key, 1)
	more.name = "More_" + key
	row.add_child(more)


func _arrow(text: String, key: String, step: int) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(56, ROW_HEIGHT)
	button.theme_type_variation = &"SmallButton"
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(_step.bind(key, step))
	_arrows.append(button)
	return button


func _add_toggle(parent: Control, key: String, id: String, text: String) -> void:
	var button := Button.new()
	button.name = "Toggle_%s_%s" % [key, id]
	button.text = text
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.theme_type_variation = &"SmallButton"
	button.pressed.connect(_flip.bind(key, id))
	parent.add_child(button)
	_toggles.append([button, key, id])


func _step(key: String, step: int) -> void:
	if not editable:
		return
	var options := choices(key)
	var data := _rules.to_dict()
	var index := maxi(options.find(data[key]), 0)
	data[key] = options[clampi(index + step, 0, options.size() - 1)]
	_send(data)


func _flip(key: String, id: String) -> void:
	var data := _rules.to_dict()
	var listed: Array = data[key]
	if id in listed:
		listed.erase(id)
	elif key == "disabled_games":
		var station := _station_of(id)
		var pool: Array = MinigameCatalog.POOLS.get(station, [])
		var left := pool.filter(
			func(game: String) -> bool: return game not in listed and game != id
		)
		if not left.is_empty():
			listed.append(id)
	else:
		listed.append(id)
	_send(data)


func _station_of(game_id: String) -> String:
	for station: String in MinigameCatalog.POOLS:
		if game_id in MinigameCatalog.POOLS[station]:
			return station
	return ""


func _send(data: Dictionary) -> void:
	if not editable:
		return
	Sfx.play(&"ui_click")
	_rules = MatchRules.from_dict(data)
	show_rules(_rules, editable, _auto)
	rules_changed.emit(data)
