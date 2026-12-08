extends Node3D

const REFERENCE := preload("res://assets/char_survivor_hooded.glb")
const PHASES := {
	"day": DayNightCycle.Phase.DAY,
	"night": DayNightCycle.Phase.NIGHT,
	"council": DayNightCycle.Phase.COUNCIL,
}
const SHOTS := {
	"square": [Vector3(-6.5, 1.9, 7.5), Vector3(0, 4.5, 0), 65.0],
	"grand_rue": [Vector3(0.5, 1.8, 10.5), Vector3(0.5, 3.5, 32), 65.0],
	"mine": [Vector3(-11, 1.9, -21), Vector3(-13, 4, -33), 65.0],
	"quay": [Vector3(29.5, 1.9, -9), Vector3(36, 0.5, 3), 65.0],
	"ruins": [Vector3(-26.5, 1.9, 5), Vector3(-40, 2.5, 6), 65.0],
	"lane": [Vector3(-1, 1.8, -20.5), Vector3(13, 3, -16), 62.0],
	"well": [Vector3(-18, 1.9, 8), Vector3(-20, 1.2, 14), 62.0],
	"aerial": [Vector3(-20, 42, 52), Vector3(0, 0, -4), 55.0],
	"harbour": [Vector3(29, 3.2, 12), Vector3(40, 0, -4), 65.0],
	"harbour_bank": [Vector3(29.5, 2.2, -20), Vector3(32, -1.4, -6), 65.0],
	"harbour_far": [Vector3(28.5, 5, 27), Vector3(70, 4, 0), 70.0],
	"harbour_aerial": [Vector3(8, 32, 32), Vector3(32, 0, 0), 60.0],
	"quay_edge": [Vector3(28.0, 4.5, 3.0), Vector3(31.5, 0, -6.0), 65.0],
	"quay_edge_south": [Vector3(28.0, 4.5, 16.0), Vector3(31.5, 0, 24.0), 65.0],
	"cliff_front": [Vector3(-12.5, 2.0, -21), Vector3(-13, 6, -34), 75.0],
	"cliff_side": [Vector3(22, 2.2, -28.3), Vector3(-5, 6, -33), 70.0],
	"overview_east": [Vector3(70, 50, 80), Vector3(10, 0, -10), 60.0],
	"overview_north": [Vector3(-4, 20, -38), Vector3(20, 0, 15), 70.0],
	"doorstep_east": [Vector3(26.1, 1.7, 0.3), Vector3(23.3, 1.2, 4.2), 62.0],
	"doorstep_west": [Vector3(-27.8, 1.7, 3.0), Vector3(-31.0, 1.2, 7.4), 62.0],
	"doorstep_south": [Vector3(3.5, 1.7, 19.8), Vector3(0.2, 1.2, 16.0), 62.0],
	"doorstep_mine": [Vector3(-18.1, 1.7, -18.7), Vector3(-22.0, 1.2, -17.8), 62.0],
}
const REFERENCE_SPOTS := [
	Vector3(-4.5, 0, 4.5),
	Vector3(1.5, 0, 15),
	Vector3(-10.5, 0, -19),
	Vector3(28.5, 0, -2),
	Vector3(-26, 0, 5.5),
	Vector3(-18, 0, 13),
	Vector3(4, 0, -20),
]

var _view := ""

@onready var _lighting: PhaseLighting = $PhaseLighting
@onready var _camera: Camera3D = $Camera


func _ready() -> void:
	add_to_group("dumpable")
	for spot: Vector3 in REFERENCE_SPOTS:
		var reference: Node3D = REFERENCE.instantiate()
		reference.position = spot
		add_child(reference)
	show_view("day", "square")


func show_view(phase: String, shot: String) -> void:
	_view = "%s_%s" % [phase, shot]
	_lighting.show_phase(PHASES[phase])
	var framing: Array = SHOTS[shot]
	_camera.fov = framing[2]
	_camera.position = framing[0]
	_camera.look_at(framing[1])


func show_interior(phase: String, index: int, corner: int) -> void:
	_view = "%s_house%d_%d" % [phase, index, corner]
	_lighting.show_phase(PHASES[phase])
	var house: Dictionary = District.LAYOUT.data["houses"][index]
	var models: Array = District.HOUSE_MODELS.data[house["type"]]
	var model: Dictionary = models[int(house["variant"]) % models.size()]
	var hw: float = model["room"][3] * house.get("sx", 1.0) / 2 - 0.45
	var hl: float = model["room"][5] * house.get("sz", 1.0) / 2 - 0.45
	var door_x: float = model["door"][0] * house.get("sx", 1.0)
	var eye := Vector3(door_x, 1.75, -hl)
	var target := Vector3(-door_x * 0.5, 0.5, hl * 0.6)
	if corner > 0:
		eye = Vector3(-signf(door_x) * hw, 1.75, hl)
		target = Vector3(door_x * 0.5, 0.5, -hl * 0.4)
	var basis := Basis(Vector3.UP, house["facing"])
	var origin := Vector3(house["x"], 0, house["z"])
	_camera.fov = 82.0
	_camera.position = origin + basis * eye
	_camera.look_at(origin + basis * target)


func show_hearth(phase: String, index: int) -> void:
	_view = "%s_hearth%d" % [phase, index]
	_lighting.show_phase(PHASES[phase])
	var fire: Array = District.HOUSE_INTERIORS.data[index]["fire"]
	var spot := Vector3(fire[0], 0.0, fire[2])
	_frame_house(index, spot + Vector3(0.25, 1.0, -1.5), spot + Vector3(0, 0.45, 0), 60.0)


func show_door(phase: String, index: int, outside: bool) -> void:
	_view = "%s_door%d_%s" % [phase, index, "out" if outside else "in"]
	_lighting.show_phase(PHASES[phase])
	var house: Dictionary = District.LAYOUT.data["houses"][index]
	var model: Dictionary = _model(house)
	var door: Array = model["door"]
	var spot := Vector3(door[0] * house.get("sx", 1.0), 0, door[2] * house.get("sz", 1.0))
	var side := -1.0 if outside else 1.0
	_frame_house(index, spot + Vector3(0.5, 1.6, 2.4 * side), spot + Vector3(0, 1.15, 0), 62.0)
	var basis := Basis(Vector3.UP, house["facing"])
	var world := Vector3(house["x"], 0, house["z"]) + basis * spot
	var best: HouseDoor = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(HouseDoor.GROUP):
		var distance := (node as HouseDoor).global_position.distance_to(world)
		if distance < best_distance:
			best = node
			best_distance = distance
	best.set_closed(true)


func show_station(phase: String, id: String) -> void:
	_view = "%s_station_%s" % [phase, id]
	_lighting.show_phase(PHASES[phase])
	var prop := $District.get_node("TaskProp_" + id) as Node3D
	var station: Vector3 = TaskBoard.STATIONS[id][1]
	var away := ((station - prop.position) * Vector3(1, 0, 1)).normalized()
	var target := prop.position + Vector3.UP * 0.7
	var space := get_world_3d().direct_space_state
	_camera.fov = 75.0
	for back: float in [1.0, 0.6, 0.2]:
		var eye := station + away * back + Vector3.UP * 1.8
		var ray := PhysicsRayQueryParameters3D.create(target + Vector3.UP * 0.6, eye, 1)
		_camera.position = eye
		if space.intersect_ray(ray).is_empty():
			break
	_camera.look_at(target)


func _model(house: Dictionary) -> Dictionary:
	var models: Array = District.HOUSE_MODELS.data[house["type"]]
	return models[int(house["variant"]) % models.size()]


func _frame_house(index: int, eye: Vector3, target: Vector3, fov: float) -> void:
	var house: Dictionary = District.LAYOUT.data["houses"][index]
	var basis := Basis(Vector3.UP, house["facing"])
	var origin := Vector3(house["x"], 0, house["z"])
	_camera.fov = fov
	_camera.position = origin + basis * eye
	_camera.look_at(origin + basis * target)


func dump_state() -> Dictionary:
	return {
		"view": _view,
		"children": $District.get_child_count(),
		"task_props": $District.find_children("TaskProp_*", "StaticBody3D", false, false).size(),
		"lanterns": $District.find_children("Lantern*", "OmniLight3D", false, false).size(),
		"mud_quads": _mud_quads(),
		"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"objects": Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
	}


func _mud_quads() -> int:
	var mud := $District.get_node_or_null("StreetMud") as MeshInstance3D
	if mud == null:
		return 0
	return mud.mesh.surface_get_array_len(0) / 6
