class_name HumanVisual
extends Node3D

const MODELS := {
	"Prêcheur": preload("res://assets/char_voyante.gltf"),
	"Chasseur": preload("res://assets/char_chasseur.gltf"),
	"Roublard": preload("res://assets/char_petite_fille.gltf"),
	"Sonneur": preload("res://assets/char_sonneur.gltf"),
	"Mage": preload("res://assets/char_mage.gltf"),
	"Apothicaire": preload("res://assets/char_apothicaire.gltf"),
	"Garde": preload("res://assets/char_garde.gltf"),
	"Mineur": preload("res://assets/char_mineur.gltf"),
}
const DEFAULT_MODEL := preload("res://assets/char_villageois.gltf")
const CLIMB_SCENE := preload("res://assets/anim_climb_ladder.glb")
const CLIMB := &"ladder/Climb"
const ACTIONS_SCENE := preload("res://assets/anim_actions.glb")
const ACTIONS := &"act"
const HIPS := "DEF-hips"
const MIN_TURN_SECONDS := 1.0
const UPPER_ROOT := "DEF-spine.001"
const UPPER := &"up"
const CLIMB_CYCLE_RISE := 0.6
const FOOT_OFFSET := -0.9
const WALK_SPEED := 0.3
const JOG_SPEED := 2.6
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

static var _clip_cache := {}

var model: Node3D
var model_title := "-"
var switches := 0
var crouching := false
var last_action := &""
var actions_played := 0
var casts_proxy_shadow := true

var _animation: AnimationPlayer
var _color_material := StandardMaterial3D.new()
var _last_position := Vector3.ZERO
var _dead := false
var _window_distance := 0.0
var _window_rise := 0.0
var _window_time := 0.0
var _clearance := INF
var _skirt_chains := 0
var _action_left := 0.0
var _upper: AnimationPlayer
var _upper_left := 0.0
var _upper_fade := 0.0
var _speed := 0.0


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
	_add_clip(_clip_source(CLIMB_SCENE), &"ladder", &"Climb")
	_add_actions()
	_add_upper_layer()
	_add_springs()
	for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.mesh.surface_get_material(i)
			if mat and mat.resource_name == COLOR_SLOT:
				mesh.set_surface_override_material(i, _color_material)
	if casts_proxy_shadow:
		ShadowProxy.apply(model)
	if _dead:
		_play_death(true)
	else:
		_animation.play(&"Idle")
	_sync_playback()


func set_color(color: Color) -> void:
	_color_material.albedo_color = color


func play_death() -> void:
	_dead = true
	_stop_upper()
	if _animation:
		_play_death(false)


func play_revive() -> void:
	_dead = false
	_action_left = 0.0
	if _animation:
		_animation.play(&"Idle", BLEND)


func play_action(clip: StringName, speed := 1.0, toward: Variant = null) -> bool:
	var full := StringName("%s/%s" % [ACTIONS, clip])
	if _dead or _animation == null or not _animation.has_animation(full):
		return false
	if _riding() or _on_rungs():
		return false
	last_action = clip
	actions_played += 1
	if _speed > WALK_SPEED and _play_upper(clip, speed, 0.0):
		return true
	_animation.speed_scale = speed
	_animation.play(full, BLEND * 0.5)
	_action_left = _animation.get_animation(full).length / maxf(speed, 0.01)
	if toward is Vector3:
		FaceTarget.turn(self, toward, maxf(_action_left, MIN_TURN_SECONDS))
	return true


func acting() -> bool:
	return _action_left > 0.0 or _upper_left > 0.0


func upper_action() -> String:
	if _upper == null or not _upper.is_playing() or _upper_left <= 0.0:
		return ""
	return String(_upper.current_animation)


func _play_upper(clip: StringName, speed: float, from: float) -> bool:
	var clip_name := StringName("%s/%s" % [UPPER, clip])
	if _upper == null or not _upper.has_animation(clip_name):
		return false
	_upper.stop()
	_sync_upper_to_body()
	_upper.speed_scale = speed
	_upper.play(clip_name, BLEND)
	if from > 0.0:
		_upper.seek(from, true)
	_upper_left = (_upper.get_animation(clip_name).length - from) / maxf(speed, 0.01)
	_upper_fade = 0.0
	return true


func _sync_upper_to_body() -> bool:
	var body := StringName("%s/%s" % [UPPER, _animation.current_animation])
	if not _upper.has_animation(body):
		return false
	_upper.speed_scale = _animation.speed_scale
	_upper.play(body)
	_upper.seek(_animation.current_animation_position, true)
	return true


func _tick_upper(delta: float) -> void:
	if _upper == null:
		return
	if _upper_left > 0.0 and (_on_rungs() or _riding()):
		_stop_upper()
		return
	if _upper_left > 0.0:
		_upper_left -= delta
		if _upper_left > 0.0:
			return
		var body := StringName("%s/%s" % [UPPER, _animation.current_animation])
		if _upper.has_animation(body):
			_upper.speed_scale = _animation.speed_scale
			_upper.play(body, BLEND)
			_upper.seek(_animation.current_animation_position, true)
			_upper_fade = BLEND
		else:
			_upper.stop()
	elif _upper_fade > 0.0:
		_upper_fade -= delta
		if _upper_fade <= 0.0:
			_upper.stop()


func _stop_upper() -> void:
	_upper_left = 0.0
	_upper_fade = 0.0
	if _upper:
		_upper.stop()


func _add_upper_layer() -> void:
	var skeleton := _skeleton()
	if skeleton == null or skeleton.find_bone(UPPER_ROOT) < 0:
		return
	var bones := {}
	var stack: Array[int] = [skeleton.find_bone(UPPER_ROOT)]
	while not stack.is_empty():
		var bone: int = stack.pop_back()
		bones[skeleton.get_bone_name(bone)] = true
		for child in skeleton.get_bone_children(bone):
			stack.append(child)
	var library := AnimationLibrary.new()
	for full in _animation.get_animation_list():
		if String(full).begins_with("ladder/") or full == &"Death01":
			continue
		var clip := _animation.get_animation(full).duplicate() as Animation
		for i in range(clip.get_track_count() - 1, -1, -1):
			var bone := String(clip.track_get_path(i).get_concatenated_subnames())
			if not bones.has(bone) or clip.track_get_type(i) != Animation.TYPE_ROTATION_3D:
				clip.remove_track(i)
		library.add_animation(StringName(String(full).trim_prefix("%s/" % ACTIONS)), clip)
	_upper = AnimationPlayer.new()
	_upper.name = "UpperBody"
	_animation.get_parent().add_child(_upper)
	_upper.root_node = _upper.get_path_to(_animation.get_node(_animation.root_node))
	_upper.add_animation_library(UPPER, library)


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
	_window_rise += moved.y
	_window_time += delta
	_tick_upper(delta)
	if _action_left > 0.0:
		_action_left -= delta
		var walking := _window_time >= SPEED_WINDOW and _window_distance / _window_time > WALK_SPEED
		if _action_left > 0.0 and not walking:
			return
		if _action_left > 0.0:
			_play_upper(last_action, _animation.speed_scale, _animation.current_animation_position)
		_action_left = 0.0
		_animation.speed_scale = 1.0
	if _window_time < SPEED_WINDOW:
		return
	var speed := _window_distance / _window_time
	_speed = speed
	var rise := _window_rise / _window_time
	_window_distance = 0.0
	_window_rise = 0.0
	_window_time = 0.0
	var wanted := &"Idle"
	_animation.speed_scale = 1.0
	if _riding():
		wanted = &"Idle"
	elif crouching and _animation.has_animation(&"Crouch_Idle"):
		wanted = &"Crouch_Idle"
	elif _on_rungs() and _animation.has_animation(CLIMB):
		wanted = CLIMB
		_animation.speed_scale = rise / CLIMB_CYCLE_RISE
	elif speed > JOG_SPEED:
		wanted = &"Jog_Fwd"
		_animation.speed_scale = speed / (JOG_NATURAL_SPEED * model.scale.x * _rig_scale())
	elif speed > WALK_SPEED:
		wanted = &"Walk"
	if _animation.current_animation != wanted:
		_animation.play(wanted, BLEND)
		switches += 1


func _riding() -> bool:
	var body := get_parent().get_parent() as Character
	return body != null and body.riding()


func _on_rungs() -> bool:
	var body := get_parent().get_parent() as Character
	if body == null:
		return false
	var ladder := Ladder.around(body)
	return ladder != null and ladder.on_rungs(body.feet_position())


func _add_clip(source: Animation, library_name: StringName, clip_name: StringName) -> void:
	var clip := _retarget(source, true)
	if clip == null:
		return
	var library := AnimationLibrary.new()
	library.add_animation(clip_name, clip)
	_animation.add_animation_library(library_name, library)


func _add_actions() -> void:
	if _skeleton() == null:
		return
	var scene := ACTIONS_SCENE.instantiate()
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	var source_skeleton: Skeleton3D = scene.find_children("*", "Skeleton3D", true, false)[0]
	var library := AnimationLibrary.new()
	for clip_name in player.get_animation_list():
		var clip := _retarget(player.get_animation(clip_name), false, source_skeleton)
		if clip:
			library.add_animation(clip_name, clip)
	_animation.add_animation_library(ACTIONS, library)
	scene.free()


func _retarget(source: Animation, loop: bool, source_skeleton: Skeleton3D = null) -> Animation:
	var skeleton := _skeleton()
	if skeleton == null:
		return null
	var root := _animation.get_node(_animation.root_node)
	var skeleton_path := str(root.get_path_to(skeleton))
	var clip := Animation.new()
	clip.length = source.length
	clip.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for i in source.get_track_count():
		var bone := String(source.track_get_path(i).get_concatenated_subnames())
		if skeleton.find_bone(bone) < 0:
			continue
		var type := source.track_get_type(i)
		if type == Animation.TYPE_ROTATION_3D:
			var track := clip.add_track(Animation.TYPE_ROTATION_3D)
			clip.track_set_path(track, NodePath(skeleton_path + ":" + bone))
			for k in source.track_get_key_count(i):
				clip.rotation_track_insert_key(
					track, source.track_get_key_time(i, k), source.track_get_key_value(i, k)
				)
		elif type == Animation.TYPE_POSITION_3D and bone == HIPS and source_skeleton:
			_add_hips_track(clip, source, i, skeleton, source_skeleton, skeleton_path)
	return clip


func _add_hips_track(
	clip: Animation,
	source: Animation,
	index: int,
	skeleton: Skeleton3D,
	source_skeleton: Skeleton3D,
	skeleton_path: String
) -> void:
	var source_bone := source_skeleton.find_bone(HIPS)
	if source_bone < 0:
		return
	var source_rest := source_skeleton.get_bone_rest(source_bone).origin
	var rest := skeleton.get_bone_rest(skeleton.find_bone(HIPS)).origin
	var ratio := rest.length() / maxf(source_rest.length(), 0.001)
	var track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(track, NodePath(skeleton_path + ":" + HIPS))
	for k in source.track_get_key_count(index):
		var value: Vector3 = source.track_get_key_value(index, k)
		clip.position_track_insert_key(
			track, source.track_get_key_time(index, k), rest + (value - source_rest) * ratio
		)


static func _clip_source(packed: PackedScene) -> Animation:
	if _clip_cache.has(packed):
		return _clip_cache[packed]
	var scene := packed.instantiate()
	var player: AnimationPlayer = scene.find_children("*", "AnimationPlayer", true, false)[0]
	_clip_cache[packed] = player.get_animation(player.get_animation_list()[0])
	scene.free()
	return _clip_cache[packed]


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
	if _upper:
		_upper.active = active
	_last_position = global_position


func current_animation() -> String:
	return String(_animation.current_animation) if _animation else ""
