extends Node3D

const LOCAL_PLAYER := &"Player"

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


func _ready() -> void:
	navigation.bake_navigation_mesh(false)
	cycle.phase_changed.connect(_on_phase_changed)
	game_match.notice.connect(hud.notify)
	council.finished.connect(_on_council_finished)
	council_panel.bind(council, roster, LOCAL_PLAYER)
	council_panel.vote_requested.connect(_on_vote_requested)
	rules.game_over.connect(_on_game_over)


func _process(_delta: float) -> void:
	hud.show_time(council.time_left if council.is_running() else cycle.time_left)
	if game_match.is_player_carrier():
		var carrier := game_match.carrier
		var monster := carrier.state == Carrier.State.MONSTER
		var text := ""
		if carrier.can_mutate():
			text = "Muer (F)"
		elif monster:
			text = "Humain (F)"
		hud.show_actions(text, monster)
	else:
		hud.show_actions("", false)
	var role := game_match.player_role()
	hud.show_power(role.power_label() if role and role.can_use_power() else "")


func _on_phase_changed(phase: DayNightCycle.Phase, day: int) -> void:
	lighting.show_phase(phase)
	game_match.set_phase(phase)
	hud.show_phase(phase, day)
	var in_council := phase == DayNightCycle.Phase.COUNCIL
	cycle.set_process(not in_council and not rules.over)
	if in_council:
		council.start()
	else:
		council.abort()


func _on_vote_requested(target: StringName) -> void:
	council.cast_vote(LOCAL_PLAYER, target)


func _on_council_finished() -> void:
	if not rules.over:
		cycle.skip_to_next_phase()


func _on_game_over(winner: Roster.Team, reason: String) -> void:
	cycle.set_process(false)
	council.abort()
	game_over_panel.show_result(winner, reason, roster)
