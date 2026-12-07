extends Node3D

const MODELS: JSON = preload("res://district/house_models.json")
const REFERENCE := preload("res://assets/char_survivor_hooded.glb")
const PHASES := {"day": DayNightCycle.Phase.DAY, "night": DayNightCycle.Phase.NIGHT}
const SPACING := Vector2(10.0, 30.0)

var _view := ""
var _rows: Array[String] = []

@onready var _lighting: PhaseLighting = $PhaseLighting
@onready var _camera: Camera3D = $Camera
@onready var _houses: Node3D = $Houses


func _ready() -> void:
	add_to_group("dumpable")
	var row := 0
	for kind: String in MODELS.data:
		_rows.append(kind)
		var models: Array = MODELS.data[kind]
		for i in models.size():
			var house: Node3D = load(models[i]["model"]).instantiate()
			house.position = Vector3((i - 1) * SPACING.x, 0, row * SPACING.y - 40.0)
			house.rotation.y = PI
			_houses.add_child(house)
			var reference: Node3D = REFERENCE.instantiate()
			reference.position = house.position + Vector3(2.2, 0, models[i]["d"] / 2.0 + 1.6)
			add_child(reference)
		row += 1
	_lighting.glow_root = _houses
	_lighting._collect_glow()
	show_view("day", _rows[0])


func show_view(phase: String, kind: String) -> void:
	_view = "%s_%s" % [phase, kind]
	_lighting.show_phase(PHASES[phase])
	var z := _rows.find(kind) * SPACING.y - 40.0
	_camera.position = Vector3(-7.0, 4.0, z + 16.0)
	_camera.look_at(Vector3(0, 5.0, z))


func show_face(kind: String, index: int, face: int) -> void:
	_view = "%s%d_face%d" % [kind, index + 1, face]
	_lighting.show_phase(PHASES["day"])
	var target: Node3D
	var k := 0
	for row in _rows.size():
		for i in MODELS.data[_rows[row]].size():
			var house: Node3D = _houses.get_child(k)
			house.visible = _rows[row] == kind and i == index
			if house.visible:
				target = house
			k += 1
	var model: Dictionary = MODELS.data[kind][index]
	var height: float = model.get("height", 10.0)
	var reach := maxf(model["w"], model["d"]) * 0.5 + height * 0.8
	var angle := target.rotation.y + face * PI / 2
	_lighting.sun_yaw_degrees = rad_to_deg(angle) + 35.0
	_lighting.show_phase(PHASES["day"])
	var centre := target.position + Vector3(0, height * 0.45, 0)
	_camera.position = centre + Vector3(sin(angle), 0.25, cos(angle)) * reach
	_camera.look_at(centre)


func dump_state() -> Dictionary:
	return {"view": _view, "houses": _houses.get_child_count()}
