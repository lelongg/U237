class_name District
extends Node3D

const LAYOUT: JSON = preload("res://district/village_layout.json")
const HOUSE_MODELS: JSON = preload("res://district/house_models.json")
const VILLAGE_CHUNKS: JSON = preload("res://district/village_chunks.json")
const PROP_LAYER := 4
const CHARACTER_LAYER := 2
const BELFRY_SIZE := Vector3(4, 14, 4)
const GROUND_EXTENT := Rect2(-46, -40, 78, 84)
const BOUNDARY_HEIGHT := 6.0
const CLIFF_DEPTH := 8.0
const CLIFF_HEIGHT := 20.0
const WALL_HEIGHT := 8.0
const WALL_THICKNESS := 1.0
const WALL_SEGMENT := 6.25
const WALL_FIRST_X := -31.25
const WALL_PATTERN := [2, 0, 0, 1, 0, 2, 0, 0, 1, 0, 0]
const GATE_INDEX := 5
const GARDEN_WALL_SIZE := Vector2(2.3, 0.45)
const BRIDGE_LENGTH := 7.0
const BRIDGE_WIDTH := 4.4

const GROUND_SCENE := preload("res://assets/env_ground.gltf")
const BELFRY_SCENE := preload("res://assets/env_belfry.gltf")
const CLIFF_SCENE := preload("res://assets/env_cliff.gltf")
const RIVER_SCENE := preload("res://assets/env_river.gltf")
const RUINS_SCENE := preload("res://assets/env_ruins.gltf")
const SKYLINE_SCENE := preload("res://assets/env_skyline.gltf")
const WALL_SCENES := [
	preload("res://assets/env_wall_0.gltf"),
	preload("res://assets/env_wall_1.gltf"),
	preload("res://assets/env_wall_2.gltf"),
]
const GATE_SCENE := preload("res://assets/env_wall_gate.gltf")
const STALL_SCENE := preload("res://assets/prop_stall.gltf")
const BARREL_SCENE := preload("res://assets/prop_barrel.gltf")
const CRATE_SCENE := preload("res://assets/prop_crate.gltf")
const BRAZIER_SCENE := preload("res://assets/prop_brazier.gltf")
const WELL_SCENE := preload("res://assets/prop_well.gltf")
const WELL_POSITION := Vector3(-19.5, 0, 12.5)
const CRATE_SIZE := 0.9

const STALLS := [Vector3(-5, 0, -5), Vector3(5, 0, -5), Vector3(-5.5, 0, 4.5)]
const BRAZIERS := [
	Vector3(-3.5, 0, 3.5),
	Vector3(3.5, 0, 3.5),
	Vector3(-17, 0, 10),
	Vector3(-10, 0, -26),
	Vector3(20.5, 0, 13),
	Vector3(26, 0, 3.5),
	Vector3(3, 0, 21),
	Vector3(-21, 0, 4.5),
	Vector3(-2, 0, -19.8),
]
const TORCH_COLOR := Color(1, 0.6, 0.25)
const TORCH_RANGE := 8.0

var waypoints: Array[Vector3] = []


func _ready() -> void:
	var layout: Dictionary = LAYOUT.data
	var ground := GROUND_EXTENT
	_solid(
		"Ground",
		Vector3(ground.get_center().x, -0.25, ground.get_center().y),
		Vector3(ground.size.x, 0.5, ground.size.y)
	)
	for scene: PackedScene in [GROUND_SCENE, SKYLINE_SCENE, CLIFF_SCENE, RIVER_SCENE, RUINS_SCENE]:
		_visual(scene, Vector3.ZERO)
	_solid("Belfry", Vector3(0, BELFRY_SIZE.y / 2, 0), BELFRY_SIZE)
	_visual(BELFRY_SCENE, Vector3.ZERO)
	_build_cliff(layout["cliff"])
	_build_river(layout["river_x"], layout["bridge_z"])
	_build_plague_wall(layout["wall_z"], layout["river_x"])
	_build_ruins_edge(layout["ruins_x"], layout["wall_z"])
	for chunk: String in VILLAGE_CHUNKS.data:
		_visual(load(chunk), Vector3.ZERO)
	for house: Dictionary in layout["houses"]:
		_house(house)
	for piece: Array in layout["walls"]:
		_garden_wall(Vector2(piece[0], piece[1]), Vector2(piece[2], piece[3]))
	for prop: Array in layout["props"]:
		var pos := Vector3(prop[1], 0, prop[2])
		if prop[0] == "barrel":
			_barrel(pos)
		else:
			_crate(pos, prop[3])
	for p in STALLS:
		_stall(p)
	for p in BRAZIERS:
		_brazier(p)
	_cylinder_prop("Well", WELL_POSITION, WELL_SCENE, 1.0, 1.0)
	for p: Array in layout["waypoints"]:
		waypoints.append(Vector3(p[0], 0, p[1]))


func _house(house: Dictionary) -> void:
	var models: Array = HOUSE_MODELS.data[house["type"]]
	var model: Dictionary = models[int(house["variant"]) % models.size()]
	var walls := _house_body(house, 1)
	for box: Array in model["solids"]:
		_add_box(walls, Vector3(box[0], box[1], box[2]), Vector3(box[3], box[4], box[5]))
	var furniture := _house_body(house, PROP_LAYER)
	for box: Array in model["furniture"]:
		_add_box(furniture, Vector3(box[0], box[1], box[2]), Vector3(box[3], box[4], box[5]))
	var room: Array = model["room"]
	var indoor := Area3D.new()
	indoor.name = "Indoor"
	indoor.collision_layer = 0
	indoor.collision_mask = CHARACTER_LAYER
	indoor.position = walls.position
	indoor.rotation = walls.rotation
	var shape := BoxShape3D.new()
	shape.size = Vector3(room[3], room[4], room[5])
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(room[0], room[1], room[2])
	indoor.add_child(collision)
	indoor.body_entered.connect(_set_indoor.bind(true))
	indoor.body_exited.connect(_set_indoor.bind(false))
	add_child(indoor, true)


func _set_indoor(body: Node3D, value: bool) -> void:
	var input := body.get_node_or_null("PlayerInput") as PlayerInput
	if input:
		input.indoor = value


func _house_body(house: Dictionary, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "House" if layer == 1 else "Furniture"
	body.collision_layer = layer
	body.position = Vector3(house["x"], 0, house["z"])
	body.rotation.y = house["facing"]
	add_child(body, true)
	return body


func _garden_wall(a: Vector2, b: Vector2) -> void:
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var facing := atan2(-dir.y, dir.x)
	var centre := (a + b) / 2
	var height := GARDEN_WALL_SIZE.x
	_oriented_solid(
		"GardenWall",
		Vector3(centre.x, height / 2, centre.y),
		Vector3(length, height, GARDEN_WALL_SIZE.y),
		facing
	)


func _build_cliff(points: Array) -> void:
	for i in points.size() - 1:
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		var dir := (b - a).normalized()
		var north := Vector2(dir.y, -dir.x)
		var centre := (a + b) / 2 + north * (CLIFF_DEPTH / 2 + 0.3)
		_oriented_solid(
			"Cliff",
			Vector3(centre.x, CLIFF_HEIGHT / 2, centre.y),
			Vector3(a.distance_to(b) + 1.0, CLIFF_HEIGHT, CLIFF_DEPTH),
			atan2(-dir.y, dir.x)
		)


func _build_river(river_x: float, bridge_z: float) -> void:
	var z0 := GROUND_EXTENT.position.y
	var z1 := GROUND_EXTENT.end.y
	var x := river_x + 0.3
	var gap := BRIDGE_WIDTH / 2
	_solid(
		"QuayNorth",
		Vector3(x, BOUNDARY_HEIGHT / 2, (z0 + bridge_z - gap) / 2),
		Vector3(0.6, BOUNDARY_HEIGHT, bridge_z - gap - z0)
	)
	_solid(
		"QuaySouth",
		Vector3(x, BOUNDARY_HEIGHT / 2, (bridge_z + gap + z1) / 2),
		Vector3(0.6, BOUNDARY_HEIGHT, z1 - bridge_z - gap)
	)
	var deck_x := river_x + BRIDGE_LENGTH / 2
	_solid("Bridge", Vector3(deck_x, -0.25, bridge_z), Vector3(BRIDGE_LENGTH, 0.5, BRIDGE_WIDTH))
	for side in [-1, 1]:
		_solid(
			"BridgeParapet",
			Vector3(deck_x, BOUNDARY_HEIGHT / 2, bridge_z + side * (gap - 0.2)),
			Vector3(BRIDGE_LENGTH, BOUNDARY_HEIGHT, 0.4)
		)
	_solid(
		"BridgeBreak",
		Vector3(river_x + BRIDGE_LENGTH - 0.3, BOUNDARY_HEIGHT / 2, bridge_z),
		Vector3(0.6, BOUNDARY_HEIGHT, BRIDGE_WIDTH)
	)


func _build_plague_wall(wall_z: float, river_x: float) -> void:
	var z := wall_z + WALL_THICKNESS / 2
	var x0 := WALL_FIRST_X - WALL_SEGMENT / 2
	var x1 := maxf(river_x + 2.0, WALL_FIRST_X + WALL_SEGMENT * (WALL_PATTERN.size() - 0.5))
	_solid(
		"PlagueWall",
		Vector3((x0 + x1) / 2, WALL_HEIGHT / 2, z),
		Vector3(x1 - x0, WALL_HEIGHT, WALL_THICKNESS)
	)
	for i in WALL_PATTERN.size():
		var scene: PackedScene = WALL_SCENES[WALL_PATTERN[i]]
		if i == GATE_INDEX:
			scene = GATE_SCENE
		_visual(scene, Vector3(WALL_FIRST_X + i * WALL_SEGMENT, 0, z))


func _build_ruins_edge(ruins_x: float, wall_z: float) -> void:
	var z0 := GROUND_EXTENT.position.y
	_solid(
		"RuinsEdge",
		Vector3(ruins_x - 0.5, BOUNDARY_HEIGHT / 2, (z0 + wall_z) / 2),
		Vector3(1.0, BOUNDARY_HEIGHT, wall_z - z0)
	)


func _stall(pos: Vector3) -> void:
	var body := _prop_body("Stall", pos, STALL_SCENE)
	_add_box(body, Vector3(0, 0.5, 0), Vector3(2.2, 1.0, 0.9))
	_add_box(body, Vector3(0, 2.2, -0.2), Vector3(2.6, 0.1, 1.6))
	for x in [-1.2, 1.2]:
		_add_box(body, Vector3(x, 1.1, -0.9), Vector3(0.1, 2.2, 0.1))
		_add_box(body, Vector3(x, 1.0, 0.7), Vector3(0.1, 2.0, 0.1))


func _barrel(pos: Vector3) -> void:
	_cylinder_prop("Barrel", pos, BARREL_SCENE, 0.4, 1.1)


func _crate(pos: Vector3, facing := 0.0) -> void:
	var body := _prop_body("Crate", pos, CRATE_SCENE)
	body.rotation.y = facing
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


func _oriented_solid(node_name: String, pos: Vector3, size: Vector3, facing: float) -> void:
	_solid(node_name, pos, size)
	get_child(get_child_count() - 1).rotation.y = facing


func _visual(scene: PackedScene, pos: Vector3, facing := 0.0, scale_by := Vector3.ONE) -> void:
	var node: Node3D = scene.instantiate()
	node.position = pos
	node.rotation.y = facing
	node.scale = scale_by
	add_child(node, true)
