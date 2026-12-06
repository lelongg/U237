extends Node

enum Mode { SOLO, HOST, SERVER, CLIENT }

const SETTINGS: NetSettings = preload("res://net/net_settings.tres")

var mode := Mode.SOLO
var server_url := ""
var fell_back := false

var _timeout: SceneTreeTimer


func _ready() -> void:
	add_to_group("dumpable")
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_fall_back_to_solo)
	multiplayer.server_disconnected.connect(_fall_back_to_solo)
	var args := _parse_args()
	var port := int(args.get("port", SETTINGS.port))
	match args.get("net", ""):
		"server":
			host(port, Mode.SERVER)
		"host":
			host(port, Mode.HOST)
		_:
			var url: String = args.get("join", _url_from_page())
			if url.is_empty() and OS.has_feature("web"):
				url = SETTINGS.server_url
			if not url.is_empty():
				join(url)


func host(port: int, as_mode: Mode) -> Error:
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		push_error("network: cannot listen on port %d (%s)" % [port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	mode = as_mode
	print("network: %s listening on port %d" % [Mode.keys()[mode].to_lower(), port])
	return OK


func join(url: String) -> Error:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = SETTINGS.inbound_buffer_size
	var err := peer.create_client(url)
	if err != OK:
		push_warning("network: cannot reach %s (%s)" % [url, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	server_url = url
	_timeout = get_tree().create_timer(SETTINGS.connect_timeout)
	_timeout.timeout.connect(_on_connect_timeout)
	print("network: joining %s" % url)
	return OK


func is_online() -> bool:
	return mode != Mode.SOLO


func has_local_player() -> bool:
	return mode != Mode.SERVER


func is_waiting_for_server() -> bool:
	return (
		mode == Mode.CLIENT
		and (
			multiplayer.multiplayer_peer.get_connection_status()
			!= MultiplayerPeer.CONNECTION_CONNECTED
		)
	)


func dump_state() -> Dictionary:
	return {
		"mode": Mode.keys()[mode].to_lower(),
		"peer_id": multiplayer.get_unique_id(),
		"peers": multiplayer.get_peers().size(),
		"connected": is_online() and not is_waiting_for_server(),
		"fell_back": fell_back,
	}


func _on_connected() -> void:
	print("network: connected as peer %d" % multiplayer.get_unique_id())


func _on_connect_timeout() -> void:
	if is_waiting_for_server():
		push_warning("network: no answer from %s, playing solo" % server_url)
		_fall_back_to_solo()


func _fall_back_to_solo() -> void:
	if mode == Mode.SOLO:
		return
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.SOLO
	fell_back = true
	push_warning("network: lost %s, back to solo" % server_url)
	get_tree().reload_current_scene.call_deferred()


func _url_from_page() -> String:
	if not OS.has_feature("web"):
		return ""
	var value: Variant = JavaScriptBridge.eval(
		"new URLSearchParams(window.location.search).get('server') || ''", true
	)
	return str(value) if value != null else ""


func _parse_args() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv := arg.substr(2).split("=", true, 1)
			result[kv[0]] = kv[1]
	return result
