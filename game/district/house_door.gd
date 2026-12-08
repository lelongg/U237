class_name HouseDoor
extends StaticBody3D

signal smashed(by: Character, silent: bool)

const GROUP := &"house_door"
const WOOD_COLOR := Color(0.55, 0.48, 0.42)
const WOOD_TEXTURE := preload("res://assets/textures/dark_planks_diff.jpg")
const WOOD_NORMAL := preload("res://assets/textures/dark_planks_nor.jpg")
const WOOD_TILE := 1.2
const THICKNESS := 0.06
const SWING_SECONDS := 0.25
const SMASH_REACH := 0.9
const CROSS_SIDE := 0.42
const CROSS_HEIGHT := 1.55
const CROSS_SIZE := 0.38
const WALL_HALF := 0.17

static var _material: StandardMaterial3D
static var _chalk_material: StandardMaterial3D

@export var width := 1.2
@export var height := 2.15
@export var reach := 1.8

var closed := false
var broken := false
var chalked := false

var _facing := 0.0
var _open_yaw := -PI / 2
var _shape: CollisionShape3D
var _leaf: MeshInstance3D
var _tween: Tween
var _debris: DoorDebris
var _smash_side := 1.0
var _cross: Node3D


static func _wood() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.albedo_color = WOOD_COLOR
		_material.albedo_texture = WOOD_TEXTURE
		_material.normal_enabled = true
		_material.normal_texture = WOOD_NORMAL
		_material.roughness = 0.9
		_material.uv1_triplanar = true
		_material.uv1_scale = Vector3.ONE / WOOD_TILE
	return _material


static func nearest(tree: SceneTree, character: Character) -> HouseDoor:
	var best: HouseDoor = null
	var best_distance := INF
	for node in tree.get_nodes_in_group(GROUP):
		var door := node as HouseDoor
		if not door.in_reach(character):
			continue
		var d := door.global_position.distance_to(character.global_position)
		if d < best_distance:
			best = door
			best_distance = d
	return best


func setup(
	hinge: Vector3, facing: float, open_yaw: float, leaf_width: float, leaf_height: float
) -> void:
	position = hinge
	_facing = facing
	_open_yaw = open_yaw
	width = leaf_width
	height = leaf_height
	rotation.y = _target_yaw()


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = 1
	collision_mask = 0
	var box := BoxShape3D.new()
	box.size = Vector3(width, height, THICKNESS)
	_shape = CollisionShape3D.new()
	_shape.shape = box
	_shape.position = Vector3(width / 2, height / 2, 0)
	add_child(_shape)
	var mesh := BoxMesh.new()
	mesh.size = box.size
	mesh.material = _wood()
	_leaf = MeshInstance3D.new()
	_leaf.mesh = mesh
	_leaf.position = _shape.position
	add_child(_leaf)


func _physics_process(_delta: float) -> void:
	if not closed or broken or not multiplayer.is_server():
		return
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		if c.alive and c.form == Character.Form.MONSTER and _touches(c, SMASH_REACH):
			smash(c, c.has_upgrade(&"mue_silent_door"))
			return


func in_reach(c: Character) -> bool:
	return not broken and c.alive and _touches(c, reach)


func toggle() -> void:
	if broken or not multiplayer.is_server():
		return
	_set_state(not closed, false)


func set_closed(value: bool) -> void:
	if not broken and multiplayer.is_server():
		_set_state(value, false)


func smash(by: Character, silent := false) -> void:
	if broken or not multiplayer.is_server():
		return
	_smash_side = -1.0 if to_local(by.global_position).z > 0.0 else 1.0
	_set_state(false, true)
	smashed.emit(by, silent)


func repair() -> void:
	if multiplayer.is_server():
		_set_state(false, false)


func set_chalked(value: bool) -> void:
	chalked = value
	if value and _cross == null:
		_cross = _chalk_cross()
		_cross.transform = (
			Transform3D(Basis(Vector3.UP, _facing), position)
			* Transform3D(Basis(), Vector3(width + CROSS_SIDE, CROSS_HEIGHT, 0))
		)
		get_parent().add_child(_cross)
	if _cross:
		_cross.visible = value


func distance_to(c: Character) -> float:
	var leaf := _leaf.global_position
	return Vector2(leaf.x - c.global_position.x, leaf.z - c.global_position.z).length()


func label() -> String:
	return "Fermer la porte (T)" if not closed else "Ouvrir la porte (T)"


func dump_state() -> Dictionary:
	return {
		"closed": closed,
		"broken": broken,
		"chalked": chalked,
		"debris": _debris.pieces.size() if _debris else 0,
		"debris_low": _debris.dump_state()["lowest"] if _debris else 0.0,
	}


func _touches(c: Character, distance: float) -> bool:
	if not c.on_level_of(global_position):
		return false
	var local := to_local(c.global_position)
	if closed:
		return local.x > -0.3 and local.x < width + 0.3 and absf(local.z) <= distance
	var hinge := Vector2(global_position.x, global_position.z)
	return hinge.distance_to(Vector2(c.global_position.x, c.global_position.z)) <= distance + 0.5


func _set_state(is_closed: bool, is_broken: bool) -> void:
	_apply(is_closed, is_broken, _smash_side)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_mirror.rpc(is_closed, is_broken, _smash_side)


@rpc("authority", "call_remote", "reliable")
func _mirror(is_closed: bool, is_broken: bool, side: float) -> void:
	_apply(is_closed, is_broken, side)


func _apply(is_closed: bool, is_broken: bool, side: float) -> void:
	var shattering := is_broken and not broken
	closed = is_closed
	broken = is_broken
	_shape.set_deferred("disabled", broken)
	if shattering:
		_shatter(side)
	elif not broken and _debris:
		_debris.queue_free()
		_debris = null
	_leaf.visible = not broken
	if _tween:
		_tween.kill()
	if broken:
		return
	_tween = create_tween()
	_tween.tween_property(self, "rotation:y", _target_yaw(), SWING_SECONDS)


func _shatter(side: float) -> void:
	if _debris:
		_debris.queue_free()
	var parent := get_parent_node_3d()
	var leaf_size := Vector3(width, height, THICKNESS)
	_debris = DoorDebris.shatter(
		parent, _leaf.global_transform, leaf_size, _wood(), side, hash(get_path())
	)
	var center := _leaf.global_position
	var out := global_transform.basis.z * side
	FeedbackBurst.spawn(parent, &"splinters", center, (out + Vector3.UP * 0.5).normalized())
	FeedbackBurst.spawn(parent, &"dust", center - Vector3.UP * height * 0.4, Vector3.UP)


func _chalk_cross() -> Node3D:
	if _chalk_material == null:
		_chalk_material = StandardMaterial3D.new()
		_chalk_material.albedo_color = Color(0.93, 0.92, 0.86)
		_chalk_material.roughness = 1.0
		_chalk_material.emission_enabled = true
		_chalk_material.emission = Color(0.35, 0.35, 0.32)
	var cross := Node3D.new()
	cross.name = "ChalkCross"
	var stroke := BoxMesh.new()
	stroke.size = Vector3(0.06, CROSS_SIZE, 0.004)
	stroke.material = _chalk_material
	for side in [-1.0, 1.0]:
		for tilt in [-PI / 4, PI / 4]:
			var mark := MeshInstance3D.new()
			mark.mesh = stroke
			mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mark.position = Vector3(0, 0, side * WALL_HALF)
			mark.rotation.z = tilt
			cross.add_child(mark)
	return cross


func _target_yaw() -> float:
	return _facing + (0.0 if closed and not broken else _open_yaw)
