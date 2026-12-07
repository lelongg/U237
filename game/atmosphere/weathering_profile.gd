class_name WeatheringProfile
extends Resource

@export var materials: PackedStringArray = []
@export_range(0.0, 1.0) var grime := 0.35
@export var grime_height := 1.4
@export_range(0.0, 1.0) var streaks := 0.15
@export_range(0.0, 1.0) var porosity := 0.5
@export_range(0.0, 1.0) var wet_roughness := 0.22
@export var untinted_gain := 0.0
