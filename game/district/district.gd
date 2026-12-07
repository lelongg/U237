class_name District
extends Node3D

const HALF_SIZE := 24.0
const WALL_HEIGHT := 8.0
const WALL_THICKNESS := 1.0
const SQUARE_HALF := 8.0
const RING_STREET := 4.0
const WALL_LANE := 2.0
const ALLEY := 3.0
const BELFRY_SIZE := Vector3(4, 14, 4)
const LAYOUT_SEED := 237
const PROP_LAYER := 4

const HOUSE_MODEL_SIZE := Vector2(3.4, 10.0)
const HOUSES := [
	[preload("res://assets/env_house_a.gltf"), 5.3, 4],
	[preload("res://assets/env_house_b.gltf"), 7.8, 3],
	[preload("res://assets/env_house_c.gltf"), 5.3, 1],
	[preload("res://assets/env_house_d.gltf"), 7.8, 3],
	[preload("res://assets/env_house_e.gltf"), 2.8, 1],
]
const GROUND_SCENE := preload("res://assets/env_ground.gltf")
const BELFRY_SCENE := preload("res://assets/env_belfry.gltf")
const WALL_SCENES := [
	preload("res://assets/env_wall_0.gltf"),
	preload("res://assets/env_wall_1.gltf"),
	preload("res://assets/env_wall_2.gltf"),
]
const WALL_PATTERN := [0, 0, 1, 0, 2, 0, 0, 1]
const WALL_SEGMENT := 6.25
const GATE_SCENE := preload("res://assets/env_wall_gate.gltf")
const GATE_SEGMENT := 4
const TOWER_SCENE := preload("res://assets/env_wall_tower.gltf")
const TOWER_SIZE := 5.0
const RUBBLE_SCENE := preload("res://assets/env_rubble.gltf")
const RUBBLE_MODEL_SIZE := Vector3(2.6, 1.4, 3.0)
const SKYLINE_SCENE := preload("res://assets/env_skyline.gltf")
const STALL_SCENE := preload("res://assets/prop_stall.gltf")
const BARREL_SCENE := preload("res://assets/prop_barrel.gltf")
const CRATE_SCENE := preload("res://assets/prop_crate.gltf")
const BRAZIER_SCENE := preload("res://assets/prop_brazier.gltf")
const CRATE_SIZE := 0.9

const STALLS := [Vector3(-5, 0, -5), Vector3(5, 0, -5), Vector3(-5.5, 0, 4.5)]
const BARRELS := [
	Vector3(12.6, 0, 3.17),
	Vector3(13.5, 0, 3.17),
	Vector3(-12.6, 0, -9.4),
	Vector3(3.17, 0, 12.6),
	Vector3(-23, 0, 20.5),
	Vector3(7, 0, 7),
]
const CRATES := [
	Vector3(-12.7, 0, 3.17),
	Vector3(20.6, 0, -17),
	Vector3(-3.17, 0, -12.7),
	Vector3(6.5, 0, 6.2),
	Vector3(-16.8, 0, 22.9),
]
const BRAZIERS := [
	Vector3(-3.5, 0, 3.5),
	Vector3(3.5, 0, 3.5),
	Vector3(-10, 0, -10),
	Vector3(10, 0, -10),
	Vector3(-10, 0, 10),
	Vector3(10, 0, 10),
]
const TORCH_COLOR := Color(1, 0.6, 0.25)
const TORCH_RANGE := 8.0
const WAYPOINTS := [
	Vector3(-5, 0, 0),
	Vector3(5, 0, 0),
	Vector3(0, 0, 6),
	Vector3(0, 0, -6),
	Vector3(-10, 0, 0),
	Vector3(10, 0, 0),
	Vector3(0, 0, -10),
	Vector3(0, 0, 10),
	Vector3(-10, 0, -10),
	Vector3(10, 0, -10),
	Vector3(-10, 0, 10),
	Vector3(10, 0, 10),
	Vector3(17, 0, 3.17),
	Vector3(-17, 0, 3.17),
	Vector3(3.17, 0, 17),
	Vector3(-3.17, 0, -17),
	Vector3(17, 0, 17),
	Vector3(-17, 0, 17),
	Vector3(17, 0, -17),
	Vector3(-17, 0, -17),
	Vector3(23, 0, 10),
	Vector3(-23, 0, -10),
	Vector3(10, 0, 23),
	Vector3(-10, 0, -23),
	Vector3(23, 0, 23),
	Vector3(-23, 0, -23),
]
const RUBBLE := [
	[Vector3(23, 0, 0), Vector3(2, 1.6, 2.5)],
	[Vector3(-6, 0, -23), Vector3(2.5, 1.8, 2)],
]

var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = LAYOUT_SEED
	var extent := HALF_SIZE * 2 + WALL_THICKNESS * 2
	_solid("Ground", Vector3(0, -0.25, 0), Vector3(extent, 0.5, extent))
	_visual(GROUND_SCENE, Vector3.ZERO)
	_visual(SKYLINE_SCENE, Vector3.ZERO)
	_build_city_wall()
	_build_houses()
	_solid("Belfry", Vector3(0, BELFRY_SIZE.y / 2, 0), BELFRY_SIZE)
	_visual(BELFRY_SCENE, Vector3.ZERO)
	for p in STALLS:
		_stall(p)
	for p in BARRELS:
		_barrel(p)
	for p in CRATES:
		_crate(p)
	for p in BRAZIERS:
		_brazier(p)
	for r in RUBBLE:
		_solid("Rubble", r[0] + Vector3(0, r[1].y / 2, 0), r[1], PROP_LAYER)
		_visual(RUBBLE_SCENE, r[0], 0.0, r[1] / RUBBLE_MODEL_SIZE)


func _build_city_wall() -> void:
	var span := HALF_SIZE * 2 + WALL_THICKNESS * 2
	var offset := HALF_SIZE + WALL_THICKNESS / 2
	var y := WALL_HEIGHT / 2
	var along_x := Vector3(span, WALL_HEIGHT, WALL_THICKNESS)
	var along_z := Vector3(WALL_THICKNESS, WALL_HEIGHT, span)
	_solid("WallNorth", Vector3(0, y, -offset), along_x)
	_solid("WallSouth", Vector3(0, y, offset), along_x)
	_solid("WallEast", Vector3(offset, y, 0), along_z)
	_solid("WallWest", Vector3(-offset, y, 0), along_z)
	_wall_side(Vector3(0, 0, -offset), Vector3.RIGHT, PI, false)
	_wall_side(Vector3(0, 0, offset), Vector3.RIGHT, 0.0, true)
	_wall_side(Vector3(offset, 0, 0), Vector3.BACK, PI / 2, false)
	_wall_side(Vector3(-offset, 0, 0), Vector3.BACK, -PI / 2, false)
	var corner := HALF_SIZE + TOWER_SIZE / 2
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_visual(TOWER_SCENE, Vector3(sx * corner, 0, sz * corner))


func _wall_side(center: Vector3, along: Vector3, facing: float, gate: bool) -> void:
	var count := WALL_PATTERN.size()
	for i in count:
		var shift := (i - (count - 1) / 2.0) * WALL_SEGMENT
		var scene: PackedScene = WALL_SCENES[WALL_PATTERN[posmod(i + roundi(facing * 3), count)]]
		if gate and i == GATE_SEGMENT:
			scene = GATE_SCENE
		_visual(scene, center + along * shift, facing)


func _build_houses() -> void:
	var inner := SQUARE_HALF + RING_STREET
	var outer := HALF_SIZE - WALL_LANE
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			_house_row(_span(inner, outer, sx), _span(inner, outer, sz), Vector3.AXIS_Z, 2)
	for s in [-1, 1]:
		var side := _span(inner, outer, s)
		var mid := Vector2(-SQUARE_HALF, SQUARE_HALF)
		_house_row(side, mid, Vector3.AXIS_Z, 3)
		_house_row(mid, side, Vector3.AXIS_X, 3)


func _span(a: float, b: float, side: int) -> Vector2:
	return Vector2(a, b) if side > 0 else Vector2(-b, -a)


func _house_row(xs: Vector2, zs: Vector2, axis: int, count: int) -> void:
	var range_v := zs if axis == Vector3.AXIS_Z else xs
	var length := (range_v.y - range_v.x - ALLEY * (count - 1)) / count
	for i in count:
		var a := range_v.x + i * (length + ALLEY)
		var cell_x := xs if axis == Vector3.AXIS_Z else Vector2(a, a + length)
		var cell_z := Vector2(a, a + length) if axis == Vector3.AXIS_Z else zs
		var house: Array = _pick_house()
		var size := Vector3(cell_x.y - cell_x.x, house[1], cell_z.y - cell_z.x)
		var center := Vector3((cell_x.x + cell_x.y) / 2, size.y / 2, (cell_z.x + cell_z.y) / 2)
		_solid("House", center, size)
		var base := Vector3(center.x, 0, center.z)
		if size.z > size.x:
			var facing := 0.0 if center.z > 0 else PI
			var scale_z := Vector3(size.x / HOUSE_MODEL_SIZE.x, 1, size.z / HOUSE_MODEL_SIZE.y)
			_visual(house[0], base, facing, scale_z)
		else:
			var scale_x := Vector3(size.z / HOUSE_MODEL_SIZE.x, 1, size.x / HOUSE_MODEL_SIZE.y)
			_visual(house[0], base, PI / 2 * signf(center.x), scale_x)


func _pick_house() -> Array:
	var total := 0
	for house: Array in HOUSES:
		total += house[2]
	var roll := _rng.randi_range(1, total)
	for house: Array in HOUSES:
		roll -= house[2]
		if roll <= 0:
			return house
	return HOUSES[0]


func _stall(pos: Vector3) -> void:
	var body := _prop_body("Stall", pos, STALL_SCENE)
	_add_box(body, Vector3(0, 0.5, 0), Vector3(2.2, 1.0, 0.9))
	_add_box(body, Vector3(0, 2.2, -0.2), Vector3(2.6, 0.1, 1.6))
	for x in [-1.2, 1.2]:
		_add_box(body, Vector3(x, 1.1, -0.9), Vector3(0.1, 2.2, 0.1))
		_add_box(body, Vector3(x, 1.0, 0.7), Vector3(0.1, 2.0, 0.1))


func _barrel(pos: Vector3) -> void:
	_cylinder_prop("Barrel", pos, BARREL_SCENE, 0.4, 1.1)


func _crate(pos: Vector3) -> void:
	var body := _prop_body("Crate", pos, CRATE_SCENE)
	_add_box(body, Vector3(0, CRATE_SIZE / 2, 0), Vector3.ONE * CRATE_SIZE)


func _brazier(pos: Vector3) -> void:
	_cylinder_prop("Brazier", pos, BRAZIER_SCENE, 0.3, 0.9)
	var light := OmniLight3D.new()
	light.name = "Torch"
	light.light_color = TORCH_COLOR
	light.omni_range = TORCH_RANGE
	light.position = pos + Vector3(0, 1.8, 0)
	light.add_to_group(&"torch")
	add_child(light, true)


func _cylinder_prop(
	node_name: String, pos: Vector3, scene: PackedScene, radius: float, height: float
) -> void:
	var body := _prop_body(node_name, pos, scene)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position.y = height / 2
	body.add_child(collision)


func _prop_body(node_name: String, pos: Vector3, scene: PackedScene) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = PROP_LAYER
	body.position = pos
	body.add_child(scene.instantiate())
	add_child(body, true)
	return body


func _add_box(body: StaticBody3D, offset: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = offset
	body.add_child(collision)


func _solid(node_name: String, pos: Vector3, size: Vector3, layer := 1) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = layer
	body.position = pos
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	add_child(body, true)


func _visual(scene: PackedScene, pos: Vector3, facing := 0.0, scale_by := Vector3.ONE) -> void:
	var node: Node3D = scene.instantiate()
	node.position = pos
	node.rotation.y = facing
	node.scale = scale_by
	add_child(node, true)
