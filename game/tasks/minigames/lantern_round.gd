extends ScoreMinigame

const COLS := 7
const ROWS := 3
const TOP := 84.0
const BOTTOM := 24.0
const RADIUS := 26.0
const SEED := 2301

@export var first_count := 4
@export var max_count := 12
@export var seconds_per_lantern := 1.1
@export var lantern_shrink := 0.93
@export var min_seconds_per_lantern := 0.5
@export var restart_seconds := 1.2
@export var sway_round := 4
@export var decoy_round := 6
@export var sway := 26.0

var _round := 0
var _spots: Array[Vector2] = []
var _lit := 0
var _clock := 0.0
var _limit := 1.0
var _score := 0
var _runs := 0
var _over := 0.0
var _wrong := -1
var _flash := 0.0
var _time := 0.0
var _decoys: Array[Vector2] = []


func _init() -> void:
	instruction = "Allumez les lanternes dans l'ordre, de 1 à la dernière, au plus vite."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _score == 0 and _over <= 0.0:
		_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if decoy_at(event.position):
		_wrong = -2
		_fail()
		return
	var index := lantern_at(event.position)
	if index < 0 or index < _lit:
		return
	if index != _lit:
		_wrong = index
		_fail()
		return
	_lit += 1
	_score += 1
	_flash = 0.2
	Sfx.play(&"ignite")
	record(_score)
	if _lit >= _spots.size():
		Sfx.play(&"task_hit")
		_round += 1
		_deal()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_time += delta
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3 or _spots.is_empty():
		queue_redraw()
		return
	_clock += delta
	if _clock >= _limit:
		_wrong = -1
		_fail()
	queue_redraw()


func lantern_at(at: Vector2) -> int:
	for i in _spots.size():
		if spot(i).distance_to(at) <= RADIUS + 12.0:
			return i
	return -1


func decoy_at(at: Vector2) -> bool:
	for d in _decoys:
		if d.distance_to(at) <= RADIUS + 4.0:
			return true
	return false


func spot(index: int) -> Vector2:
	if _round < sway_round:
		return _spots[index]
	return _spots[index] + Vector2(sin(_time * 1.6 + index * 1.3) * sway, 0)


func _deal() -> void:
	seed_rolls(SEED + _round * 17)
	var count := mini(first_count + _round, max_count)
	var cells: Array[int] = []
	for i in COLS * ROWS:
		cells.append(i)
	for i in range(cells.size() - 1, 0, -1):
		var j := roll_index(i + 1)
		var swap := cells[i]
		cells[i] = cells[j]
		cells[j] = swap
	var cell := Vector2((size.x - 40.0) / COLS, (size.y - TOP - BOTTOM) / ROWS)
	_spots.clear()
	for k in count:
		var c := cells[k]
		var jitter := Vector2(roll() - 0.5, roll() - 0.5) * (cell - Vector2.ONE * RADIUS * 2.6)
		_spots.append(
			(
				Vector2(20.0, TOP)
				+ Vector2(c % COLS + 0.5, floori(c / float(COLS)) + 0.5) * cell
				+ jitter
			)
		)
	_decoys.clear()
	if _round >= decoy_round:
		for k in 2:
			var c := cells[count + k]
			_decoys.append(
				Vector2(20.0, TOP) + Vector2(c % COLS + 0.5, floori(c / float(COLS)) + 0.5) * cell
			)
	_lit = 0
	if _round == sway_round:
		announce("Le vent se lève : les lanternes se balancent !")
	elif _round == decoy_round:
		announce("Ne touchez pas les lanternes brisées !")
	_clock = 0.0
	var per := maxf(min_seconds_per_lantern, seconds_per_lantern * pow(lantern_shrink, _round))
	_limit = count * per + 0.8


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func jump(level: int) -> void:
	_round = level
	_deal()


func _reset() -> void:
	_round = 0
	_score = 0
	_wrong = -1
	_deal()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.32, 0.34, 0.42)
	)
	for i in _spots.size():
		if i < _lit:
			MinigameArt.glow(self, spot(i), 90, Color(MinigameArt.CANDLE, 0.55))
	for i in _spots.size():
		_draw_lantern(spot(i), i)
	for d in _decoys:
		_draw_broken(d)
	MinigameArt.vignette(self, size)
	draw_news()
	var left := 1.0 - _clock / _limit
	var bar := Rect2(Vector2(40, size.y - 16), Vector2(size.x - 80, 10))
	draw_rect(bar, Color(0, 0, 0, 0.55))
	var sand := Color(0.95, 0.75, 0.3) if left > 0.3 else Color(0.95, 0.35, 0.2)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(left, 0.0, 1.0), 10)), sand)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		var text := "La ronde est trop lente !"
		if _wrong >= 0:
			text = "Pas dans l'ordre !"
		elif _wrong == -2:
			text = "Elle est brisée !"
		MinigameArt.caption(self, Vector2(0, size.y - 30), size.x, text, 26)


func _draw_broken(at: Vector2) -> void:
	var iron := Color(0.25, 0.22, 0.2)
	var body := Rect2(at + Vector2(-20, -24), Vector2(40, 48))
	draw_rect(body, Color(0.08, 0.08, 0.1))
	draw_rect(body, iron, false, 3.0)
	draw_rect(Rect2(at + Vector2(-25, -31), Vector2(50, 8)), iron)
	draw_rect(Rect2(at + Vector2(-25, 23), Vector2(50, 8)), iron)
	draw_polyline(
		PackedVector2Array(
			[
				at + Vector2(-16, -18),
				at + Vector2(-2, -4),
				at + Vector2(-10, 6),
				at + Vector2(12, 20)
			]
		),
		Color(0.75, 0.75, 0.8),
		2.0
	)


func _draw_lantern(at: Vector2, index: int) -> void:
	var brass := Color(0.78, 0.6, 0.3)
	var lit := index < _lit
	var glass := Color(1.0, 0.84, 0.45) if lit else Color(0.18, 0.2, 0.24)
	var body := Rect2(at + Vector2(-20, -24), Vector2(40, 48))
	draw_rect(body, glass)
	draw_rect(body, brass.darkened(0.3), false, 3.0)
	draw_rect(Rect2(at + Vector2(-25, -31), Vector2(50, 8)), brass)
	draw_rect(Rect2(at + Vector2(-25, 23), Vector2(50, 8)), brass)
	if _over > 0.0 and index == _lit:
		draw_arc(at, RADIUS + 10, 0, TAU, 32, Color(1, 0.95, 0.6), 4.0)
	if index == _wrong and _over > 0.0:
		draw_arc(at, RADIUS + 10, 0, TAU, 32, Color(0.95, 0.2, 0.15), 4.0)
	var font := get_theme_default_font()
	var ink := Color(0.15, 0.08, 0.02) if lit else MinigameArt.INK
	var label := str(index + 1)
	draw_string_outline(
		font,
		at + Vector2(-30, 9),
		label,
		HORIZONTAL_ALIGNMENT_CENTER,
		60,
		26,
		5,
		MinigameArt.SHADOW
	)
	draw_string(font, at + Vector2(-30, 9), label, HORIZONTAL_ALIGNMENT_CENTER, 60, 26, ink)


func dump_state() -> Dictionary:
	var spots: Array = []
	for s in _spots:
		spots.append(get_global_rect().position + s)
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"lit": _lit,
		"decoys": _decoys.size(),
		"count": _spots.size(),
		"clock": snappedf(_clock, 0.01),
		"limit": snappedf(_limit, 0.01),
		"spots": spots,
		"size": size,
		"origin": get_global_rect().position,
	}
