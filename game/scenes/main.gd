extends Node3D

signal quit_requested
signal lobby_requested

const LOCAL_PLAYER := &"Player"
const HUD_PUSH_SECONDS := 0.2
const START_SEAL_DELAY := 6.0
const START_SEAL_NOTICE := "Sceau de départ : choisissez une amélioration."
const LEVEL_GROUP := &"level"
const OBJECTIVE_TASKS := "Faites vos tâches et cherchez des indices."
const OBJECTIVE_CLUES := "Cherchez des indices et surveillez les autres."
const OBJECTIVE_NIGHT := "Couvre-feu : restez chez vous ou sortez à vos risques."
const OBJECTIVE_MISSION := "Mission secrète : %s"
const MISSION_ROW := "Mission secrète"
const MISSION_DONE_ROW := "✓ Mission accomplie"
const DOOR_NOISE := "Fracas tout près : une porte vole en éclats !"
const DOOR_NOISE_RADIUS := 30.0
const MUTATING_LABEL := "Mue en cours..."
const DAY_MUTATE_LABEL := "Muer : la nuit"
const OBJECTIVE_HUNT := "Cachez-vous pour muer, puis chassez."
const OBJECTIVE_COUNCIL := "Débattez et votez : qui porte la Mue ?"
const OBJECTIVE_DEAD := "Vous êtes mort : observez en silence."
const DUSK_WARNING := "La cloche tinte : le soir tombe, la nuit arrive dans %d s."
const DAWN_WARNING := "La cloche tinte : l'aube point, le village s'éveille dans %d s."
const TRACE_RANGE := 20.0
const TRACKER_RANGE := 40.0

var night_vision := NightVision.new()
var phase_transition := PhaseTransition.new()

var _remote_hud := {}
var _hud_push_left := 0.0

@onready var cycle: DayNightCycle = $DayNightCycle
@onready var lighting: PhaseLighting = $PhaseLighting
@onready var hud: Hud = $Hud
@onready var navigation: NavigationRegion3D = $NavigationRegion3D
@onready var game_match: Match = $Match
@onready var council: Council = $Council
@onready var council_panel: CouncilPanel = $CouncilPanel
@onready var council_chat: CouncilChat = $CouncilChat
@onready var rules: GameRules = $GameRules
@onready var roster: Roster = $Roster
@onready var game_over_panel: GameOverPanel = $GameOverPanel
@onready var task_board: TaskBoard = $TaskBoard
@onready var clue_board: ClueBoard = $ClueBoard
@onready var upgrade_board: UpgradeBoard = $UpgradeBoard
@onready var mission_clues: MissionClues = $MissionClues
@onready var mission_board: MissionBoard = $MissionBoard
@onready var item_board: ItemBoard = $ItemBoard
@onready var soundscape: Soundscape = $Soundscape
@onready var debug_commands: DebugCommands = $DebugCommands
@onready var debug_panel: DebugPanel = $DebugPanel
@onready var spectator_camera: Camera3D = $SpectatorCamera
@onready var shader_warmup: ShaderWarmup = $ShaderWarmup
@onready var voice_mixer: VoiceMixer = $VoiceMixer
@onready var thermal_vision: ThermalVision = $ThermalVision


func _ready() -> void:
	add_to_group(LEVEL_GROUP)
	add_child(night_vision)
	add_child(phase_transition)
	navigation.bake_navigation_mesh(false)
	cycle.phase_changed.connect(_on_phase_changed)
	game_match.notice.connect(hud.notify)
	game_match.watch_shown.connect(hud.show_watch)
	game_match.mue_spread.connect(rules.check_balance)
	council.finished.connect(_on_council_finished)
	council.alarm_started.connect(_on_alarm_started)
	council.alarm_raised.connect(_on_alarm_raised)
	council_panel.bind(
		council, roster, LOCAL_PLAYER if multiplayer.is_server() else &"", council_chat
	)
	council_panel.vote_requested.connect(_on_vote_requested)
	council_panel.accuse_requested.connect(council_chat.accuse)
	council_panel.message_submitted.connect(council_chat.submit)
	council_panel.mission_reveal_requested.connect(_on_mission_reveal)
	mission_board.mission_revealed.connect(_on_mission_revealed)
	rules.game_over.connect(_on_game_over)
	task_board.character_notice.connect(game_match.tell)
	clue_board.character_notice.connect(game_match.tell)
	upgrade_board.character_notice.connect(game_match.tell)
	mission_board.character_notice.connect(game_match.tell)
	item_board.character_notice.connect(game_match.tell)
	mission_board.mission_completed.connect(upgrade_board.reward_mission)
	upgrade_board.clue_earned.connect(mission_clues.give)
	mission_clues.character_notice.connect(game_match.tell)
	task_board.gold_won.connect(upgrade_board.grant_seal.bind(UpgradeBoard.GOLD_NOTICE))
	hud.mission_step.connect(_on_mission_step)
	hud.door_toggle.connect(_on_door_toggle)
	hud.search_requested.connect(_on_search)
	hud.item_used.connect(_on_item_used)
	for door in get_tree().get_nodes_in_group(HouseDoor.GROUP):
		(door as HouseDoor).smashed.connect(_on_door_smashed.bind(door))
	debug_panel.command_requested.connect(debug_commands.request)
	debug_panel.minigame_requested.connect(hud.minigame.try_game)
	hud.task_step.connect(_on_task_step)
	hud.task_score.connect(_on_task_score)
	hud.upgrade_chosen.connect(_on_upgrade_chosen)
	hud.mic_toggled.connect(Voice.set_muted)
	hud.quit_requested.connect(quit_requested.emit)
	game_over_panel.return_pressed.connect(lobby_requested.emit)
	if not multiplayer.is_server():
		_warm_up_shaders()
		return
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		await get_tree().process_frame
	upgrade_board.rng.seed = hash([game_match.rng_seed, UpgradeBoard.GROUP])
	($BotVoter as BotVoter).rng.seed = hash([game_match.rng_seed, "voter"])
	($BotChatter as BotChatter).rng.seed = hash([game_match.rng_seed, "chatter"])
	mission_clues.rng.seed = hash([game_match.rng_seed, MissionClues.GROUP])
	game_match.rules.apply_to_boards(item_board, clue_board, mission_clues, upgrade_board)
	game_match.begin()
	mission_board.assign_homes(game_match.all_characters(), game_match.rng_seed)
	item_board.stock(game_match.all_characters(), game_match.rng_seed)
	_apply_party(game_match.party)
	if game_match.rules.start_upgrade:
		_grant_start_seals()
	cycle.start()
	var sandbox := Sandbox.take()
	if not sandbox.is_empty():
		debug_commands.start_sandbox(sandbox)
	_warm_up_shaders()


func _warm_up_shaders() -> void:
	if Harness.shader_warmup and not ShaderWarmup.warmed:
		shader_warmup.run()


func _grant_start_seals() -> void:
	await get_tree().create_timer(START_SEAL_DELAY, false).timeout
	if rules.over:
		return
	for character in game_match.all_characters():
		upgrade_board.grant_seal(character, START_SEAL_NOTICE)
	upgrade_board.settle_bots()


func _apply_party(party: PartySize) -> void:
	var timing := cycle.settings.duplicate() as CycleSettings
	timing.day_seconds = party.day_seconds
	timing.night_seconds = party.night_seconds
	timing.day_count = party.day_count
	cycle.settings = timing
	var debate := council.settings.duplicate() as CouncilSettings
	debate.debate_seconds = party.debate_seconds
	debate.vote_seconds = party.vote_seconds
	council.settings = debate
	clue_board.mud_spacing = party.mud_spacing


func _process(delta: float) -> void:
	hud.show_time(council.time_left if council.is_running() else cycle.time_left)
	var running := cycle.is_processing() and not rules.over
	phase_transition.update(delta, cycle.phase, cycle.time_left, running)
	hud.set_layout(
		phase_transition.black > 0.05,
		council_panel.side_width() if council_panel.root.visible else 0.0
	)
	$TouchControls.set_blocked(council_panel.root.visible or game_over_panel.root.visible)
	_show_twilight(running)
	if game_match.player:
		council_panel.local_id = game_match.player.name
		var input := game_match.player.get_node_or_null("PlayerInput") as PlayerInput
		lighting.set_underground(input != null and input.tunnels)
		lighting.set_cave(input != null and input.underground and not input.tunnels)
		council_chat.local_id = game_match.player.name
	elif not spectator_camera.current:
		spectator_camera.make_current()
	hud.show_voice(Voice.is_available(), Voice.mic_state, Voice.muted)
	Character.ghosts_seen = game_match.player == null or not game_match.player.alive
	var state := _remote_hud
	if multiplayer.is_server():
		state = hud_state(game_match.player)
		_push_remote_huds(delta)
	var upgrades: Array = state.get("upgrades", {}).get("ids", [])
	if not multiplayer.is_server() and game_match.player:
		game_match.player.upgrades.assign(
			upgrades.map(func(id: String) -> StringName: return StringName(id))
		)
	thermal_vision.far_sight = upgrades.has("girl_sharp_eyes")
	if game_match.player:
		var player_input := game_match.player.get_node_or_null("PlayerInput") as PlayerInput
		if player_input:
			player_input.spyglass = upgrades.has("bell_spyglass")
	thermal_vision.scent = upgrades.has("mue_scent")
	thermal_vision.trails = upgrades.has("girl_trails")
	thermal_vision.memory = upgrades.has("girl_memory")
	thermal_vision.patrol = upgrades.has("guard_patrol")
	thermal_vision.night = cycle.phase == DayNightCycle.Phase.NIGHT
	Carrier.set_trace_view_range(
		get_tree(), TRACKER_RANGE if upgrades.has("hunter_tracker") else TRACE_RANGE
	)
	thermal_vision.update(game_match.player, game_match.all_characters())
	night_vision.update(
		game_match.player if is_instance_valid(game_match.player) else null,
		upgrades.has("mue_night_vision")
	)
	voice_mixer.mix(
		game_match.player if is_instance_valid(game_match.player) else null,
		get_viewport().get_camera_3d(),
		game_match.all_characters(),
		cycle.phase == DayNightCycle.Phase.COUNCIL,
		state.get("hear_dead", false)
	)
	hud.show_actions(
		state.get("mutate", ""),
		state.get("attack", false),
		state.get("mutate_ready", true),
		state.get("mutate_timer", []),
		state.get("attack_timer", [])
	)
	hud.show_mue_extras(
		state.get("bite", false),
		state.get("erase", ""),
		state.get("scream", false),
		state.get("erase_timer", [])
	)
	hud.show_power(
		state.get("power", ""), state.get("power_ready", true), state.get("power_timer", [])
	)
	hud.show_alarm(state.get("alarm", ""))
	hud.show_tasks(state.get("panel", ""), state.get("compass", []))
	if game_match.player:
		hud.task_list.origin = game_match.player.global_position
	hud.task_list.has_origin = game_match.player != null
	hud.show_work(
		state.get("work", false),
		state.get("station", ""),
		state.get("steps", []),
		state.get("game", ""),
		state.get("best", 0)
	)
	hud.show_night_action(
		state.get("mission_verb", ""),
		state.get("mission_steps", []),
		state.get("door", ""),
		state.get("search", ""),
		state.get("usable", [])
	)
	mission_board.show_local(state)
	item_board.show_local(state)
	hud.minigame.set_alone(state.get("alone", false))
	hud.show_objective(state.get("objective", ""))
	hud.show_role_card(state.get("role_card", {}))
	hud.show_clues_found(state.get("clues", 0))
	hud.show_upgrades(state.get("upgrades", {}))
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
		state["bite"] = monster and carrier.can_bite()
		state["erase"] = clue_board.erase_label(character)
		state["erase_timer"] = clue_board.erase_timer(character)
		state["attack_timer"] = carrier.attack_timer
		state["mutate_timer"] = carrier.transition_timer
		state["scream"] = carrier.can_scream()
		state["mutate_ready"] = true
		if carrier.can_mutate():
			state["mutate"] = "Muer (F)"
		elif monster:
			state["mutate"] = "Humain (F)"
		elif carrier.state != Carrier.State.HUMAN:
			state["mutate"] = MUTATING_LABEL
			state["mutate_ready"] = false
		elif cycle.phase == DayNightCycle.Phase.DAY and character.alive:
			state["mutate"] = DAY_MUTATE_LABEL
			state["mutate_ready"] = false
	var role := character.get_node_or_null("Role") as Role
	if role:
		var timer := role.power_timer()
		if role.can_use_power():
			state["power"] = role.power_label()
		elif timer.has("label"):
			state["power"] = timer["label"]
			state["power_ready"] = false
		if not timer.is_empty():
			state["power_timer"] = [timer["left"], timer["total"], timer.get("active", false)]
	state["alarm"] = council.alarm_label(character)
	var tasks := task_board.summary(character)
	var clues := "\n\n".join(
		[tasks, clue_board.summary(character), mission_clues.summary(character)].filter(
			func(text: String) -> bool: return not text.is_empty()
		)
	)
	state["clues"] = clue_board.found_count(character)
	var pockets := item_board.summary(character)
	state["panel"] = "\n\n".join(
		[tasks, clues, pockets].filter(func(t: String) -> bool: return not t.is_empty())
	)
	state["compass"] = task_board.pending(character).map(
		func(id: String) -> Array:
			var at := task_board.station_position(id)
			return [at.x, at.y, at.z]
	)
	state["panel"] = clues
	var minigame := task_board.minigame_state(character)
	state["work"] = not (task_board.station_in_reach(character).is_empty() and minigame.is_empty())
	state.merge(minigame)
	state.merge(mission_board.hud_state(character))
	var in_council := council.stage != Council.Stage.IDLE
	state.merge(item_board.hud_state(character))
	if state["work"] or in_council or not state.get("mission_verb", "").is_empty():
		state["search"] = ""
	else:
		var door := HouseDoor.nearest(get_tree(), character)
		if door and door.distance_to(character) < item_board.spot_distance(character):
			state["door"] = door.label()
			state["search"] = ""
	state["pending"] = task_board.pending(character)
	state["role_card"] = game_match.role_card(character)
	state["upgrades"] = upgrade_board.hud_state(character)
	var seer := role as Seer
	state["hear_dead"] = seer != null and seer.hears_dead()
	state["objective"] = _objective(character, carrier != null, not state["pending"].is_empty())
	if state.has("mission") and character.alive and not state["mission_done"]:
		state["objective"] = OBJECTIVE_MISSION % state["mission"]
	_phase_panel(state, character)
	return state


func _phase_panel(state: Dictionary, character: Character) -> void:
	if cycle.phase == DayNightCycle.Phase.DAY:
		return
	state["panel"] = ""
	state["compass"] = []
	if cycle.phase != DayNightCycle.Phase.NIGHT or not state.has("mission") or not character.alive:
		return
	if state["mission_done"]:
		state["panel"] = MISSION_DONE_ROW
	else:
		state["panel"] = TaskList.PENDING_MARK + MISSION_ROW
		state["compass"] = [state["mission_at"]]


func _objective(character: Character, is_carrier: bool, has_tasks: bool) -> String:
	if not character.alive:
		return OBJECTIVE_DEAD
	match cycle.phase:
		DayNightCycle.Phase.NIGHT:
			return OBJECTIVE_HUNT if is_carrier else OBJECTIVE_NIGHT
		DayNightCycle.Phase.COUNCIL:
			return OBJECTIVE_COUNCIL
	return OBJECTIVE_TASKS if has_tasks else OBJECTIVE_CLUES


func _push_remote_huds(delta: float) -> void:
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		return
	_hud_push_left -= delta
	if _hud_push_left > 0.0:
		return
	_hud_push_left = HUD_PUSH_SECONDS
	for c in game_match.humans():
		var peer := game_match.human_peer(c)
		if c != game_match.player and _is_open(peer):
			_receive_hud.rpc_id(peer, hud_state(c))


func _is_open(peer: int) -> bool:
	if peer not in multiplayer.get_peers():
		return false
	var socket := multiplayer.multiplayer_peer as WebSocketMultiplayerPeer
	return socket == null or socket.get_peer(peer).get_ready_state() == WebSocketPeer.STATE_OPEN


@rpc("authority", "call_remote", "unreliable_ordered")
func _receive_hud(state: Dictionary) -> void:
	_remote_hud = state


func _on_phase_changed(phase: DayNightCycle.Phase, day: int) -> void:
	lighting.show_phase(phase)
	soundscape.show_phase(phase)
	phase_transition.show_phase(phase, day)
	var night := phase == DayNightCycle.Phase.NIGHT
	var crier := ""
	if mission_board.night and not night and multiplayer.is_server():
		crier = mission_board.dawn(game_match.living_characters())
	mission_board.set_night(night)
	game_match.set_phase(phase)
	if night and multiplayer.is_server():
		_curfew(day)
	task_board.set_day(phase == DayNightCycle.Phase.DAY)
	clue_board.set_phase(phase, day)
	if phase == DayNightCycle.Phase.DAY and multiplayer.is_server():
		task_board.deal(game_match.living_characters(), game_match.rng_seed + day)
		get_tree().call_group(HouseDoor.GROUP, "repair")
	hud.show_phase(phase, day)
	var in_council := phase == DayNightCycle.Phase.COUNCIL
	cycle.set_process(not in_council and not rules.over)
	if not multiplayer.is_server():
		return
	if in_council:
		council.start()
	else:
		council.abort()
	if not crier.is_empty():
		game_match.tell_everyone("%s : %s" % [MissionBoard.CRIER, crier])
		council_chat.announce(MissionBoard.CRIER, crier)
	var medals := task_board.medals.report() if in_council else ""
	if not medals.is_empty():
		council_chat.announce(TaskBoard.MEDALS_SENDER, medals)


func _show_twilight(running: bool) -> void:
	var span := cycle.settings.twilight_seconds
	var twilight := 0.0
	if running and cycle.phase != DayNightCycle.Phase.COUNCIL and span > 0.0:
		twilight = clampf(1.0 - cycle.time_left / span, 0.0, 1.0)
	lighting.set_twilight(twilight)
	if soundscape.warn(twilight > 0.0):
		var text := DUSK_WARNING if cycle.phase == DayNightCycle.Phase.DAY else DAWN_WARNING
		hud.notify(text % ceili(cycle.time_left))


func _curfew(day: int) -> void:
	var living := game_match.living_characters()
	mission_board.send_home(living)
	mission_board.deal(living, game_match.rng_seed * 31 + day)


func _on_door_smashed(by: Character, silent: bool, door: HouseDoor) -> void:
	if silent:
		return
	Sfx.broadcast_at(&"attack", door.global_position)
	ActionFeedback.send(get_tree(), &"door_smash", by)
	for c in game_match.humans():
		if c != by and c.global_position.distance_to(door.global_position) <= DOOR_NOISE_RADIUS:
			game_match.tell(c, DOOR_NOISE)


func _on_door_toggle() -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).door_toggle()


func _on_search() -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).item_action("")


func _on_item_used(id: String) -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).item_action(id)


func _on_mission_step() -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).mission_step()


func _on_mission_reveal() -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).reveal_mission()


func _on_mission_revealed(character: Character, done: bool, text: String) -> void:
	var state: String = MissionBoard.REVEAL_STATE[done]
	var who := roster.display_name_of(character.name)
	var line := (
		MissionBoard.REVEAL_YOU % [state, text]
		if who == Match.LOCAL_LABEL
		else MissionBoard.REVEAL % [who, state, text]
	)
	council_chat.announce(MissionBoard.CRIER, line)


func _on_task_step(station_id: String) -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).task_step(station_id)


func _on_task_score(station_id: String, value: int) -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).task_score(station_id, value)


func _on_upgrade_chosen(id: String) -> void:
	var input := game_match.player.get_node_or_null("PlayerInput") if game_match.player else null
	if input:
		(input as PlayerInput).choose_upgrade(id)


func _on_vote_requested(target: StringName, examine: bool) -> void:
	Sfx.play(&"ui_vote")
	if multiplayer.is_server():
		var voter := game_match.player.name if game_match.player else LOCAL_PLAYER
		council.cast_vote(voter, target, examine)
	else:
		council.request_vote(target, examine)


func _on_alarm_started(summons: String) -> void:
	var delay := ceili(council.settings.alarm_seconds)
	game_match.tell_everyone("%s Le conseil se réunit dans %d s." % [summons, delay])
	for carrier in game_match.carriers:
		if carrier.state != Carrier.State.HUMAN:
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
	hud.hide()
	$TouchControls.set_blocked(true)
	var local_id := game_match.player.name if is_instance_valid(game_match.player) else &""
	game_over_panel.show_result(winner, reason, roster, local_id)


@rpc("authority", "call_remote", "reliable")
func _show_game_over(winner: Roster.Team, reason: String, teams: Dictionary) -> void:
	roster.reveal_teams(teams)
	rules.show_end(winner, reason)
