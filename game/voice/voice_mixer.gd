class_name VoiceMixer
extends Node

const PLAYER_PREFIX := "Player"
const HOST_PEER := 1

@export var settings: VoiceSettings

var gains := {}


func _ready() -> void:
	add_to_group("dumpable")


func _exit_tree() -> void:
	Voice.stop_mixing()


func mix(
	listener: Character,
	camera: Camera3D,
	everyone: Array[Character],
	council: bool,
	hears_dead := false
) -> void:
	if listener != null and not listener.is_inside_tree():
		listener = null
	var listener_alive := listener != null and listener.alive
	var ear := camera.global_transform if camera else Transform3D.IDENTITY
	if listener_alive:
		ear.origin = listener.global_position
	gains = {}
	var peers := {}
	for speaker in everyone:
		if speaker == listener or not speaker.is_inside_tree():
			continue
		var offset := speaker.global_position - ear.origin
		var entry := {
			"gain": gain(listener_alive, speaker, offset.length(), council, hears_dead),
			"pan": 0.0 if not speaker.alive else _pan(ear.basis, offset),
		}
		gains[String(speaker.name)] = entry
		var peer := peer_of(speaker)
		if peer > 0:
			peers[peer] = entry
	Voice.set_mix(peers)
	Voice.transmitting = listener == null or listener.form != Character.Form.MONSTER


func gain(
	listener_alive: bool, speaker: Character, distance: float, council: bool, hears_dead := false
) -> float:
	if speaker.form == Character.Form.MONSTER:
		return 0.0
	if not speaker.alive:
		return 0.0 if listener_alive and not hears_dead else 1.0
	if council:
		return 1.0
	return settings.falloff(distance)


func peer_of(character: Character) -> int:
	var node_name := String(character.name)
	if not node_name.begins_with(PLAYER_PREFIX):
		return 0
	var suffix := node_name.trim_prefix(PLAYER_PREFIX)
	if suffix.is_empty():
		return HOST_PEER
	return int(suffix) if suffix.is_valid_int() else 0


func dump_state() -> Dictionary:
	return {"gains": gains}


func _pan(basis: Basis, offset: Vector3) -> float:
	var flat := offset - basis.y * offset.dot(basis.y)
	if flat.length() < 0.01:
		return 0.0
	return clampf(flat.normalized().dot(basis.x), -1.0, 1.0) * settings.pan_strength
