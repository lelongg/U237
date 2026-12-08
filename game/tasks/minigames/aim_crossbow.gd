extends ScoreMinigame

const TARGETS := [0.5, 0.3, 0.72, 0.42, 0.62, 0.24, 0.78, 0.36, 0.56, 0.46]
const MARGIN := 40.0

@export var base_speed := 260.0
@export var speed_growth := 1.07
@export var base_half_width := 60.0
@export var shrink := 0.93
@export var min_half_width := 10.0
@export var restart_seconds := 1.0

var _sight := 0.0
var _dir := 1.0
var _speed := 0.0
var _half := 0.0
var _target := 0
var _score := 0
var _runs := 0
var _over := 0.0
var _bolts: Array[Dictionary] = []
var _miss_x := -1.0


func _init() -> void:
	instruction = "Tirez quand le viseur passe sur la cible : elle rétrécit et le viseur accélère."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _speed == 0.0:
		_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	Sfx.play(&"shot")
	var center := _target_x()
	if absf(_sight - center) <= _half:
		_bolts.append({"x": _sight - center, "life": 0.6})
		_score += 1
		_target += 1
		_speed *= speed_growth
		_half = maxf(min_half_width, _half * shrink)
		Sfx.play(&"task_hit")
		record(_score)
		return
	_miss_x = _sight
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func _process(delta: float) -> void:
	for bolt in _bolts:
		bolt.life -= delta
	_bolts = _bolts.filter(func(b: Dictionary) -> bool: return b.life > 0.0)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_sight += _dir * _speed * delta
	if _sight > size.x - MARGIN:
		_sight = size.x - MARGIN
		_dir = -1.0
	elif _sight < MARGIN:
		_sight = MARGIN
		_dir = 1.0
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.5, 0.42, 0.34)
	)
	var center := Vector2(_target_x(), size.y * 0.55)
	MinigameArt.glow(self, center, 200, Color(MinigameArt.CANDLE, 0.4))
	var straw := Color(0.78, 0.64, 0.36)
	draw_circle(center, _half + 34, straw.darkened(0.35))
	draw_circle(center, _half + 28, straw)
	draw_circle(center, _half, Color(0.75, 0.2, 0.15))
	draw_circle(center, maxf(4.0, _half * 0.45), Color(0.95, 0.85, 0.6))
	for bolt in _bolts:
		var at := center + Vector2(bolt.x, -6)
		draw_line(at, at + Vector2(-18, -30), Color(0.35, 0.22, 0.12), 4.0)
		draw_circle(at, 3, Color(0.2, 0.2, 0.2))
	var y0 := size.y * 0.2
	var y1 := size.y * 0.9
	var sight_color := Color(1.0, 0.92, 0.7) if _over <= 0.0 else Color(0.9, 0.3, 0.2)
	var sx := _sight if _over <= 0.0 else _miss_x
	draw_line(Vector2(sx, y0), Vector2(sx, y1), Color(0, 0, 0, 0.5), 6.0)
	draw_line(Vector2(sx, y0), Vector2(sx, y1), sight_color, 2.0)
	draw_arc(Vector2(sx, center.y), 18, 0, TAU, 24, sight_color, 3.0)
	MinigameArt.shade(self, size, center, size.x * 0.7)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.35), size.x, "Raté ! On recommence", 26)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"sight": snappedf(_sight, 0.1),
		"target": snappedf(_target_x(), 0.1),
		"half": snappedf(_half, 0.1),
		"speed": snappedf(_speed, 0.1),
		"over": _over > 0.0,
	}


func _target_x() -> float:
	return TARGETS[_target % TARGETS.size()] * size.x


func _reset() -> void:
	_score = 0
	_target = 0
	_sight = MARGIN
	_dir = 1.0
	_speed = base_speed
	_half = base_half_width
