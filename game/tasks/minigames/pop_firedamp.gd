extends ScoreMinigame

const LIVES := 3
const HIT_RADIUS := 44.0
const LAMP_LINE := 70.0

@export var base_rise := 70.0
@export var rise_per_pop := 4.0
@export var base_interval := 1.1
@export var interval_per_pop := 0.025
@export var min_interval := 0.4
@export var restart_seconds := 1.0

var _bubbles: Array[Dictionary] = []
var _pops: Array[Dictionary] = []
var _spawned := 0
var _next := 0.3
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _time := 0.0
var _flash := 0.0


func _init() -> void:
	instruction = "Crevez les poches de grisou avant qu'elles n'atteignent les lampes."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func bubble_at(bubble: Dictionary) -> Vector2:
	return Vector2(bubble.x + sin(_time * 2.0 + bubble.seed) * 24.0, bubble.y)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	for bubble in _bubbles:
		if bubble_at(bubble).distance_to(event.position) <= HIT_RADIUS:
			_bubbles.erase(bubble)
			_pops.append({"at": event.position, "life": 0.3})
			_score += 1
			Sfx.play(&"task_hit")
			record(_score)
			return


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	for p in _pops:
		p.life -= delta
	_pops = _pops.filter(func(p: Dictionary) -> bool: return p.life > 0.0)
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
		var x := fposmod(_spawned * 0.381 + 0.2, 1.0) * (size.x - 160.0) + 80.0
		_bubbles.append({"x": x, "y": size.y + 30.0, "seed": float(_spawned)})
		_spawned += 1
		_next = maxf(min_interval, base_interval - interval_per_pop * _score)
	var rise := base_rise + rise_per_pop * _score
	var reached: Array[Dictionary] = []
	for bubble in _bubbles:
		bubble.y -= rise * delta
		if bubble.y <= LAMP_LINE:
			reached.append(bubble)
	for bubble in reached:
		_bubbles.erase(bubble)
		_lives -= 1
		_flash = 0.4
		Sfx.play(&"task_miss")
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		_bubbles.clear()
		report()
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.ROCK, Color(0.32, 0.3, 0.27))
	draw_rect(Rect2(0, 0, size.x, LAMP_LINE), Color(0.12, 0.09, 0.07))
	for k in 4:
		var lamp := Vector2(size.x * (k + 0.5) / 4.0, LAMP_LINE - 14)
		MinigameArt.glow(self, lamp, 70, Color(1.0, 0.7, 0.3, 0.7))
		draw_circle(lamp, 9, Color(1.0, 0.85, 0.5))
	for bubble in _bubbles:
		var at := bubble_at(bubble)
		draw_circle(at, 30, Color(0.55, 0.8, 0.45, 0.35))
		draw_arc(at, 30, 0, TAU, 24, Color(0.75, 0.95, 0.6, 0.8), 3.0)
		draw_circle(at + Vector2(-10, -10), 6, Color(1, 1, 1, 0.4))
	for p in _pops:
		draw_arc(p.at, 30 + (0.3 - p.life) * 120, 0, TAU, 24, Color(0.8, 1.0, 0.7, p.life * 3), 3.0)
	if _flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1.0, 0.5, 0.2, _flash * 0.6))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 116), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.5), size.x, "Coup de grisou ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"spawned": _spawned,
	}


func _reset() -> void:
	_score = 0
	_lives = LIVES
	_spawned = 0
	_next = 0.3
	_bubbles.clear()
