extends ScoreMinigame

const LIVES := 3
const HIT_RADIUS := 46.0
const RIM := 120.0

@export var base_speed := 0.9
@export var speed_per_rat := 0.04
@export var base_interval := 1.2
@export var interval_per_rat := 0.03
@export var min_interval := 0.45
@export var lap := 1.0
@export var restart_seconds := 1.0

var _rats: Array[Dictionary] = []
var _spawned := 0
var _next := 0.3
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _hits: Array[Dictionary] = []


func _init() -> void:
	instruction = "Touchez les rats qui courent sur la margelle avant qu'ils plongent dans le seau."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _center() -> Vector2:
	return size * Vector2(0.5, 0.58)


func rat_at(rat: Dictionary) -> Vector2:
	return _center() + Vector2.from_angle(rat.angle) * Vector2(RIM * 1.9, RIM)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	for rat in _rats:
		if rat_at(rat).distance_to(event.position) <= HIT_RADIUS:
			_hits.append({"at": rat_at(rat), "life": 0.3})
			_rats.erase(rat)
			_score += 1
			Sfx.play(&"task_hit")
			record(_score)
			return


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
		var dir := 1.0 if _spawned % 2 == 0 else -1.0
		_rats.append({"angle": _spawned * 2.4, "dir": dir, "run": 0.0})
		_spawned += 1
		_next = maxf(min_interval, base_interval - interval_per_rat * _score)
	var speed := base_speed + speed_per_rat * _score
	var gone: Array[Dictionary] = []
	for rat in _rats:
		rat.angle += rat.dir * speed * TAU * delta / 2.0
		rat.run += speed * delta / 2.0
		if rat.run >= lap:
			gone.append(rat)
	for rat in gone:
		_rats.erase(rat)
		_lives -= 1
		Sfx.play(&"task_miss")
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		_rats.clear()
		report()
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.4, 0.37, 0.34)
	)
	var center := _center()
	draw_set_transform(center, 0.0, Vector2(1.9, 1.0))
	draw_circle(Vector2.ZERO, RIM + 26, Color(0.48, 0.45, 0.42))
	draw_circle(Vector2.ZERO, RIM - 26, Color(0.03, 0.04, 0.06))
	draw_set_transform(Vector2.ZERO)
	MinigameArt.tile(
		self,
		Rect2(center - Vector2(28, 30), Vector2(56, 44)),
		MinigameArt.WOOD,
		Color(0.6, 0.45, 0.3)
	)
	for rat in _rats:
		var at := rat_at(rat)
		var ahead := Vector2.from_angle(rat.angle + rat.dir * PI / 2) * Vector2(1.9, 1.0)
		var face := ahead.normalized()
		draw_circle(at, 19, Color(0.1, 0.07, 0.06))
		draw_circle(at + face * 16, 12, Color(0.1, 0.07, 0.06))
		draw_circle(at, 16, Color(0.62, 0.47, 0.36))
		draw_circle(at + face * 16, 9, Color(0.7, 0.54, 0.42))
		draw_line(at - face * 14, at - face * 40, Color(0.9, 0.62, 0.6), 4.0)
		draw_circle(at + face * 20 + face.orthogonal() * 4, 2, Color(1, 0.4, 0.3))
	for h in _hits:
		draw_arc(h.at, 24 + (0.3 - h.life) * 80, 0, TAU, 24, Color(1, 0.9, 0.6, h.life * 3), 3.0)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.3), size.x, "Le seau est infesté ! On recommence", 26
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
	_rats.clear()
