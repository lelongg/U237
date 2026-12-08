extends Node

enum Mode { SOLO, HOST, SERVER, CLIENT }
enum Intent { ANY, CREATE, JOIN }

const SETTINGS: NetSettings = preload("res://net/net_settings.tres")
const ONLINE_MENU := preload("res://net/online_menu.tscn")
const UNREACHABLE_TEXT := "Serveur injoignable. Réessayez dans un instant ou jouez seul."
const LOST_TEXT := "Connexion perdue avec le salon %s. Touchez Rejoindre pour y revenir."

var mode := Mode.SOLO
var server_url := ""
var online_url := SETTINGS.server_url
var fell_back := false
var online_offered := false
var room_from_link := ""
var intent := Intent.ANY
var wanted_room := ""
var solo_chosen := false
var notice := ""
var current_room := ""
var reconnecting := false
var rejoins := 0
var auto_rejoin_done := false

var _deadline_ms := 0


func _ready() -> void:
	add_to_group("dumpable")
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_lost)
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
				online_offered = true
				if room_from_link:
					join_room(room_from_link)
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
	peer.handshake_timeout = SETTINGS.handshake_timeout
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


func create_room() -> void:
	_join_online(Intent.CREATE, "")


func join_room(code: String) -> void:
	var clean := Invite.clean_code(code)
	if clean.is_empty():
		return
	_join_online(Intent.JOIN, clean)


func play_solo() -> void:
	solo_chosen = true
	notice = ""


func go_home() -> void:
	solo_chosen = false
	if mode == Mode.CLIENT:
		leave()
	else:
		get_tree().reload_current_scene.call_deferred()


func home_offered() -> bool:
	return online_offered and mode == Mode.SOLO and not solo_chosen


func refuse(text: String) -> void:
	if mode != Mode.CLIENT:
		return
	print("network: refused by %s (%s)" % [server_url, text])
	notice = text
	current_room = ""
	reconnecting = false
	_go_solo()


func leave() -> void:
	if mode != Mode.CLIENT:
		return
	print("network: leaving %s" % server_url)
	current_room = ""
	reconnecting = false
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
		"intent": Intent.keys()[intent].to_lower(),
		"wanted_room": wanted_room,
		"home": home_offered(),
		"notice": notice,
		"current_room": current_room,
		"reconnecting": reconnecting,
		"rejoins": rejoins,
	}


func _join_online(how: Intent, code: String) -> void:
	if mode != Mode.SOLO or online_url.is_empty():
		return
	fell_back = false
	notice = ""
	solo_chosen = false
	intent = how
	wanted_room = code
	if join(online_url, SETTINGS.wake_timeout) == OK:
		get_tree().reload_current_scene.call_deferred()


func _open_client() -> Error:
	var peer := WebSocketMultiplayerPeer.new()
	peer.inbound_buffer_size = SETTINGS.inbound_buffer_size
	peer.handshake_timeout = SETTINGS.handshake_timeout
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


func _on_server_lost() -> void:
	if mode != Mode.CLIENT:
		return
	if current_room.is_empty() or reconnecting:
		_fall_back_to_solo()
		return
	print("network: lost %s, rejoining room %s" % [server_url, current_room])
	multiplayer.multiplayer_peer.close()
	reconnecting = true
	rejoins += 1
	intent = Intent.JOIN
	wanted_room = current_room
	if join(server_url, SETTINGS.wake_timeout) == OK:
		get_tree().reload_current_scene.call_deferred()
	else:
		_fall_back_to_solo()


func _fall_back_to_solo() -> void:
	if mode == Mode.SOLO:
		return
	fell_back = true
	notice = LOST_TEXT % current_room if reconnecting else UNREACHABLE_TEXT
	reconnecting = false
	current_room = ""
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
