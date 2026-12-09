extends ScoreMinigame

const LANES := 3
const PATTERN := [0, 1, 2, 1, 0, 2, 2, 0, 1, 0, 2, 1]
const LIVES := 3
const HIT_WINDOW := 42.0
const TONES := [Color(0.9, 0.6, 0.3), Color(0.85, 0.8, 0.4), Color(0.6, 0.75, 0.9)]

@export var base_fall := 200.0
@export var fall_per_hit := 6.0
@export var base_interval := 0.75
@export var interval_per_hit := 0.012
@export var min_interval := 0.3
@export var restart_seconds := 1.0

var _notes: Array[Dictionary] = []
var _spawned := 0
var _next := 0.2
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _hits: Array[Dictionary] = []


func _init() -> void:
	instruction = "Touchez la bonne colonne quand la cloche arrive sur la poutre."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func hit_y() -> float:
	return size.y - 50.0


func lane_x(lane: int) -> float:
	return size.x * (lane + 0.5) / LANES


func _gui_input(event: InputEvent) -> void:
	var at := tap_at(event)
	if at == Vector2.INF or _over > 0.0 or medal() >= 3:
		return
	var lane := clampi(floori(at.x / size.x * LANES), 0, LANES - 1)
	var target := {}
	for note in _notes:
		if note.lane == lane and absf(note.y - hit_y()) <= HIT_WINDOW:
			if target.is_empty() or note.y > target.y:
				target = note
	if not target.is_empty():
		_notes.erase(target)
		_score += 1
		_hits.append({"lane": lane, "life": 0.3, "good": true})
		Sfx.play(&"bell")
		record(_score)
		return
	_hits.append({"lane": lane, "life": 0.3, "good": false})
	_lose()


func _process(delta: float) -> void:
	for h in _hits:
		h.life -= delta
	_hits = _hits.filter(func(h: Dictionary) -> bool: return h.life > 0.0)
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
		_notes.append({"lane": PATTERN[_spawned % PATTERN.size()], "y": -20.0})
		_spawned += 1
		_next = maxf(min_interval, base_interval - interval_per_hit * _score)
	var speed := base_fall + fall_per_hit * _score
	var missed: Array[Dictionary] = []
	for note in _notes:
		note.y += speed * delta
		if note.y > hit_y() + HIT_WINDOW:
			missed.append(note)
	for note in missed:
		_notes.erase(note)
		_lose()
	queue_redraw()


func _lose() -> void:
	if _over > 0.0:
		return
	_lives -= 1
	Sfx.play(&"task_miss")
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		_notes.clear()
		report()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.36, 0.3, 0.26)
	)
	for lane in LANES:
		var x := lane_x(lane)
		draw_line(Vector2(x, 0), Vector2(x, size.y), Color(0, 0, 0, 0.35), 40.0)
		draw_circle(Vector2(x, hit_y()), 30, Color(0.1, 0.07, 0.05))
		draw_arc(Vector2(x, hit_y()), 30, 0, TAU, 24, Color(TONES[lane], 0.8), 3.0)
	draw_rect(Rect2(0, hit_y() - 3, size.x, 6), Color(0.45, 0.3, 0.18))
	for note in _notes:
		var at := Vector2(lane_x(note.lane), note.y)
		var tone: Color = TONES[note.lane]
		draw_colored_polygon(
			PackedVector2Array(
				[
					at + Vector2(-12, -18),
					at + Vector2(12, -18),
					at + Vector2(22, 12),
					at + Vector2(-22, 12)
				]
			),
			tone
		)
		draw_circle(at + Vector2(0, 14), 5, tone.darkened(0.5))
	for h in _hits:
		var color := (
			Color(1, 0.9, 0.5, h.life * 3.0) if h.good else Color(1, 0.3, 0.2, h.life * 3.0)
		)
		MinigameArt.glow(self, Vector2(lane_x(h.lane), hit_y()), 90, color)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.45), size.x, "Fausse note ! On recommence", 26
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
	_next = 0.2
	_notes.clear()
