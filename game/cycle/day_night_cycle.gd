class_name DayNightCycle
extends Node

signal phase_changed(phase: Phase, day: int)

enum Phase { DAY, NIGHT, COUNCIL }

const PHASE_NAMES := {Phase.DAY: "day", Phase.NIGHT: "night", Phase.COUNCIL: "council"}

@export var settings: CycleSettings

var phase := Phase.DAY
var day := 1
var time_left := 0.0


func _ready() -> void:
	add_to_group("dumpable")
	time_left = _duration(phase)
	phase_changed.emit.call_deferred(phase, day)


func _process(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		skip_to_next_phase()


func skip_to_next_phase() -> void:
	match phase:
		Phase.DAY:
			phase = Phase.NIGHT
		Phase.NIGHT:
			phase = Phase.COUNCIL
		Phase.COUNCIL:
			phase = Phase.DAY
			day += 1
	time_left = _duration(phase)
	phase_changed.emit(phase, day)


func phase_name() -> String:
	return PHASE_NAMES[phase]


func dump_state() -> Dictionary:
	return {"phase": phase_name(), "day": day, "time_left": snappedf(time_left, 0.1)}


func _duration(p: Phase) -> float:
	match p:
		Phase.NIGHT:
			return settings.night_seconds
		Phase.COUNCIL:
			return settings.council_seconds
	return settings.day_seconds
