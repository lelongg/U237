extends ScoreMinigame

const BREW := Color(0.42, 0.62, 0.3)
const GRACE := 1.2

@export var base_center := 4.0
@export var swing := 1.6
@export var base_half := 1.6
@export var min_half := 0.8
@export var shrink_per_second := 0.025
@export var smoothing := 0.15
@export var restart_seconds := 1.2

var _stirring := false
var _last_angle := 0.0
var _paddle := 0.0
var _speed := 0.0
var _turned := 0.0
var _started := false
var _held := 0.0
var _out := 0.0
var _runs := 0
var _over := 0.0
var _time := 0.0


func _init() -> void:
	instruction = "Tournez autour du chaudron : l'aiguille doit rester dans l'or."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func band() -> Vector2:
	var center := base_center + swing * sin(_held * 0.45)
	var half := maxf(min_half, base_half - shrink_per_second * _held)
	return Vector2(center - half, center + half)


func _center() -> Vector2:
	return size * Vector2(0.4, 0.58)


func _angle_at(at: Vector2) -> float:
	return (at - _center()).angle()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_stirring = event.pressed
		_last_angle = _angle_at(event.position)
	elif event is InputEventMouseMotion and _stirring:
		var angle := _angle_at(event.position)
		_turned += absf(wrapf(angle - _last_angle, -PI, PI))
		_last_angle = angle
		_paddle = angle


func _process(delta: float) -> void:
	_time += delta
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or delta <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_speed = lerpf(_speed, _turned / delta, smoothing)
	_turned = 0.0
	var limits := band()
	var inside := _speed >= limits.x and _speed <= limits.y
	if not _started:
		_started = inside
		queue_redraw()
		return
	_held += delta
	_out = 0.0 if inside else _out + delta
	if _out > GRACE:
		_runs += 1
		_over = restart_seconds
		Sfx.play(&"task_miss")
		report()
	else:
		record(floori(_held))
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.3, 0.27, 0.26))
	var center := _center()
	MinigameArt.glow(self, center + Vector2(0, 80), 160, Color(1.0, 0.5, 0.2, 0.6))
	draw_circle(center, 120, Color(0.12, 0.11, 0.1))
	var wobble := sin(_time * 3.0) * 4.0 * clampf(_speed / 6.0, 0.0, 1.5)
	draw_circle(center, 104, BREW.darkened(0.2))
	draw_circle(center + Vector2(wobble, 0), 96, BREW)
	for k in 6:
		var swirl := center + Vector2.from_angle(_paddle + k * TAU / 6) * (40 + k * 8)
		draw_circle(swirl, 6, BREW.lightened(0.3))
	var tip := center + Vector2.from_angle(_paddle) * 70
	draw_line(center + Vector2.from_angle(_paddle) * 10, tip, Color(0.5, 0.35, 0.2), 10.0)
	var gauge := Rect2(size.x * 0.78, 70, 36, size.y - 100)
	var top := 9.0
	draw_rect(gauge, Color(0.1, 0.08, 0.07))
	var limits := band()
	var y0 := gauge.end.y - limits.y / top * gauge.size.y
	var y1 := gauge.end.y - limits.x / top * gauge.size.y
	draw_rect(Rect2(gauge.position.x, y0, gauge.size.x, y1 - y0), Color(1.0, 0.8, 0.3, 0.6))
	var needle := gauge.end.y - clampf(_speed / top, 0.0, 1.0) * gauge.size.y
	var needle_color := Color(1, 1, 1) if _out <= 0.0 else Color(1.0, 0.3, 0.2)
	draw_rect(Rect2(gauge.position.x - 10, needle - 3, gauge.size.x + 20, 6), needle_color)
	MinigameArt.caption(
		self, Vector2(gauge.position.x - 40, gauge.position.y - 10), 116, "Trop vite", 14
	)
	MinigameArt.caption(
		self, Vector2(gauge.position.x - 40, gauge.end.y + 22), 116, "Trop lent", 14
	)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), 220, "%.1f s" % _held, 36)
	MinigameArt.caption(self, Vector2(16, 80), 160, "Record %d s" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.5), size.x, "Le remède a tourné ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"held": snappedf(_held, 0.1),
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"speed": snappedf(_speed, 0.01),
		"band": band(),
		"started": _started,
	}


func _reset() -> void:
	_held = 0.0
	_out = 0.0
	_started = false
	_speed = 0.0
