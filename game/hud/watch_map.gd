class_name WatchMap
extends Control

const WORLD_HALF := 33.0
const BELFRY_HALF := 2.0
const BACKGROUND := Color(0.02, 0.03, 0.06, 0.85)
const OUTLINE := Color(0.55, 0.5, 0.4)
const BELFRY_COLOR := Color(0.45, 0.42, 0.38)
const TORCH_COLOR := Color(1.0, 0.68, 0.28)
const TORCH_RADIUS := 6.0
const TRAIL_COLOR := Color(1.0, 0.68, 0.28, 0.35)
const TRAIL_RADIUS := 2.5

@export var show_seconds := 6.0

var torches: Array[Vector2] = []
var trail: Array[Vector2] = []

var _left := 0.0


func _ready() -> void:
	hide()


func _process(delta: float) -> void:
	if not visible:
		return
	_left -= delta
	if _left <= 0.0:
		hide()


func show_torches(points: Array[Vector2], past: Array[Vector2] = []) -> void:
	torches = points
	trail = past
	_left = show_seconds
	show()
	queue_redraw()


func _draw() -> void:
	var side := minf(size.x, size.y)
	var area := Rect2(Vector2.ZERO, Vector2(side, side))
	draw_rect(area, BACKGROUND)
	draw_rect(area, OUTLINE, false, 2.0)
	var belfry := Vector2.ONE * BELFRY_HALF
	draw_rect(Rect2(_to_map(-belfry, side), belfry * 2.0 / (WORLD_HALF * 2.0) * side), BELFRY_COLOR)
	for point in trail:
		draw_circle(_to_map(point, side), TRAIL_RADIUS, TRAIL_COLOR)
	for torch in torches:
		var at := _to_map(torch, side).clamp(
			Vector2.ONE * TORCH_RADIUS, Vector2.ONE * (side - TORCH_RADIUS)
		)
		draw_circle(at, TORCH_RADIUS, TORCH_COLOR)


func _to_map(world: Vector2, side: float) -> Vector2:
	return (world / (WORLD_HALF * 2.0) + Vector2(0.5, 0.5)) * side
