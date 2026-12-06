class_name Hud
extends CanvasLayer

const PHASE_LABELS := {
	DayNightCycle.Phase.DAY: "Jour",
	DayNightCycle.Phase.NIGHT: "Nuit",
	DayNightCycle.Phase.COUNCIL: "Conseil",
}

@export var notice_seconds := 4.0

var _notice_tween: Tween

@onready var phase_label: Label = %PhaseLabel
@onready var time_label: Label = %TimeLabel
@onready var notice_label: Label = %NoticeLabel
@onready var mutate_button: Button = %MutateButton
@onready var attack_button: Button = %AttackButton
@onready var power_button: Button = %PowerButton


func _ready() -> void:
	add_to_group("dumpable")
	notice_label.modulate.a = 0.0
	mutate_button.pressed.connect(_press_action.bind(&"mutate"))
	attack_button.pressed.connect(_press_action.bind(&"attack"))
	power_button.pressed.connect(_press_action.bind(&"power"))
	show_power("")
	show_actions("", false)


func show_phase(phase: DayNightCycle.Phase, day: int) -> void:
	phase_label.text = "%s %d" % [PHASE_LABELS[phase], day]


func show_time(seconds: float) -> void:
	var s := maxi(0, ceili(seconds))
	time_label.text = "%d:%02d" % [s / 60, s % 60]


func notify(text: String) -> void:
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


func dump_state() -> Dictionary:
	return {
		"notice": notice_label.text if notice_label.modulate.a > 0.0 else "",
		"mutate_button": mutate_button.visible,
		"attack_button": attack_button.visible,
		"power_button": power_button.text if power_button.visible else "",
	}


func _press_action(action: StringName) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
