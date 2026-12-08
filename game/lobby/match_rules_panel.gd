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
const START_UPGRADE_TEXT := {false: "Non", true: "Oui, pour tous"}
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
const STEPPERS := [
	["day_seconds", "Durée du jour"],
	["night_seconds", "Durée de la nuit"],
	["nights", "Nuits à tenir pour le village"],
	["bites", "Morsures du Rongeur"],
	["role_choice", "Choix du rôle"],
	["difficulty", "Difficulté des mini-jeux"],
	["start_upgrade", "Amélioration dès le début"],
]

var editable := false

var _rules := MatchRules.new()
var _auto := PartySize.new()
var _values := {}
var _arrows: Array[Button] = []
var _role_buttons := {}
var _game_buttons := {}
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
	for stepper: Array in STEPPERS:
		_add_stepper(rows, stepper[0], stepper[1])
	_add_section(rows, ROLES_HINT)
	var role_grid := GridContainer.new()
	role_grid.columns = 4
	rows.add_child(role_grid)
	for role_id: String in Match.ROLES:
		var button := _toggle(Match.ROLES[role_id]["title"])
		button.name = "AllowRole_" + role_id
		button.pressed.connect(_toggle_role.bind(role_id))
		role_grid.add_child(button)
		_role_buttons[role_id] = button
	_add_section(rows, GAMES_HINT)
	for station: String in MinigameCatalog.POOLS:
		var games: Array = MinigameCatalog.POOLS[station]
		if games.size() < 2:
			continue
		var row := HBoxContainer.new()
		rows.add_child(row)
		var label := Label.new()
		label.text = TaskBoard.STATIONS.get(station, [station])[0]
		label.theme_type_variation = &"SmallLabel"
		label.custom_minimum_size = Vector2(220, 0)
		row.add_child(label)
		for game_id: String in games:
			var button := _toggle(MinigameCatalog.title(game_id))
			button.name = "Game_" + game_id
			button.pressed.connect(_toggle_game.bind(game_id, station))
			row.add_child(button)
			_game_buttons[game_id] = button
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
	for role_id: String in _role_buttons:
		var button := _role_buttons[role_id] as Button
		button.set_pressed_no_signal(_rules.allows_role(role_id))
		button.disabled = not editable
	for game_id: String in _game_buttons:
		var button := _game_buttons[game_id] as Button
		button.set_pressed_no_signal(game_id not in _rules.disabled_games)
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
	if rules.start_upgrade:
		parts.append(SUMMARY_START_UPGRADE)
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


func _add_stepper(rows: VBoxContainer, key: String, title: String) -> void:
	var row := HBoxContainer.new()
	row.name = "Row_" + key
	rows.add_child(row)
	var label := Label.new()
	label.text = title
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


func _toggle(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.toggle_mode = true
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, ROW_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.theme_type_variation = &"SmallButton"
	return button


func _add_section(rows: VBoxContainer, text: String) -> void:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"SmallLabel"
	rows.add_child(label)


func _step(key: String, step: int) -> void:
	if not editable:
		return
	var options := choices(key)
	var data := _rules.to_dict()
	var index := maxi(options.find(data[key]), 0)
	data[key] = options[clampi(index + step, 0, options.size() - 1)]
	_send(data)


func _toggle_role(role_id: String) -> void:
	var data := _rules.to_dict()
	var roles: Array = data["roles"]
	if role_id in roles:
		roles.erase(role_id)
	else:
		roles.append(role_id)
	_send(data)


func _toggle_game(game_id: String, station: String) -> void:
	var data := _rules.to_dict()
	var off: Array = data["disabled_games"]
	if game_id in off:
		off.erase(game_id)
	else:
		var games: Array = MinigameCatalog.POOLS[station]
		var left := games.filter(func(id: String) -> bool: return id not in off and id != game_id)
		if not left.is_empty():
			off.append(game_id)
	_send(data)


func _send(data: Dictionary) -> void:
	if not editable:
		return
	Sfx.play(&"ui_click")
	_rules = MatchRules.from_dict(data)
	show_rules(_rules, editable, _auto)
	rules_changed.emit(data)
