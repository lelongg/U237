extends ScoreMinigame

const LIVES := 3
const TOSSES := [[0.3, 0.9], [0.7, -0.8], [0.5, 0.3], [0.2, 1.1], [0.8, -1.0], [0.45, -0.4]]
const LOG_RADIUS := 34.0

@export var gravity := 700.0
@export var base_rise := 640.0
@export var interval := 1.1
@export var interval_per_chop := 0.025
@export var min_interval := 0.45
@export var restart_seconds := 1.0

var _logs: Array[Dictionary] = []
var _halves: Array[Dictionary] = []
var _trail: Array[Vector2] = []
var _swiping := false
var _spawned := 0
var _next := 0.4
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Tranchez d'un glissé les bûches lancées en l'air avant qu'elles retombent."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_swiping = event.pressed
		_trail.clear()
		if event.pressed:
			_trail.append(event.position)
	elif event is InputEventMouseMotion and _swiping:
		var from: Vector2 = _trail[-1] if _trail else event.position
		_trail.append(event.position)
		if _trail.size() > 8:
			_trail.pop_front()
		_cut(from, event.position)


func _cut(from: Vector2, to: Vector2) -> void:
	if _over > 0.0 or medal() >= 3 or from.distance_to(to) < 4.0:
		return
	for piece in _logs.duplicate():
		var nearest := Geometry2D.get_closest_point_to_segment(piece.at, from, to)
		if nearest.distance_to(piece.at) > LOG_RADIUS:
			continue
		_logs.erase(piece)
		for side: float in [-1.0, 1.0]:
			_halves.append({"at": piece.at, "v": Vector2(side * 160.0, -120.0), "spin": side})
		_score += 1
		Sfx.play(&"task_hit")
		record(_score)


func _process(delta: float) -> void:
	for h in _halves:
		h.v.y += gravity * delta
		h.at += h.v * delta
	_halves = _halves.filter(func(h: Dictionary) -> bool: return h.at.y < size.y + 60.0)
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
		var toss: Array = TOSSES[_spawned % TOSSES.size()]
		var rise := base_rise * sqrt(size.y / 338.0)
		_logs.append(
			{
				"at": Vector2(toss[0] * size.x, size.y + 30.0),
				"v": Vector2(toss[1] * 120.0, -rise),
				"turn": 0.0
			}
		)
		_spawned += 1
		_next = maxf(min_interval, interval - interval_per_chop * _score)
	var dropped: Array[Dictionary] = []
	for piece in _logs:
		piece.v.y += gravity * delta
		piece.at += piece.v * delta
		piece.turn += delta * 3.0
		if piece.v.y > 0.0 and piece.at.y > size.y + 40.0:
			dropped.append(piece)
	for piece in dropped:
		_logs.erase(piece)
		_lives -= 1
		Sfx.play(&"task_miss")
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		_logs.clear()
		report()
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.32, 0.33, 0.36))
	for piece in _logs:
		_draw_log(piece.at, piece.turn, 1.0)
	for h in _halves:
		_draw_log(h.at + Vector2(h.spin * 10.0, 0), h.spin * 0.8, 0.5)
	if _trail.size() > 1:
		draw_polyline(PackedVector2Array(_trail), Color(1, 0.95, 0.8, 0.8), 5.0, true)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.45), size.x, "Trop de bûches perdues ! On recommence", 24
		)


func _draw_log(at: Vector2, turn: float, width: float) -> void:
	draw_set_transform(at, turn)
	var rect := Rect2(-LOG_RADIUS, -16 * width - 4, LOG_RADIUS * 2, 32 * width + 8)
	MinigameArt.tile(self, rect, MinigameArt.BARK, Color(1.0, 0.82, 0.6))
	draw_rect(rect, Color(0.15, 0.09, 0.04), false, 3.0)
	draw_circle(Vector2(LOG_RADIUS, 0), 16 * width + 4, Color(0.85, 0.7, 0.45))
	draw_set_transform(Vector2.ZERO)


func dump_state() -> Dictionary:
	var logs: Array = []
	for piece in _logs:
		logs.append(get_global_rect().position + piece.at)
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"logs": logs,
	}


func _reset() -> void:
	_score = 0
	_lives = LIVES
	_spawned = 0
	_next = 0.4
	_logs.clear()
