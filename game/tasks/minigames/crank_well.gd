extends TaskMinigame

const STONE := Color(0.32, 0.3, 0.28)
const WATER := Color(0.12, 0.2, 0.24)
const ROPE := Color(0.7, 0.6, 0.4)
const BUCKET := Color(0.4, 0.28, 0.15)
const HANDLE := Color(0.85, 0.8, 0.7)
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
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.09, 0.08))
	var well := Rect2(Vector2(size.x * 0.12, size.y * 0.1), Vector2(size.x * 0.3, size.y * 0.85))
	draw_rect(well, STONE)
	draw_rect(well.grow(-18), WATER)
	var depth := float(_left) / _total - _turned / TAU / _total
	var bucket_y := well.position.y + 30 + depth * (well.size.y - 90)
	var center_x := well.get_center().x
	draw_line(Vector2(center_x, well.position.y), Vector2(center_x, bucket_y), ROPE, 3.0)
	draw_rect(Rect2(Vector2(center_x - 26, bucket_y), Vector2(52, 44)), BUCKET)
	var crank := _crank()
	draw_arc(crank, CRANK_RADIUS, 0, TAU, 48, Color(1, 1, 1, 0.25), 20.0)
	var arm := Vector2.from_angle(_last_angle if _last_angle != INF else -PI / 2) * CRANK_RADIUS
	draw_line(crank, crank + arm, HANDLE, 8.0, true)
	draw_circle(crank, 14, HANDLE)
	draw_circle(crank + arm, 22, HANDLE)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"turned": snappedf(_turned, 0.01),
		"crank": get_global_rect().position + _crank(),
		"radius": CRANK_RADIUS,
	}


func _crank() -> Vector2:
	return Vector2(size.x * 0.7, size.y * 0.5)
