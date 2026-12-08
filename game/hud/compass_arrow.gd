class_name CompassArrow
extends Control

const FILL := Color(0.96, 0.72, 0.38)
const DISC := Color(0.06, 0.04, 0.03, 0.75)
const RIM := Color(0.55, 0.42, 0.25)
const HERE_RADIUS := 0.35

var angle := 0.0:
	set(value):
		if not is_equal_approx(value, angle):
			angle = value
			queue_redraw()
var here := false:
	set(value):
		if value != here:
			here = value
			queue_redraw()


func _draw() -> void:
	var center := size / 2.0
	var r := minf(size.x, size.y) / 2.0
	draw_circle(center, r, DISC)
	draw_arc(center, r - 1.0, 0.0, TAU, 24, RIM, 1.5, true)
	if here:
		draw_circle(center, r * HERE_RADIUS, FILL)
		return
	var shape := PackedVector2Array(
		[
			Vector2(0, -r * 0.78),
			Vector2(r * 0.52, r * 0.55),
			Vector2(0, r * 0.28),
			Vector2(-r * 0.52, r * 0.55),
		]
	)
	draw_colored_polygon(Transform2D(angle, center) * shape, FILL)
