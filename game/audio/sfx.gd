extends Node

const SETTINGS := preload("res://audio/audio_settings.tres")

var settings: AudioSettings = SETTINGS

var _rng := RandomNumberGenerator.new()
var _played: Dictionary[StringName, int] = {}
var _last: StringName = &""
var _silent := DisplayServer.get_name() == "headless"


func _ready() -> void:
	add_to_group("dumpable")
	for bus_name in settings.bus_volumes_db:
		var index := AudioServer.get_bus_index(bus_name)
		if index >= 0:
			AudioServer.set_bus_volume_db(index, settings.bus_volumes_db[bus_name])


func play(id: StringName) -> void:
	var cue := _cue(id)
	if cue == null or _silent:
		return
	var player := AudioStreamPlayer.new()
	_setup(player, cue)
	add_child(player)
	player.play()


func play_at(id: StringName, at: Vector3) -> void:
	var cue := _cue(id)
	if cue == null or _silent:
		return
	var player := AudioStreamPlayer3D.new()
	_setup(player, cue)
	player.unit_size = cue.unit_size
	player.max_distance = cue.max_distance
	player.position = at
	add_child(player)
	player.play()


func broadcast_at(id: StringName, at: Vector3) -> void:
	play_at(id, at)
	if multiplayer.is_server() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_play_remote.rpc(id, at)


func broadcast(id: StringName) -> void:
	play(id)
	if multiplayer.is_server() and not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_play_remote_everywhere.rpc(id)


func play_on(player: Node, id: StringName) -> void:
	var cue := _cue(id)
	if cue == null or _silent:
		return
	player.stream = cue.pick(_rng)
	player.bus = cue.bus
	player.volume_db = cue.volume_db
	player.pitch_scale = cue.pick_pitch(_rng)
	player.play()


func count(id: StringName) -> int:
	return _played.get(id, 0)


func dump_state() -> Dictionary:
	var buses := {}
	for i in AudioServer.bus_count:
		buses[AudioServer.get_bus_name(i)] = snappedf(AudioServer.get_bus_volume_db(i), 0.1)
	var active := 0
	for child in get_children():
		if child.playing:
			active += 1
	return {"played": _played.duplicate(), "last": String(_last), "active": active, "buses": buses}


func _cue(id: StringName) -> SoundCue:
	var cue: SoundCue = settings.cues.get(id)
	if cue == null:
		push_warning("Sfx: unknown cue %s" % id)
		return null
	_played[id] = _played.get(id, 0) + 1
	_last = id
	return cue


func _setup(player: Node, cue: SoundCue) -> void:
	player.stream = cue.pick(_rng)
	player.bus = cue.bus
	player.volume_db = cue.volume_db
	player.pitch_scale = cue.pick_pitch(_rng)
	player.finished.connect(player.queue_free)


@rpc("authority", "call_remote", "reliable")
func _play_remote(id: StringName, at: Vector3) -> void:
	play_at(id, at)


@rpc("authority", "call_remote", "reliable")
func _play_remote_everywhere(id: StringName) -> void:
	play(id)
