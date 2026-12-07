extends TaskMinigame

const WATER := Color(0.12, 0.2, 0.24)
const ROPE := Color(0.7, 0.6, 0.4)
const CRANK_RADIUS := 90.0
const GRIP := 70.0

var _left := 0
var _total := 1
var _turned := 0.0
var _last_angle := INF


func _init() -> void:
	instruction = "Tournez la manivelle du doigt pour remonter le seau."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_total = maxi(1, steps_total)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and not event.pressed:
		_last_angle = INF
		return
	if not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	var offset: Vector2 = event.position - _crank()
	if offset.length() < CRANK_RADIUS - GRIP or offset.length() > CRANK_RADIUS + GRIP:
		_last_angle = INF
		return
	var angle := offset.angle()
	if _last_angle != INF and _left > 0:
		_turned += absf(angle_difference(_last_angle, angle))
		if _turned >= TAU:
			_turned -= TAU
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()
	_last_angle = angle
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.5, 0.47, 0.44))
	var well := Rect2(Vector2(size.x * 0.12, size.y * 0.1), Vector2(size.x * 0.3, size.y * 0.85))
	MinigameArt.tile(self, well, MinigameArt.WALL, Color(0.8, 0.78, 0.74))
	var shaft := well.grow(-18)
	draw_rect(shaft, Color(0.03, 0.04, 0.05))
	draw_rect(Rect2(shaft.position.x, shaft.end.y - 40, shaft.size.x, 40), WATER)
	var depth := float(_left) / _total - _turned / TAU / _total
	var bucket_y := well.position.y + 30 + depth * (well.size.y - 90)
	var center_x := well.get_center().x
	draw_line(Vector2(center_x, well.position.y), Vector2(center_x, bucket_y), ROPE, 3.0)
	var bucket := Rect2(Vector2(center_x - 26, bucket_y), Vector2(52, 44))
	MinigameArt.tile(self, bucket, MinigameArt.WOOD, Color(0.8, 0.6, 0.4))
	for y in [bucket.position.y + 8, bucket.end.y - 10]:
		draw_rect(Rect2(bucket.position.x, y, bucket.size.x, 4), Color(0.25, 0.25, 0.27))
	draw_rect(
		Rect2(well.position.x - 10, well.position.y - 14, well.size.x + 20, 16),
		Color(0.3, 0.22, 0.14)
	)
	var crank := _crank()
	draw_arc(crank, CRANK_RADIUS, 0, TAU, 48, Color(MinigameArt.CANDLE, 0.18), GRIP * 0.6)
	draw_arc(crank, CRANK_RADIUS, 0, TAU, 48, Color(MinigameArt.INK, 0.35), 2.0)
	var arm := Vector2.from_angle(_last_angle if _last_angle != INF else -PI / 2) * CRANK_RADIUS
	draw_line(crank, crank + arm, Color(0.35, 0.25, 0.15), 14.0, true)
	draw_circle(crank, 18, Color(0.3, 0.3, 0.32))
	draw_circle(crank + arm, 24, Color(0.55, 0.4, 0.25))
	draw_circle(crank + arm, 24, MinigameArt.SHADOW, false, 3.0)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.3), size.x * 0.55)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"turned": snappedf(_turned, 0.01),
		"crank": get_global_rect().position + _crank(),
		"radius": CRANK_RADIUS,
	}


func _crank() -> Vector2:
	return Vector2(size.x * 0.7, size.y * 0.5)
