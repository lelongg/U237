extends Node3D

const REFERENCE := preload("res://assets/char_survivor_hooded.glb")
const PHASES := {
	"day": DayNightCycle.Phase.DAY,
	"night": DayNightCycle.Phase.NIGHT,
}
const CLUES := [
	[ClueBoard.BODY, Vector3(3.9, 0, 0.8), 0.0],
	[ClueBoard.MUD, Vector3(-2.0, 0, 7.0), -PI / 2.0],
	[ClueBoard.MUD, Vector3(2.0, 0, 7.2), -PI / 2.0],
	[ClueBoard.MUD, Vector3(6.0, 0, 6.8), -PI / 2.0],
	[ClueBoard.GLOW, Vector3(-7.5, 0, 1.5), 0.0],
	[ClueBoard.POISON, Vector3(-4.6, 0, -1.0), 0.0],
	[ClueBoard.FORCED, Vector3(0.0, 0, -3.7), 0.0],
]
const SHOTS := {
	"plan": [Vector3(2.0, 8.0, 7.1), Vector3(2.0, 0.0, 7.0), 70.0],
	"wide": [Vector3(8.5, 5.5, 10.0), Vector3(1.0, 0.0, 2.0), 62.0],
	"body": [Vector3(6.6, 1.8, 3.4), Vector3(3.6, 0.2, 0.6), 55.0],
	"body_top": [Vector3(4.6, 4.6, 2.6), Vector3(3.8, 0.0, 0.6), 55.0],
	"body_low": [Vector3(7.6, 0.7, -0.8), Vector3(3.6, 0.2, 0.8), 50.0],
	"wall": [Vector3(5.8, 1.2, 0.2), Vector3(2.6, 0.6, 0.8), 55.0],
	"mud": [Vector3(5.0, 1.6, 9.0), Vector3(0.5, 0.0, 7.0), 55.0],
	"mud_close": [Vector3(0.6, 1.4, 8.6), Vector3(2.0, 0.0, 7.1), 50.0],
	"glow": [Vector3(-9.4, 1.8, 3.6), Vector3(-7.5, 0.0, 1.5), 50.0],
	"poison": [Vector3(-6.4, 1.7, 1.0), Vector3(-4.6, 0.0, -1.0), 50.0],
	"forced": [Vector3(1.6, 1.7, -6.4), Vector3(0.0, 0.2, -3.6), 50.0],
}

var _view := ""

@onready var _lighting: PhaseLighting = $PhaseLighting
@onready var _camera: Camera3D = $Camera
@onready var _clues: ClueBoard = $ClueBoard


func _ready() -> void:
	add_to_group("dumpable")
	var reference: Node3D = REFERENCE.instantiate()
	reference.position = Vector3(5.6, 0, -0.6)
	reference.rotation.y = -2.2
	add_child(reference)
	show_view("day", "wide")


func place_clues() -> void:
	for clue: Array in CLUES:
		_clues.place_at(clue[0], clue[1], clue[2])


func show_view(phase: String, shot: String) -> void:
	_view = "%s_%s" % [phase, shot]
	_lighting.show_phase(PHASES[phase])
	var framing: Array = SHOTS[shot]
	_camera.fov = framing[2]
	_camera.position = framing[0]
	_camera.look_at(framing[1])


func dump_state() -> Dictionary:
	return {"view": _view}
