class_name ShaderWarmup
extends Node3D

const CELL := 0.12
const COLUMNS := 16
const RIG_DEPTH := 2.6
const GAP := 0.8
const SAMPLE_COLOR := Color(0.5, 0.5, 0.5)

@export var phase_lighting: PhaseLighting
@export var scan_root: Node
@export var extra_scenes: Array[PackedScene] = []
@export var frames_per_preset := 2
@export var rig_origin := Vector3(0, -120, 0)
@export var overlay: CanvasItem

var copies := 0
var presets := 0
var done := false


func _ready() -> void:
	add_to_group("dumpable")
	if overlay:
		overlay.hide()


func run() -> void:
	if DisplayServer.get_name() == "headless" or phase_lighting == null:
		_finish()
		return
	if overlay:
		overlay.show()
	var rig := Node3D.new()
	add_child(rig)
	rig.global_position = rig_origin
	var camera := Camera3D.new()
	rig.add_child(camera)
	var previous := get_viewport().get_camera_3d()
	camera.make_current()
	var lit := Node3D.new()
	rig.add_child(lit)
	for scene in extra_scenes:
		_place_scene(lit, scene.instantiate())
	_fill(lit, scan_root if scan_root else get_parent())
	var size := Vector2(COLUMNS, ceili(copies / float(COLUMNS))) * CELL
	var top := size.y * 0.5
	lit.position = Vector3(-GAP - size.x, top, -RIG_DEPTH)
	var unlit := lit.duplicate() as Node3D
	unlit.position = Vector3(GAP, top, -RIG_DEPTH)
	rig.add_child(unlit)
	var light := OmniLight3D.new()
	light.omni_range = size.length() * 0.5 + CELL
	light.position = lit.position + Vector3(size.x * 0.5, -top, CELL * 2)
	rig.add_child(light)
	await _cycle_presets()
	if is_instance_valid(previous):
		previous.make_current()
	else:
		camera.clear_current(true)
	rig.queue_free()
	await _cycle_presets()
	phase_lighting.release()
	_finish()


func dump_state() -> Dictionary:
	return {"done": done, "copies": copies, "presets": presets}


func _cycle_presets() -> void:
	for preset in phase_lighting.all_presets():
		phase_lighting.hold(preset)
		presets += 1
		for i in frames_per_preset:
			await get_tree().process_frame


func _finish() -> void:
	done = true
	if overlay:
		overlay.hide()


func _fill(grid: Node3D, root: Node) -> void:
	var seen := {}
	for geometry: GeometryInstance3D in grid.find_children("*", "GeometryInstance3D", true, false):
		seen[_key(geometry)] = true
	for geometry: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		if grid.is_ancestor_of(geometry):
			continue
		var key := _key(geometry)
		if seen.has(key):
			continue
		seen[key] = true
		_place(grid, _copy(geometry))
	for sample in _samples():
		_place(grid, sample)


func _key(geometry: GeometryInstance3D) -> String:
	var parts: Array = [geometry.get_class(), geometry.material_override, geometry.cast_shadow]
	if geometry is MeshInstance3D:
		var mesh_instance := geometry as MeshInstance3D
		parts.append(mesh_instance.mesh)
		for i in mesh_instance.get_surface_override_material_count():
			parts.append(mesh_instance.get_surface_override_material(i))
	elif geometry is MultiMeshInstance3D:
		parts.append((geometry as MultiMeshInstance3D).multimesh)
	elif geometry is CPUParticles3D:
		parts.append((geometry as CPUParticles3D).mesh)
	elif geometry is GPUParticles3D:
		parts.append((geometry as GPUParticles3D).draw_pass_1)
		parts.append((geometry as GPUParticles3D).process_material)
	elif geometry is SpriteBase3D or geometry is Label3D:
		parts.append(geometry.get("texture"))
	return str(parts)


func _copy(geometry: GeometryInstance3D) -> GeometryInstance3D:
	var copy := geometry.duplicate(0) as GeometryInstance3D
	for child in copy.get_children():
		copy.remove_child(child)
		child.free()
	copy.visible = true
	copy.visibility_range_begin = 0.0
	copy.visibility_range_end = 0.0
	copy.transform = Transform3D.IDENTITY
	if copy is MeshInstance3D:
		(copy as MeshInstance3D).skeleton = NodePath()
	if copy is CPUParticles3D:
		(copy as CPUParticles3D).emitting = true
	if copy is GPUParticles3D:
		(copy as GPUParticles3D).emitting = true
	return copy


func _place(grid: Node3D, node: GeometryInstance3D) -> void:
	var size := node.get_aabb().get_longest_axis_size()
	var cell := Vector3(copies % COLUMNS, -(copies / COLUMNS), 0) * CELL
	grid.add_child(node)
	if size > 0.0:
		node.scale = Vector3.ONE * (CELL * 0.8 / size)
	node.position = cell - node.get_aabb().get_center() * node.scale
	copies += 1


func _place_scene(grid: Node3D, scene: Node3D) -> void:
	grid.add_child(scene)
	var bounds := AABB()
	for geometry: GeometryInstance3D in scene.find_children("*", "GeometryInstance3D", true, false):
		bounds = bounds.merge(geometry.get_aabb())
	var size := bounds.get_longest_axis_size()
	if size > 0.0:
		scene.scale = Vector3.ONE * (CELL * 0.8 / size)
	scene.position = Vector3(copies % COLUMNS, -(copies / COLUMNS), 0) * CELL
	for player: AnimationPlayer in scene.find_children("*", "AnimationPlayer", true, false):
		var names := player.get_animation_list()
		if not names.is_empty():
			player.play(names[0])
	copies += 1


func _samples() -> Array[GeometryInstance3D]:
	var plain := StandardMaterial3D.new()
	plain.albedo_color = SAMPLE_COLOR
	var glowing := plain.duplicate() as StandardMaterial3D
	glowing.emission_enabled = true
	glowing.emission = SAMPLE_COLOR
	var result: Array[GeometryInstance3D] = []
	for material in [plain, glowing]:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.material_override = material
		result.append(box)
	var label := Label3D.new()
	label.text = "U237"
	result.append(label)
	return result

