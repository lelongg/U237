extends TaskMinigame

const BARK := Color(0.45, 0.32, 0.2)
const LOG_SIZE := Vector2(220, 40)

@export var start_delay := 1.0
@export var swing_speed := 1.8
@export var tolerance := 0.07

var _left := 0
var _time := 0.0
var _stack: Array[float] = []
var _rolled := 0
var _falling := 0.0
var _fall_x := 0.0
var _fall_good := true


func _init() -> void:
	instruction = "Touchez pour lâcher la bûche juste au-dessus de la pile."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	for i in steps_total - steps_left:
		_stack.append(0.5)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	if _time < start_delay or _falling > 0.0:
		return
	_fall_x = hook_x()
	_falling = 0.45
	_fall_good = absf(_fall_x - 0.5) <= tolerance
	if not _fall_good:
		_rolled += 1
		Sfx.play(&"task_miss")
		return
	_stack.append(_fall_x)
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_time += delta
	_falling = maxf(0.0, _falling - delta)
	queue_redraw()


func hook_x() -> float:
	return 0.5 + 0.34 * sin(swing_speed * maxf(0.0, _time - start_delay))


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.44, 0.4, 0.36))
	var ground := Rect2(0, size.y * 0.9, size.x, size.y * 0.1)
	MinigameArt.tile(self, ground, MinigameArt.COBBLES, Color(0.42, 0.38, 0.34))
	var base := Vector2(size.x * 0.5, size.y * 0.9)
	draw_rect(Rect2(base - Vector2(140, 4), Vector2(280, 8)), Color(0.9, 0.8, 0.5, 0.35))
	for i in _stack.size():
		_draw_log(Vector2(_stack[i] * size.x, base.y - LOG_SIZE.y * (i + 0.5)))
	var top_y := base.y - LOG_SIZE.y * (_stack.size() + 0.5)
	if _falling > 0.0:
		var t := 1.0 - _falling / 0.45
		var x := _fall_x * size.x + (0.0 if _fall_good else signf(_fall_x - 0.5) * t * 200.0)
		_draw_log(Vector2(x, lerpf(size.y * 0.16, top_y + (0.0 if _fall_good else 60.0), t)))
	elif _left > 0:
		var hand := Vector2(hook_x() * size.x, size.y * 0.16)
		draw_line(Vector2(hand.x, 0), hand, Color(0.7, 0.6, 0.4), 5.0)
		_draw_log(hand)
	MinigameArt.glow(
		self, Vector2(size.x * 0.5, size.y * 0.6), size.x * 0.4, Color(MinigameArt.CANDLE, 0.35)
	)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.5), size.x * 0.85)
	var text := "Bûches empilées : %d" % _stack.size()
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, text, 18)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"stacked": _stack.size(),
		"rolled": _rolled,
		"hook_x": snappedf(hook_x(), 0.01),
	}


func _draw_log(center: Vector2) -> void:
	var rect := Rect2(center - LOG_SIZE / 2, LOG_SIZE)
	draw_rect(Rect2(rect.position + Vector2(4, 6), rect.size), Color(0, 0, 0, 0.4))
	MinigameArt.tile(self, rect, MinigameArt.BARK, BARK.lightened(0.7))
	draw_rect(rect, Color(0.12, 0.07, 0.03), false, 2.0)
	draw_circle(Vector2(rect.end.x, center.y), LOG_SIZE.y / 2, Color(0.78, 0.62, 0.4))
	draw_arc(Vector2(rect.end.x, center.y), LOG_SIZE.y / 4, 0, TAU, 12, BARK, 2.0, true)
