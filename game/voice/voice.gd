extends Node

const SETTINGS: VoiceSettings = preload("res://voice/voice_settings.tres")
const WEB_SCRIPT := "res://voice/voice_web.js"
const SIGNAL_KINDS: Array[String] = ["offer", "answer", "ice"]
const FULL_MIX := {"gain": 1.0, "pan": 0.0}
const SILENT_MIX := {"gain": 0.0, "pan": 0.0}

var muted := false
var volume := 1.0
var transmitting := true
var mic_state := "off"
var ready_peers: PackedInt32Array = []
var relayed := 0

var _web: JavaScriptObject
var _announced := false
var _mix := {}
var _mixing := false


func _ready() -> void:
	add_to_group("dumpable")
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.server_disconnected.connect(_on_disconnected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)


func _process(_delta: float) -> void:
	if _web == null:
		return
	mic_state = str(_web.micState())
	if not _announced and mic_state != "asking" and _is_connected():
		_announced = true
		_announce.rpc_id(1)
	var outbox: Variant = JSON.parse_string(str(_web.takeOutbox()))
	if outbox is Array and _is_connected():
		for message: Dictionary in outbox:
			_relay.rpc_id(1, int(message.to), str(message.kind), str(message.data))
	_web.setMix(JSON.stringify(_peer_mix()))
	_web.setTransmitting(transmitting, muted)


func is_available() -> bool:
	return _web != null


func set_mix(mix: Dictionary) -> void:
	_mix = mix
	_mixing = true


func stop_mixing() -> void:
	_mix = {}
	_mixing = false
	transmitting = true


func set_muted(value: bool) -> void:
	muted = value


func stats() -> Dictionary:
	if _web == null:
		return {}
	var parsed: Variant = JSON.parse_string(str(_web.stats()))
	return parsed if parsed is Dictionary else {}


func dump_state() -> Dictionary:
	return {
		"available": is_available(),
		"mic": mic_state,
		"muted": muted,
		"volume": volume,
		"transmitting": transmitting,
		"ready_peers": ready_peers.size(),
		"relayed": relayed,
		"mixing": _mixing,
	}


func _peer_mix() -> Dictionary:
	var result := {}
	for id in ready_peers:
		if id != multiplayer.get_unique_id():
			var entry: Dictionary = (_mix.get(id, SILENT_MIX) if _mixing else FULL_MIX).duplicate()
			entry["gain"] = float(entry["gain"]) * volume
			result[id] = entry
	return result


func _is_connected() -> bool:
	var peer := multiplayer.multiplayer_peer
	return (
		peer != null
		and not peer is OfflineMultiplayerPeer
		and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED
	)


func _on_connected() -> void:
	if not OS.has_feature("web"):
		return
	if _web == null:
		JavaScriptBridge.eval(FileAccess.get_file_as_string(WEB_SCRIPT), true)
		_web = JavaScriptBridge.get_interface("u237Voice")
	_announced = false
	_web.start(SETTINGS.web_config())


func _on_disconnected() -> void:
	ready_peers = []
	_announced = false
	if _web:
		_web.closeAll()


func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server() and id in ready_peers:
		ready_peers.remove_at(ready_peers.find(id))
		_set_peers.rpc(ready_peers)


@rpc("any_peer", "call_remote", "reliable")
func _announce() -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if id not in ready_peers:
		ready_peers.append(id)
	_set_peers.rpc(ready_peers)


@rpc("authority", "call_remote", "reliable")
func _set_peers(ids: PackedInt32Array) -> void:
	ready_peers = ids
	if _web:
		_web.setPeers(JSON.stringify({"ids": Array(ids), "me": multiplayer.get_unique_id()}))


@rpc("any_peer", "call_remote", "reliable")
func _relay(to: int, kind: String, data: String) -> void:
	var from := multiplayer.get_remote_sender_id()
	if (
		not multiplayer.is_server()
		or kind not in SIGNAL_KINDS
		or data.length() > SETTINGS.max_signal_bytes
		or from not in ready_peers
		or to not in ready_peers
	):
		return
	relayed += 1
	_deliver.rpc_id(to, from, kind, data)


@rpc("authority", "call_remote", "reliable")
func _deliver(from: int, kind: String, data: String) -> void:
	if _web:
		_web.receive(from, kind, data)
