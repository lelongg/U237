extends TaskMinigame

const BREW := Color(0.42, 0.62, 0.3)

@export var spill_speed := 14.0
@export var smoothing := 0.2

var _left := 0
var _stirring := false
var _last_angle := 0.0
var _turn := 0.0
var _moved := 0.0
var _speed := 0.0
var _paddle := 0.0
var _turns := 0
var _spills := 0
var _spill := 0.0


func _init() -> void:
	instruction = "Tournez le doigt autour du chaudron pour remuer, sans aller trop vite."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if _left <= 0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_stirring = event.pressed
		_last_angle = _angle_at(event.position)
	elif event is InputEventMouseMotion and _stirring:
		var angle := _angle_at(event.position)
		var step := wrapf(angle - _last_angle, -PI, PI)
		_last_angle = angle
		_paddle = angle
		_moved += absf(step)
		_turn += step
		if absf(_turn) >= TAU:
			_turn = 0.0
			_turns += 1
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()


func _process(delta: float) -> void:
	_spill = maxf(0.0, _spill - delta)
	if delta > 0.0:
		_speed = lerpf(_speed, _moved / delta, smoothing)
	_moved = 0.0
	if _speed > spill_speed and _spill <= 0.0:
		_spills += 1
		_spill = 0.8
		_turn = 0.0
		_speed = 0.0
		_stirring = false
		Sfx.play(&"task_miss")
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.4, 0.36, 0.32))
	var center := _center()
	MinigameArt.glow(self, center + Vector2(0, 110), 200, Color(1.0, 0.5, 0.2, 0.45))
	draw_circle(center + Vector2(8, 12), 150, Color(0, 0, 0, 0.45))
	draw_circle(center, 150, Color(0.18, 0.18, 0.2))
	draw_arc(center, 146, 0, TAU, 48, Color(0.45, 0.45, 0.5), 8.0, true)
	draw_circle(center, 128, BREW.darkened(0.5))
	var swirl := _turn + _paddle
	for i in 3:
		var a := swirl + TAU * i / 3.0
		draw_arc(center, 50 + i * 24, a, a + 1.6, 12, BREW.lightened(0.3), 5.0, true)
	var tip := center + Vector2.from_angle(_paddle) * 80
	draw_line(tip, tip + Vector2(30, -170), Color(0.55, 0.38, 0.22), 14.0, true)
	draw_circle(tip, 14, Color(0.5, 0.34, 0.2))
	if _spill > 0.0:
		for i in 8:
			var out := center + Vector2.from_angle(TAU * i / 8.0) * (150 + (0.8 - _spill) * 120)
			draw_circle(out, 18, Color(BREW, _spill))
		MinigameArt.caption(self, Vector2(0, size.y - 40), size.x, "Ça déborde, doucement !", 22)
	MinigameArt.shade(self, size, center, size.x * 0.55)
	draw_arc(
		center, 186, -PI / 2, -PI / 2 + TAU * absf(_turn) / TAU, 32, MinigameArt.CANDLE, 6.0, true
	)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Tours : %d" % _turns, 18)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"turns": _turns,
		"spills": _spills,
		"turn": snappedf(_turn, 0.01),
		"speed": snappedf(_speed, 0.1),
		"center": get_global_rect().position + _center(),
	}


func _center() -> Vector2:
	return Vector2(size.x * 0.5, size.y * 0.52)


func _angle_at(point: Vector2) -> float:
	return (point - _center()).angle()
