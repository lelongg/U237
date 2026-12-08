extends TaskMinigame

const LENGTH := 170.0
const STEP_SECONDS := 5.0
const FALL_ANGLE := 1.1
const WOOD := Color(0.55, 0.38, 0.22)

@export var gravity := 4.0
@export var push := 0.004
@export var gust_every := 2.5
@export var gust_strength := 0.9
@export var restart_seconds := 1.0

var _left := 0
var _total := 1
var _angle := 0.03
var _spin := 0.0
var _base_x := 0.0
var _target_x := 0.0
var _base_v := 0.0
var _held := 0.0
var _best := 0.0
var _runs := 0
var _fallen := 0.0
var _gust := 0.0
var _gust_time := 0.0
var _gust_count := 0


func _init() -> void:
	instruction = "Glissez le doigt sous la torche pour la garder droite le plus longtemps possible."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_total = maxi(1, steps_total)
	_best = (steps_total - steps_left) * STEP_SECONDS


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _base_x == 0.0:
		_base_x = size.x * 0.5
		_target_x = _base_x


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed or event is InputEventMouseMotion:
		_target_x = clampf(event.position.x, 40.0, size.x - 40.0)


func _process(delta: float) -> void:
	if _fallen > 0.0:
		_fallen -= delta
		if _fallen <= 0.0:
			_reset()
		queue_redraw()
		return
	if _left <= 0 or delta <= 0.0:
		queue_redraw()
		return
	var new_v := (_target_x - _base_x) / delta
	new_v = clampf(new_v, -2400.0, 2400.0)
	var accel := (new_v - _base_v) / delta
	_base_v = new_v
	_base_x = _target_x
	_gust_time += delta
	if _gust_time >= gust_every:
		_gust_time = 0.0
		_gust_count += 1
		_gust = gust_strength * (1.0 if _gust_count % 2 else -1.0) * (1.0 + _held * 0.05)
	_gust = move_toward(_gust, 0.0, delta * 2.0)
	_spin += (gravity * sin(_angle) - push * accel * cos(_angle) + _gust) * delta
	_spin *= 0.995
	_angle += _spin * delta
	_held += delta
	if _held > _best:
		_best = _held
		while _left > 0 and _best >= (_total - _left + 1) * STEP_SECONDS:
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()
	if absf(_angle) > FALL_ANGLE:
		_runs += 1
		_fallen = restart_seconds
		Sfx.play(&"task_miss")
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.4, 0.37, 0.34))
	var hand := Vector2(_base_x, size.y - 80)
	var angle := _angle if _fallen <= 0.0 else signf(_angle) * PI * 0.5
	var tip := hand + Vector2.UP.rotated(angle) * LENGTH
	MinigameArt.glow(self, tip, 160, Color(1.0, 0.55, 0.2, 0.7 if _fallen <= 0.0 else 0.2))
	draw_line(hand, tip, WOOD.darkened(0.3), 16.0, true)
	draw_line(hand, tip, WOOD, 10.0, true)
	if _fallen <= 0.0:
		for i in 3:
			var flick := sin(Time.get_ticks_msec() / 70.0 + i) * 5.0
			var up := Vector2.UP.rotated(angle * 0.4)
			draw_circle(
				tip + up * (18 + i * 16) + Vector2(flick, 0),
				26 - i * 7,
				Color(1.0, 0.7 - i * 0.2, 0.2)
			)
	draw_circle(hand + Vector2(0, 14), 26, Color(0.7, 0.55, 0.45))
	if absf(_gust) > 0.1:
		var side := signf(_gust)
		for i in 3:
			var y := size.y * (0.25 + i * 0.1)
			draw_line(
				Vector2(size.x * 0.5 - side * 300, y),
				Vector2(size.x * 0.5 - side * 200, y),
				Color(1, 1, 1, 0.35),
				3.0
			)
	MinigameArt.shade(self, size, tip, size.x * 0.65)
	MinigameArt.caption(self, Vector2(0, 46), 200, "%.1f s" % _held, 36)
	var text := "Record : %.1f s   (objectif %d s)" % [_best, int(_total * STEP_SECONDS)]
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, text, 18)
	if _fallen > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.45), size.x, "Elle tombe ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"held": snappedf(_held, 0.1),
		"best": snappedf(_best, 0.1),
		"runs": _runs,
		"angle": snappedf(_angle, 0.01),
		"fallen": _fallen > 0.0,
	}


func _reset() -> void:
	_angle = 0.03 * (1.0 if _runs % 2 else -1.0)
	_spin = 0.0
	_held = 0.0
	_gust = 0.0
	_gust_time = 0.0
