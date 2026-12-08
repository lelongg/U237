class_name Lobby
extends Node

signal changed

enum State { WAITING, COUNTDOWN, PLAYING }

const STATE_NAMES := {
	State.WAITING: "waiting", State.COUNTDOWN: "countdown", State.PLAYING: "playing"
}
const SETTINGS: LobbySettings = preload("res://lobby/lobby_settings.tres")
const LEVEL_SCENE := preload("res://scenes/main.tscn")
const LOADING_SCENE := preload("res://ui/loading/loading_screen.tscn")
const PROFILE_PATH := "user://profile.cfg"
const DEFAULT_NAME := "Joueur %d"
const HOST_PEER := 1
const RANDOM_ROLE := ""
const HOST_PREPARING := "L'hôte prépare la partie"
const PREPARING_BROADCAST_SECONDS := 0.5

@export var level_root: Node

var state := State.WAITING
var countdown := 0.0
var matches := 0
var host := 0
var last_result := ""
var players := {}
var local_name := ""
var room_code := ""
var invite_status := ""

var min_characters := SETTINGS.min_characters

var _next_order := 0
var _autostart := 0
var _return_left := -1.0
var _code_rng := RandomNumberGenerator.new()
var _rehearsal: LevelRehearsal
var _launch_pending := false
var _pending_fill := true
var _loading: LoadingScreen
var _level_resources: Array = []
var _host_preparing := -1.0
var _preparing_broadcast_left := 0.0

@onready var panel: LobbyPanel = $LobbyPanel


func _ready() -> void:
	add_to_group("dumpable")
	_load_profile()
	panel.name_submitted.connect(set_player_name)
	panel.ready_toggled.connect(set_ready)
	panel.start_pressed.connect(start)
	panel.role_chosen.connect(set_role)
	panel.invite_pressed.connect(invite)
	panel.leave_pressed.connect(Network.leave)
	panel.online_pressed.connect(Network.join_online)
	changed.connect(panel.refresh.bind(self))
	level_root.child_entered_tree.connect(_on_level_added)
	_loading = LOADING_SCENE.instantiate() as LoadingScreen
	_loading.visible = false
	add_child(_loading)
	_start_rehearsal.call_deferred()
	if not multiplayer.is_server():
		if (
			multiplayer.multiplayer_peer.get_connection_status()
			== MultiplayerPeer.CONNECTION_CONNECTED
		):
			_send_profile()
		else:
			multiplayer.connected_to_server.connect(_send_profile)
		changed.emit()
		return
	_autostart = int(_user_args().get("autostart", "0"))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if Network.has_local_player():
		_add_player(HOST_PEER, local_name)
	_check_autostart()
	changed.emit()


func _process(delta: float) -> void:
	if _launch_pending and _rehearsal:
		_loading.show_progress(_rehearsal.progress(), _rehearsal.stage())
		_preparing_broadcast_left -= delta
		if _preparing_broadcast_left <= 0.0:
			_preparing_broadcast_left = PREPARING_BROADCAST_SECONDS
			_broadcast()
	if state == State.COUNTDOWN:
		countdown = maxf(countdown - delta, 0.0)
		panel.refresh(self)
		if countdown <= 0.0 and multiplayer.is_server():
			_launch()
	elif _return_left >= 0.0 and multiplayer.is_server():
		_return_left -= delta
		if _return_left < 0.0:
			back_to_lobby()


func set_player_name(value: String) -> void:
	local_name = _clean_name(value)
	_save_profile()
	if multiplayer.is_server():
		_rename(multiplayer.get_unique_id(), local_name)
	else:
		_request_name.rpc_id(1, local_name)


func set_ready(value: bool) -> void:
	if multiplayer.is_server():
		_set_ready(multiplayer.get_unique_id(), value)
	else:
		_request_ready.rpc_id(1, value)


func set_role(role_id: String) -> void:
	if multiplayer.is_server():
		_set_role(multiplayer.get_unique_id(), role_id)
	else:
		_request_role.rpc_id(1, role_id)


func invite() -> void:
	if room_code.is_empty():
		return
	var url := Invite.link(room_code)
	invite_status = Invite.share(room_code, url)
	panel.show_invite(Invite.message(room_code, url), invite_status)


func role_holder(role_id: String) -> int:
	if not Match.ROLES.has(role_id):
		return 0
	for peer: int in players:
		if players[peer].get("role", RANDOM_ROLE) == role_id:
			return peer
	return 0


func start() -> void:
	if multiplayer.is_server():
		_try_start(multiplayer.get_unique_id())
	else:
		_request_start.rpc_id(1)


func set_min_characters(value: int) -> void:
	if multiplayer.is_server():
		min_characters = clampi(value, 1, Network.SETTINGS.max_players)
		_broadcast()


func back_to_lobby() -> void:
	if not multiplayer.is_server():
		return
	_return_left = -1.0
	state = State.WAITING
	for child in level_root.get_children():
		level_root.remove_child(child)
		child.queue_free()
	_broadcast()


func leave_match() -> void:
	if Network.mode == Network.Mode.CLIENT:
		Network.leave()
	else:
		back_to_lobby()


func is_solo() -> bool:
	return multiplayer.multiplayer_peer is OfflineMultiplayerPeer


func is_local_host() -> bool:
	return host == multiplayer.get_unique_id()


func local_player() -> Dictionary:
	return players.get(multiplayer.get_unique_id(), {})


func is_spectating() -> bool:
	return state == State.PLAYING and local_player().get("spectator", true)


func bots_needed() -> int:
	var count := players.values().filter(func(p: Dictionary) -> bool: return not p["spectator"])
	return maxi(min_characters - count.size(), 0)


func dump_state() -> Dictionary:
	var ready_count := players.values().filter(func(p: Dictionary) -> bool: return p["ready"])
	return {
		"state": STATE_NAMES[state],
		"players": players.size(),
		"ready": ready_count.size(),
		"matches": matches,
		"host": is_local_host(),
		"spectating": is_spectating(),
		"panel_visible": panel.is_shown(),
		"name": local_player().get("name", ""),
		"role": local_player().get("role", RANDOM_ROLE),
		"roles": _taken_roles(),
		"last_result": last_result,
		"room_code": room_code,
		"invite_visible": panel.invite_button.is_visible_in_tree(),
		"online_visible": panel.online_button.is_visible_in_tree(),
		"leave_text": panel.leave_button.text,
		"online_in_frame": panel.online_in_frame(),
		"invite_status": invite_status,
		"rehearsing": _rehearsal != null,
		"host_preparing": _host_preparing,
		"loading_visible": _loading.visible,
	}


func _taken_roles() -> Dictionary:
	var taken := {}
	for p: Dictionary in players.values():
		var role_id: String = p.get("role", RANDOM_ROLE)
		if Match.ROLES.has(role_id):
			taken[role_id] = p["name"]
	return taken


func _on_peer_connected(peer: int) -> void:
	if players.size() >= mini(Network.SETTINGS.max_players, Match.ROLES.size()):
		push_warning("lobby: full, refusing peer %d" % peer)
		multiplayer.multiplayer_peer.disconnect_peer(peer)
		return
	_add_player(peer, "")
	_check_autostart()


func _on_peer_disconnected(peer: int) -> void:
	if not players.erase(peer):
		return
	_elect_host()
	if players.is_empty() and state != State.WAITING:
		back_to_lobby.call_deferred()
		return
	if state == State.WAITING:
		_start_if_all_ready()
	_broadcast()


func _add_player(peer: int, wanted: String) -> void:
	if players.is_empty():
		_code_rng.randomize()
		room_code = Invite.new_code(_code_rng)
	var slot := _free_slot()
	players[peer] = {
		"name": wanted if wanted else DEFAULT_NAME % (slot + 1),
		"slot": slot,
		"ready": false,
		"role": RANDOM_ROLE,
		"order": _next_order,
		"spectator": state != State.WAITING,
	}
	_next_order += 1
	_elect_host()
	_broadcast()


func _free_slot() -> int:
	var taken := players.values().map(func(p: Dictionary) -> int: return p["slot"])
	var slot := 0
	while slot in taken:
		slot += 1
	return slot


func _elect_host() -> void:
	host = 0
	var first := -1
	for peer: int in players:
		if first < 0 or players[peer]["order"] < first:
			first = players[peer]["order"]
			host = peer


func _rename(peer: int, value: String) -> void:
	if not players.has(peer):
		return
	var clean := _clean_name(value)
	if clean:
		players[peer]["name"] = clean
		_broadcast()


func _set_ready(peer: int, value: bool) -> void:
	if state != State.WAITING or not players.has(peer):
		return
	players[peer]["ready"] = value
	_start_if_all_ready()
	_broadcast()


func _set_role(peer: int, role_id: String) -> void:
	if state != State.WAITING or not players.has(peer):
		return
	var known := role_id == RANDOM_ROLE or Match.ROLES.has(role_id)
	var holder := role_holder(role_id)
	if not known or (holder != 0 and holder != peer):
		_broadcast()
		return
	players[peer]["role"] = role_id
	_broadcast()


func _try_start(peer: int) -> void:
	if state == State.WAITING and peer == host:
		_begin_countdown()


func _start_if_all_ready() -> void:
	if players.is_empty() or state != State.WAITING:
		return
	for p: Dictionary in players.values():
		if not p["ready"]:
			return
	_begin_countdown()


func _begin_countdown() -> void:
	if is_solo() or SETTINGS.countdown_seconds <= 0.0:
		_launch()
		return
	state = State.COUNTDOWN
	countdown = SETTINGS.countdown_seconds
	_broadcast()


func _check_autostart() -> void:
	if _autostart > 0 and matches == 0 and state == State.WAITING and players.size() >= _autostart:
		_launch.call_deferred(false)


func _launch(fill_with_bots := true) -> void:
	if state == State.PLAYING or _launch_pending:
		return
	if _rehearsal:
		_launch_pending = true
		_pending_fill = fill_with_bots
		_broadcast()
		_loading.show_progress(_rehearsal.progress(), _rehearsal.stage())
		return
	var participants: Array[Dictionary] = []
	for peer: int in players:
		var p: Dictionary = players[peer]
		p["spectator"] = false
		p["ready"] = false
		(
			participants
			. append(
				{
					"peer": peer,
					"name": p["name"],
					"slot": p["slot"],
					"order": p["order"],
					"role": p.get("role", RANDOM_ROLE),
				}
			)
		)
	participants.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool: return a["order"] < b["order"]
	)
	var level := LEVEL_SCENE.instantiate()
	var game_match := level.get_node("Match") as Match
	game_match.participants = participants
	if fill_with_bots:
		game_match.bot_count = bots_needed()
	game_match.rng_seed = SETTINGS.base_seed + matches
	matches += 1
	state = State.PLAYING
	last_result = ""
	level_root.add_child(level)
	(level.get_node("GameRules") as GameRules).game_over.connect(_on_game_over)
	_broadcast()


func _on_game_over(winner: Roster.Team, _reason: String) -> void:
	last_result = GameOverPanel.TITLES[winner]
	if _autostart == 0:
		_return_left = SETTINGS.return_delay


func _snapshot() -> Dictionary:
	return {
		"state": state,
		"countdown": countdown,
		"matches": matches,
		"host": host,
		"last_result": last_result,
		"min_characters": min_characters,
		"room_code": room_code,
		"players": players,
		"preparing": _rehearsal.progress() if _launch_pending and _rehearsal else -1.0,
	}


func _broadcast() -> void:
	if not is_solo():
		_apply_snapshot.rpc(_snapshot())
	changed.emit()


func _send_profile() -> void:
	_request_name.rpc_id(1, local_name)


func _clean_name(value: String) -> String:
	return value.strip_edges().replace("\n", " ").left(SETTINGS.max_name_length)


func _load_profile() -> void:
	var config := ConfigFile.new()
	if config.load(PROFILE_PATH) == OK:
		local_name = _clean_name(str(config.get_value("player", "name", "")))


func _save_profile() -> void:
	var config := ConfigFile.new()
	config.set_value("player", "name", local_name)
	config.save(PROFILE_PATH)


func _user_args() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv := arg.substr(2).split("=", true, 1)
			result[kv[0]] = kv[1]
	return result


@rpc("any_peer", "call_remote", "reliable")
func _request_name(value: String) -> void:
	if multiplayer.is_server():
		_rename(multiplayer.get_remote_sender_id(), value)


@rpc("any_peer", "call_remote", "reliable")
func _request_ready(value: bool) -> void:
	if multiplayer.is_server():
		_set_ready(multiplayer.get_remote_sender_id(), value)


@rpc("any_peer", "call_remote", "reliable")
func _request_role(role_id: String) -> void:
	if multiplayer.is_server():
		_set_role(multiplayer.get_remote_sender_id(), role_id)


@rpc("any_peer", "call_remote", "reliable")
func _request_start() -> void:
	if multiplayer.is_server():
		_try_start(multiplayer.get_remote_sender_id())


@rpc("authority", "call_remote", "reliable")
func _apply_snapshot(snapshot: Dictionary) -> void:
	state = snapshot["state"]
	countdown = snapshot["countdown"]
	matches = snapshot["matches"]
	host = snapshot["host"]
	last_result = snapshot["last_result"]
	min_characters = snapshot["min_characters"]
	room_code = snapshot.get("room_code", "")
	players = snapshot["players"]
	_show_host_preparing(snapshot.get("preparing", -1.0))
	changed.emit()


func _show_host_preparing(value: float) -> void:
	_host_preparing = value
	if value >= 0.0 and level_root.get_child_count() == 0:
		_loading.show_progress(value, HOST_PREPARING)
	elif not _launch_pending:
		_loading.hide()


func _start_rehearsal() -> void:
	if (
		ShaderWarmup.warmed
		or not Harness.shader_warmup
		or _autostart > 0
		or DisplayServer.get_name() == "headless"
		or level_root.get_child_count() > 0
	):
		return
	_rehearsal = LevelRehearsal.new()
	_rehearsal.name = "LevelRehearsal"
	_rehearsal.level_scene = LEVEL_SCENE
	_rehearsal.ready.connect(func() -> void: _level_resources = _rehearsal.loaded)
	_rehearsal.tree_exited.connect(_on_rehearsal_done, CONNECT_DEFERRED)
	add_child(_rehearsal)


func _on_rehearsal_done() -> void:
	_rehearsal = null
	if _launch_pending:
		_launch_pending = false
		_loading.hide()
		_launch(_pending_fill)


func _on_level_added(level: Node) -> void:
	_show_host_preparing(-1.0)
	if _rehearsal:
		_rehearsal.free()
		_rehearsal = null
	if level.has_signal(&"quit_requested"):
		level.connect(&"quit_requested", leave_match)
