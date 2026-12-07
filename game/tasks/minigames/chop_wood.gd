extends TaskMinigame

const BACK := Color(0.16, 0.13, 0.1)
const BARK := Color(0.35, 0.24, 0.14)
const HEART := Color(0.72, 0.56, 0.34)
const CRACK := Color(0.2, 0.12, 0.06)
const BLOCK := Color(0.28, 0.2, 0.12)
const MIN_SWIPE := 140.0
const MAX_TILT := 0.45

var _left := 0
var _split := 0.0
var _press := Vector2.INF
var _weak := 0


func _init() -> void:
	instruction = "Abattez la hache : glissez vite du haut vers le bas, le long de la fente."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_press = event.position
		return
	if _press == Vector2.INF or _left <= 0:
		return
	var swipe: Vector2 = event.position - _press
	_press = Vector2.INF
	var tilt := absf(swipe.angle_to(Vector2.DOWN))
	if swipe.length() < MIN_SWIPE or tilt > MAX_TILT:
		_weak += 1
		Sfx.play(&"ui_click")
		return
	_split = 0.4
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_split = maxf(0.0, _split - delta)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var center := Vector2(size.x / 2, size.y * 0.62)
	draw_rect(Rect2(center + Vector2(-150, 40), Vector2(300, size.y * 0.3)), BLOCK)
	if _left <= 0:
		return
	var gap := 60.0 * _split / 0.4
	for side in [-1.0, 1.0]:
		var half := center + Vector2(side * (gap + 45), 0)
		draw_rect(Rect2(half + Vector2(-45, -110), Vector2(90, 150)), BARK)
		draw_rect(Rect2(half + Vector2(-36, -100), Vector2(72, 130)), HEART)
	draw_line(center + Vector2(0, -100), center + Vector2(0, 30), CRACK, 4.0)
	draw_line(Vector2(center.x, size.y * 0.05), center + Vector2(0, -120), Color(1, 1, 1, 0.3), 3.0)


func dump_state() -> Dictionary:
	return {"left": _left, "weak": _weak}
