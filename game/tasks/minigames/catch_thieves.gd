extends ScoreMinigame

const COLS := 3
const ROWS := 2
const LIVES := 3
const VILLAGER_EVERY := 3

@export var base_show := 1.4
@export var show_per_catch := 0.04
@export var min_show := 0.55
@export var base_interval := 1.0
@export var interval_per_catch := 0.025
@export var min_interval := 0.4
@export var restart_seconds := 1.0

var _figures: Array[Dictionary] = []
var _spawned := 0
var _next := 0.5
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _marks: Array[Dictionary] = []


func _init() -> void:
	instruction = "Touchez les voleurs encapuchonnés, pas les villageois à lanterne."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func window_rect(i: int) -> Rect2:
	var cell := Vector2(size.x / COLS, (size.y - 60) / ROWS)
	var col := i % COLS
	var row := i / COLS
	return Rect2(
		Vector2(col * cell.x + cell.x * 0.22, 60 + row * cell.y + 8), cell * Vector2(0.56, 0.82)
	)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	for figure in _figures:
		if not window_rect(figure.window).grow(10).has_point(event.position):
			continue
		_figures.erase(figure)
		if figure.thief:
			_score += 1
			_marks.append({"at": event.position, "life": 0.4, "good": true})
			Sfx.play(&"task_hit")
			record(_score)
		else:
			_lose(event.position)
		return


func _process(delta: float) -> void:
	for mark in _marks:
		mark.life -= delta
	_marks = _marks.filter(func(m: Dictionary) -> bool: return m.life > 0.0)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_next -= delta
	if _next <= 0.0:
		_spawn()
	var left: Array[Dictionary] = []
	for figure in _figures:
		figure.time -= delta
		if figure.time <= 0.0:
			left.append(figure)
	for figure in left:
		_figures.erase(figure)
		if figure.thief:
			_lose(window_rect(figure.window).get_center())
	queue_redraw()


func _lose(at: Vector2) -> void:
	_lives -= 1
	_marks.append({"at": at, "life": 0.5, "good": false})
	Sfx.play(&"task_miss")
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		_figures.clear()
		report()


func _spawn() -> void:
	var window := (_spawned * 4 + 1) % (COLS * ROWS)
	if _figures.any(func(f: Dictionary) -> bool: return f.window == window):
		window = (window + 1) % (COLS * ROWS)
	var show := maxf(min_show, base_show - show_per_catch * _score)
	var thief := _spawned % VILLAGER_EVERY != VILLAGER_EVERY - 1
	_figures.append({"window": window, "time": show, "full": show, "thief": thief})
	_spawned += 1
	_next = maxf(min_interval, base_interval - interval_per_catch * _score)


func _reset() -> void:
	_score = 0
	_lives = LIVES
	_spawned = 0
	_next = 0.5
	_figures.clear()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLASTER, Color(0.42, 0.37, 0.32)
	)
	for i in COLS * ROWS:
		var rect := window_rect(i)
		MinigameArt.tile(self, rect.grow(8), MinigameArt.DARK_PLANKS, Color(0.5, 0.4, 0.3))
		draw_rect(rect, Color(0.04, 0.03, 0.03))
	for figure in _figures:
		_draw_figure(figure)
	for mark in _marks:
		var color := (
			Color(0.5, 1.0, 0.5, mark.life * 2.0)
			if mark.good
			else Color(1.0, 0.3, 0.2, mark.life * 2.0)
		)
		draw_arc(mark.at, 30 + (0.5 - mark.life) * 40, 0, TAU, 24, color, 4.0)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.5), size.x, "Ils ont filé ! On recommence", 26
		)


func _draw_figure(figure: Dictionary) -> void:
	var rect := window_rect(figure.window)
	var rise := (
		clampf((figure.full - figure.time) * 6.0, 0.0, 1.0) * clampf(figure.time * 6.0, 0.0, 1.0)
	)
	var base := Vector2(rect.get_center().x, rect.end.y)
	var head := base + Vector2(0, -rect.size.y * 0.62 * rise)
	if figure.thief:
		draw_colored_polygon(
			PackedVector2Array(
				[head + Vector2(-34, 70), head + Vector2(0, -34), head + Vector2(34, 70)]
			),
			Color(0.45, 0.08, 0.06)
		)
		draw_circle(head + Vector2(0, 6), 16, Color(0.05, 0.03, 0.03))
		draw_circle(head + Vector2(-6, 4), 3, Color(1.0, 0.9, 0.5))
		draw_circle(head + Vector2(6, 4), 3, Color(1.0, 0.9, 0.5))
	else:
		MinigameArt.glow(self, head + Vector2(28, 30), 60, Color(MinigameArt.CANDLE, 0.8))
		draw_rect(Rect2(head + Vector2(-26, 20), Vector2(52, 60)), Color(0.35, 0.4, 0.3))
		draw_circle(head, 18, Color(0.85, 0.68, 0.55))
		draw_rect(Rect2(head + Vector2(22, 22), Vector2(14, 18)), Color(1.0, 0.85, 0.45))


func dump_state() -> Dictionary:
	var shown: Array = []
	for figure in _figures:
		shown.append([figure.window, figure.thief])
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"figures": shown,
	}
