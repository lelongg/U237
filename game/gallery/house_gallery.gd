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


func dump_state() -> Dictionary:
	return {"view": _view, "houses": _houses.get_child_count()}
