class_name Hud
extends CanvasLayer

signal mic_toggled(muted: bool)

const PHASE_LABELS := {
	DayNightCycle.Phase.DAY: "Jour",
	DayNightCycle.Phase.NIGHT: "Nuit",
	DayNightCycle.Phase.COUNCIL: "Conseil",
}

const HINTS := {
	"work": "Maintenez Travailler près du poste jusqu'au bout : vos tâches chargent votre pouvoir.",
	"night":
	"La nuit tombe, le Rongeur rôde. Qui s'isole est une proie, qui disparaît est suspect.",
	"council": "Le conseil : votez en secret pendant le débat. Le plus désigné monte au bûcher.",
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

@export var notice_seconds := 4.0

var _notice_tween: Tween

@onready var phase_label: Label = %PhaseLabel
@onready var time_label: Label = %TimeLabel
@onready var notice_label: Label = %NoticeLabel
@onready var mutate_button: Button = %MutateButton
@onready var attack_button: Button = %AttackButton
@onready var power_button: Button = %PowerButton
@onready var work_button: Button = %WorkButton
@onready var alarm_button: Button = %AlarmButton
@onready var tasks_label: Label = %TasksLabel
@onready var objective_label: Label = %ObjectiveLabel
@onready var role_button: Button = %RoleButton
@onready var role_card: RoleCard = %RoleCard
@onready var help_button: Button = %HelpButton
@onready var how_to_play: HowToPlay = %HowToPlay
@onready var hint_panel: HintPanel = %HintPanel
@onready var watch_map: WatchMap = %WatchMap
@onready var mic_button: Button = %MicButton


func _ready() -> void:
	add_to_group("dumpable")
	notice_label.modulate.a = 0.0
	mutate_button.pressed.connect(_press_action.bind(&"mutate"))
	attack_button.pressed.connect(_press_action.bind(&"attack"))
	power_button.pressed.connect(_press_action.bind(&"power"))
	alarm_button.pressed.connect(_press_action.bind(&"alarm"))
	work_button.button_down.connect(Input.action_press.bind(&"work"))
	work_button.button_up.connect(Input.action_release.bind(&"work"))
	work_button.hidden.connect(Input.action_release.bind(&"work"))
	role_button.pressed.connect(role_card.show)
	role_button.hide()
	help_button.pressed.connect(how_to_play.open)
	mic_button.toggled.connect(mic_toggled.emit)
	role_card.how_to_play_requested.connect(how_to_play.open)
	show_work(false)
	show_power("")
	show_alarm("")
	show_actions("", false)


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
	notice_label.text = text
	if _notice_tween:
		_notice_tween.kill()
	notice_label.modulate.a = 1.0
	_notice_tween = create_tween()
	_notice_tween.tween_interval(notice_seconds)
	_notice_tween.tween_property(notice_label, "modulate:a", 0.0, 0.5)


func show_actions(mutate_text: String, can_attack: bool) -> void:
	mutate_button.visible = not mutate_text.is_empty()
	mutate_button.text = mutate_text
	attack_button.visible = can_attack


func show_power(text: String) -> void:
	power_button.visible = not text.is_empty()
	power_button.text = text


func show_alarm(text: String) -> void:
	alarm_button.visible = not text.is_empty()
	alarm_button.text = text


func show_watch(torches: Array[Vector2]) -> void:
	watch_map.show_torches(torches)


func show_tasks(text: String) -> void:
	tasks_label.text = text


func show_work(can_work: bool) -> void:
	work_button.visible = can_work
	if can_work:
		hint_panel.offer("work", HINTS["work"])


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


func show_role_card(card: Dictionary) -> void:
	role_card.set_card(card)
	role_button.visible = role_card.has_card()


func dump_state() -> Dictionary:
	return {
		"notice": notice_label.text if notice_label.modulate.a > 0.0 else "",
		"mutate_button": mutate_button.visible,
		"attack_button": attack_button.visible,
		"power_button": power_button.text if power_button.visible else "",
		"work_button": work_button.visible,
		"alarm_button": alarm_button.text if alarm_button.visible else "",
		"watch_torches": watch_map.torches.size() if watch_map.visible else -1,
		"tasks": tasks_label.text,
		"objective": objective_label.text,
		"tasks_lines": tasks_label.text.count("\n") + 1 if tasks_label.text else 0,
		"min_button_px": _smallest_visible_button_side(),
		"mic_button": mic_button.text if mic_button.visible else "",
	}


func _smallest_visible_button_side() -> float:
	var smallest := 0.0
	for button: Button in [
		mutate_button,
		attack_button,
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


func _press_action(action: StringName) -> void:
	Sfx.play(&"ui_click")
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
