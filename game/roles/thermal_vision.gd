class_name ThermalVision
extends CanvasLayer

const SHADER := preload("res://roles/thermal_silhouette.gdshader")
const HALO := preload("res://roles/thermal_halo.gdshader")
const WORLD := preload("res://roles/thermal_world.gdshader")
const GIRL_TITLE := "Roublard"
const WARM := 0.74
const HOT := 0.97
const COLD := 0.3
const WORLD_PRIORITY := 100
const BODY_PRIORITY := 120

@export var sight_range := 25.0
@export var far_sight_range := 40.0

var active := false
var far_sight := false
var shown := {}

var _materials: Array[ShaderMaterial] = []
var _graded := {}

var _warm := _material(WARM)
var _hot := _material(HOT)
var _cold := _material(COLD)

var _world := _world_filter()


func _ready() -> void:
	add_to_group("dumpable")
	add_child(_world)


func update(viewer: Character, everyone: Array[Character]) -> void:
	active = (viewer != null and viewer.alive and viewer.hiding and viewer.role_title == GIRL_TITLE)
	_world.visible = active
	_grade(active)
	shown.clear()
	for c in everyone:
		var heat := _heat_of(viewer, c) if active else null
		c.thermal = heat
		if heat:
			shown[String(c.name)] = _label(heat)


func dump_state() -> Dictionary:
	return {"active": active, "shown": shown}


func _grade(raw: bool) -> void:
	var env := get_viewport().world_3d.environment if is_inside_tree() else null
	if env == null:
		return
	if raw and _graded.is_empty():
		_graded = {"tonemap": env.tonemap_mode, "adjust": env.adjustment_enabled}
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.adjustment_enabled = false
	elif not raw and not _graded.is_empty():
		env.tonemap_mode = _graded["tonemap"]
		env.adjustment_enabled = _graded["adjust"]
		_graded = {}
	var exposure := 1.0 / maxf(env.tonemap_exposure, 0.01) if raw else 1.0
	for material in _materials:
		material.set_shader_parameter(&"exposure", exposure)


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


func _material(temperature: float) -> ShaderMaterial:
	var halo := ShaderMaterial.new()
	halo.shader = HALO
	halo.set_shader_parameter(&"temperature", temperature)
	halo.render_priority = BODY_PRIORITY - 1
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter(&"temperature", temperature)
	material.render_priority = BODY_PRIORITY
	material.next_pass = halo
	_materials.append(material)
	_materials.append(halo)
	return material


func _world_filter() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = WORLD
	material.render_priority = WORLD_PRIORITY
	quad.material = material
	_materials.append(material)
	var filter := MeshInstance3D.new()
	filter.name = "WorldFilter"
	filter.mesh = quad
	filter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	filter.extra_cull_margin = 16384.0
	filter.ignore_occlusion_culling = true
	filter.visible = false
	return filter
