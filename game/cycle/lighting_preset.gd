class_name LightingPreset
extends Resource

@export var sun_color := Color.WHITE
@export var sun_energy := 1.0
@export var sun_shadows := true
@export_range(0.0, 1.0) var sun_shadow_opacity := 1.0
@export var daylight := 1.0
@export_range(-90.0, 0.0) var sun_pitch_degrees := -45.0
@export var ambient_color := Color(0.6, 0.6, 0.6)
@export var ambient_energy := 0.5
@export var sky_texture: Texture2D
@export var sky_tint := Color.WHITE
@export var fog_color := Color(0.62, 0.64, 0.62)
@export var fog_density := 0.008
@export var fog_height_density := 0.0
@export var volumetric_fog_density := 0.0
@export var torch_energy := 0.0
@export var window_glow := 0.0
@export var mist_color := Color(0.5, 0.52, 0.55)
@export_range(0.0, 1.0) var mist_opacity := 0.0
@export_range(0.0, 1.0) var dust := 0.0
@export var exposure := 1.1
@export_range(0.0, 1.0) var wetness := 0.0
