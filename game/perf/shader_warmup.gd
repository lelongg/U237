class_name ShaderWarmup
extends Node3D

signal finished

const CELL := 0.12
const COLUMNS := 16
const RIG_DEPTH := 2.6
const SAMPLE_COLOR := Color(0.5, 0.5, 0.5)
const CHARACTER_EYE := 1.0
const CHARACTER_VIEW := 2.5
const STAGE_LIGHTS := "Lumières du jour et de la nuit"
const STAGE_CHARACTERS := "Habitants"
const STAGE_STREETS := "Rues du village"

static var warmed := false

@export var phase_lighting: PhaseLighting
@export var scan_root: Node
@export var extra_scenes: Array[PackedScene] = []
@export var extra_materials: Array[Material] = []
@export var frames_per_preset := 2
@export var rig_origin := Vector3(0, -120, 0)
@export var overlay: LoadingScreen
@export var street_view := Transform3D(Basis.IDENTITY, Vector3(0, 3, 9))

var stand_ins: Array[Node3D] = []
var copies := 0
var presets := 0
var visits := 0
var done := false
var running := false
var stage := ""
var _holds_total := 1
var _hidden_lights: Array[Light3D] = []


func _ready() -> void:
	add_to_group("dumpable")
	if overlay:
		overlay.hide()


func run(show_overlay := true) -> void:
	if DisplayServer.get_name() == "headless" or phase_lighting == null:
		_finish()
		return
	running = true
	var visited := _visit_targets().size()
	_holds_total = phase_lighting.all_presets().size() * (4 + 2 * visited)
	if overlay and show_overlay:
		_report(STAGE_LIGHTS)
	var rig := Node3D.new()
	add_child(rig)
	rig.global_position = rig_origin
	var camera := Camera3D.new()
	rig.add_child(camera)
	var previous := get_viewport().get_camera_3d()
	camera.make_current()
	var grid := Node3D.new()
	rig.add_child(grid)
	for scene in extra_scenes:
		_place_scene(grid, scene.instantiate())
	_fill(grid, scan_root if scan_root else get_parent())
	var size := Vector2(COLUMNS, ceili(copies / float(COLUMNS))) * CELL
	var top := size.y * 0.5
	grid.position = Vector3(-size.x * 0.5, top, -RIG_DEPTH)
	var light := OmniLight3D.new()
	light.omni_range = size.length() + RIG_DEPTH
	light.position = Vector3(0, 0, CELL * 2 - RIG_DEPTH)
	rig.add_child(light)
	stage = STAGE_LIGHTS
	await _cycle_presets()
	light.visible = false
	await _cycle_presets()
	if not is_inside_tree():
		return
	stage = STAGE_CHARACTERS
	await _visit_characters(camera)
	if not is_inside_tree():
		return
	stage = STAGE_STREETS
	if is_instance_valid(previous):
		previous.make_current()
		rig.queue_free()
	else:
		camera.global_transform = street_view
		for child in rig.get_children():
			if child != camera:
				child.queue_free()
	await _cycle_presets()
	await _cycle_presets(true)
	if not is_inside_tree():
		return
	if is_instance_valid(rig):
		rig.queue_free()
	phase_lighting.release()
	warmed = true
	_finish()


func progress() -> float:
	return clampf(float(presets) / _holds_total, 0.0, 1.0)


func dump_state() -> Dictionary:
	return {
		"done": done,
		"warmed": warmed,
		"copies": copies,
		"presets": presets,
		"visits": visits,
		"progress": progress(),
		"sounds": _sounds_playing(),
	}


func _sounds_playing() -> int:
	var playing := 0
	for node in find_children("*", "", true, false):
		if node.get("playing") == true and node.has_method("get_playback_position"):
			playing += 1
	return playing


func _cycle_presets(dark := false) -> void:
	for preset in phase_lighting.all_presets():
		phase_lighting.hold(preset, not dark)
		presets += 1
		if dark:
			_hide_point_lights()
			RenderingServer.frame_pre_draw.connect(_hide_point_lights)
		for i in frames_per_preset:
			if not is_inside_tree():
				break
			await get_tree().process_frame
		if dark:
			_stop_hiding_lights()
		if not is_inside_tree():
			return
		if overlay and overlay.visible:
			_report(stage)


func _visit_characters(camera: Camera3D) -> void:
	for character: Node3D in _visit_targets():
		var target := character.global_position + Vector3.UP * CHARACTER_EYE
		camera.global_position = target + character.global_basis.z * CHARACTER_VIEW
		camera.look_at(target)
		var visual := character.get("visual") as Node3D if character is Character else character
		var was_visible := visual != null and visual.visible
		if visual:
			visual.visible = true
		await _cycle_presets()
		await _cycle_presets(true)
		if not is_inside_tree():
			return
		if visual:
			visual.visible = was_visible
		visits += 1


func _visit_targets() -> Array[Node3D]:
	var targets: Array[Node3D] = []
	for character: Node3D in get_tree().get_nodes_in_group(Character.GROUP):
		targets.append(character)
	targets.append_array(stand_ins)
	return targets


func _report(text: String) -> void:
	overlay.show_progress(progress(), text)


func _exit_tree() -> void:
	_stop_hiding_lights()


func _stop_hiding_lights() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_hide_point_lights):
		RenderingServer.frame_pre_draw.disconnect(_hide_point_lights)
		_show_point_lights()


func _hide_point_lights() -> void:
	if not is_inside_tree():
		return
	for light: Light3D in get_tree().root.find_children("*", "Light3D", true, false):
		if light.visible and not light is DirectionalLight3D:
			light.visible = false
			_hidden_lights.append(light)


func _show_point_lights() -> void:
	for light in _hidden_lights:
		if is_instance_valid(light):
			light.visible = true
	_hidden_lights.clear()


func _finish() -> void:
	done = true
	running = false
	if overlay:
		overlay.hide()
	finished.emit()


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
	return copy


func _place(grid: Node3D, node: GeometryInstance3D) -> void:
	var size := node.get_aabb().get_longest_axis_size()
	var cell := Vector3(copies % COLUMNS, -(copies / COLUMNS), 0) * CELL
	grid.add_child(node)
	if node is CPUParticles3D:
		(node as CPUParticles3D).emitting = true
	if node is GPUParticles3D:
		(node as GPUParticles3D).emitting = true
	if size > 0.0:
		node.scale = Vector3.ONE * (CELL * 0.8 / size)
	node.position = cell - node.get_aabb().get_center() * node.scale
	copies += 1


func _place_scene(grid: Node3D, scene: Node3D) -> void:
	for node in scene.find_children("*", "", true, false):
		if node is AudioStreamPlayer or node is AudioStreamPlayer2D or node is AudioStreamPlayer3D:
			node.get_parent().remove_child(node)
			node.free()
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
	for material in extra_materials:
		var quad := MeshInstance3D.new()
		quad.mesh = QuadMesh.new()
		quad.material_override = material
		quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		result.append(quad)
	var label := Label3D.new()
	label.text = "U237"
	result.append(label)
	return result
