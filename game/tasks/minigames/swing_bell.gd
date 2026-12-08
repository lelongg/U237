extends ScoreMinigame

const PUSH_ZONE := 0.35

@export var gravity := 12.0
@export var damping := 0.12
@export var push := 1.1
@export var band_low := 0.9
@export var band_high := 1.7
@export var narrow_per_ring := 0.025
@export var min_band := 0.22
@export var restart_seconds := 1.2

var _angle := 0.0
var _spin := 0.0
var _score := 0
var _runs := 0
var _over := 0.0
var _quiet := 0
var _peak := 0.0
var _ring := 0.0
var _started := false
var _flipped := false


func _init() -> void:
	instruction = "Touchez quand la cloche passe en bas : chaque volée doit finir dans l'or."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if absf(_angle) > PUSH_ZONE:
		return
	_started = true
	_spin += push * (signf(_spin) if absf(_spin) > 0.05 else 1.0)
	Sfx.play(&"task_hit")


func band() -> Vector2:
	var low := band_low + narrow_per_ring * 0.5 * _score
	var high := maxf(low + min_band, band_high - narrow_per_ring * 1.5 * _score)
	return Vector2(low, high)


func _process(delta: float) -> void:
	_ring = maxf(0.0, _ring - delta)
	if _over > 0.0:
		_over -= delta
		if _flipped:
			_angle += 6.0 * delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var before := _spin
	_spin += (-gravity * sin(_angle) - damping * _spin) * delta
	_angle += _spin * delta
	_peak = maxf(_peak, absf(_angle))
	if _started and signf(before) != signf(_spin) and before != 0.0:
		_on_peak()
	queue_redraw()


func _on_peak() -> void:
	var limits := band()
	if _peak > limits.y:
		_flipped = true
		_end()
	elif _peak >= limits.x:
		_score += 1
		_quiet = 0
		_ring = 0.4
		Sfx.play(&"bell")
		record(_score)
	else:
		_quiet += 1
		if _quiet >= 4:
			_end()
	_peak = 0.0


func _end() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.3, 0.28, 0.3))
	var pivot := Vector2(size.x * 0.5, 40)
	var arm := size.y * 0.62
	var limits := band()
	for side: float in [-1.0, 1.0]:
		var a0 := PI / 2 - side * limits.x
		var a1 := PI / 2 - side * limits.y
		draw_arc(pivot, arm + 30, minf(a0, a1), maxf(a0, a1), 16, Color(1.0, 0.8, 0.3, 0.7), 10.0)
	draw_arc(
		pivot, arm + 30, PI / 2 - PUSH_ZONE, PI / 2 + PUSH_ZONE, 12, Color(1, 1, 1, 0.25), 10.0
	)
	draw_rect(Rect2(pivot + Vector2(-160, -16), Vector2(320, 20)), Color(0.25, 0.17, 0.1))
	var down := Vector2.DOWN.rotated(_angle)
	var mouth := pivot + down * arm
	if _ring > 0.0:
		MinigameArt.glow(self, mouth, 160 * (1.0 + _ring), Color(1.0, 0.8, 0.4, _ring * 1.5))
	draw_line(pivot, pivot + down * (arm - 60), Color(0.2, 0.15, 0.1), 8.0)
	var side_v := down.orthogonal()
	var bell := PackedVector2Array(
		[
			pivot + down * (arm - 70) + side_v * 26,
			pivot + down * arm + side_v * 56,
			pivot + down * arm - side_v * 56,
			pivot + down * (arm - 70) - side_v * 26,
		]
	)
	draw_colored_polygon(bell, Color(0.7, 0.52, 0.25))
	draw_line(bell[1], bell[2], Color(0.45, 0.32, 0.15), 6.0)
	draw_circle(mouth + down * 4, 9, Color(0.3, 0.22, 0.12))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), 200, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 80), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		var text := "Renversée ! On recommence" if _flipped else "Elle se tait. On recommence"
		MinigameArt.caption(self, Vector2(0, size.y - 20), size.x, text, 24)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"angle": snappedf(_angle, 0.001),
		"spin": snappedf(_spin, 0.001),
		"band": band(),
	}


func _reset() -> void:
	_angle = 0.0
	_spin = 0.0
	_score = 0
	_quiet = 0
	_peak = 0.0
	_started = false
	_flipped = false
