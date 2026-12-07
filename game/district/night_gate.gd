class_name NightGate
extends StaticBody3D

signal forced(by: Character)

const GROUP := &"night_gate"
const BAR_COLOR := Color(0.12, 0.11, 0.1)
const BAR_SPACING := 0.22
const BAR_THICKNESS := 0.05
const FORCE_REACH := 1.3

@export var allowed_role := ""
@export var size := Vector3(1.8, 2.4, 0.12)

var night := false
var broken := false

var _shape: CollisionShape3D
var _bars: Node3D
var _excepted := {}


func _ready() -> void:
	add_to_group(GROUP)
	add_to_group("dumpable")
	collision_layer = 1
	collision_mask = 0
	var box := BoxShape3D.new()
	box.size = size
	_shape = CollisionShape3D.new()
	_shape.shape = box
	_shape.position.y = size.y / 2
	add_child(_shape)
	_build_bars()
	_apply()


func _physics_process(_delta: float) -> void:
	if not night or broken:
		return
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var c := node as Character
		var allowed := c.alive and c.role_title == allowed_title()
		if allowed != _excepted.get(c, false):
			_excepted[c] = allowed
			if allowed:
				add_collision_exception_with(c)
			else:
				remove_collision_exception_with(c)
		if multiplayer.is_server() and c.form == Character.Form.MONSTER and _touches(c):
			_break(c)
			return


func set_night(value: bool) -> void:
	night = value
	broken = false
	_apply()


func allowed_title() -> String:
	return Match.ROLES.get(allowed_role, {}).get("title", "")


func dump_state() -> Dictionary:
	return {"night": night, "broken": broken, "closed": not _shape.disabled}


func _touches(c: Character) -> bool:
	var local := to_local(c.global_position)
	return absf(local.x) <= size.x / 2 + 0.3 and absf(local.z) <= FORCE_REACH


func _break(by: Character) -> void:
	broken = true
	_apply()
	forced.emit(by)
	if not multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_mirror_broken.rpc()


@rpc("authority", "call_remote", "reliable")
func _mirror_broken() -> void:
	broken = true
	_apply()


func _apply() -> void:
	var closed := night and not broken
	_shape.set_deferred("disabled", not closed)
	_bars.visible = night
	_bars.rotation = Vector3(-1.3, 0, 0) if broken else Vector3.ZERO


func _build_bars() -> void:
	_bars = Node3D.new()
	add_child(_bars)
	var material := StandardMaterial3D.new()
	material.albedo_color = BAR_COLOR
	material.metallic = 0.6
	var count := int(size.x / BAR_SPACING)
	for i in count + 1:
		var bar := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(BAR_THICKNESS, size.y, BAR_THICKNESS)
		mesh.material = material
		bar.mesh = mesh
		bar.position = Vector3(-size.x / 2 + i * size.x / count, size.y / 2, 0)
		_bars.add_child(bar)
	for y in [0.15, size.y - 0.15]:
		var rail := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(size.x, 0.08, 0.08)
		mesh.material = material
		rail.mesh = mesh
		rail.position = Vector3(0, y, 0)
		_bars.add_child(rail)
