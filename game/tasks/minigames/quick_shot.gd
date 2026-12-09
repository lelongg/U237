extends ScoreMinigame

enum Phase { WAIT, RAT, CAT }

const WAITS := [1.6, 2.4, 1.1, 2.9, 1.9, 1.3, 2.6, 1.5, 2.1, 3.2, 1.2, 2.0]
const BUSHES := [0.2, 0.5, 0.8]
const CAT_ROUNDS := [3, 6, 8, 11, 13, 15, 17, 19]

@export var base_window := 0.9
@export var window_shrink := 0.93
@export var min_window := 0.33
@export var cat_seconds := 1.0
@export var restart_seconds := 1.3
@export var double_round := 8
@export var second_delay := 0.3

var _phase := Phase.WAIT
var _wait := 0.0
var _shown := 0.0
var _window := 1.0
var _bush := 0
var _round := 0
var _cats := 0
var _score := 0
var _runs := 0
var _over := 0.0
var _flash := 0.0
var _reaction := -1
var _verdict := ""
var _shot_at := Vector2(-100, -100)
var _second := false
var _extra := 0


func _init() -> void:
	instruction = "Guettez la haie : touchez dès que le rat jaillit. Pas avant, et jamais le chat !"
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	_shot_at = event.position
	Sfx.play(&"shot")
	match _phase:
		Phase.RAT:
			_reaction = roundi(_shown * 1000.0)
			_score += 1
			_flash = 0.35
			Sfx.play(&"task_hit")
			record(_score)
			if _second:
				_second = false
				_phase = Phase.WAIT
				_wait = second_delay
				_extra += 1
			else:
				_next_round()
		Phase.CAT:
			_fail("Pas le chat !")
		_:
			_fail("Trop tôt !")


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	match _phase:
		Phase.WAIT:
			_wait -= delta
			if _wait <= 0.0:
				_pop()
		Phase.RAT:
			_shown += delta
			if _shown >= _window:
				_fail("Il s'est sauvé !")
		Phase.CAT:
			_shown += delta
			if _shown >= cat_seconds:
				_cats += 1
				_phase = Phase.WAIT
				_wait = WAITS[(_round + _cats) % WAITS.size()] * 0.6
	queue_redraw()


func _pop() -> void:
	_shown = 0.0
	_bush = (_round * 2 + _cats + _extra) % BUSHES.size()
	var cat := _round in CAT_ROUNDS and _cats < CAT_ROUNDS.find(_round) + 1
	_phase = Phase.CAT if cat else Phase.RAT


func _next_round() -> void:
	_round += 1
	_phase = Phase.WAIT
	_wait = WAITS[_round % WAITS.size()]
	_window = maxf(min_window, base_window * pow(window_shrink, _round))
	_second = _round >= double_round and _round % 2 == 0
	if _round == double_round:
		announce("Attention, ils sortent parfois à deux !")


func _fail(text: String) -> void:
	_verdict = text
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func jump(level: int) -> void:
	_round = level - 1
	_cats = CAT_ROUNDS.filter(func(r: int) -> bool: return r < level).size()
	_next_round()


func _reset() -> void:
	_round = -1
	_cats = 0
	_extra = 0
	_score = 0
	_next_round()


func bush_at(index: int) -> Vector2:
	return Vector2(size.x * BUSHES[index], size.y * 0.78)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.2, 0.22, 0.3))
	MinigameArt.tile(
		self,
		Rect2(0, size.y * 0.15, size.x, size.y * 0.55),
		MinigameArt.WALL,
		Color(0.5, 0.5, 0.55, 0.75)
	)
	MinigameArt.backdrop(
		self,
		Rect2(0, size.y * 0.7, size.x, size.y * 0.3),
		MinigameArt.COBBLES,
		Color(0.45, 0.42, 0.38)
	)
	MinigameArt.glow(
		self, Vector2(size.x * 0.5, size.y * 0.3), 300, Color(MinigameArt.CANDLE, 0.25)
	)
	var critter := _phase != Phase.WAIT and _over <= 0.0
	if critter or (_over > 0.0 and _phase != Phase.WAIT):
		var rise := clampf(_shown / 0.12, 0.0, 1.0)
		var at := bush_at(_bush) - Vector2(0, 50 + 46 * rise)
		if _phase == Phase.RAT:
			_draw_rat(at)
		else:
			_draw_cat(at)
	for i in BUSHES.size():
		_draw_bush(bush_at(i))
	if _flash > 0.0:
		draw_circle(_shot_at, 30 * (1.0 + (0.35 - _flash) * 4.0), Color(1, 0.9, 0.5, _flash * 2.0))
	MinigameArt.vignette(self, size)
	draw_news()
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _reaction >= 0 and _over <= 0.0:
		MinigameArt.caption(self, Vector2(0, 92), size.x, "%d ms" % _reaction, 24)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, 120), size.x, _verdict, 30)


func _draw_bush(at: Vector2) -> void:
	var leaf := Color(0.2, 0.32, 0.16)
	for k in 5:
		var off := Vector2((k - 2) * 34.0, -absf(k - 2.0) * -8.0 - 28.0)
		draw_circle(at + off, 42, leaf.darkened(0.25))
		draw_circle(at + off + Vector2(-4, -4), 36, leaf.lightened(0.05 * (k % 2)))


func _draw_rat(at: Vector2) -> void:
	var fur := Color(0.55, 0.5, 0.45)
	draw_circle(at + Vector2(0, 18), 34, fur.darkened(0.2))
	draw_circle(at, 26, fur)
	draw_circle(at + Vector2(-18, -22), 11, fur.lightened(0.2))
	draw_circle(at + Vector2(18, -22), 11, fur.lightened(0.2))
	draw_circle(at + Vector2(-18, -22), 6, Color(0.85, 0.55, 0.55))
	draw_circle(at + Vector2(18, -22), 6, Color(0.85, 0.55, 0.55))
	draw_circle(at + Vector2(-9, -4), 5, Color(1.0, 0.15, 0.1))
	draw_circle(at + Vector2(9, -4), 5, Color(1.0, 0.15, 0.1))
	draw_circle(at + Vector2(0, 12), 5, Color(0.9, 0.5, 0.5))
	draw_arc(at, 27, 0, TAU, 24, Color(0.08, 0.06, 0.05), 3.0)


func _draw_cat(at: Vector2) -> void:
	var fur := Color(0.07, 0.06, 0.07)
	draw_circle(at + Vector2(0, 18), 36, fur)
	draw_circle(at, 28, fur)
	draw_colored_polygon(
		PackedVector2Array([at + Vector2(-26, -8), at + Vector2(-20, -42), at + Vector2(-4, -24)]),
		fur
	)
	draw_colored_polygon(
		PackedVector2Array([at + Vector2(26, -8), at + Vector2(20, -42), at + Vector2(4, -24)]), fur
	)
	draw_circle(at + Vector2(-10, -2), 6, Color(1.0, 0.85, 0.2))
	draw_circle(at + Vector2(10, -2), 6, Color(1.0, 0.85, 0.2))
	draw_line(at + Vector2(-10, -7), at + Vector2(-10, 3), fur, 2.0)
	draw_line(at + Vector2(10, -7), at + Vector2(10, 3), fur, 2.0)
	draw_arc(at, 29, 0, TAU, 24, Color(0.6, 0.55, 0.5), 2.0)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"phase": Phase.keys()[_phase],
		"wait": snappedf(_wait, 0.01),
		"window": snappedf(_window, 0.01),
		"reaction": _reaction,
		"cats": _cats,
		"verdict": _verdict if _over > 0.0 else "",
		"size": size,
		"origin": get_global_rect().position,
	}
