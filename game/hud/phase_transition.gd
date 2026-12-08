class_name PhaseTransition
extends CanvasLayer

const NIGHTFALL := "Le village s'endort"
const DAWN := "Le village se réveille"

@export var lead_seconds := 1.5
@export var hold_seconds := 1.4
@export var fade_seconds := 1.2

var title := ""
var black := 0.0

var _last_phase := DayNightCycle.Phase.DAY
var _card_left := 0.0
var _veil := ColorRect.new()
var _card := VBoxContainer.new()
var _title_label := Label.new()
var _subtitle_label := Label.new()


func _ready() -> void:
	name = "PhaseTransition"
	layer = 3
	add_to_group("dumpable")
	_veil.name = "Veil"
	_veil.color = Color.BLACK
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_veil)
	_card.name = "Card"
	_card.set_anchors_preset(Control.PRESET_FULL_RECT)
	_card.alignment = BoxContainer.ALIGNMENT_CENTER
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	for label in [_title_label, _subtitle_label]:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_card.add_child(label)
	_title_label.theme_type_variation = &"TitleLabel"
	_subtitle_label.theme_type_variation = &"HeaderLabel"
	_apply(0.0, 0.0)


func show_phase(phase: DayNightCycle.Phase, day: int) -> void:
	var previous := _last_phase
	_last_phase = phase
	if phase == previous:
		return
	if phase == DayNightCycle.Phase.NIGHT:
		_start(NIGHTFALL, "Nuit %d" % day)
	elif previous == DayNightCycle.Phase.NIGHT:
		_start(DAWN, "Aube du jour %d" % (day + 1))


func update(delta: float, phase: DayNightCycle.Phase, time_left: float, running: bool) -> void:
	if _card_left > 0.0:
		_card_left = maxf(0.0, _card_left - delta)
		var shown := clampf(_card_left / fade_seconds, 0.0, 1.0)
		_apply(shown, shown)
		if _card_left == 0.0:
			title = ""
		return
	var lead := 0.0
	if running and phase != DayNightCycle.Phase.COUNCIL and time_left < lead_seconds:
		lead = 1.0 - maxf(time_left, 0.0) / lead_seconds
	_apply(lead, 0.0)


func dump_state() -> Dictionary:
	return {"title": title, "black": snappedf(black, 0.01)}


func _start(text: String, subtitle: String) -> void:
	title = text
	_title_label.text = text
	_subtitle_label.text = subtitle
	_card_left = hold_seconds + fade_seconds
	_apply(1.0, 1.0)


func _apply(veil: float, card: float) -> void:
	black = veil
	_veil.modulate.a = veil
	_veil.visible = veil > 0.0
	_card.modulate.a = card
	_card.visible = card > 0.0
