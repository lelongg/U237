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
const REFUSE_DELAY := 0.5
const ROOM_NOT_FOUND := "Aucun salon %s sur le serveur. Vérifiez le code, ou créez une partie."
const ROOM_BUSY := (
	"Une partie est déjà ouverte sur le serveur (salon unique pour l'instant) : "
	+ "demandez son code à ses joueurs pour la rejoindre."
)
const ROOM_FULL := "Le salon %s est complet."
const ROOM_MEMORY_SECONDS := 7200.0
const KEY_LENGTH := 16
const TAB_KEY_JS := (
	"(function(k){var s=window.sessionStorage;var v=s.getItem('u237_key');"
	+ "if(!v){v=k;s.setItem('u237_key',v);}return v;})('%s')"
)

@export var level_root: Node

var state := State.WAITING
var countdown := 0.0
var matches := 0
var seeds: Array[int] = []
var host := 0
var last_result := ""
var players := {}
var local_name := ""
var room_code := ""
var invite_status := ""
var last_room := ""
var room_active := false
var owners := {}
var player_key := ""
var rules := MatchRules.new()

var min_characters := SETTINGS.min_characters
var countdown_seconds := SETTINGS.countdown_seconds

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
var _room_left := -1.0
var _keys := {}
var _back_votes := {}

@onready var panel: LobbyPanel = $LobbyPanel


func _ready() -> void:
	add_to_group("dumpable")
	add_to_group(SeatKeeper.LOBBY_GROUP)
	_load_profile()
	panel.name_submitted.connect(set_player_name)
	panel.ready_toggled.connect(set_ready)
	panel.start_pressed.connect(start)
	panel.role_chosen.connect(set_role)
	panel.invite_pressed.connect(invite)
	panel.leave_pressed.connect(leave_room)
	panel.online_pressed.connect(Network.go_home)
	panel.create_pressed.connect(_create_room)
	panel.join_pressed.connect(_join_room)
	panel.solo_pressed.connect(_play_solo)
	panel.cancel_launch_pressed.connect(_cancel_launch)
	panel.rules_changed.connect(_send_rules)
	rules.apply_minigames()
	panel.sandbox_launched.connect(_start_sandbox)
	changed.connect(panel.refresh.bind(self))
	level_root.child_entered_tree.connect(_on_level_added)
	_loading = LOADING_SCENE.instantiate() as LoadingScreen
	_loading.visible = false
	add_child(_loading)
	_start_rehearsal.call_deferred()
	if Network.home_offered() and not Network.auto_rejoin_done:
		Network.auto_rejoin_done = true
		if room_active and last_room:
			print("lobby: back to room %s" % last_room)
			Network.join_room(last_room)
	Network.auto_rejoin_done = true
	if not multiplayer.is_server():
		if (
			multiplayer.multiplayer_peer.get_connection_status()
			== MultiplayerPeer.CONNECTION_CONNECTED
		):
			_send_enter()
		else:
			multiplayer.connected_to_server.connect(_send_enter)
		changed.emit()
		return
	_autostart = int(_user_args().get("autostart", "0"))
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if Network.has_local_player():
		if not is_solo():
			_open_room()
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
	elif state == State.PLAYING and players.is_empty() and multiplayer.is_server():
		if not _seats_held():
			back_to_lobby()
	if _room_left >= 0.0 and multiplayer.is_server():
		_room_left -= delta
		if _room_left < 0.0 and players.is_empty():
			print("lobby: room %s closed" % room_code)
			room_code = ""


func set_player_name(value: String) -> void:
	local_name = _clean_name(value)
	_save_profile()
	if multiplayer.is_server():
		_rename(multiplayer.get_unique_id(), local_name)
	else:
		_request_name.rpc_id(1, local_name)


func _create_room() -> void:
	set_player_name(panel.home_name())
	Network.create_room()


func _join_room(code: String) -> void:
	set_player_name(panel.home_name())
	Network.join_room(code)


func _play_solo() -> void:
	set_player_name(panel.home_name())
	Network.play_solo()
	changed.emit()


func _start_sandbox(config: Dictionary) -> void:
	if not is_solo() or state != State.WAITING:
		return
	Sandbox.request(config)
	if Network.home_offered():
		_play_solo()
	start()


func _cancel_launch() -> void:
	if multiplayer.is_server():
		_cancel_countdown(multiplayer.get_unique_id())
	else:
		_request_cancel_launch.rpc_id(1)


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


func disconnect_all() -> void:
	if not multiplayer.is_server() or is_solo():
		return
	for peer in multiplayer.get_peers():
		if peer in multiplayer.get_peers():
			multiplayer.multiplayer_peer.disconnect_peer(peer)
			await get_tree().create_timer(REFUSE_DELAY * 2.0).timeout


func set_countdown_seconds(value: float) -> void:
	countdown_seconds = maxf(value, 0.0)


func hand_seat(seat: String, peer: int) -> void:
	owners[seat] = peer
	_broadcast()


func back_to_lobby() -> void:
	if not multiplayer.is_server():
		return
	_return_left = -1.0
	state = State.WAITING
	owners.clear()
	_back_votes.clear()
	for child in level_root.get_children():
		level_root.remove_child(child)
		child.queue_free()
	_broadcast()


func leave_room() -> void:
	room_active = false
	_save_profile()
	Network.leave()


func leave_match() -> void:
	if Network.mode == Network.Mode.CLIENT:
		leave_room()
	else:
		back_to_lobby()
		if is_solo() and Network.online_offered:
			Network.go_home()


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
		"seeds_distinct": _distinct_seeds(),
		"seeds_from_base": _seeds_from_base(),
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
		"home_visible": panel.home.is_visible_in_tree(),
		"home_status": panel.home_status.text,
		"home_code": panel.code_edit.text,
		"home_in_view": panel.home_in_view(),
		"taps": panel.tap_points(),
		"qr_url": panel.qr_url(),
		"qr_overlay": panel.qr_overlay.visible,
		"last_room": last_room,
		"room_active": room_active,
		"ready_enabled": panel.ready_button.visible and not panel.ready_button.disabled,
		"countdown": countdown,
		"leave_text": panel.leave_button.text,
		"online_in_frame": panel.online_in_frame(),
		"invite_status": invite_status,
		"rehearsing": _rehearsal != null,
		"host_preparing": _host_preparing,
		"loading_visible": _loading.visible,
		"back_votes": _back_votes.size(),
		"owners": owners,
		"rules": rules.to_dict(),
		"rules_open": panel.rules_panel.visible,
		"rules_editable": panel.rules_panel.editable,
		"rules_taps": panel.rules_panel.tap_points(),
		"rules_summary": panel.rules_summary,
		"medal_scale": MinigameCatalog.medal_scale,
		"disabled_games": MinigameCatalog.disabled.duplicate(),
	}


func _taken_roles() -> Dictionary:
	var taken := {}
	for p: Dictionary in players.values():
		var role_id: String = p.get("role", RANDOM_ROLE)
		if Match.ROLES.has(role_id):
			taken[role_id] = p["name"]
	return taken


func _on_peer_connected(peer: int) -> void:
	print("lobby: peer %d connected, waiting for its request" % peer)


func _enter(peer: int, how: int, code: String, wanted: String, key: String) -> void:
	if players.has(peer):
		return
	if how == Network.Intent.CREATE:
		if not players.is_empty():
			_refuse(peer, ROOM_BUSY)
			return
		_open_room()
	elif how == Network.Intent.JOIN:
		if room_code.is_empty() or Invite.clean_code(code) != room_code:
			_refuse(peer, ROOM_NOT_FOUND % Invite.clean_code(code))
			return
	elif room_code.is_empty():
		_open_room()
	if players.size() >= mini(Network.SETTINGS.max_players, Match.ROLES.size()):
		_refuse(peer, ROOM_FULL % room_code)
		return
	_room_left = -1.0
	_keys[peer] = key
	_add_player(peer, _clean_name(wanted))
	if state == State.PLAYING and _current_match() and _current_match().seats.reclaim(key, peer):
		players[peer]["spectator"] = false
		_broadcast()
	_check_autostart()


func _open_room() -> void:
	var forced := Invite.clean_code(str(_user_args().get("room-code", "")))
	_code_rng.randomize()
	room_code = forced if forced else Invite.new_code(_code_rng)
	_room_left = -1.0
	print("lobby: room %s opened" % room_code)


func _refuse(peer: int, text: String) -> void:
	push_warning("lobby: refusing peer %d: %s" % [peer, text])
	_refused.rpc_id(peer, text)
	await get_tree().create_timer(REFUSE_DELAY).timeout
	if multiplayer.multiplayer_peer and peer in multiplayer.get_peers():
		multiplayer.multiplayer_peer.disconnect_peer(peer)


func _on_peer_disconnected(peer: int) -> void:
	_keys.erase(peer)
	_back_votes.erase(peer)
	if not players.erase(peer):
		return
	if players.is_empty():
		_room_left = SETTINGS.room_keep_seconds
	_elect_host()
	if players.is_empty() and state == State.COUNTDOWN:
		back_to_lobby.call_deferred()
		return
	if state == State.WAITING:
		_start_if_all_ready()
	_broadcast()


func _add_player(peer: int, wanted: String) -> void:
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
	if state == State.PLAYING or _launch_pending or not players.has(peer):
		return
	players[peer]["ready"] = value
	if not value and state == State.COUNTDOWN:
		_stop_countdown()
	_start_if_all_ready()
	_broadcast()


func _cancel_countdown(peer: int) -> void:
	if state == State.COUNTDOWN and peer == host and not _launch_pending:
		_stop_countdown()
		_broadcast()


func _stop_countdown() -> void:
	state = State.WAITING
	countdown = 0.0


func _set_role(peer: int, role_id: String) -> void:
	if state != State.WAITING or not players.has(peer):
		return
	var known := (
		role_id == RANDOM_ROLE
		or (Match.ROLES.has(role_id) and rules.role_choice and rules.allows_role(role_id))
	)
	var holder := role_holder(role_id)
	if not known or (holder != 0 and holder != peer):
		_broadcast()
		return
	players[peer]["role"] = role_id
	_broadcast()


func _send_rules(data: Dictionary) -> void:
	if multiplayer.is_server():
		_set_rules(multiplayer.get_unique_id(), data)
	else:
		_request_rules.rpc_id(1, data)


func _set_rules(peer: int, data: Dictionary) -> void:
	if state != State.WAITING or peer != host:
		_broadcast()
		return
	rules = MatchRules.from_dict(data)
	rules.apply_minigames()
	for p: Dictionary in players.values():
		var role_id: String = p.get("role", RANDOM_ROLE)
		if role_id != RANDOM_ROLE and not (rules.role_choice and rules.allows_role(role_id)):
			p["role"] = RANDOM_ROLE
	_broadcast()


func _try_start(peer: int) -> void:
	if state == State.WAITING and peer == host:
		_begin_countdown()


func _start_if_all_ready() -> void:
	if players.size() < 2 or state != State.WAITING:
		return
	for p: Dictionary in players.values():
		if not p["ready"]:
			return
	_begin_countdown()


func _begin_countdown() -> void:
	if is_solo() or countdown_seconds <= 0.0:
		_launch()
		return
	state = State.COUNTDOWN
	countdown = countdown_seconds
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
					"key": _keys.get(peer, ""),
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
	game_match.rng_seed = _match_seed()
	seeds.append(game_match.rng_seed)
	game_match.rules = MatchRules.from_dict(rules.to_dict())
	matches += 1
	state = State.PLAYING
	last_result = ""
	_back_votes.clear()
	owners.clear()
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
		"owners": owners,
		"back_votes": _back_votes.keys(),
		"rules": rules.to_dict(),
	}


func _broadcast() -> void:
	if not is_solo():
		_apply_snapshot.rpc(_snapshot())
	changed.emit()


func _send_enter() -> void:
	_ensure_key()
	_request_enter.rpc_id(1, Network.intent, Network.wanted_room, local_name, player_key)


func _clean_name(value: String) -> String:
	return value.strip_edges().replace("\n", " ").left(SETTINGS.max_name_length)


func _load_profile() -> void:
	var config := ConfigFile.new()
	if config.load(PROFILE_PATH) == OK:
		local_name = _clean_name(str(config.get_value("player", "name", "")))
		player_key = str(config.get_value("player", "key", ""))
		var saved_at := float(config.get_value("room", "saved_at", 0.0))
		if Time.get_unix_time_from_system() - saved_at < ROOM_MEMORY_SECONDS:
			last_room = Invite.clean_code(str(config.get_value("room", "code", "")))
			room_active = bool(config.get_value("room", "active", false))


func _save_profile() -> void:
	var config := ConfigFile.new()
	config.set_value("player", "name", local_name)
	config.set_value("player", "key", player_key)
	if last_room:
		config.set_value("room", "code", last_room)
		config.set_value("room", "saved_at", Time.get_unix_time_from_system())
		config.set_value("room", "active", room_active)
	config.save(PROFILE_PATH)


func _remember_room(code: String) -> void:
	if code.is_empty() or not Network.is_online() or multiplayer.is_server():
		return
	Network.current_room = code
	Network.reconnecting = false
	if code == last_room and room_active:
		return
	last_room = code
	room_active = true
	_save_profile()


func back_votes() -> Vector2i:
	return Vector2i(_back_votes.size(), maxi(players.size(), 1))


func _ask_back() -> void:
	if multiplayer.is_server():
		_vote_back(multiplayer.get_unique_id())
	else:
		_request_back.rpc_id(1)


func _vote_back(peer: int) -> void:
	if state != State.PLAYING or _return_left < 0.0:
		return
	if is_solo():
		back_to_lobby()
		return
	if not players.has(peer):
		return
	_back_votes[peer] = true
	if players.keys().all(func(p: int) -> bool: return _back_votes.has(p)):
		back_to_lobby()
	else:
		_broadcast()


func _current_match() -> Match:
	for level in level_root.get_children():
		var found := level.get_node_or_null("Match") as Match
		if found and not level.is_queued_for_deletion():
			return found
	return null


func _seats_held() -> bool:
	var found := _current_match()
	return found != null and not found.seats.held.is_empty()


func _ensure_key() -> void:
	var fresh := Crypto.new().generate_random_bytes(KEY_LENGTH).hex_encode()
	if OS.has_feature("web"):
		player_key = str(JavaScriptBridge.eval(TAB_KEY_JS % fresh, true))
		return
	if player_key:
		return
	player_key = fresh
	_save_profile()


func _distinct_seeds() -> int:
	var unique := {}
	for value in seeds:
		unique[value] = true
	return unique.size()


func _seeds_from_base() -> int:
	var count := 0
	for i in seeds.size():
		if seeds[i] == SETTINGS.base_seed + i:
			count += 1
	return count


func _match_seed() -> int:
	var fixed: String = _user_args().get("seed", "")
	if Harness.fixed_seed() or not fixed.is_empty():
		var base := SETTINGS.base_seed if fixed.is_empty() else int(fixed)
		return base + matches
	return randi()


func _user_args() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv := arg.substr(2).split("=", true, 1)
			result[kv[0]] = kv[1]
	return result


@rpc("any_peer", "call_remote", "reliable")
func _request_enter(how: int, code: String, wanted: String, key: String) -> void:
	if multiplayer.is_server():
		_enter(multiplayer.get_remote_sender_id(), how, code, wanted, key.left(KEY_LENGTH * 2))


@rpc("authority", "call_remote", "reliable")
func _refused(text: String) -> void:
	Network.refuse(text)


@rpc("any_peer", "call_remote", "reliable")
func _request_cancel_launch() -> void:
	if multiplayer.is_server():
		_cancel_countdown(multiplayer.get_remote_sender_id())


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
func _request_rules(data: Dictionary) -> void:
	if multiplayer.is_server():
		_set_rules(multiplayer.get_remote_sender_id(), data)


@rpc("any_peer", "call_remote", "reliable")
func _request_start() -> void:
	if multiplayer.is_server():
		_try_start(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func _request_back() -> void:
	if multiplayer.is_server():
		_vote_back(multiplayer.get_remote_sender_id())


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
	owners = snapshot.get("owners", {})
	_back_votes.clear()
	for peer: int in snapshot.get("back_votes", []):
		_back_votes[peer] = true
	rules = MatchRules.from_dict(snapshot.get("rules", {}))
	rules.apply_minigames()
	if _current_match():
		_current_match().seats.apply_owners(owners)
	_remember_room(room_code)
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
	if level.has_signal(&"lobby_requested"):
		level.connect(&"lobby_requested", _ask_back)
