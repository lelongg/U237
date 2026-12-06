extends Node3D

@onready var cycle: DayNightCycle = $DayNightCycle
@onready var lighting: PhaseLighting = $PhaseLighting
@onready var hud: Hud = $Hud
@onready var navigation: NavigationRegion3D = $NavigationRegion3D
@onready var game_match: Match = $Match


func _ready() -> void:
	navigation.bake_navigation_mesh(false)
	cycle.phase_changed.connect(_on_phase_changed)
	game_match.notice.connect(hud.notify)


func _process(_delta: float) -> void:
	hud.show_time(cycle.time_left)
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
