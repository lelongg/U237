class_name ThermalVision
extends CanvasLayer

const SHADER := preload("res://roles/thermal_silhouette.gdshader")
const GIRL_TITLE := "Roublard"
const WARM := Color(1.0, 0.55, 0.12, 0.85)
const HOT := Color(1.0, 0.05, 0.03, 0.95)
const COLD := Color(0.25, 0.45, 0.85, 0.7)

@export var sight_range := 25.0
@export var far_sight_range := 40.0

var active := false
var far_sight := false
var shown := {}

var _warm := _material(WARM)
var _hot := _material(HOT)
var _cold := _material(COLD)

@onready var tint: ColorRect = $Tint


func _ready() -> void:
	add_to_group("dumpable")
	tint.visible = false


func update(viewer: Character, everyone: Array[Character]) -> void:
	active = (viewer != null and viewer.alive and viewer.hiding and viewer.role_title == GIRL_TITLE)
	tint.visible = active
	shown.clear()
	for c in everyone:
		var heat := _heat_of(viewer, c) if active else null
		c.thermal = heat
		if heat:
			shown[String(c.name)] = _label(heat)


func dump_state() -> Dictionary:
	return {"active": active, "shown": shown}


func _heat_of(viewer: Character, c: Character) -> Material:
	if c == viewer or c.hiding or c.smoked:
		return null
	if c.body_position().distance_to(viewer.global_position) > _range():
		return null
	if not c.alive:
		return _cold
	return _hot if c.form == Character.Form.MONSTER else _warm


func _range() -> float:
	return far_sight_range if far_sight else sight_range


func _label(heat: Material) -> String:
	if heat == _hot:
		return "hot"
	return "cold" if heat == _cold else "warm"


func _material(color: Color) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"heat", color)
	material.render_priority = 10
	return material
