extends ScoreMinigame

const NOTCH_STEPS := [2.1, 1.3, 2.6, 1.7, 2.9, 1.1, 2.3, 1.5]

@export var base_speed := 2.2
@export var speed_growth := 1.06
@export var tolerance := 0.26
@export var restart_seconds := 1.0

var _angle := -PI / 2
var _dir := 1.0
var _speed := 0.0
var _notch := 0.0
var _score := 0
var _runs := 0
var _over := 0.0
var _flash := 0.0


func _init() -> void:
	instruction = "Touchez quand le crochet passe sur l'encoche dorée."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if absf(angle_difference(_angle, _notch)) <= tolerance:
		_score += 1
		_dir = -_dir
		_speed *= speed_growth
		_notch = _angle + _dir * NOTCH_STEPS[_score % NOTCH_STEPS.size()]
		_flash = 0.25
		Sfx.play(&"task_hit")
		record(_score)
		return
	_fail()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var before := angle_difference(_notch, _angle) * _dir
	_angle += _dir * _speed * delta
	var after := angle_difference(_notch, _angle) * _dir
	if after > tolerance and before <= tolerance and before > -PI / 2:
		_fail()
	queue_redraw()


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.4, 0.3, 0.24)
	)
	var center := size * Vector2(0.5, 0.58)
	var radius := 104.0
	MinigameArt.glow(self, center, 220, Color(MinigameArt.CANDLE, 0.35))
	draw_circle(center, radius + 34, Color(0.32, 0.3, 0.28))
	draw_circle(center, radius + 26, Color(0.55, 0.5, 0.42))
	draw_arc(center, radius, 0, TAU, 64, Color(0.15, 0.13, 0.12), 22.0, true)
	var notch := center + Vector2.from_angle(_notch) * radius
	draw_circle(notch, 14, Color(1.0, 0.8, 0.3))
	var pick := center + Vector2.from_angle(_angle) * radius
	var pick_color := Color(0.9, 0.9, 0.95) if _over <= 0.0 else Color(0.9, 0.3, 0.2)
	draw_line(
		center + Vector2.from_angle(_angle) * (radius - 20),
		pick + Vector2.from_angle(_angle) * 16,
		pick_color,
		7.0
	)
	draw_rect(Rect2(center + Vector2(-12, -26), Vector2(24, 52)), Color(0.08, 0.06, 0.05))
	draw_circle(center + Vector2(0, -26), 16, Color(0.08, 0.06, 0.05))
	if _flash > 0.0:
		draw_arc(center, radius + 40, 0, TAU, 48, Color(1, 0.9, 0.5, _flash * 3.0), 4.0)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y - 20), size.x, "Crac ! On recommence", 26)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"angle": snappedf(_angle, 0.001),
		"notch": snappedf(_notch, 0.001),
	}


func _reset() -> void:
	_angle = -PI / 2
	_dir = 1.0
	_speed = base_speed
	_score = 0
	_notch = _angle + NOTCH_STEPS[0]
