class_name ThermalVision
extends CanvasLayer

const SHADER := preload("res://roles/thermal_silhouette.gdshader")
const HALO := preload("res://roles/thermal_halo.gdshader")
const WORLD := preload("res://roles/thermal_world.gdshader")
const GIRL_TITLE := "Roublard"
const GUARD_TITLE := "Garde"
const WARM := 0.74
const HOT := 0.97
const COLD := 0.3
const WORLD_PRIORITY := 100
const BODY_PRIORITY := 120
const TRAIL_RADIUS := 0.22
const MEMORY_RADIUS := 0.35
const MEMORY_HEIGHT := 1.7

@export var sight_range := 25.0
@export var far_sight_range := 40.0
@export var scent_range := 15.0
@export var patrol_range := 25.0
@export var patrol_seconds := 5.0
@export var trail_seconds := 5.0
@export var trail_spacing := 0.4
@export var memory_seconds := 10.0

var active := false
var far_sight := false
var scent := false
var trails := false
var memory := false
var patrol := false
var night := false
var shown := {}
var spotted := {}
var memory_marks := 0

var _materials: Array[ShaderMaterial] = []
var _graded := {}

var _warm := _material(WARM)
var _hot := _material(HOT)
var _cold := _material(COLD)
var _outdoors := {}
var _trail_left := 0.0
var _last_hot := Vector3.INF
var _marks: Array[Node3D] = []

var _world := _world_filter()


func _ready() -> void:
	add_to_group("dumpable")
	add_child(_world)


func update(viewer: Character, everyone: Array[Character]) -> void:
	var was_active := active
	active = (viewer != null and viewer.alive and viewer.hiding and viewer.role_title == GIRL_TITLE)
	_world.visible = active
	_grade(active)
	var smelling := (
		scent and viewer != null and viewer.alive and viewer.form == Character.Form.MONSTER
	)
	_track_patrol(viewer, everyone)
	shown.clear()
	for c in everyone:
		var heat: Material = null
		if active:
			heat = _heat_of(viewer, c)
		elif smelling:
			heat = _scent_of(viewer, c)
		elif spotted.has(String(c.name)):
			heat = _warm
		c.thermal = heat
		if heat:
			shown[String(c.name)] = _label(heat)
	if active:
		_remember_hot(viewer, everyone)
		_drop_trails(viewer, everyone)
	elif was_active and memory and _last_hot.is_finite() and viewer:
		_mark(viewer, _last_hot, _hot, memory_seconds, true)
		memory_marks += 1
	if not active:
		_last_hot = Vector3.INF


func dump_state() -> Dictionary:
	_marks = _marks.filter(func(m: Node3D) -> bool: return is_instance_valid(m))
	return {
		"active": active,
		"shown": shown,
		"spotted": spotted.keys(),
		"marks": _marks.size(),
		"memory_marks": memory_marks,
	}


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


func _scent_of(viewer: Character, c: Character) -> Material:
	if c == viewer or c.hiding or not c.alive:
		return null
	if c.global_position.distance_to(viewer.global_position) > scent_range:
		return null
	return _hot if c.form == Character.Form.MONSTER else _warm


func _track_patrol(viewer: Character, everyone: Array[Character]) -> void:
	var delta := get_process_delta_time()
	for key: String in spotted.keys():
		spotted[key] -= delta
		if spotted[key] <= 0.0:
			spotted.erase(key)
	var watching := (
		patrol and night and viewer != null and viewer.alive and viewer.role_title == GUARD_TITLE
	)
	if not watching:
		_outdoors.clear()
		spotted.clear()
		return
	for c in everyone:
		if c == viewer or not c.alive:
			continue
		var key := String(c.name)
		var outside := not _indoors(c)
		var near := c.global_position.distance_to(viewer.global_position) <= patrol_range
		if outside and _outdoors.get(key, true) == false and near:
			spotted[key] = patrol_seconds
		_outdoors[key] = outside


func _indoors(c: Character) -> bool:
	for area in get_tree().get_nodes_in_group(District.INDOOR_GROUP):
		if (area as Area3D).overlaps_body(c):
			return true
	return false


func _remember_hot(viewer: Character, everyone: Array[Character]) -> void:
	for c in everyone:
		if c != viewer and c.alive and c.form == Character.Form.MONSTER and c.thermal == _hot:
			_last_hot = c.global_position


func _drop_trails(viewer: Character, everyone: Array[Character]) -> void:
	if not trails:
		return
	_trail_left -= get_process_delta_time()
	if _trail_left > 0.0:
		return
	_trail_left = trail_spacing
	for c in everyone:
		if c.thermal == _warm or c.thermal == _hot:
			_mark(viewer, c.global_position, c.thermal as ShaderMaterial, trail_seconds, false)


func _mark(
	viewer: Character, at: Vector3, heat: ShaderMaterial, seconds: float, tall: bool
) -> void:
	var mark := MeshInstance3D.new()
	if tall:
		var capsule := CapsuleMesh.new()
		capsule.radius = MEMORY_RADIUS
		capsule.height = MEMORY_HEIGHT
		mark.mesh = capsule
	else:
		var sphere := SphereMesh.new()
		sphere.radius = TRAIL_RADIUS
		sphere.height = TRAIL_RADIUS * 2.0
		sphere.radial_segments = 8
		sphere.rings = 4
		mark.mesh = sphere
	mark.material_override = heat
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	viewer.get_parent().add_child(mark)
	mark.global_position = at
	var tween := mark.create_tween()
	tween.tween_property(mark, ^"scale", Vector3.ONE * 0.05, seconds)
	tween.tween_callback(mark.queue_free)
	_marks.append(mark)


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
