extends ScoreMinigame

const LIVES := 3
const SWIPE := 50.0

@export var base_time := 2.0
@export var time_per_sort := 0.05
@export var min_time := 0.7
@export var restart_seconds := 1.0

var _herb := 0
var _timer := 0.0
var _press := Vector2.ZERO
var _pressed := false
var _fly := 0.0
var _fly_dir := 0.0
var _fly_good := false
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Glissez les remèdes verts à gauche, les poisons violets à droite."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func poison() -> bool:
	return (_herb * 7 + 3) % 5 < 2


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_pressed = true
		_press = event.position
		return
	if not _pressed or _over > 0.0 or _fly > 0.0 or medal() >= 3:
		return
	_pressed = false
	var dx: float = event.position.x - _press.x
	if absf(dx) < SWIPE:
		return
	_sorted(signf(dx), (dx > 0.0) == poison())


func _sorted(direction: float, good: bool) -> void:
	_fly = 0.3
	_fly_dir = direction
	_fly_good = good
	if good:
		_score += 1
		Sfx.play(&"task_hit")
		record(_score)
	else:
		_lives -= 1
		Sfx.play(&"task_miss")


func _process(delta: float) -> void:
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if _fly > 0.0:
		_fly -= delta
		if _fly <= 0.0:
			_next()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_timer -= delta
	if _timer <= 0.0:
		_sorted(0.0, false)
	queue_redraw()


func _next() -> void:
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		report()
		return
	_herb += 1
	_timer = maxf(min_time, base_time - time_per_sort * _score)


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WOOD, Color(0.45, 0.35, 0.26))
	var left := Rect2(20, 70, 170, size.y - 90)
	var right := Rect2(size.x - 190, 70, 170, size.y - 90)
	draw_rect(left, Color(0.2, 0.35, 0.2, 0.6))
	draw_rect(right, Color(0.35, 0.2, 0.4, 0.6))
	MinigameArt.caption(self, Vector2(left.position.x, left.end.y - 14), left.size.x, "Remèdes", 20)
	MinigameArt.caption(
		self, Vector2(right.position.x, right.end.y - 14), right.size.x, "Poisons", 20
	)
	var center := size * Vector2(0.5, 0.58)
	if _fly > 0.0:
		center.x += _fly_dir * (0.3 - _fly) * 1400.0
	if _over <= 0.0:
		MinigameArt.glow(self, center, 120, Color(MinigameArt.CANDLE, 0.4))
		draw_circle(center, 56, Color(0.85, 0.78, 0.6))
		if poison():
			for k in 5:
				var petal := center + Vector2.from_angle(k * TAU / 5) * 20
				draw_circle(petal, 14, Color(0.55, 0.25, 0.65))
			draw_circle(center, 9, Color(0.95, 0.85, 0.3))
		else:
			for k in 3:
				var leaf := center + Vector2.from_angle(-PI / 2 + (k - 1) * 0.7) * 22
				draw_circle(leaf, 16, Color(0.3, 0.6, 0.25))
			draw_line(center, center + Vector2(0, 34), Color(0.25, 0.4, 0.15), 4.0)
		var timer_max := maxf(min_time, base_time - time_per_sort * _score)
		draw_arc(
			center,
			66,
			-PI / 2,
			-PI / 2 + TAU * clampf(_timer / timer_max, 0.0, 1.0),
			40,
			Color(1, 0.85, 0.4),
			5.0
		)
	if _fly > 0.0 and not _fly_good:
		MinigameArt.caption(
			self,
			Vector2(0, size.y * 0.35),
			size.x,
			"Mauvais tas !" if _fly_dir != 0.0 else "Trop lent !",
			24
		)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.5), size.x, "Officine en désordre ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"herb": _herb,
		"poison": poison(),
	}


func _reset() -> void:
	_herb = 0
	_score = 0
	_lives = LIVES
	_timer = base_time
	_fly = 0.0
