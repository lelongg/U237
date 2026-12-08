class_name DayNightCycle
extends Node

signal phase_changed(phase: Phase, day: int)

enum Phase { DAY, NIGHT, COUNCIL }

const PHASE_NAMES := {Phase.DAY: "day", Phase.NIGHT: "night", Phase.COUNCIL: "council"}

@export var settings: CycleSettings

var phase := Phase.DAY
var day := 1
var time_left := 0.0
var frozen := false

var _after_council := Phase.DAY


func _ready() -> void:
	add_to_group("dumpable")
	time_left = _duration(phase)
	if multiplayer.is_server():
		set_process(false)
		return
	phase_changed.emit.call_deferred(phase, day)
	if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_request_phase.rpc_id(1)
	else:
		multiplayer.connected_to_server.connect(_request_phase.rpc_id.bind(1))


func _process(delta: float) -> void:
	if frozen:
		return
	time_left -= delta
	if time_left <= 0.0 and multiplayer.is_server():
		skip_to_next_phase()


func start() -> void:
	time_left = _duration(phase)
	set_process(true)
	phase_changed.emit(phase, day)


func skip_to_next_phase() -> void:
	if not multiplayer.is_server():
		return
	match phase:
		Phase.DAY:
			phase = Phase.NIGHT
		Phase.NIGHT:
			phase = Phase.COUNCIL
		Phase.COUNCIL:
			phase = _after_council
			if phase == Phase.DAY:
				day += 1
			_after_council = Phase.DAY
	time_left = _duration(phase)
	phase_changed.emit(phase, day)
	_send_phase(0)


func call_council() -> void:
	if not multiplayer.is_server() or phase == Phase.COUNCIL:
		return
	_after_council = Phase.NIGHT if phase == Phase.DAY else Phase.DAY
	phase = Phase.COUNCIL
	time_left = _duration(phase)
	phase_changed.emit(phase, day)
	_send_phase(0)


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


func _send_phase(peer: int) -> void:
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	if peer == 0:
		_apply_phase.rpc(phase, day, time_left)
	else:
		_apply_phase.rpc_id(peer, phase, day, time_left)


@rpc("any_peer", "call_remote", "reliable")
func _request_phase() -> void:
	if multiplayer.is_server():
		_send_phase(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _apply_phase(new_phase: Phase, new_day: int, remaining: float) -> void:
	time_left = remaining
	if new_phase == phase and new_day == day:
		return
	phase = new_phase
	day = new_day
	phase_changed.emit(phase, day)
