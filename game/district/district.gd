class_name District
extends Node3D

enum Place { HOUSE, CAVE, TUNNEL }

const LAYOUT: JSON = preload("res://district/village_layout.json")
const HOUSE_MODELS: JSON = preload("res://district/house_models.json")
const VILLAGE_CHUNKS: JSON = preload("res://district/village_chunks.json")
const STREET_PROPS: JSON = preload("res://district/street_props.json")
const HOUSE_INTERIORS: JSON = preload("res://district/house_interiors.json")
const TASK_PROPS: JSON = preload("res://district/task_props.json")
const PROP_LAYER := 4
const SEARCHABLE_CLUTTER := ["sacks", "barrel", "crate_long", "firewood"]
const FAR_CHUNK_DISTANCE := 26.0
const DETAIL_GROUP := &"detail"
const SCENERY_GROUP := &"scenery"
const INDOOR_GROUP := &"indoor"
const CHARACTER_LAYER := 2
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
const MINE_ROOF := 3.7
const UNDERGROUND_LIGHT_COLOR := Color(1.0, 0.78, 0.52)
const UNDERGROUND_LIGHT_RANGE := 8.0
const UNDERGROUND_LIGHT_ENERGY := 2.4
const UNDERGROUND_LIGHT_FLICKER := 0.12

const GROUND_SCENE := preload("res://assets/env_ground.gltf")
const BELFRY_SCENE := preload("res://assets/env_belfry.gltf")
const CLIFF_SCENE := preload("res://assets/env_cliff.gltf")
const RIVER_SCENE := preload("res://assets/env_river.gltf")
const RUINS_SCENE := preload("res://assets/env_ruins.gltf")
const TUNNELS_SCENE := preload("res://assets/env_tunnels.gltf")
const MINE_SCENE := preload("res://assets/env_mine.gltf")
const SKYLINE_SCENE := preload("res://assets/env_skyline.gltf")
const TERRAIN_SCENE := preload("res://assets/env_terrain.gltf")
const SIGNPOSTS_SCENE := preload("res://assets/env_signposts.gltf")
const VILLAGE_LAYERS: ShaderMaterial = preload("res://district/village_layers.tres")
const MATERIAL_OVERRIDES := {
	"cliff": preload("res://district/cliff_rock.tres"),
	"canal": preload("res://district/canal_water.tres"),
}
const WALL_SCENES := [
	preload("res://assets/env_wall_0.gltf"),
	preload("res://assets/env_wall_1.gltf"),
	preload("res://assets/env_wall_2.gltf"),
]
const GATE_SCENE := preload("res://assets/env_wall_gate.gltf")
const STALL_SCENE := preload("res://assets/prop_stall.gltf")
const BARREL_SCENE := preload("res://assets/street_barrel.gltf")
const CRATE_SCENE := preload("res://assets/prop_crate.gltf")
const BRAZIER_SCENE := preload("res://assets/prop_brazier.gltf")
const WELL_SCENE := preload("res://assets/prop_well.gltf")
const FIRE_SCENE := preload("res://district/fire.tscn")
const HOME_STEP_IN := 1.3
const HOME_STEP_OUT := 1.0
const WELL_POSITION := Vector3(-19.5, 0, 12.5)
const CRATE_SIZE := 0.9
const CLUTTER_MIN_HEIGHT := 1.0
const TASK_PROP_SHADOW := "_shadow"
const SIGNPOST_RADIUS := 0.12
const SIGNPOST_HEIGHT := 3.6
const SIGN_VISIBLE := 40.0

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
const LANTERN_GLASS := Vector3(0, 2.28, -0.56)
const LANTERN_RANGE := 5.5
const SHAFT_LANTERN_RANGE := 5.0
const SHAFT_LANTERN_ENERGY := 1.2
const LANTERN_FLICKER := 0.08
const WALL_LANTERN_SCENE := preload("res://assets/street_wall_lantern.gltf")
const DARK_GLASS_SOURCE := "glass_warm"
const DARK_GLASS_COLOR := Color(0.07, 0.06, 0.05)
const DARK_GLASS_GROW := 0.006
const INTERIOR_VISIBLE := 11.0
const INTERIOR_FADE := 1.5
const BAKED_SHADER := preload("res://district/baked_interior.gdshader")
const EMBER_SHADER := preload("res://district/hearth_ember.gdshader")
const INTERIOR_LIGHTMAP := "res://assets/textures/int_light_%d.png"
const CONTACT_SHADOW := &"contact_shadow"
const CONTACT_SHADOW_OPACITY := 0.9
const CANDLE_COLOR := Color(1, 0.66, 0.36)
const CANDLE_RANGE := 7.0
const CANDLE_ENERGY := 2.6
const CANDLE_ATTENUATION := 0.7
const HEARTH_COLOR := Color(1, 0.45, 0.18)
const HEARTH_RANGE := 4.5
const HEARTH_ENERGY := 1.4
const CANDLE_FLICKER := 0.12

var waypoints: Array[Vector3] = []
var homes: Array[Dictionary] = []
var lanterns: Array[Vector3] = []
var search_spots: Array[Dictionary] = []
var lantern_lights: Array[FireLight] = []

var _lantern_mounts: Array[Transform3D] = []
var _lantern_covers := {}

var _candles := InteriorCandles.new()
var _contact_shadow: StandardMaterial3D
var _baked_materials := {}
var _ember: ShaderMaterial
var _kept := {}


func _ready() -> void:
	_candles.name = "InteriorCandles"
	add_child(_candles)
	var layout: Dictionary = LAYOUT.data
	var tunnels: Dictionary = layout["tunnels"]
	var mine: Dictionary = layout["mine"]
	for box: Array in tunnels["ground"]:
		_layout_box("Ground", box)
	_build_underground(tunnels, Place.TUNNEL)
	for box: Array in tunnels["rails"]:
		_layout_box("HatchRail", box, PROP_LAYER)
	for p: Array in tunnels["lantern_lights"]:
		_shaft_lantern(Vector3(p[0], p[1], p[2]))
	_build_underground(mine, Place.CAVE)
	_build_ladders(tunnels["ladders"])
	for scene: PackedScene in [
		GROUND_SCENE, CLIFF_SCENE, RIVER_SCENE, RUINS_SCENE, TUNNELS_SCENE, MINE_SCENE
	]:
		_visual(scene, Vector3.ZERO)
	for scene: PackedScene in [TERRAIN_SCENE, SKYLINE_SCENE]:
		_visual(scene, Vector3.ZERO)
		_no_shadow(get_child(-1), "*")
	_no_shadow(self, "env_cliff_far")
	_no_shadow(self, "env_river")
	_no_shadow(self, "env_tunnels")
	_build_belfry()
	_visual(BELFRY_SCENE, Vector3.ZERO)
	_build_cliff(layout["cliff"], mine["cut"])
	_build_river(layout["river_x"], layout["bridge_z"])
	_build_plague_wall(layout["wall_z"], layout["river_x"])
	_build_ruins_edge(layout["ruins_x"], layout["wall_z"])
	for chunk: Dictionary in VILLAGE_CHUNKS.data:
		var origin := Vector3(chunk["origin"][0], 0, chunk["origin"][1])
		_chunk_visual(_keep(chunk["near"]), origin, 0.0, FAR_CHUNK_DISTANCE)
		if chunk["far"] != null:
			_chunk_visual(_keep(chunk["far"]), origin, FAR_CHUNK_DISTANCE, 0.0)
	for i in layout["houses"].size():
		_house(layout["houses"][i], HOUSE_INTERIORS.data[i])
	for piece: Array in layout["walls"]:
		_garden_wall(Vector2(piece[0], piece[1]), Vector2(piece[2], piece[3]))
	for prop: Array in layout["props"]:
		var pos := Vector3(prop[1], 0, prop[2])
		if prop[0] == "barrel":
			_barrel(pos)
		else:
			_crate(pos, prop[3])
	for item: Array in layout.get("clutter", []):
		_clutter(item[0], Vector3(item[1], 0, item[2]), item[3])
	for lantern: Array in layout.get("lanterns", []):
		_lantern(Vector3(lantern[0], 0, lantern[1]), lantern[2])
	_build_signposts(layout.get("signposts", []))
	add_to_group("dumpable")
	add_child(StreetMud.build(layout.get("mud", [])))
	for p in STALLS:
		_stall(p)
	for p in BRAZIERS:
		_brazier(p)
	_cylinder_prop("Well", WELL_POSITION, WELL_SCENE, 1.0, 1.0)
	for id: String in TASK_PROPS.data:
		_task_prop(id, TASK_PROPS.data[id])
	for p: Array in layout["waypoints"]:
		waypoints.append(Vector3(p[0], 0, p[1]))
	ShadowProxy.apply(self)


func loaded_resources() -> Array:
	return _kept.values()


func _house(house: Dictionary, interior: Dictionary) -> void:
	var models: Array = HOUSE_MODELS.data[house["type"]]
	var model: Dictionary = models[int(house["variant"]) % models.size()]
	var scale_by := Vector3(house.get("sx", 1.0), 1.0, house.get("sz", 1.0))
	var walls := _house_body(house, 1)
	for box: Array in model["solids"]:
		_add_box(walls, _box_offset(box) * scale_by, _box_size(box) * scale_by)
	var furniture := _house_body(house, PROP_LAYER)
	for box: Array in model["furniture"]:
		_add_box(furniture, _box_offset(box) * scale_by, _box_size(box) * scale_by)
	for box: Array in interior["furniture"]:
		_add_box(furniture, _box_offset(box), _box_size(box))
	for spot: Dictionary in interior["search_spots"]:
		var at: Array = spot["at"]
		_search_spot(spot["kind"], furniture.transform * Vector3(at[0], at[1], at[2]))
	var room: Array = model["room"]
	_interior(furniture, interior, Vector2(room[3] * scale_by.x, room[5] * scale_by.z) / 2)
	_indoor_area(
		walls.position, walls.rotation.y, _box_offset(room) * scale_by, _box_size(room) * scale_by
	)
	var door: Array = model["door"]
	var turn := Basis(Vector3.UP, walls.rotation.y)
	var threshold := Vector3(door[0], 0, door[2]) * scale_by
	var home := {
		"inside": walls.position + turn * (threshold + Vector3.BACK * HOME_STEP_IN),
		"door": walls.position + turn * (threshold + Vector3.FORWARD * HOME_STEP_OUT),
		"occupant": house.get("occupant", ""),
	}
	homes.append(home)
	var door_node := HouseDoor.new()
	door_node.name = "HouseDoor"
	var leaf: Dictionary = model["door_leaf"]
	var hinge := Vector3(leaf["hinge"][0], leaf["hinge"][1], leaf["hinge"][2]) * scale_by
	var closed_dir: Array = leaf["closed_dir"]
	var closed_yaw := atan2(-float(closed_dir[2]), float(closed_dir[0]))
	door_node.setup(
		walls.position + turn * hinge,
		walls.rotation.y + closed_yaw,
		leaf["open_yaw"],
		leaf["width"] * scale_by.x,
		leaf["height"]
	)
	add_child(door_node, true)


func _use_contact_shadow(geometry: GeometryInstance3D, lightmap: Texture2D) -> void:
	var mesh_instance := geometry as MeshInstance3D
	if mesh_instance == null:
		return
	for i in mesh_instance.mesh.get_surface_count():
		var material := mesh_instance.mesh.surface_get_material(i)
		if material != null and material.resource_name == CONTACT_SHADOW:
			mesh_instance.set_surface_override_material(i, _contact_shadow_material())
		elif lightmap and material != null and material.resource_name.begins_with("ember"):
			mesh_instance.set_surface_override_material(i, _ember_material())
		elif lightmap and material is StandardMaterial3D and not material.emission_enabled:
			mesh_instance.set_surface_override_material(i, _baked_material(material, lightmap))


func _baked_material(source: StandardMaterial3D, lightmap: Texture2D) -> ShaderMaterial:
	var key := "%s %s" % [source.resource_name, lightmap.resource_path]
	if not _baked_materials.has(key):
		var material := ShaderMaterial.new()
		material.shader = BAKED_SHADER
		material.set_shader_parameter("albedo_texture", source.albedo_texture)
		material.set_shader_parameter("albedo_color", source.albedo_color)
		material.set_shader_parameter("lightmap", lightmap)
		_baked_materials[key] = material
	return _baked_materials[key]


func _ember_material() -> ShaderMaterial:
	if _ember == null:
		_ember = ShaderMaterial.new()
		_ember.shader = EMBER_SHADER
	return _ember


func _contact_shadow_material() -> StandardMaterial3D:
	if _contact_shadow == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, CONTACT_SHADOW_OPACITY))
		gradient.set_color(1, Color(1, 1, 1, 0))
		var blob := GradientTexture2D.new()
		blob.gradient = gradient
		blob.fill = GradientTexture2D.FILL_RADIAL
		blob.fill_from = Vector2(0.5, 0.5)
		blob.fill_to = Vector2(1.0, 0.5)
		blob.width = 64
		blob.height = 64
		_contact_shadow = StandardMaterial3D.new()
		_contact_shadow.albedo_color = Color.BLACK
		_contact_shadow.albedo_texture = blob
		_contact_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_contact_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_contact_shadow.render_priority = -1
	return _contact_shadow


func _keep(path: String) -> Resource:
	if not _kept.has(path):
		_kept[path] = load(path)
	return _kept[path]


func _interior(body: StaticBody3D, interior: Dictionary, room_half: Vector2) -> void:
	if interior["model"] != "":
		var node: Node3D = _keep(interior["model"]).instantiate()
		node.name = "Interior"
		var lightmap_path := INTERIOR_LIGHTMAP % interior["house"]
		var lightmap: Texture2D = (
			_keep(lightmap_path) if ResourceLoader.exists(lightmap_path) else null
		)
		for geometry: GeometryInstance3D in node.find_children(
			"*", "GeometryInstance3D", true, false
		):
			geometry.visibility_range_end = INTERIOR_VISIBLE
			geometry.visibility_range_end_margin = INTERIOR_FADE
			geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_use_contact_shadow(geometry, lightmap)
		body.add_child(node)
	var candle := Vector3(interior["light"][0], interior["light"][1], interior["light"][2])
	var hearth := Vector3(interior["hearth"][0], interior["hearth"][1], interior["hearth"][2])
	_candles.add(
		_room_light(body, "Candle", candle, CANDLE_COLOR, CANDLE_RANGE, CANDLE_ENERGY), room_half
	)
	_candles.add(
		_room_light(body, "Hearth", hearth, HEARTH_COLOR, HEARTH_RANGE, HEARTH_ENERGY), room_half
	)
	var fire := HearthFire.new()
	fire.position = Vector3(interior["fire"][0], interior["fire"][1], interior["fire"][2])
	fire.visibility_range_end = INTERIOR_VISIBLE
	body.add_child(fire)


func _room_light(
	body: Node3D, light_name: String, pos: Vector3, color: Color, reach: float, energy: float
) -> FireLight:
	var light := FireLight.new()
	light.name = light_name
	light.flicker = CANDLE_FLICKER
	light.light_color = color
	light.omni_range = reach
	light.omni_attenuation = CANDLE_ATTENUATION
	light.light_energy = energy
	light.position = pos
	body.add_child(light)
	return light


func _box_offset(box: Array) -> Vector3:
	return Vector3(box[0], box[1], box[2])


func _box_size(box: Array) -> Vector3:
	return Vector3(box[3], box[4], box[5])


func _indoor_area(
	pos: Vector3, facing: float, offset: Vector3, size: Vector3, place := Place.HOUSE
) -> void:
	var indoor := Area3D.new()
	indoor.name = "Indoor"
	indoor.add_to_group(INDOOR_GROUP)
	indoor.collision_layer = 0
	indoor.collision_mask = CHARACTER_LAYER
	indoor.position = pos
	indoor.rotation.y = facing
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = offset
	indoor.add_child(collision)
	indoor.body_entered.connect(_set_indoor.bind(indoor, true, place))
	indoor.body_exited.connect(_set_indoor.bind(indoor, false, place))
	add_child(indoor, true)


func _set_indoor(body: Node3D, area: Area3D, inside: bool, place: Place) -> void:
	if body is Character:
		body.headlamp.set_place(area, inside, place)
	var input := body.get_node_or_null("PlayerInput") as PlayerInput
	if input:
		input.set_area(area, inside, place)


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


func _build_cliff(points: Array, cut: Array) -> void:
	for i in points.size() - 1:
		var a := Vector2(points[i][0], points[i][1])
		var b := Vector2(points[i + 1][0], points[i + 1][1])
		if a.x < cut[0] and b.x > cut[1]:
			var y := lerpf(a.y, b.y, (cut[0] - a.x) / (b.x - a.x))
			var y2 := lerpf(a.y, b.y, (cut[1] - a.x) / (b.x - a.x))
			_cliff_piece(a, Vector2(cut[0], y), 0.0, CLIFF_HEIGHT)
			_cliff_piece(Vector2(cut[1], y2), b, 0.0, CLIFF_HEIGHT)
			_cliff_piece(Vector2(cut[0], y), Vector2(cut[1], y2), MINE_ROOF, CLIFF_HEIGHT)
		else:
			_cliff_piece(a, b, 0.0, CLIFF_HEIGHT)


func _cliff_piece(a: Vector2, b: Vector2, bottom: float, top: float) -> void:
	var dir := (b - a).normalized()
	var north := Vector2(dir.y, -dir.x)
	var centre := (a + b) / 2 + north * (CLIFF_DEPTH / 2 + 0.3)
	var pad := 1.0 if bottom == 0.0 else 0.0
	_oriented_solid(
		"Cliff",
		Vector3(centre.x, (bottom + top) / 2, centre.y),
		Vector3(a.distance_to(b) + pad, top - bottom, CLIFF_DEPTH),
		atan2(-dir.y, dir.x)
	)


func _build_belfry() -> void:
	var data: Dictionary = LAYOUT.data["belfry"]
	var body := StaticBody3D.new()
	body.name = "Belfry"
	var boxes: Array = data["walls"] + data["ramps"] + data["landings"] + data["landing_rails"]
	boxes += data["slab"] + data["stage"] + [data["leaf"]]
	for box: Array in boxes:
		var shape := BoxShape3D.new()
		shape.size = Vector3(box[3], box[4], box[5])
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = Vector3(box[0], box[1], box[2])
		collision.rotation = Vector3(box[7], box[6], 0)
		body.add_child(collision)
	add_child(body, true)
	for box: Array in data["clips"]:
		var clip := _solid(
			"BelfryClip",
			Vector3(box[0], box[1], box[2]),
			Vector3(box[3], box[4], box[5]),
			PROP_LAYER
		)
		clip.add_to_group(BelfryStairwell.CLIP_GROUP)
	var room: Array = data["indoor"]
	_indoor_area(Vector3.ZERO, 0.0, Vector3(0, room[1], 0), Vector3(room[3], room[4], room[5]))


func _build_underground(data: Dictionary, place: Place) -> void:
	for box: Array in data["solids"]:
		_layout_box("Underground", box)
	for box: Array in data["indoor"]:
		_indoor_area(
			Vector3(box[0], 0, box[2]),
			box[6],
			Vector3(0, box[1], 0),
			Vector3(box[3], box[4], box[5]),
			place
		)
	for p: Array in data["lights"]:
		var light := FireLight.new()
		light.name = "UndergroundLight"
		light.flicker = UNDERGROUND_LIGHT_FLICKER
		light.light_color = UNDERGROUND_LIGHT_COLOR
		light.omni_range = UNDERGROUND_LIGHT_RANGE
		light.light_energy = UNDERGROUND_LIGHT_ENERGY
		light.position = Vector3(p[0], p[1], p[2])
		add_child(light, true)


func _build_ladders(ladders: Dictionary) -> void:
	for id: String in ladders:
		var data: Dictionary = ladders[id]
		var ladder := Ladder.new()
		ladder.name = "Ladder_" + id
		ladder.width = data["width"]
		ladder.depth = data["depth"]
		ladder.position = Vector3(data["edge"][0], 0, data["edge"][1])
		ladder.rotation.y = atan2(data["dir"][0], data["dir"][1])
		add_child(ladder, true)


func _layout_box(node_name: String, box: Array, layer := 1) -> void:
	_solid(node_name, Vector3(box[0], box[1], box[2]), Vector3(box[3], box[4], box[5]), layer)
	get_child(get_child_count() - 1).rotation = Vector3(box[7], box[6], 0)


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
	_search_spot("street_barrel", pos + Vector3.UP * 0.55)


func _crate(pos: Vector3, facing := 0.0) -> void:
	var body := _prop_body("Crate", pos, CRATE_SCENE)
	body.rotation.y = facing
	_add_box(body, Vector3(0, CRATE_SIZE / 2, 0), Vector3.ONE * CRATE_SIZE)
	_search_spot("street_crate", pos + Vector3.UP * CRATE_SIZE / 2)


func _search_spot(kind: String, at: Vector3) -> void:
	search_spots.append({"kind": kind, "at": at})


func _clutter(kind: String, pos: Vector3, yaw: float) -> void:
	var size: Array = STREET_PROPS.data[kind]
	var body := StaticBody3D.new()
	body.name = "Clutter"
	body.collision_layer = PROP_LAYER
	body.position = pos
	body.rotation.y = yaw
	add_child(body, true)
	var height := maxf(size[1], CLUTTER_MIN_HEIGHT)
	_add_box(body, Vector3(0, height / 2.0, 0), Vector3(size[0], height, size[2]))
	if kind in SEARCHABLE_CLUTTER:
		_search_spot(kind, pos + Vector3.UP * height / 2.0)


func _task_prop(id: String, prop: Dictionary) -> void:
	var station: Vector3 = TaskBoard.STATIONS[id][1]
	var offset: Array = prop["offset"]
	var body := _prop_body(
		"TaskProp_" + id, station + Vector3(offset[0], 0, offset[1]), load(prop["model"])
	)
	body.rotation.y = deg_to_rad(prop["yaw"])
	for mesh: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
		mesh.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			if mesh.name.ends_with(TASK_PROP_SHADOW)
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
	var shape: Array = prop["box"]
	_add_box(body, Vector3(shape[0], shape[1], shape[2]), Vector3(shape[3], shape[4], shape[5]))


func _lantern(wall: Vector3, facing: float) -> void:
	var light := FireLight.new()
	light.name = "Lantern"
	light.flicker = LANTERN_FLICKER
	light.light_color = TORCH_COLOR
	light.omni_range = LANTERN_RANGE
	light.position = wall + LANTERN_GLASS.rotated(Vector3.UP, facing)
	light.add_to_group(PhaseLighting.TORCH_GROUP)
	add_child(light, true)
	lanterns.append(wall + LANTERN_GLASS.rotated(Vector3.UP, facing) * Vector3(1, 0, 1))
	lantern_lights.append(light)
	_lantern_mounts.append(Transform3D(Basis(Vector3.UP, facing), wall))


func set_lantern_lit(index: int, lit: bool) -> void:
	if index >= 0 and index < lantern_lights.size():
		lantern_lights[index].lit = lit
		lantern_lights[index].set_level(lantern_lights[index].level)
		_cover_lantern(index, not lit)


func lanterns_out() -> int:
	return lantern_lights.filter(func(light: FireLight) -> bool: return not light.lit).size()


func _cover_lantern(index: int, dark: bool) -> void:
	if not _lantern_covers.has(index):
		if not dark:
			return
		var cover: Node3D = WALL_LANTERN_SCENE.instantiate()
		cover.name = "DarkLantern"
		cover.transform = _lantern_mounts[index]
		add_child(cover, true)
		for mesh: MeshInstance3D in cover.find_children("*", "MeshInstance3D", true, false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mesh.mesh.get_surface_count():
				var glass := mesh.mesh.surface_get_material(i).resource_name == DARK_GLASS_SOURCE
				mesh.set_surface_override_material(i, _dark_glass() if glass else _hidden())
		_lantern_covers[index] = cover
	(_lantern_covers[index] as Node3D).visible = dark


func _dark_glass() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = DARK_GLASS_COLOR
	material.roughness = 0.35
	material.grow = true
	material.grow_amount = DARK_GLASS_GROW
	return material


func _hidden() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_color = Color(0, 0, 0, 0)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return material


func _shaft_lantern(pos: Vector3) -> void:
	var light := FireLight.new()
	light.name = "ShaftLantern"
	light.flicker = LANTERN_FLICKER
	light.light_color = TORCH_COLOR
	light.omni_range = SHAFT_LANTERN_RANGE
	light.light_energy = SHAFT_LANTERN_ENERGY
	light.position = pos
	add_child(light, true)


func dump_state() -> Dictionary:
	var signs := get_node_or_null("Signposts")
	return {
		"signposts": get_tree().get_node_count_in_group(&"signpost"),
		"sign_meshes": signs.get_child_count() if signs else 0,
		"dark_lanterns":
		_lantern_covers.values().filter(func(c: Node3D) -> bool: return c.visible).size(),
	}


func _build_signposts(posts: Array) -> void:
	_visual(SIGNPOSTS_SCENE, Vector3.ZERO)
	var signs: Node3D = get_child(-1)
	signs.name = "Signposts"
	for geometry: GeometryInstance3D in signs.find_children("*", "GeometryInstance3D", true, false):
		geometry.visibility_range_end = SIGN_VISIBLE
	_no_shadow(signs, "TunnelSign*")
	for post: Array in posts:
		var body := StaticBody3D.new()
		body.name = "Signpost"
		body.add_to_group(&"signpost")
		body.collision_layer = PROP_LAYER
		body.position = Vector3(post[0], 0, post[1])
		add_child(body, true)
		var shape := CylinderShape3D.new()
		shape.radius = SIGNPOST_RADIUS
		shape.height = SIGNPOST_HEIGHT
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position.y = SIGNPOST_HEIGHT / 2
		body.add_child(collision)


func _brazier(pos: Vector3) -> void:
	_cylinder_prop("Brazier", pos, BRAZIER_SCENE, 0.3, 0.9)
	var light: OmniLight3D = FIRE_SCENE.instantiate()
	light.name = "Torch"
	light.light_color = TORCH_COLOR
	light.omni_range = TORCH_RANGE
	light.position = pos + Vector3(0, 1.8, 0)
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
	var visual := scene.instantiate()
	visual.add_to_group(DETAIL_GROUP)
	body.add_child(visual)
	add_child(body, true)
	return body


func _add_box(body: StaticBody3D, offset: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = offset
	body.add_child(collision)


func _solid(node_name: String, pos: Vector3, size: Vector3, layer := 1) -> StaticBody3D:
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
	return body


func _oriented_solid(node_name: String, pos: Vector3, size: Vector3, facing: float) -> void:
	_solid(node_name, pos, size)
	get_child(get_child_count() - 1).rotation.y = facing


func _chunk_visual(scene: PackedScene, origin: Vector3, begin: float, end: float) -> void:
	var node: Node3D = scene.instantiate()
	node.position = origin
	for geometry: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		geometry.visibility_range_begin = begin
		geometry.visibility_range_end = end
		for i in geometry.mesh.get_surface_count():
			var material := geometry.mesh.surface_get_material(i)
			if material != null and material.resource_name == VILLAGE_LAYERS.resource_name:
				geometry.set_surface_override_material(i, VILLAGE_LAYERS)
	node.add_to_group(SCENERY_GROUP)
	add_child(node, true)


func _visual(scene: PackedScene, pos: Vector3, facing := 0.0, scale_by := Vector3.ONE) -> void:
	var node: Node3D = scene.instantiate()
	node.position = pos
	node.rotation.y = facing
	node.scale = scale_by
	node.add_to_group(SCENERY_GROUP)
	_override_materials(node)
	add_child(node, true)


func _no_shadow(node: Node, pattern: String) -> void:
	for geometry: GeometryInstance3D in node.find_children(
		pattern, "GeometryInstance3D", true, false
	):
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		geometry.set_meta(GraphicsQuality.BACKDROP_META, true)


func _override_materials(node: Node) -> void:
	for geometry: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		for i in geometry.mesh.get_surface_count():
			var material := geometry.mesh.surface_get_material(i)
			if material != null and MATERIAL_OVERRIDES.has(material.resource_name):
				geometry.set_surface_override_material(
					i, MATERIAL_OVERRIDES[material.resource_name]
				)
