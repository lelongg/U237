class_name Hud
extends CanvasLayer

signal task_step(station_id: String)
signal task_score(station_id: String, value: int)
signal mission_step
signal door_toggle
signal search_requested
signal item_used(id: String)
signal mic_toggled(muted: bool)
signal upgrade_chosen(id: String)
signal quit_requested

const PHASE_LABELS := {
	DayNightCycle.Phase.DAY: "Jour",
	DayNightCycle.Phase.NIGHT: "Nuit",
	DayNightCycle.Phase.COUNCIL: "Conseil",
}

const HINTS := {
	"work":
	"Touchez Travailler près du poste et faites la tâche : vos tâches chargent votre pouvoir.",
	"night":
	(
		"Couvre-feu : chacun rentre chez soi. Suivez la colonne de lumière "
		+ "et remplissez votre mission secrète. À l'aube, le crieur nomme ceux qui ont échoué."
	),
	"council":
	(
		"Le conseil : votez en secret pendant le débat, pour brûler ou pour examiner. "
		+ "Le plus désigné monte au bûcher, ou montre s'il porte une marque de morsure."
	),
	"clue":
	"Indice trouvé : il dit où et quand le Rongeur est passé, jamais qui. Recoupez les alibis.",
}

const MIC_LABELS := {
	"on": "Micro",
	"asking": "Micro...",
	"denied": "Micro refusé",
	"unsupported": "Sans micro",
}
const MUTED_LABEL := "Muet"
const WORK_TEXT := "Travailler (T)"
const KEY_BUTTONS := [
	["mutate", "mutate_button"],
	["attack", "attack_button"],
	["bite", "bite_button"],
	["erase", "erase_button"],
	["scream", "scream_button"],
	["power", "power_button"],
	["work", "work_button"],
	["alarm", "alarm_button"],
]
const QUIT_SOLO_TEXT := "Quitter : vous retournez à la salle d'attente."
const QUIT_ONLINE_TEXT := "Quitter : vous quittez le serveur et rejouez en solo."

@export var notice_seconds := 4.0
@export var notice_chars_per_second := 16.0
@export var hint_gap := 6.0
@export var top_width := 420.0
@export var top_width_beside_panel := 320.0

var minigame: TaskMinigamePanel
var upgrade_panel: UpgradePanel

var _notice_tween: Tween
var _minigame_station := ""
var _minigame_steps: Array = []
var _mission_verb := ""
var _door_label := ""
var _search_label := ""
var _item_buttons: Array[Button] = []
var _usable: Array = []
var _can_work := false
var _minigame_game := ""
var _minigame_best := 0
var _right_inset := 0.0
var _covered := false
var _timers := {}

@onready var phase_label: Label = %PhaseLabel
@onready var time_label: Label = %TimeLabel
@onready var notice_label: Label = %NoticeLabel
@onready var notice_box: Control = %NoticeBox
@onready var top: Control = $Top
@onready var mutate_button: Button = %MutateButton
@onready var attack_button: Button = %AttackButton
@onready var bite_button: Button = %BiteButton
@onready var erase_button: Button = %EraseButton
@onready var scream_button: Button = %ScreamButton
@onready var power_button: Button = %PowerButton
@onready var work_button: Button = %WorkButton
@onready var alarm_button: Button = %AlarmButton
@onready var task_list: TaskList = %TaskList
@onready var objective_label: Label = %ObjectiveLabel
@onready var role_button: Button = %RoleButton
@onready var role_card: RoleCard = %RoleCard
@onready var help_button: Button = %HelpButton
@onready var how_to_play: HowToPlay = %HowToPlay
@onready var hint_panel: HintPanel = %HintPanel
@onready var watch_map: WatchMap = %WatchMap
@onready var mic_button: Button = %MicButton
@onready var menu_button: Button = %MenuButton
@onready var quit_panel: Control = %QuitPanel
@onready var quit_text: Label = %QuitText
@onready var resume_button: Button = %ResumeButton
@onready var settings_button: Button = %SettingsButton
@onready var quit_button: Button = %QuitButton


func _ready() -> void:
	add_to_group("dumpable")
	notice_box.modulate.a = 0.0
	mutate_button.pressed.connect(_press_action.bind(&"mutate"))
	attack_button.pressed.connect(_press_action.bind(&"attack"))
	bite_button.pressed.connect(_press_action.bind(&"bite"))
	erase_button.pressed.connect(_press_action.bind(&"erase"))
	scream_button.pressed.connect(_press_action.bind(&"scream"))
	power_button.pressed.connect(_press_action.bind(&"power"))
	alarm_button.pressed.connect(_press_action.bind(&"alarm"))
	minigame = TaskMinigamePanel.new()
	minigame.name = "TaskMinigame"
	add_child(minigame)
	minigame.step_done.connect(task_step.emit)
	minigame.score_done.connect(task_score.emit)
	upgrade_panel = UpgradePanel.new()
	upgrade_panel.name = "UpgradePanel"
	add_child(upgrade_panel)
	upgrade_panel.chosen.connect(upgrade_chosen.emit)
	work_button.pressed.connect(_on_work_pressed)
	role_button.pressed.connect(role_card.show)
	role_button.hide()
	help_button.pressed.connect(how_to_play.open)
	mic_button.toggled.connect(mic_toggled.emit)
	role_card.how_to_play_requested.connect(how_to_play.open)
	menu_button.pressed.connect(toggle_quit_panel)
	resume_button.pressed.connect(quit_panel.hide)
	settings_button.pressed.connect(_on_settings_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	for button: BaseButton in _juiced_buttons():
		ButtonJuice.attach(button)
	for button: Button in [mutate_button, attack_button, bite_button, erase_button, power_button]:
		_timers[button] = PowerTimer.attach(button)
	show_work(false)
	show_night_action("", [], "", "")
	show_power("")
	show_alarm("")
	show_actions("", false)
	show_mue_extras(false, "")


func show_phase(phase: DayNightCycle.Phase, day: int) -> void:
	phase_label.text = "%s %d" % [PHASE_LABELS[phase], day]
	if phase == DayNightCycle.Phase.NIGHT:
		hint_panel.offer("night", HINTS["night"])
	elif phase == DayNightCycle.Phase.COUNCIL:
		hint_panel.offer("council", HINTS["council"])


func show_time(seconds: float) -> void:
	var s := maxi(0, ceili(seconds))
	time_label.text = "%d:%02d" % [s / 60, s % 60]


func notify(text: String) -> void:
	Sfx.play(&"ui_notice")
	notice_label.text = KeyHints.text(text)
	if _notice_tween:
		_notice_tween.kill()
	notice_box.show()
	notice_box.modulate.a = 1.0
	_notice_tween = create_tween()
	_notice_tween.tween_interval(maxf(notice_seconds, text.length() / notice_chars_per_second))
	_notice_tween.tween_property(notice_box, "modulate:a", 0.0, 0.5)


func show_actions(
	mutate_text: String,
	can_attack: bool,
	mutate_ready := true,
	mutate_timer: Array = [],
	attack_timer: Array = []
) -> void:
	mutate_button.visible = not mutate_text.is_empty()
	mutate_button.disabled = not mutate_ready
	_set_timed(mutate_button, mutate_text, mutate_timer)
	attack_button.visible = can_attack
	_set_timed(attack_button, "Attaquer (E)", attack_timer)
	attack_button.disabled = not attack_timer.is_empty()
	_set_timed(bite_button, "Mordre (V)", attack_timer)
	bite_button.disabled = not attack_timer.is_empty()


func show_mue_extras(
	can_bite: bool, erase_text: String, can_scream := false, erase_timer: Array = []
) -> void:
	scream_button.visible = can_scream
	bite_button.visible = can_bite
	erase_button.visible = not erase_text.is_empty()
	erase_button.disabled = not erase_timer.is_empty()
	_set_timed(erase_button, erase_text, erase_timer)


func show_power(text: String, ready := true, timer: Array = []) -> void:
	power_button.visible = not text.is_empty()
	power_button.disabled = not ready
	_set_timed(power_button, text, timer)


func show_alarm(text: String) -> void:
	alarm_button.visible = not text.is_empty()
	alarm_button.text = KeyHints.text(text)


func show_watch(torches: Array[Vector2], trail: Array[Vector2] = []) -> void:
	watch_map.show_torches(torches, trail)


func show_tasks(text: String, targets: Array = []) -> void:
	task_list.show_rows(text, targets)


func show_work(can_work: bool, station_id := "", steps: Array = [], game := "", best := 0) -> void:
	_can_work = can_work
	_minigame_best = best
	_minigame_station = station_id if not MinigameCatalog.pool(station_id).is_empty() else ""
	_minigame_steps = steps
	_minigame_game = game
	minigame.sync(_minigame_station, steps)
	if can_work:
		hint_panel.offer("work", HINTS["work"])


func show_night_action(
	verb: String, steps: Array, door: String, search := "", usable: Array = []
) -> void:
	_show_items(usable)
	_mission_verb = verb
	_door_label = door
	_search_label = search
	var idle := _minigame_station.is_empty()
	var door_shown := not door.is_empty() and idle
	var search_shown := not search.is_empty() and idle
	work_button.visible = _can_work or not verb.is_empty() or door_shown or search_shown
	if not verb.is_empty():
		work_button.text = KeyHints.text(
			"%s (T) %d/%d" % [verb, steps[0], steps[1]] if steps.size() == 2 else verb
		)
	elif search_shown:
		work_button.text = KeyHints.text(search)
	elif door_shown:
		work_button.text = KeyHints.text(door)
	else:
		work_button.text = KeyHints.text(WORK_TEXT)


func _show_items(usable: Array) -> void:
	_usable = usable
	while _item_buttons.size() < usable.size():
		var button := Button.new()
		button.name = "ItemButton%d" % _item_buttons.size()
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = power_button.custom_minimum_size
		button.size_flags_vertical = power_button.size_flags_vertical
		var index := _item_buttons.size()
		button.pressed.connect(_use_item.bind(index))
		$Actions.add_child(button)
		$Actions.move_child(button, work_button.get_index())
		ButtonJuice.attach(button)
		_item_buttons.append(button)
	for i in _item_buttons.size():
		_item_buttons[i].visible = i < usable.size()
		if i < usable.size():
			_item_buttons[i].text = KeyHints.text(usable[i][1])


func show_clues_found(count: int) -> void:
	if count > 0:
		hint_panel.offer("clue", HINTS["clue"])


func show_objective(text: String) -> void:
	objective_label.text = text


func show_voice(available: bool, mic: String, muted: bool) -> void:
	mic_button.visible = available
	mic_button.disabled = mic != "on"
	mic_button.set_pressed_no_signal(muted)
	mic_button.text = MUTED_LABEL if muted and mic == "on" else MIC_LABELS.get(mic, "Micro")


func show_upgrades(state: Dictionary) -> void:
	upgrade_panel.sync(state)


func show_role_card(card: Dictionary) -> void:
	role_card.set_card(card)
	role_button.visible = role_card.has_card()


func dump_state() -> Dictionary:
	return {
		"notice": notice_label.text if notice_box.modulate.a > 0.0 else "",
		"key_hints": not KeyHints.touch,
		"shown": visible,
		"tasks_shown": task_list.visible,
		"top_right": roundf(top.get_global_rect().end.x),
		"mutate_button": mutate_button.visible and not mutate_button.disabled,
		"mutate_text": _label_of(mutate_button) if mutate_button.visible else "",
		"attack_button": attack_button.visible,
		"bite_button": bite_button.visible,
		"erase_button": _usable_label(erase_button),
		"scream_button": scream_button.visible,
		"power_button": _usable_label(power_button),
		"power_shown": _label_of(power_button) if power_button.visible else "",
		"work_button": work_button.visible,
		"work_text": work_button.text if work_button.visible else "",
		"mission_verb": _mission_verb,
		"item_buttons": _usable.map(func(u: Array) -> String: return u[1]),
		"minigame": minigame.visible,
		"alarm_button": alarm_button.text if alarm_button.visible else "",
		"watch_torches": watch_map.torches.size() if watch_map.visible else -1,
		"tasks": task_list.text,
		"compass": task_list.directions(),
		"objective": objective_label.text,
		"tasks_lines": task_list.text.count("\n") + 1 if task_list.text else 0,
		"min_button_px": _smallest_visible_button_side(),
		"mic_button": mic_button.text if mic_button.visible else "",
		"quit_panel": quit_panel.visible,
		"button_pops": ButtonJuice.pops,
		"button_punches": ButtonJuice.punches,
		"power_scale": snappedf(power_button.scale.x, 0.01),
		"timers": _timer_dump(),
	}


func _set_timed(button: Button, text: String, timer: Array) -> void:
	var overlay: PowerTimer = _timers[button]
	overlay.show_timer(timer)
	var left := overlay.left if overlay.total > 0.0 else 0.0
	button.text = PowerTimer.seconds_text(KeyHints.text(text), left)


func _label_of(button: Button) -> String:
	return button.text.get_slice("\n", 0)


func _usable_label(button: Button) -> String:
	return _label_of(button) if button.visible and not button.disabled else ""


func _timer_dump() -> Dictionary:
	var out := {}
	for button: Button in _timers:
		var overlay: PowerTimer = _timers[button]
		if button.visible and overlay.total > 0.0 and overlay.left > 0.0:
			out[String(button.name)] = {
				"left": snappedf(overlay.left, 0.1),
				"fraction": snappedf(overlay.fraction(), 0.01),
				"active": overlay.active,
			}
	return out


func _smallest_visible_button_side() -> float:
	var smallest := 0.0
	for button: Button in [
		mutate_button,
		attack_button,
		bite_button,
		erase_button,
		scream_button,
		power_button,
		work_button,
		role_button,
		help_button,
		mic_button
	]:
		if button.is_visible_in_tree():
			var side := minf(button.size.x, button.size.y)
			smallest = side if smallest == 0.0 else minf(smallest, side)
	return smallest


func open_minigame() -> void:
	if not _minigame_station.is_empty():
		minigame.open(_minigame_station, _minigame_steps, _minigame_game, _minigame_best)


func toggle_quit_panel() -> void:
	quit_text.text = QUIT_ONLINE_TEXT if Network.mode == Network.Mode.CLIENT else QUIT_SOLO_TEXT
	quit_panel.visible = not quit_panel.visible


func _juiced_buttons() -> Array[BaseButton]:
	return [
		mutate_button,
		attack_button,
		bite_button,
		erase_button,
		scream_button,
		power_button,
		work_button,
		alarm_button,
	]


func _process(_delta: float) -> void:
	hint_panel.paused = (
		_covered
		or minigame.visible
		or upgrade_panel.is_open()
		or role_card.visible
		or how_to_play.visible
		or quit_panel.visible
	)
	_place_hint()


func set_layout(covered: bool, pixels: float) -> void:
	_covered = covered
	$Actions.visible = pixels <= 0.0
	if is_equal_approx(pixels, _right_inset):
		return
	_right_inset = pixels
	upgrade_panel.set_right_inset(pixels)
	var width := top_width
	var center := 0.0
	if pixels > 0.0:
		var view := get_viewport().get_visible_rect().size.x
		var left := hint_gap
		for button: Control in $TopLeft.get_children():
			if button.visible:
				left = maxf(left, button.get_global_rect().end.x + hint_gap)
		width = minf(top_width_beside_panel, view - pixels - left)
		center = (left + view - pixels) / 2.0 - view / 2.0
	top.offset_left = center - width / 2.0
	top.offset_right = center + width / 2.0


func _place_hint() -> void:
	if not hint_panel.visible:
		return
	var box := top.get_global_rect()
	var bottom := box.position.y
	for child: Control in top.get_children():
		if child.visible and child.modulate.a > 0.0:
			bottom = maxf(bottom, child.get_global_rect().end.y)
	hint_panel.size = Vector2(box.size.x, 0.0)
	hint_panel.global_position = Vector2(box.position.x, bottom + hint_gap)


func _input(event: InputEvent) -> void:
	if KeyHints.track(event):
		role_card.refresh()
	for pair: Array in KEY_BUTTONS:
		if event.is_action_pressed(pair[0]) and not event.is_echo():
			ButtonJuice.punch(get(pair[1]))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("work"):
		_on_work_pressed()
	elif event.is_action_pressed("use_item"):
		_use_item(0)
	elif event.is_action_pressed("ui_cancel"):
		toggle_quit_panel()
		get_viewport().set_input_as_handled()


func _on_settings_pressed() -> void:
	quit_panel.hide()
	Settings.open_panel()


func _on_quit_pressed() -> void:
	quit_panel.hide()
	quit_requested.emit()


func _on_work_pressed() -> void:
	if not _mission_verb.is_empty():
		Sfx.play(&"ui_click")
		mission_step.emit()
	elif not _minigame_station.is_empty():
		open_minigame()
	elif not _search_label.is_empty():
		Sfx.play(&"ui_click")
		search_requested.emit()
	elif not _door_label.is_empty():
		Sfx.play(&"ui_click")
		door_toggle.emit()


func _use_item(index: int) -> void:
	if index < _usable.size():
		Sfx.play(&"ui_click")
		item_used.emit(_usable[index][0])


func _press_action(action: StringName) -> void:
	Sfx.play(&"ui_click")
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
