extends Node3D

@onready var cycle: DayNightCycle = $DayNightCycle
@onready var lighting: PhaseLighting = $PhaseLighting
@onready var hud: Hud = $Hud
@onready var navigation: NavigationRegion3D = $NavigationRegion3D


func _ready() -> void:
	navigation.bake_navigation_mesh(false)
	cycle.phase_changed.connect(_on_phase_changed)


func _process(_delta: float) -> void:
	hud.show_time(cycle.time_left)


func _on_phase_changed(phase: DayNightCycle.Phase, day: int) -> void:
	lighting.show_phase(phase)
	hud.show_phase(phase, day)
