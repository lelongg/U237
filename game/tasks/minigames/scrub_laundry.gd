extends ScoreMinigame

const LIVES := 3
const SWIPE := 45.0
const DIRECTIONS := [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]
const ORDER := [2, 0, 3, 1, 1, 2, 0, 3, 2, 3, 0, 1]

@export var base_time := 1.8
@export var time_per_wring := 0.04
@export var min_time := 0.6
@export var restart_seconds := 1.0

var _index := 0
var _timer := 0.0
var _press := Vector2.ZERO
var _pressed := false
var _flash := 0.0
var _good := false
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Glissez dans le sens de la flèche pour tordre le linge, vite !"
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func wanted() -> int:
	return ORDER[_index % ORDER.size()]


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_pressed = true
		_press = event.position
		return
	if not _pressed or _over > 0.0 or _flash > 0.0 or medal() >= 3:
		return
	_pressed = false
	var move: Vector2 = event.position - _press
	if move.length() < SWIPE:
		return
	var best_dir := 0
	for i in DIRECTIONS.size():
		if move.normalized().dot(DIRECTIONS[i]) > move.normalized().dot(DIRECTIONS[best_dir]):
			best_dir = i
	_judge(best_dir == wanted())


func _judge(good: bool) -> void:
	_good = good
	_flash = 0.25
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
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			_next()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_timer -= delta
	if _timer <= 0.0:
		_judge(false)
	queue_redraw()


func _next() -> void:
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		report()
		return
	_index += 1
	_timer = maxf(min_time, base_time - time_per_wring * _score)


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.45, 0.4, 0.36)
	)
	var center := size * Vector2(0.5, 0.6)
	draw_circle(center, 120, Color(0.35, 0.28, 0.2))
	draw_circle(center, 104, Color(0.3, 0.45, 0.55))
	var twist := _score * 0.4 + (0.25 - _flash) * 2.0 if _flash > 0.0 else _score * 0.4
	draw_set_transform(center, twist)
	MinigameArt.tile(self, Rect2(-80, -26, 160, 52), MinigameArt.CLOTH, Color(0.9, 0.87, 0.8))
	draw_set_transform(Vector2.ZERO)
	if _over <= 0.0:
		var dir: Vector2 = DIRECTIONS[wanted()]
		var color := Color(1.0, 0.85, 0.4)
		if _flash > 0.0:
			color = Color(0.5, 1.0, 0.5) if _good else Color(1.0, 0.3, 0.2)
		var tip := center + dir * 70
		draw_line(center - dir * 50, tip, color, 12.0)
		draw_colored_polygon(
			PackedVector2Array(
				[tip + dir * 30, tip + dir.orthogonal() * 26, tip - dir.orthogonal() * 26]
			),
			color
		)
		var timer_max := maxf(min_time, base_time - time_per_wring * _score)
		draw_arc(
			center,
			130,
			-PI / 2,
			-PI / 2 + TAU * clampf(_timer / timer_max, 0.0, 1.0),
			40,
			color,
			5.0
		)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(16, 46), 120, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 80), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 104), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.5), size.x, "Linge trempé ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"wanted": wanted(),
	}


func _reset() -> void:
	_index = 0
	_score = 0
	_lives = LIVES
	_timer = base_time
	_flash = 0.0
