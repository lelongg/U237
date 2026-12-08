extends Node

enum Mode { SOLO, HOST, SERVER, CLIENT }

const SETTINGS: NetSettings = preload("res://net/net_settings.tres")
const ONLINE_MENU := preload("res://net/online_menu.tscn")

var mode := Mode.SOLO
var server_url := ""
var online_url := SETTINGS.server_url
var fell_back := false
var online_offered := false
var room_from_link := ""

var _deadline_ms := 0


func _ready() -> void:
	add_to_group("dumpable")
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_fall_back_to_solo)
	var args := _parse_args()
	var port := int(args.get("port", SETTINGS.port))
	online_url = args.get("server-url", online_url)
	room_from_link = Invite.clean_code(args.get("room", Invite.code_from_page()))
	match args.get("net", ""):
		"server":
			host(port, Mode.SERVER)
		"host":
			host(port, Mode.HOST)
		_:
			var url: String = args.get("join", _url_from_page())
			if not url.is_empty():
				join(url)
			elif not online_url.is_empty() and (OS.has_feature("web") or args.has("online-ui")):
				if room_from_link:
					join(online_url, SETTINGS.wake_timeout)
				online_offered = true
				add_child(ONLINE_MENU.instantiate())


func _process(_delta: float) -> void:
	if (
		is_waiting_for_server()
		and Time.get_ticks_msec() > _deadline_ms + int(SETTINGS.connect_timeout * 1000)
	):
		push_warning("network: no answer from %s, playing solo" % server_url)
		_fall_back_to_solo()


func host(port: int, as_mode: Mode) -> Error:
	var peer := WebSocketMultiplayerPeer.new()
	var err := peer.create_server(port)
	if err != OK:
		push_error("network: cannot listen on port %d (%s)" % [port, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	mode = as_mode
	if mode == Mode.SERVER:
		Engine.max_fps = NetworkTime.tickrate
		Engine.physics_ticks_per_second = NetworkTime.tickrate
	print("network: %s listening on port %d" % [Mode.keys()[mode].to_lower(), port])
	return OK


func join(url: String, patience := 0.0) -> Error:
	server_url = url
	_deadline_ms = Time.get_ticks_msec() + int(patience * 1000)
	return _open_client()


func join_online() -> void:
	if mode != Mode.SOLO or online_url.is_empty():
		return
	fell_back = false
	if join(online_url, SETTINGS.wake_timeout) == OK:
		get_tree().reload_current_scene.call_deferred()


func leave() -> void:
	if mode != Mode.CLIENT:
		return
	print("network: leaving %s" % server_url)
	_go_solo()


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
		"room_from_link": room_from_link,
	}


func _open_client() -> Error:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = SETTINGS.inbound_buffer_size
	var err := peer.create_client(server_url)
	if err != OK:
		push_warning("network: cannot reach %s (%s)" % [server_url, error_string(err)])
		return err
	multiplayer.multiplayer_peer = peer
	mode = Mode.CLIENT
	print("network: joining %s" % server_url)
	return OK


func _on_connected() -> void:
	print("network: connected as peer %d" % multiplayer.get_unique_id())


func _on_connection_failed() -> void:
	if mode != Mode.CLIENT:
		return
	if Time.get_ticks_msec() + SETTINGS.retry_delay * 1000 < _deadline_ms:
		print("network: %s not ready, retrying" % server_url)
		await get_tree().create_timer(SETTINGS.retry_delay).timeout
		if mode == Mode.CLIENT and is_waiting_for_server():
			_open_client()
		return
	_fall_back_to_solo()


func _fall_back_to_solo() -> void:
	if mode == Mode.SOLO:
		return
	fell_back = true
	push_warning("network: lost %s, back to solo" % server_url)
	_go_solo()


func _go_solo() -> void:
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	mode = Mode.SOLO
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
