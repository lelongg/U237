class_name Hud
extends CanvasLayer

const PHASE_LABELS := {
	DayNightCycle.Phase.DAY: "Jour",
	DayNightCycle.Phase.NIGHT: "Nuit",
	DayNightCycle.Phase.COUNCIL: "Conseil",
}

@onready var phase_label: Label = %PhaseLabel
@onready var time_label: Label = %TimeLabel


func show_phase(phase: DayNightCycle.Phase, day: int) -> void:
	phase_label.text = "%s %d" % [PHASE_LABELS[phase], day]


func show_time(seconds: float) -> void:
	var s := maxi(0, ceili(seconds))
	time_label.text = "%d:%02d" % [s / 60, s % 60]
