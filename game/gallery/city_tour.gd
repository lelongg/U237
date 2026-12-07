extends Node3D

const REFERENCE := preload("res://assets/char_survivor_hooded.glb")
const PHASES := {
	"day": DayNightCycle.Phase.DAY,
	"night": DayNightCycle.Phase.NIGHT,
	"council": DayNightCycle.Phase.COUNCIL,
}
const SHOTS := {
	"square": [Vector3(-6.5, 1.9, 7.5), Vector3(0, 4.5, 0), 65.0],
	"street": [Vector3(10, 1.7, 1.2), Vector3(10, 3.5, 22), 65.0],
	"facades": [Vector3(4.5, 2.2, -10.5), Vector3(15, 3.5, -17), 60.0],
	"gate": [Vector3(3.1, 1.7, 12.5), Vector3(3.1, 4.5, 25), 65.0],
	"wall_lane": [Vector3(-23, 1.7, -2), Vector3(-23, 4.0, 22), 60.0],
	"aerial": [Vector3(8, 30, 40), Vector3(0, 0, 0), 55.0],
	"skyline": [Vector3(9.5, 1.8, -9.5), Vector3(30, 14, -45), 65.0],
}
const REFERENCE_SPOTS := [
	Vector3(-4.5, 0, 4.5),
	Vector3(10, 0, 6),
	Vector3(6.5, 0, -11.5),
	Vector3(3.6, 0, 18),
	Vector3(-23, 0, 3),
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


func dump_state() -> Dictionary:
	return {"view": _view, "children": $District.get_child_count()}
