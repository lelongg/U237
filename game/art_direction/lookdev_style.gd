class_name LookdevStyle
extends Resource

enum Shading { PBR, TOON, VERTEX }

@export var title := ""
@export var shading := Shading.PBR
@export var palette: Dictionary = {}
@export var roughness := 0.85
@export_range(0.0, 1.0) var grime := 0.0
@export var outline_width := 0.0
@export var outline_color := Color.BLACK
@export_range(1, 8) var pixel_shrink := 1
@export var emission_energy := 2.0

@export_group("Day")
@export var day_sky := Color(0.6, 0.6, 0.6)
@export var day_ambient := Color(0.5, 0.5, 0.5)
@export var day_ambient_energy := 0.6
@export var day_sun := Color(1, 0.95, 0.85)
@export var day_sun_energy := 1.2
@export var day_fog_density := 0.02

@export_group("Night")
@export var night_sky := Color(0.02, 0.03, 0.05)
@export var night_ambient := Color(0.2, 0.25, 0.35)
@export var night_ambient_energy := 0.3
@export var night_moon := Color(0.5, 0.6, 0.8)
@export var night_moon_energy := 0.15
@export var night_fog_density := 0.05

@export_group("Lights")
@export var torch_color := Color(1, 0.6, 0.3)
@export var torch_energy := 2.0
@export var torch_range := 7.0
@export var lueur_color := Color(0.45, 0.75, 1)
@export var lueur_energy := 2.0
@export var lueur_range := 5.0
@export var rim_energy := 4.0
@export var backdrop_strength := 0.35

@export_group("Post")
@export var glow := true
@export var glow_intensity := 0.8
@export var tonemap := Environment.TONE_MAPPER_FILMIC
@export var exposure := 1.0
@export var saturation := 1.0
