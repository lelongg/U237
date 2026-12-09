extends ScoreMinigame

const BOARDS := [Vector2i(4, 2), Vector2i(5, 2), Vector2i(6, 2), Vector2i(4, 3), Vector2i(6, 3)]
const POTIONS := [
	Color(0.85, 0.15, 0.15),
	Color(0.2, 0.75, 0.25),
	Color(0.2, 0.45, 0.95),
	Color(0.95, 0.8, 0.15),
	Color(0.7, 0.3, 0.9),
	Color(0.95, 0.5, 0.1),
	Color(0.2, 0.85, 0.85),
	Color(0.95, 0.45, 0.7),
	Color(0.92, 0.92, 0.88),
]
const TOP := 84.0
const BOTTOM := 30.0
const SEED := 97

@export var peek_seconds := 1.4
@export var peek_shrink := 0.85
@export var seconds_per_pair := 3.4
@export var pair_shrink := 0.9
@export var min_seconds_per_pair := 1.8
@export var mismatch_seconds := 0.55
@export var restart_seconds := 1.2
@export var twins_board := 2
@export var no_peek_board := 3

var _board := 0
var _cards: Array[int] = []
var _open: Array[bool] = []
var _found: Array[bool] = []
var _picked: Array[int] = []
var _peek := 0.0
var _hide := 0.0
var _clock := 0.0
var _limit := 1.0
var _score := 0
var _runs := 0
var _over := 0.0
var _flash := 0.0


func _init() -> void:
	instruction = "Débouchez deux fioles : si elles sont pareilles, elles restent ouvertes."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if _peek > 0.0 or _hide > 0.0:
		return
	var index := card_at(event.position)
	if index < 0 or _open[index]:
		return
	_open[index] = true
	_picked.append(index)
	Sfx.play(&"task_hit")
	if _picked.size() < 2:
		return
	var a: int = _picked[0]
	var b: int = _picked[1]
	if _cards[a] == _cards[b]:
		_found[a] = true
		_found[b] = true
		_picked.clear()
		_score += 1
		_flash = 0.3
		Sfx.play(&"ignite")
		record(_score)
		if _found.all(func(f: bool) -> bool: return f):
			_board += 1
			_deal()
		return
	_hide = mismatch_seconds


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
	if _peek > 0.0:
		_peek -= delta
		if _peek <= 0.0:
			for i in _open.size():
				_open[i] = false
	elif _hide > 0.0:
		_hide -= delta
		if _hide <= 0.0:
			for i in _picked:
				_open[i] = false
			_picked.clear()
	if _peek <= 0.0:
		_clock += delta
		if _clock >= _limit:
			_fail()
	queue_redraw()


func potion_color(kind: int) -> Color:
	if _board >= twins_board and kind % 2 == 1:
		return POTIONS[(kind - 1) % POTIONS.size()].darkened(0.1)
	return POTIONS[kind % POTIONS.size()]


func grid() -> Vector2i:
	return BOARDS[mini(_board, BOARDS.size() - 1)]


func cell() -> Vector2:
	var g := grid()
	var side := minf((size.x - 40.0) / g.x, (size.y - TOP - BOTTOM) / g.y)
	return Vector2(side, side)


func card_center(index: int) -> Vector2:
	var g := grid()
	var c := cell()
	var origin := Vector2((size.x - c.x * g.x) / 2.0, TOP)
	return origin + Vector2(index % g.x + 0.5, floori(index / float(g.x)) + 0.5) * c


func card_at(at: Vector2) -> int:
	var half := cell() * 0.45
	for i in _cards.size():
		if Rect2(card_center(i) - half, half * 2.0).has_point(at):
			return i
	return -1


func _deal() -> void:
	var g := grid()
	var pairs := g.x * g.y / 2
	seed_rolls(SEED + _board * 31)
	_cards.clear()
	for p in pairs:
		_cards.append(p)
		_cards.append(p)
	for i in range(_cards.size() - 1, 0, -1):
		var j := roll_index(i + 1)
		var swap := _cards[i]
		_cards[i] = _cards[j]
		_cards[j] = swap
	_open.assign(_cards.map(func(_c: int) -> bool: return true))
	_found.assign(_cards.map(func(_c: int) -> bool: return false))
	_picked.clear()
	_hide = 0.0
	_peek = peek_seconds * pow(peek_shrink, mini(_board, BOARDS.size() - 1))
	if _board >= no_peek_board:
		_peek = 0.0
		for i in _open.size():
			_open[i] = false
	if _board == twins_board:
		announce("Des fioles de même couleur : regardez le signe !")
	elif _board == no_peek_board:
		announce("Plus d'aperçu : à vous de chercher !")
	_clock = 0.0
	var per_pair := seconds_per_pair * pow(pair_shrink, _board)
	_limit = pairs * maxf(min_seconds_per_pair, per_pair)


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	for i in _open.size():
		_open[i] = true
	Sfx.play(&"task_miss")
	report()


func jump(level: int) -> void:
	_board = level
	_deal()


func _reset() -> void:
	_board = 0
	_score = 0
	_deal()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.42, 0.32, 0.24)
	)
	MinigameArt.glow(self, size * Vector2(0.5, 0.6), 360, Color(MinigameArt.CANDLE, 0.3))
	var c := cell()
	for i in _cards.size():
		_draw_vial(card_center(i), c.x, i)
	MinigameArt.vignette(self, size)
	draw_news()
	var left := 1.0 - _clock / _limit if _peek <= 0.0 else 1.0
	var bar := Rect2(Vector2(40, size.y - 18), Vector2(size.x - 80, 10))
	draw_rect(bar, Color(0, 0, 0, 0.55))
	var sand := Color(0.95, 0.75, 0.3) if left > 0.3 else Color(0.95, 0.35, 0.2)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(left, 0.0, 1.0), 10)), sand)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _peek > 0.0 and _over <= 0.0:
		MinigameArt.caption(self, Vector2(0, 74), size.x, "Retenez les couleurs !", 22)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y - 26), size.x, "Le sablier est vide !", 26)


func _draw_vial(at: Vector2, side: float, index: int) -> void:
	var s := side / 100.0
	var glass := Color(0.78, 0.85, 0.82, 0.35)
	var body := Rect2(at + Vector2(-26, -14) * s, Vector2(52, 50) * s)
	var neck := Rect2(at + Vector2(-10, -36) * s, Vector2(20, 24) * s)
	var shown := _open[index] or _found[index]
	if shown:
		var potion := potion_color(_cards[index])
		if _found[index]:
			MinigameArt.glow(self, at + Vector2(0, 10) * s, 50 * s, Color(potion, 0.6))
		draw_rect(body, potion)
		draw_rect(Rect2(body.position, Vector2(body.size.x, 8 * s)), potion.lightened(0.35))
		_draw_rune(at + Vector2(0, 11) * s, 11 * s, _cards[index])
	else:
		draw_rect(body, Color(0.2, 0.18, 0.16))
	draw_rect(body, glass)
	draw_rect(neck, glass)
	draw_rect(body, Color(0.08, 0.06, 0.05), false, 3.0 * s)
	draw_rect(neck, Color(0.08, 0.06, 0.05), false, 3.0 * s)
	if not shown:
		draw_rect(Rect2(at + Vector2(-13, -46) * s, Vector2(26, 14) * s), Color(0.55, 0.38, 0.22))
		draw_rect(
			Rect2(at + Vector2(-13, -46) * s, Vector2(26, 14) * s),
			Color(0.08, 0.06, 0.05),
			false,
			2.0 * s
		)
	if _found[index] and _flash > 0.0:
		draw_arc(at, 50 * s, 0, TAU, 32, Color(1, 0.9, 0.5, _flash * 3.0), 4.0)


func _draw_rune(at: Vector2, r: float, kind: int) -> void:
	var ink := Color(0.06, 0.04, 0.03, 0.85)
	match kind % 9:
		0:
			draw_arc(at, r, 0, TAU, 20, ink, 3.0)
		1:
			draw_polyline(
				PackedVector2Array(
					[
						at + Vector2(0, -r),
						at + Vector2(r, r),
						at + Vector2(-r, r),
						at + Vector2(0, -r)
					]
				),
				ink,
				3.0
			)
		2:
			draw_rect(Rect2(at - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6), ink, false, 3.0)
		3:
			draw_line(at + Vector2(-r, 0), at + Vector2(r, 0), ink, 3.0)
			draw_line(at + Vector2(0, -r), at + Vector2(0, r), ink, 3.0)
		4:
			draw_line(at + Vector2(-r, -r), at + Vector2(r, r), ink, 3.0)
			draw_line(at + Vector2(-r, r), at + Vector2(r, -r), ink, 3.0)
		5:
			draw_polyline(
				PackedVector2Array(
					[
						at + Vector2(0, -r),
						at + Vector2(r, 0),
						at + Vector2(0, r),
						at + Vector2(-r, 0),
						at + Vector2(0, -r)
					]
				),
				ink,
				3.0
			)
		6:
			draw_circle(at, r * 0.45, ink)
		7:
			draw_arc(at, r, PI * 0.25, PI * 1.75, 16, ink, 3.0)
		_:
			for k in 3:
				draw_line(
					at + Vector2(-r, (k - 1) * r * 0.7),
					at + Vector2(r, (k - 1) * r * 0.7),
					ink,
					3.0
				)


func dump_state() -> Dictionary:
	var state := {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"board": _board,
		"cards": _cards.duplicate(),
		"found": _found.count(true),
		"peek": _peek > 0.0,
		"clock": snappedf(_clock, 0.01),
		"limit": snappedf(_limit, 0.01),
		"size": size,
		"origin": get_global_rect().position,
	}
	if not _cards.is_empty():
		state["first"] = get_global_rect().position + card_center(0)
	return state
