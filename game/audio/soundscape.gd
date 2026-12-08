class_name Soundscape
extends Node

const PHASE_AMBIENCES := {
	DayNightCycle.Phase.DAY: &"day",
	DayNightCycle.Phase.NIGHT: &"night",
	DayNightCycle.Phase.COUNCIL: &"council",
}
const SILENT_DB := -60.0

@export var settings: AudioSettings
@export var bell_position := Vector3(0, 12, 0)

var ambience: StringName = &""
var stingers_played := 0
var warnings_rung := 0

var _rng := RandomNumberGenerator.new()
var _tween: Tween
var _silent := DisplayServer.get_name() == "headless"
var _warned := false

@onready var layers: Array[AudioStreamPlayer] = [$AmbienceA, $AmbienceB]
@onready var stinger_timer: Timer = $StingerTimer


func _ready() -> void:
	add_to_group("dumpable")
	stinger_timer.timeout.connect(_on_stinger_timer)


func show_phase(phase: DayNightCycle.Phase) -> void:
	var next: StringName = PHASE_AMBIENCES[phase]
	if next == ambience:
		return
	ambience = next
	Sfx.play_at(&"bell", bell_position)
	_crossfade(settings.ambiences.get(next))
	_restart_stingers()


func warn(active: bool) -> bool:
	if not active:
		_warned = false
		return false
	if _warned:
		return false
	_warned = true
	warnings_rung += 1
	Sfx.play(&"bell_warn")
	return true


func stop() -> void:
	ambience = &""
	_crossfade(null)
	stinger_timer.stop()


func active_layer() -> AudioStreamPlayer:
	return layers[0]


func dump_state() -> Dictionary:
	var current := active_layer()
	return {
		"ambience": String(ambience),
		"playing": 1.0 if current.playing else 0.0,
		"volume_db": snappedf(current.volume_db, 0.1),
		"position_s": snappedf(current.get_playback_position(), 0.1),
		"stingers": stingers_played,
		"warnings": warnings_rung,
	}


func _crossfade(stream: AudioStream) -> void:
	layers.reverse()
	var incoming := layers[0]
	var outgoing := layers[1]
	if _tween:
		_tween.kill()
	_tween = create_tween().set_parallel()
	_tween.tween_property(outgoing, "volume_db", SILENT_DB, settings.crossfade_seconds)
	_tween.tween_callback(outgoing.stop).set_delay(settings.crossfade_seconds)
	if stream == null or _silent:
		return
	incoming.stream = stream
	incoming.volume_db = SILENT_DB
	incoming.play()
	_tween.tween_property(
		incoming, "volume_db", settings.ambience_volume_db, settings.crossfade_seconds
	)


func _restart_stingers() -> void:
	if settings.stingers.has(ambience):
		stinger_timer.start(
			_rng.randf_range(settings.stinger_min_seconds, settings.stinger_max_seconds)
		)
	else:
		stinger_timer.stop()


func _on_stinger_timer() -> void:
	if settings.stingers.has(ambience):
		Sfx.play(settings.stingers[ambience])
		stingers_played += 1
	_restart_stingers()
