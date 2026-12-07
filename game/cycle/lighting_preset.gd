class_name LightingPreset
extends Resource

@export var sun_color := Color.WHITE
@export var sun_energy := 1.0
@export var sun_shadows := true
@export_range(-90.0, 0.0) var sun_pitch_degrees := -45.0
@export var ambient_color := Color(0.6, 0.6, 0.6)
@export var ambient_energy := 0.5
@export var sky_top_color := Color(0.4, 0.5, 0.6)
@export var sky_horizon_color := Color(0.65, 0.67, 0.68)
@export var fog_color := Color(0.62, 0.64, 0.62)
@export var fog_density := 0.008
@export var torch_energy := 0.0
