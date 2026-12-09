extends ScoreMinigame

const LANES := 3
const PATTERN := [1, 0, 2, 2, 1, 0, 1, 2, 0, 0, 2, 1]
const DOUBLE_EVERY := 5
const CART_Y := 0.82
const HIT_GAP := 58.0

@export var base_speed := 240.0
@export var speed_per_rock := 9.0
@export var base_interval := 0.9
@export var interval_per_rock := 0.015
@export var min_interval := 0.42
@export var restart_seconds := 1.0

var _lane := 1
var _cart_x := -1.0
var _rocks: Array[Dictionary] = []
var _spawned := 0
var _next := 0.6
var _score := 0
var _runs := 0
var _over := 0.0
var _scroll := 0.0


func _init() -> void:
	instruction = "Touchez à gauche ou à droite pour changer de voie et éviter les éboulis."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func lane_x(lane: int) -> float:
	return size.x * (lane + 0.5) / LANES


func _gui_input(event: InputEvent) -> void:
	var at := tap_at(event)
	if at == Vector2.INF or _over > 0.0 or medal() >= 3:
		return
	_lane = clampi(_lane + (-1 if at.x < size.x / 2 else 1), 0, LANES - 1)
	Sfx.play(&"task_hit")


func _process(delta: float) -> void:
	if _cart_x < 0.0 and size.x > 0.0:
		_cart_x = lane_x(_lane)
	_cart_x = move_toward(_cart_x, lane_x(_lane), delta * 1400.0)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var speed := base_speed + speed_per_rock * _score
	_scroll += speed * delta
	_next -= delta
	if _next <= 0.0:
		var lane: int = PATTERN[_spawned % PATTERN.size()]
		_rocks.append({"lane": lane, "y": -30.0, "passed": false})
		if _spawned % DOUBLE_EVERY == DOUBLE_EVERY - 1:
			_rocks.append({"lane": (lane + 1) % LANES, "y": -30.0, "passed": false})
		_spawned += 1
		_next = maxf(min_interval, base_interval - interval_per_rock * _score)
	var cart_y := size.y * CART_Y
	for rock in _rocks:
		rock.y += speed * delta
		var beside := absf(lane_x(rock.lane) - _cart_x) >= HIT_GAP
		if absf(rock.y - cart_y) < 34.0 and not beside:
			_runs += 1
			_over = restart_seconds
			Sfx.play(&"task_miss")
			report()
			break
		if not rock.passed and rock.y > cart_y + 34.0:
			rock.passed = true
			_score += 1
			record(_score)
	_rocks = _rocks.filter(func(r: Dictionary) -> bool: return r.y < size.y + 40.0)
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.ROCK, Color(0.3, 0.27, 0.25))
	for lane in LANES:
		var x := lane_x(lane)
		for k in 10:
			var y := fposmod(_scroll + k * 40.0, 400.0) - 40.0
			draw_rect(Rect2(x - 40, y, 80, 8), Color(0.3, 0.2, 0.12))
		draw_line(Vector2(x - 30, 0), Vector2(x - 30, size.y), Color(0.78, 0.74, 0.68), 4.0)
		draw_line(Vector2(x + 30, 0), Vector2(x + 30, size.y), Color(0.78, 0.74, 0.68), 4.0)
	for rock in _rocks:
		var at := Vector2(lane_x(rock.lane), rock.y)
		draw_circle(at, 33, Color(0.08, 0.06, 0.05))
		draw_circle(at, 30, Color(0.58, 0.54, 0.5))
		draw_circle(at + Vector2(-8, -8), 14, Color(0.78, 0.75, 0.7))
	var cart := Vector2(_cart_x, size.y * CART_Y)
	MinigameArt.glow(self, cart + Vector2(0, -50), 150, Color(MinigameArt.CANDLE, 0.6))
	draw_rect(Rect2(cart + Vector2(-36, -24), Vector2(72, 48)), Color(0.72, 0.48, 0.28))
	draw_rect(Rect2(cart + Vector2(-36, -24), Vector2(72, 48)), Color(0.25, 0.25, 0.27), false, 5.0)
	draw_circle(cart + Vector2(0, -34), 10, Color(1.0, 0.85, 0.5))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.45), size.x, "Badaboum ! On recommence", 26)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"lane": _lane,
		"spawned": _spawned,
	}


func _reset() -> void:
	_lane = 1
	_rocks.clear()
	_spawned = 0
	_next = 0.6
	_score = 0
