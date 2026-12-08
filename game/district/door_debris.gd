class_name DoorDebris
extends Node3D

const PLANKS := 5
const IRON_COLOR := Color(0.12, 0.11, 0.1)
const PUSH := 4.5
const SPIN := 6.0
const SETTLE_SECONDS := 4.0
const PLANK_MASS := 4.0
const STRAP_SIZE := Vector3(0.32, 0.05, 0.02)

static var _iron: StandardMaterial3D

var pieces: Array[RigidBody3D] = []


static func _iron_material() -> StandardMaterial3D:
	if _iron == null:
		_iron = StandardMaterial3D.new()
		_iron.albedo_color = IRON_COLOR
		_iron.metallic = 0.6
		_iron.roughness = 0.5
	return _iron


static func shatter(
	parent: Node3D,
	leaf_transform: Transform3D,
	size: Vector3,
	wood: Material,
	side: float,
	seed_value: int
) -> DoorDebris:
	var debris := DoorDebris.new()
	debris.name = "DoorDebris"
	parent.add_child(debris)
	debris.global_transform = leaf_transform
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var plank_width := size.x / PLANKS
	for i in PLANKS:
		var x := -size.x / 2 + plank_width * (i + 0.5)
		var cut := rng.randf_range(0.3, 0.7) if rng.randf() < 0.7 else 1.0
		var low := size.y * cut
		debris._piece(
			Vector3(plank_width * 0.94, low, size.z),
			Vector3(x, -size.y / 2 + low / 2, 0),
			wood,
			side,
			rng
		)
		if cut < 1.0:
			var high := size.y - low
			debris._piece(
				Vector3(plank_width * 0.94, high, size.z),
				Vector3(x, size.y / 2 - high / 2, 0),
				wood,
				side,
				rng
			)
	for y in [-size.y * 0.3, size.y * 0.3]:
		debris._piece(
			STRAP_SIZE,
			Vector3(-size.x / 2 + STRAP_SIZE.x / 2, y, size.z / 2 + STRAP_SIZE.z),
			_iron_material(),
			side,
			rng
		)
	debris.get_tree().create_timer(SETTLE_SECONDS, false).timeout.connect(debris._settle)
	return debris


func _piece(
	size: Vector3, offset: Vector3, material: Material, side: float, rng: RandomNumberGenerator
) -> void:
	var body := RigidBody3D.new()
	body.collision_layer = 0
	body.collision_mask = 1
	body.mass = PLANK_MASS * size.x * size.y / 0.5
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = size
	box_mesh.material = material
	mesh.mesh = box_mesh
	body.add_child(mesh)
	add_child(body)
	body.position = offset
	var out := global_transform.basis.z * side
	var spread := global_transform.basis.x * rng.randf_range(-0.6, 0.6)
	var impulse := (out + spread + Vector3.UP * rng.randf_range(0.2, 0.7)).normalized()
	body.linear_velocity = impulse * PUSH * rng.randf_range(0.6, 1.2)
	body.angular_velocity = (
		Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * SPIN
	)
	pieces.append(body)


func _settle() -> void:
	for body in pieces:
		body.freeze = true


func dump_state() -> Dictionary:
	var lowest := INF
	for body in pieces:
		lowest = minf(lowest, body.global_position.y)
	return {"pieces": pieces.size(), "lowest": lowest}
