extends Node3D

const LOCAL_PLAYER := &"Player"
const HUD_PUSH_SECONDS := 0.2

var _remote_hud := {}
var _hud_push_left := 0.0

@onready var cycle: DayNightCycle = $DayNightCycle
@onready var lighting: PhaseLighting = $PhaseLighting
@onready var hud: Hud = $Hud
@onready var navigation: NavigationRegion3D = $NavigationRegion3D
@onready var game_match: Match = $Match
@onready var council: Council = $Council
@onready var council_panel: CouncilPanel = $CouncilPanel
@onready var rules: GameRules = $GameRules
@onready var roster: Roster = $Roster
@onready var game_over_panel: GameOverPanel = $GameOverPanel
@onready var task_board: TaskBoard = $TaskBoard
@onready var clue_board: ClueBoard = $ClueBoard


func _ready() -> void:
	navigation.bake_navigation_mesh(false)
	cycle.phase_changed.connect(_on_phase_changed)
	game_match.notice.connect(hud.notify)
	council.finished.connect(_on_council_finished)
	council.alarm_started.connect(_on_alarm_started)
	council.alarm_raised.connect(_on_alarm_raised)
	council_panel.bind(council, roster, LOCAL_PLAYER if multiplayer.is_server() else &"")
	council_panel.vote_requested.connect(_on_vote_requested)
	rules.game_over.connect(_on_game_over)
	task_board.character_notice.connect(game_match.tell)
	clue_board.character_notice.connect(game_match.tell)


func _process(delta: float) -> void:
	hud.show_time(council.time_left if council.is_running() else cycle.time_left)
	if game_match.player:
		council_panel.local_id = game_match.player.name
	var state := _remote_hud
	if multiplayer.is_server():
		state = hud_state(game_match.player)
		_push_remote_huds(delta)
	hud.show_actions(state.get("mutate", ""), state.get("attack", false))
	hud.show_power(state.get("power", ""))
	hud.show_alarm(state.get("alarm", ""))
	hud.show_tasks(state.get("panel", ""))
	hud.show_work(state.get("work", false))
	var pending: Array[String] = []
	pending.assign(state.get("pending", []))
	task_board.highlighted = pending


func hud_state(character: Character) -> Dictionary:
	if character == null:
		return {}
	var state := {}
	var carrier := character.get_node_or_null("Carrier") as Carrier
	if carrier:
		var monster := carrier.state == Carrier.State.MONSTER
		state["attack"] = monster
		if carrier.can_mutate():
			state["mutate"] = "Muer (F)"
		elif monster:
			state["mutate"] = "Humain (F)"
	var role := character.get_node_or_null("Role") as Role
	if role and role.can_use_power():
		state["power"] = role.power_label()
	state["alarm"] = council.alarm_label(character)
	var tasks := task_board.summary(character)
	var clues := clue_board.summary(character)
	state["panel"] = tasks + ("\n\n" if tasks and clues else "") + clues
	state["work"] = not task_board.station_in_reach(character).is_empty()
	state["pending"] = task_board.pending(character)
	return state


func _push_remote_huds(delta: float) -> void:
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	_hud_push_left -= delta
	if _hud_push_left > 0.0:
		return
	_hud_push_left = HUD_PUSH_SECONDS
	for c in game_match.humans():
		var peer := game_match.human_peer(c)
		if c != game_match.player and peer in multiplayer.get_peers():
			_receive_hud.rpc_id(peer, hud_state(c))


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_hud(state: Dictionary) -> void:
	_remote_hud = state


func _on_phase_changed(phase: DayNightCycle.Phase, day: int) -> void:
	lighting.show_phase(phase)
	game_match.set_phase(phase)
	task_board.set_day(phase == DayNightCycle.Phase.DAY)
	clue_board.set_phase(phase, day)
	if phase == DayNightCycle.Phase.DAY and multiplayer.is_server():
		task_board.deal(game_match.living_characters(), game_match.rng_seed + day)
	hud.show_phase(phase, day)
	var in_council := phase == DayNightCycle.Phase.COUNCIL
	cycle.set_process(not in_council and not rules.over)
	if not multiplayer.is_server():
		return
	if in_council:
		council.start()
	else:
		council.abort()


func _on_vote_requested(target: StringName) -> void:
	if multiplayer.is_server():
		council.cast_vote(game_match.player.name if game_match.player else LOCAL_PLAYER, target)
	else:
		council.request_vote(target)


func _on_alarm_started(summons: String) -> void:
	var delay := ceili(council.settings.alarm_seconds)
	game_match.tell_everyone("%s Le conseil se réunit dans %d s." % [summons, delay])
	var carrier := game_match.carrier
	if carrier and carrier.state != Carrier.State.HUMAN:
		game_match.tell(
			carrier.character, "Vous redevenez humain dans %d s : cachez-vous !" % delay
		)


func _on_alarm_raised(_caller: StringName) -> void:
	if not rules.over:
		cycle.call_council()


func _on_council_finished() -> void:
	if not rules.over:
		cycle.skip_to_next_phase()


func _on_game_over(winner: Roster.Team, reason: String) -> void:
	cycle.set_process(false)
	if multiplayer.is_server():
		council.abort()
		if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
			_show_game_over.rpc(winner, reason, roster.teams())
	game_over_panel.show_result(winner, reason, roster)


@rpc("authority", "call_remote", "reliable")
func _show_game_over(winner: Roster.Team, reason: String, teams: Dictionary) -> void:
	roster.reveal_teams(teams)
	rules.show_end(winner, reason)
