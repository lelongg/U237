class_name District
extends Node3D

const HALF_SIZE := 24.0
const WALL_HEIGHT := 8.0
const WALL_THICKNESS := 1.0
const SQUARE_HALF := 8.0
const RING_STREET := 4.0
const WALL_LANE := 2.0
const ALLEY := 3.0
const HOUSE_MIN_HEIGHT := 4.0
const HOUSE_MAX_HEIGHT := 8.0
const ROOF_HEIGHT := 1.8
const BELFRY_SIZE := Vector3(4, 14, 4)
const LAYOUT_SEED := 237
const PROP_LAYER := 4

const GROUND_COLOR := Color(0.32, 0.3, 0.27)
const HOUSE_COLOR := Color(0.62, 0.6, 0.56)
const ROOF_COLOR := Color(0.3, 0.3, 0.32)
const WALL_COLOR := Color(0.48, 0.46, 0.43)
const PROP_COLOR := Color(0.45, 0.38, 0.3)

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

var _materials := {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = LAYOUT_SEED
	var extent := HALF_SIZE * 2 + WALL_THICKNESS * 2
	_solid("Ground", Vector3(0, -0.25, 0), Vector3(extent, 0.5, extent), GROUND_COLOR)
	_build_city_wall()
	_build_houses()
	_solid("Belfry", Vector3(0, BELFRY_SIZE.y / 2, 0), BELFRY_SIZE, WALL_COLOR)
	_roof("BelfryRoof", Vector3(0, BELFRY_SIZE.y, 0), Vector3(4.6, 3, 4.6))
	for p in STALLS:
		_stall(p)
	for p in BARRELS:
		_barrel(p)
	for p in CRATES:
		_solid("Crate", p + Vector3(0, 0.45, 0), Vector3(0.9, 0.9, 0.9), PROP_COLOR, PROP_LAYER)
	for p in BRAZIERS:
		_brazier(p)
	for r in RUBBLE:
		_solid("Rubble", r[0] + Vector3(0, r[1].y / 2, 0), r[1], WALL_COLOR, PROP_LAYER)


func _build_city_wall() -> void:
	var span := HALF_SIZE * 2 + WALL_THICKNESS * 2
	var offset := HALF_SIZE + WALL_THICKNESS / 2
	var y := WALL_HEIGHT / 2
	_solid(
		"WallNorth", Vector3(0, y, -offset), Vector3(span, WALL_HEIGHT, WALL_THICKNESS), WALL_COLOR
	)
	_solid(
		"WallSouth", Vector3(0, y, offset), Vector3(span, WALL_HEIGHT, WALL_THICKNESS), WALL_COLOR
	)
	_solid(
		"WallEast", Vector3(offset, y, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, span), WALL_COLOR
	)
	_solid(
		"WallWest", Vector3(-offset, y, 0), Vector3(WALL_THICKNESS, WALL_HEIGHT, span), WALL_COLOR
	)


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
		var size := Vector3(cell_x.y - cell_x.x, 0, cell_z.y - cell_z.x)
		size.y = _rng.randf_range(HOUSE_MIN_HEIGHT, HOUSE_MAX_HEIGHT)
		var center := Vector3((cell_x.x + cell_x.y) / 2, size.y / 2, (cell_z.x + cell_z.y) / 2)
		_solid("House", center, size, HOUSE_COLOR)
		_roof("Roof", Vector3(center.x, size.y, center.z), Vector3(size.x, ROOF_HEIGHT, size.z))


func _stall(pos: Vector3) -> void:
	_solid("Stall", pos + Vector3(0, 0.5, 0), Vector3(2.2, 1.0, 0.9), PROP_COLOR, PROP_LAYER)
	var canopy := Vector3(2.6, 0.1, 1.6)
	_solid("StallCanopy", pos + Vector3(0, 2.2, -0.2), canopy, ROOF_COLOR, PROP_LAYER)
	for x in [-1.2, 1.2]:
		var post := Vector3(0.1, 2.2, 0.1)
		_solid("StallPost", pos + Vector3(x, 1.1, -0.9), post, PROP_COLOR, PROP_LAYER)


func _barrel(pos: Vector3, node_name := "Barrel", radius := 0.4, height := 1.1) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.position = pos + Vector3(0, height / 2, 0)
	body.collision_layer = PROP_LAYER
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.material = _material(PROP_COLOR)
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	_attach(body, mesh, shape)


func _brazier(pos: Vector3) -> void:
	_barrel(pos, "Brazier", 0.3, 0.9)
	var fire := MeshInstance3D.new()
	var fire_mesh := BoxMesh.new()
	fire_mesh.size = Vector3(0.4, 0.3, 0.4)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.albedo_color = TORCH_COLOR
	fire_mat.emission_enabled = true
	fire_mat.emission = TORCH_COLOR
	fire_mesh.material = fire_mat
	fire.mesh = fire_mesh
	fire.position = pos + Vector3(0, 1.05, 0)
	add_child(fire)
	var light := OmniLight3D.new()
	light.name = "Torch"
	light.light_color = TORCH_COLOR
	light.omni_range = TORCH_RANGE
	light.position = pos + Vector3(0, 1.8, 0)
	light.add_to_group(&"torch")
	add_child(light, true)


func _solid(node_name: String, pos: Vector3, size: Vector3, color: Color, layer := 1) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = layer
	body.position = pos
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = _material(color)
	var shape := BoxShape3D.new()
	shape.size = size
	_attach(body, mesh, shape)


func _roof(node_name: String, base: Vector3, size: Vector3) -> void:
	var roof := MeshInstance3D.new()
	roof.name = node_name
	var mesh := PrismMesh.new()
	mesh.material = _material(ROOF_COLOR)
	if size.x > size.z:
		mesh.size = Vector3(size.z, size.y, size.x)
		roof.rotation.y = PI / 2
	else:
		mesh.size = size
	roof.mesh = mesh
	roof.position = base + Vector3(0, size.y / 2, 0)
	add_child(roof, true)


func _attach(body: StaticBody3D, mesh: Mesh, shape: Shape3D) -> void:
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(mesh_instance)
	body.add_child(collision)
	add_child(body, true)


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_materials[color] = mat
	return _materials[color]
