extends ScoreMinigame

const SEED := 7349
const PICKS := 3
const FULL_TURN := PI / 2
const FALLOFF := deg_to_rad(70.0)
const TIERS := [
	["Novice", 0, 18.0],
	["Apprenti", 3, 12.0],
	["Adepte", 6, 9.0],
	["Expert", 9, 7.0],
	["Maître", 12, 5.0],
]
const PIN_FROM := 6
const TIMER_FROM := 9

@export var turn_speed := 4.0
@export var strain_seconds := 0.45
@export var base_damage := 0.15
@export var miss_damage := 0.6
@export var lock_seconds := 12.0
@export var restart_seconds := 1.2

var _pick := -PI / 2
var _aiming := false
var _lock := 0.0
var _limit := 0.0
var _turning := false
var _strain := 0.0
var _sweets: Array[float] = []
var _stage := 0
var _health := 1.0
var _picks := PICKS
var _clock := 0.0
var _score := 0
var _runs := 0
var _attempts := 0
var _broken := 0
var _over := 0.0
var _flash := 0.0
var _snap := 0.0


func _init() -> void:
	instruction = "Glissez pour placer le crochet, lâchez : plus ça tourne, plus c'est près."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if _over > 0.0 or _turning or medal() >= 3:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_aiming = true
			_aim(event.position)
		elif _aiming:
			_aiming = false
			_aim(event.position)
			_try_turn()
	elif event is InputEventMouseMotion and _aiming:
		_aim(event.position)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_snap = maxf(0.0, _snap - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	if _score >= TIMER_FROM and not _turning:
		_clock -= delta
		if _clock <= 0.0:
			_break_pick()
			_clock = lock_seconds
	if _turning:
		_turn(delta)
	elif _lock > 0.0:
		_lock = maxf(0.0, _lock - turn_speed * 1.5 * delta)
	queue_redraw()


func _aim(at: Vector2) -> void:
	var offset := at - _center()
	_pick = clampf(offset.angle(), -PI, 0.0) if offset.y < 0.0 else (-PI if offset.x < 0 else 0.0)


func _try_turn() -> void:
	_attempts += 1
	var miss := maxf(0.0, absf(_pick - _sweets[_stage]) - _sweet_width())
	_limit = _stage_start() + _stage_span() * clampf(1.0 - miss / FALLOFF, 0.0, 1.0)
	_turning = true
	_strain = 0.0


func _turn(delta: float) -> void:
	_lock = minf(_limit, _lock + turn_speed * delta)
	if _lock < _limit:
		return
	if is_equal_approx(_limit, _stage_start() + _stage_span()):
		_turning = false
		if _stage + 1 < _sweets.size():
			_stage += 1
			_flash = 0.2
			Sfx.play(&"task_hit")
		else:
			_open()
		return
	_strain += delta
	if _strain < strain_seconds:
		return
	_turning = false
	var miss := clampf(absf(_pick - _sweets[_stage]) / FALLOFF, 0.0, 1.0)
	_health -= base_damage + miss_damage * miss
	Sfx.play(&"task_miss")
	if _health <= 0.0:
		_break_pick()


func _break_pick() -> void:
	_broken += 1
	_picks -= 1
	_health = 1.0
	_snap = 0.6
	if _picks <= 0:
		_runs += 1
		_over = restart_seconds
		report()


func _open() -> void:
	_score += 1
	_flash = 0.4
	Sfx.play(&"task_hit")
	record(_score)
	_new_lock()


func _new_lock() -> void:
	_lock = 0.0
	_stage = 0
	_clock = lock_seconds
	_sweets.clear()
	var pins := 2 if _score >= PIN_FROM else 1
	for k in pins:
		_sweets.append(-PI + (0.1 + roll() * 0.8) * PI)


func _tier() -> Array:
	var tier: Array = TIERS[0]
	for t: Array in TIERS:
		if _score >= int(t[1]):
			tier = t
	return tier


func _sweet_width() -> float:
	return deg_to_rad(float(_tier()[2]))


func _stage_span() -> float:
	return FULL_TURN / _sweets.size()


func _stage_start() -> float:
	return _stage_span() * _stage


func _center() -> Vector2:
	return size * Vector2(0.5, 0.62)


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.4, 0.3, 0.24)
	)
	var center := _center()
	var radius := 96.0
	MinigameArt.glow(self, center, 230, Color(MinigameArt.CANDLE, 0.35))
	draw_circle(center, radius + 30, Color(0.3, 0.27, 0.24))
	draw_circle(center, radius + 22, Color(0.62, 0.55, 0.42))
	draw_circle(center, radius, Color(0.2, 0.17, 0.15))
	var shake := (
		Vector2(sin(_strain * 90.0), 0) * 3.0 if _turning and _strain > 0.0 else Vector2.ZERO
	)
	var keyhole := Transform2D(_lock, center + shake)
	draw_set_transform_matrix(keyhole)
	draw_circle(Vector2(0, -14), 15, Color(0.05, 0.04, 0.03))
	draw_colored_polygon(
		PackedVector2Array([Vector2(-9, -8), Vector2(9, -8), Vector2(14, 34), Vector2(-14, 34)]),
		Color(0.05, 0.04, 0.03)
	)
	draw_line(Vector2(0, 0), Vector2(0, 40), Color(0.75, 0.7, 0.6), 5.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	for k in _sweets.size():
		var done := k < _stage
		draw_circle(
			center + Vector2(-34 + 22 * k, radius + 44),
			7,
			Color(1.0, 0.8, 0.3) if done else Color(0.3, 0.28, 0.25)
		)
	var tip := center + Vector2.from_angle(_pick) * 22.0
	var handle := center + Vector2.from_angle(_pick) * (radius + 56)
	var pick_color := Color(0.88, 0.88, 0.94) if _snap <= 0.0 else Color(0.9, 0.3, 0.2)
	draw_line(handle, tip, Color(0.05, 0.04, 0.04), 9.0)
	draw_line(handle, tip, pick_color, 5.0)
	draw_line(tip, tip + Vector2.from_angle(_pick + PI / 2) * 10, pick_color, 4.0)
	if _flash > 0.0:
		draw_arc(center, radius + 40, 0, TAU, 48, Color(1, 0.9, 0.5, _flash * 3.0), 4.0)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 96), 200, "Serrure %s" % _tier()[0], 18)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in PICKS:
		var alive := k < _picks
		var at := Vector2(24 + k * 22, 44)
		draw_line(
			at,
			at + Vector2(0, 26),
			Color(0.85, 0.85, 0.9) if alive else Color(0.3, 0.3, 0.3, 0.7),
			4.0
		)
	draw_rect(Rect2(16, 78, 70, 6), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(16, 78, 70 * maxf(_health, 0.0), 6), Color(0.9, 0.75, 0.4))
	if _score >= TIMER_FROM:
		var left := clampf(_clock / lock_seconds, 0.0, 1.0)
		draw_rect(Rect2(size.x * 0.3, size.y - 18, size.x * 0.4, 8), Color(0, 0, 0, 0.5))
		draw_rect(Rect2(size.x * 0.3, size.y - 18, size.x * 0.4 * left, 8), Color(0.95, 0.45, 0.25))
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _snap > 0.0 and _over <= 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.3), size.x, "Crac ! Crochet cassé", 24)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.3), size.x, "Plus de crochets ! On recommence", 24
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"picks": _picks,
		"health": snappedf(_health, 0.01),
		"attempts": _attempts,
		"broken": _broken,
		"stage": _stage,
		"pins": _sweets.size(),
		"lock": snappedf(_lock, 0.01),
		"tier": _tier()[0],
	}


func _reset() -> void:
	seed_rolls(SEED + _runs * 89)
	_score = 0
	_picks = PICKS
	_health = 1.0
	_turning = false
	_aiming = false
	_new_lock()
