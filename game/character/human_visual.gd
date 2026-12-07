class_name HumanVisual
extends Node3D

const MODELS := {
	"Voyante": preload("res://assets/char_voyante.gltf"),
	"Chasseur": preload("res://assets/char_chasseur.gltf"),
	"Petite Fille": preload("res://assets/char_petite_fille.gltf"),
	"Sonneur": preload("res://assets/char_sonneur.gltf"),
	"Mage": preload("res://assets/char_mage.gltf"),
	"Apothicaire": preload("res://assets/char_apothicaire.gltf"),
	"Garde": preload("res://assets/char_garde.gltf"),
	"Mineur": preload("res://assets/char_mineur.gltf"),
}
const DEFAULT_MODEL := preload("res://assets/char_villageois.gltf")
const FOOT_OFFSET := -0.9
const WALK_SPEED := 0.3
const JOG_SPEED := 2.6
const CLIMB_SPEED := 0.8
const JOG_NATURAL_SPEED := 4.0
const BLEND := 0.2
const SPEED_WINDOW := 0.15
const COLOR_SLOT := "PlayerColor"
const SKIRT_BONE := "Skirt%d_%d"
const LEG_COLLIDERS := {
	"DEF-thigh.L": 0.085,
	"DEF-thigh.R": 0.085,
	"DEF-shin.L": 0.065,
	"DEF-shin.R": 0.065,
}
const SKIRT_RADIUS := 0.04
const TAIL_BONE := "Tail_%d"
const TAIL_RADIUS := 0.05

var model: Node3D
var model_title := "-"
var switches := 0

var _animation: AnimationPlayer
var _color_material := StandardMaterial3D.new()
var _last_position := Vector3.ZERO
var _dead := false
var _window_distance := 0.0
var _window_climb := 0.0
var _window_time := 0.0
var _clearance := INF
var _skirt_chains := 0


func _ready() -> void:
	_last_position = global_position
	visibility_changed.connect(_sync_playback)
	if model == null:
		show_role("")


func show_role(title: String) -> void:
	if title == model_title:
		return
	model_title = title
	if model:
		model.queue_free()
	model = MODELS.get(title, DEFAULT_MODEL).instantiate()
	model.rotation.y = PI
	model.position.y = FOOT_OFFSET
	add_child(model)
	_animation = model.find_children("*", "AnimationPlayer", true, false)[0]
	_add_springs()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i)
			if mat and mat.resource_name == COLOR_SLOT:
				mesh.set_surface_override_material(i, _color_material)
	if _dead:
		_play_death(true)
	else:
		_animation.play(&"Idle")
	_sync_playback()


func set_color(color: Color) -> void:
	_color_material.albedo_color = color


func play_death() -> void:
	_dead = true
	if _animation:
		_play_death(false)


func play_revive() -> void:
	_dead = false
	if _animation:
		_animation.play(&"Idle", BLEND)


func _play_death(instant: bool) -> void:
	_animation.speed_scale = 1.0
	_animation.play(&"Death01", 0.0 if instant else BLEND)
	if instant:
		_animation.seek(_animation.current_animation_length, true)


func _process(delta: float) -> void:
	var moved := global_position - _last_position
	_last_position = global_position
	if _dead or delta <= 0.0 or _animation == null:
		return
	_window_distance += Vector2(moved.x, moved.z).length()
	_window_climb += absf(moved.y)
	_window_time += delta
	if _window_time < SPEED_WINDOW:
		return
	var speed := _window_distance / _window_time
	var climb := _window_climb / _window_time
	_window_distance = 0.0
	_window_climb = 0.0
	_window_time = 0.0
	var wanted := &"Idle"
	_animation.speed_scale = 1.0
	if speed > JOG_SPEED:
		wanted = &"Jog_Fwd"
		_animation.speed_scale = speed / (JOG_NATURAL_SPEED * model.scale.x * _rig_scale())
	elif speed > WALK_SPEED or climb > CLIMB_SPEED:
		wanted = &"Walk"
	if _animation.current_animation != wanted:
		_animation.play(wanted, BLEND)
		switches += 1


func _skeleton() -> Skeleton3D:
	var found := model.find_children("*", "Skeleton3D", true, false)
	return found[0] as Skeleton3D if not found.is_empty() else null


func _add_springs() -> void:
	var skeleton := _skeleton()
	if skeleton == null:
		return
	var has_tail := skeleton.find_bone(TAIL_BONE % 0) >= 0
	if skeleton.find_bone(SKIRT_BONE % [0, 0]) < 0 and not has_tail:
		return
	var springs := SpringBoneSimulator3D.new()
	springs.name = "Springs"
	skeleton.add_child(springs)
	for bone: String in LEG_COLLIDERS:
		var length := _bone_length(skeleton, skeleton.find_bone(bone))
		var capsule := SpringBoneCollisionCapsule3D.new()
		capsule.bone_name = bone
		capsule.radius = LEG_COLLIDERS[bone]
		capsule.height = length + 2.0 * capsule.radius
		capsule.position_offset = Vector3(0.0, length * 0.5, 0.0)
		springs.add_child(capsule)
	var chains := 0
	while skeleton.find_bone(SKIRT_BONE % [chains, 0]) >= 0:
		chains += 1
	_skirt_chains = chains
	springs.setting_count = chains + (1 if has_tail else 0)
	for i in chains:
		var last := 0
		while skeleton.find_bone(SKIRT_BONE % [i, last + 1]) >= 0:
			last += 1
		springs.set_root_bone_name(i, SKIRT_BONE % [i, 0])
		springs.set_end_bone_name(i, SKIRT_BONE % [i, last])
		springs.set_extend_end_bone(i, true)
		springs.set_end_bone_length(
			i, _bone_length(skeleton, skeleton.find_bone(SKIRT_BONE % [i, last]))
		)
		springs.set_radius(i, SKIRT_RADIUS)
		springs.set_stiffness(i, 3.0)
		springs.set_drag(i, 0.6)
		springs.set_gravity(i, 1.0)
		springs.set_enable_all_child_collisions(i, true)
	if has_tail:
		_add_tail(skeleton, springs, chains)
	skeleton.skeleton_updated.connect(_measure_clearance.bind(skeleton))


func _add_tail(skeleton: Skeleton3D, springs: SpringBoneSimulator3D, index: int) -> void:
	var last := 0
	while skeleton.find_bone(TAIL_BONE % (last + 1)) >= 0:
		last += 1
	springs.set_root_bone_name(index, TAIL_BONE % 0)
	springs.set_end_bone_name(index, TAIL_BONE % last)
	springs.set_extend_end_bone(index, true)
	springs.set_end_bone_length(index, _bone_length(skeleton, skeleton.find_bone(TAIL_BONE % last)))
	springs.set_radius(index, TAIL_RADIUS)
	springs.set_stiffness(index, 4.0)
	springs.set_drag(index, 0.5)
	springs.set_gravity(index, 0.1)
	springs.set_enable_all_child_collisions(index, true)


func spring_clearance() -> float:
	return _clearance


func reset_clearance() -> void:
	_clearance = INF


func _measure_clearance(skeleton: Skeleton3D) -> void:
	if not skeleton.is_inside_tree():
		return
	var springs := skeleton.get_node("Springs") as SpringBoneSimulator3D
	var scale := skeleton.global_basis.get_scale().x
	var joints: Array[Vector3] = []
	for i in _skirt_chains:
		var bone := skeleton.get_bone_children(skeleton.find_bone(springs.get_root_bone_name(i)))[0]
		while bone >= 0:
			joints.append(skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin)
			var children := skeleton.get_bone_children(bone)
			bone = children[0] if not children.is_empty() else -1
	var best := INF
	for capsule: SpringBoneCollisionCapsule3D in springs.get_children():
		var pose := (
			skeleton.global_transform
			* skeleton.get_bone_global_pose(skeleton.find_bone(capsule.bone_name))
		)
		var length := (capsule.height - 2.0 * capsule.radius) * scale
		var a := pose.origin
		var b := a + pose.basis.y.normalized() * length
		for joint in joints:
			var closest := Geometry3D.get_closest_point_to_segment(joint, a, b)
			best = minf(best, joint.distance_to(closest) - (capsule.radius + SKIRT_RADIUS) * scale)
	_clearance = minf(_clearance, best)


func _bone_length(skeleton: Skeleton3D, bone: int) -> float:
	for child in skeleton.get_bone_children(bone):
		return skeleton.get_bone_rest(child).origin.length()
	return 0.1


func _rig_scale() -> float:
	var rig := model.find_children("*", "Skeleton3D", true, false)
	if rig.is_empty():
		return 1.0
	return (rig[0] as Node3D).global_basis.get_scale().x / global_basis.get_scale().x


func _sync_playback() -> void:
	var active := is_visible_in_tree()
	set_process(active)
	if _animation:
		_animation.active = active
	_last_position = global_position


func current_animation() -> String:
	return String(_animation.current_animation) if _animation else ""
