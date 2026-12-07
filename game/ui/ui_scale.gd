extends Node

const BASE_HEIGHT := 540.0
const BASE_WIDTH := 960.0
const POINTS_PER_UNIT := 1.15
const MIN_FACTOR := 0.5
const MAX_FACTOR := 1.0

var factor := 1.0
var screen_scale_override := 0.0


func _ready() -> void:
	add_to_group("dumpable")
	get_window().size_changed.connect(refresh)
	refresh()


func refresh() -> void:
	var window := get_window()
	var size := Vector2(window.size)
	var stretch := minf(size.x / BASE_WIDTH, size.y / BASE_HEIGHT)
	if stretch <= 0.0:
		return
	factor = clampf(POINTS_PER_UNIT * _screen_scale() / stretch, MIN_FACTOR, MAX_FACTOR)
	window.content_scale_factor = factor


func dump_state() -> Dictionary:
	return {"factor": factor, "screen_scale": _screen_scale()}


func _screen_scale() -> float:
	if screen_scale_override > 0.0:
		return screen_scale_override
	return maxf(DisplayServer.screen_get_scale(), 1.0)
