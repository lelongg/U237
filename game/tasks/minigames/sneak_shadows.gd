extends ScoreMinigame

const GAPS := [1.0, 0.7, 1.2, 0.8, 0.6, 1.1, 0.75, 0.9]
const RUNNER_X := 130.0
const FOOT := 0.78

@export var base_speed := 260.0
@export var speed_per_jump := 10.0
@export var gravity := 2000.0
@export var jump_speed := 700.0
@export var restart_seconds := 1.0

var _y := 0.0
var _vy := 0.0
var _chimneys: Array[Dictionary] = []
var _spawned := 0
var _next := 0.6
var _score := 0
var _runs := 0
var _over := 0.0
var _scroll := 0.0
var _time := 0.0


func _init() -> void:
	instruction = "Touchez pour sauter par-dessus les cheminées."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if _y >= 0.0:
		_vy = -jump_speed
		Sfx.play(&"task_hit")


func _process(delta: float) -> void:
	_time += delta
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var speed := base_speed + speed_per_jump * _score
	_scroll += speed * delta
	_vy += gravity * delta
	_y = minf(0.0, _y + _vy * delta)
	if _y >= 0.0:
		_vy = 0.0
	_next -= delta
	if _next <= 0.0:
		var tall := _spawned % 3 == 2
		_chimneys.append(
			{"x": size.x + 30.0, "w": 34.0, "h": 70.0 if tall else 46.0, "passed": false}
		)
		_spawned += 1
		_next = GAPS[_spawned % GAPS.size()] * 260.0 / speed + 0.35
	for c in _chimneys:
		c.x -= speed * delta
		if not c.passed and c.x + c.w / 2 < RUNNER_X - 14:
			c.passed = true
			_score += 1
			record(_score)
		elif absf(c.x - RUNNER_X) < c.w / 2 + 12 and -_y < c.h:
			_runs += 1
			_over = restart_seconds
			Sfx.play(&"task_miss")
			report()
			break
	_chimneys = _chimneys.filter(func(c: Dictionary) -> bool: return c.x > -60.0)
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.22, 0.36))
	draw_circle(Vector2(size.x * 0.8, 60), 30, Color(0.85, 0.85, 0.75))
	MinigameArt.glow(self, Vector2(size.x * 0.8, 60), 90, Color(0.7, 0.75, 0.9, 0.3))
	var far := fposmod(-_scroll * 0.3, 160.0)
	for i in 8:
		var x := far + i * 160.0 - 160.0
		draw_rect(Rect2(x, size.y * 0.45, 120, size.y), Color(0.12, 0.12, 0.2))
	var roof := size.y * FOOT
	MinigameArt.tile(
		self,
		Rect2(0, roof, size.x, size.y - roof),
		MinigameArt.DARK_PLANKS,
		Color(0.62, 0.46, 0.38)
	)
	for c in _chimneys:
		var rect := Rect2(c.x - c.w / 2, roof - c.h, c.w, c.h)
		MinigameArt.glow(self, Vector2(c.x, roof - c.h - 20), 70, Color(MinigameArt.CANDLE, 0.45))
		MinigameArt.tile(self, rect, MinigameArt.WALL, Color(0.8, 0.66, 0.56))
		draw_rect(rect, Color(0.1, 0.07, 0.06), false, 3.0)
		draw_rect(Rect2(c.x - 6, roof - c.h - 22, 12, 16), Color(1.0, 0.8, 0.4))
	var feet := Vector2(RUNNER_X, roof + _y)
	var stride := sin(_time * 18.0) * 8.0 if _y >= 0.0 else 4.0
	var cloak := Color(0.05, 0.04, 0.06)
	var rim := Color(0.78, 0.82, 0.95)
	var body := PackedVector2Array(
		[
			feet + Vector2(-16, -10),
			feet + Vector2(0, -58),
			feet + Vector2(18, -12),
			feet + Vector2(-16, -10)
		]
	)
	draw_polyline(body, rim, 5.0, true)
	draw_circle(feet + Vector2(4, -60), 15, rim)
	draw_line(feet + Vector2(-4, -12), feet + Vector2(-8 - stride, 0), rim, 9.0)
	draw_line(feet + Vector2(6, -12), feet + Vector2(8 + stride, 0), rim, 9.0)
	draw_colored_polygon(
		PackedVector2Array(
			[feet + Vector2(-16, -10), feet + Vector2(0, -58), feet + Vector2(18, -12)]
		),
		cloak
	)
	draw_circle(feet + Vector2(4, -60), 12, cloak)
	draw_line(feet + Vector2(-4, -12), feet + Vector2(-8 - stride, 0), cloak, 5.0)
	draw_line(feet + Vector2(6, -12), feet + Vector2(8 + stride, 0), cloak, 5.0)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.4), size.x, "Repéré ! On recommence", 26)


func dump_state() -> Dictionary:
	var next_x := -1.0
	for c in _chimneys:
		if not c.passed:
			next_x = c.x
			break
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"y": snappedf(_y, 0.1),
		"next": snappedf(next_x, 0.1),
	}


func _reset() -> void:
	_y = 0.0
	_vy = 0.0
	_chimneys.clear()
	_spawned = 0
	_next = 0.6
	_score = 0
