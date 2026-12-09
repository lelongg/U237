extends ScoreMinigame

const N := 1
const E := 2
const S := 4
const W := 8
const STRAIGHT := N | S
const CORNER := N | E
const SEED := 6619
const TOP := 84.0
const BOTTOM := 30.0

@export var base_seconds := 16.0
@export var seconds_shrink := 0.92
@export var min_seconds := 7.0
@export var big_round := 3
@export var bolt_round := 5
@export var rock_round := 8
@export var run_seconds := 0.9
@export var restart_seconds := 1.4

var _round := 0
var _cols := 5
var _rows := 3
var _kinds: Array[int] = []
var _turns: Array[int] = []
var _bolted: Array[bool] = []
var _rocks: Array[bool] = []
var _path: Array[int] = []
var _entry := 0
var _exit := 0
var _clock := 0.0
var _limit := 1.0
var _running := 0.0
var _score := 0
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Touchez les rails pour les tourner : reliez l'entrée à la sortie avant le wagonnet."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if _running > 0.0:
		return
	var index := tile_at(event.position)
	if index < 0 or _bolted[index] or _rocks[index]:
		return
	_turns[index] = (_turns[index] + 1) % 4
	Sfx.play(&"task_hit")
	if connected():
		_running = run_seconds
		_score += 1
		Sfx.play(&"task_ring")
		record(_score)


func _process(delta: float) -> void:
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	if _running > 0.0:
		_running -= delta
		if _running <= 0.0:
			_round += 1
			_deal()
		queue_redraw()
		return
	_clock += delta
	if _clock >= _limit:
		_fail()
	queue_redraw()


func cell() -> float:
	return minf((size.x - 160.0) / _cols, (size.y - TOP - BOTTOM) / _rows)


func origin() -> Vector2:
	return Vector2((size.x - cell() * _cols) / 2.0, TOP)


func tile_rect(index: int) -> Rect2:
	var c := cell()
	return Rect2(origin() + Vector2(index % _cols, floori(index / float(_cols))) * c, Vector2(c, c))


func tile_at(at: Vector2) -> int:
	for i in _kinds.size():
		if tile_rect(i).has_point(at):
			return i
	return -1


static func rotate_mask(mask: int, turns: int) -> int:
	var out := mask
	for k in turns:
		out = ((out << 1) | (out >> 3)) & 15
	return out


func links(index: int) -> int:
	if _rocks[index]:
		return 0
	return rotate_mask(_kinds[index], _turns[index])


func connected() -> bool:
	var x := 0
	var y := _entry
	var from := W
	for _step in _cols * _rows + 1:
		var mask := links(y * _cols + x)
		if not mask & from:
			return false
		var out := mask & ~from
		if out == E and x == _cols - 1:
			return y == _exit
		match out:
			N:
				y -= 1
				from = S
			S:
				y += 1
				from = N
			E:
				x += 1
				from = W
			W:
				x -= 1
				from = E
			_:
				return false
		if x < 0 or y < 0 or x >= _cols or y >= _rows:
			return false
	return false


func _deal() -> void:
	seed_rolls(SEED + _round * 47)
	_cols = 5 if _round < big_round else 6
	_rows = 3 if _round < big_round else 4
	var count := _cols * _rows
	_kinds.assign(range(count).map(func(_i: int) -> int: return STRAIGHT))
	_turns.assign(range(count).map(func(_i: int) -> int: return 0))
	_bolted.assign(range(count).map(func(_i: int) -> bool: return false))
	_rocks.assign(range(count).map(func(_i: int) -> bool: return false))
	_path.clear()
	_entry = roll_index(_rows)
	var row := _entry
	var from := W
	var wanted: Dictionary = {}
	for x in _cols:
		var target := roll_index(_rows)
		while row != target:
			var step := 1 if target > row else -1
			var out := S if step > 0 else N
			wanted[row * _cols + x] = from | out
			from = N if step > 0 else S
			row += step
		wanted[row * _cols + x] = from | E
		from = W
	_exit = row
	for index: int in wanted:
		_path.append(index)
	for i in count:
		var mask: int = wanted.get(i, -1)
		var turns := roll_index(4)
		if mask < 0:
			_kinds[i] = CORNER if roll() < 0.5 else STRAIGHT
			_turns[i] = turns
			continue
		var kind := STRAIGHT if mask == (N | S) or mask == (E | W) else CORNER
		_kinds[i] = kind
		var solved := 0
		while rotate_mask(kind, solved) != mask:
			solved += 1
		var bolt := _round >= bolt_round and roll() < 0.35
		_bolted[i] = bolt
		_turns[i] = solved if bolt else turns
	if _round >= rock_round:
		for i in count:
			if not wanted.has(i) and roll() < 0.3:
				_rocks[i] = true
	if connected():
		for i in _path:
			if not _bolted[i]:
				_turns[i] = (_turns[i] + 1) % 4
				break
	_clock = 0.0
	_limit = maxf(min_seconds, base_seconds * pow(seconds_shrink, _round))
	if _round == big_round:
		announce("La galerie s'agrandit !")
	elif _round == bolt_round:
		announce("Les rails boulonnés ne tournent pas !")
	elif _round == rock_round:
		announce("Des éboulis bloquent des cases !")


func jump(level: int) -> void:
	_round = level
	_deal()


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func _reset() -> void:
	_round = 0
	_score = 0
	_running = 0.0
	_deal()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.ROCK, Color(0.38, 0.33, 0.28))
	var c := cell()
	var o := origin()
	var path_lit := _running > 0.0
	for i in _kinds.size():
		var rect := tile_rect(i)
		draw_rect(rect.grow(-2), Color(0.22, 0.18, 0.14))
		if _rocks[i]:
			_draw_rocks(rect)
			continue
		_draw_rail(rect, links(i), path_lit and i in _path)
		if _bolted[i]:
			for corner: Vector2 in [
				Vector2(0.15, 0.15), Vector2(0.85, 0.15), Vector2(0.15, 0.85), Vector2(0.85, 0.85)
			]:
				draw_circle(rect.position + rect.size * corner, 5, Color(0.7, 0.7, 0.72))
				draw_circle(rect.position + rect.size * corner, 2, Color(0.2, 0.2, 0.22))
	var entry := o + Vector2(0, (_entry + 0.5) * c)
	var exit := o + Vector2(c * _cols, (_exit + 0.5) * c)
	draw_line(entry - Vector2(70, 0), entry, Color(0.7, 0.6, 0.45), 6.0)
	draw_line(exit, exit + Vector2(70, 0), Color(0.7, 0.6, 0.45), 6.0)
	MinigameArt.glow(self, exit + Vector2(40, 0), 50, Color(MinigameArt.CANDLE, 0.8))
	var approach := clampf(_clock / _limit, 0.0, 1.0)
	var cart_at := entry - Vector2(70 - 56 * approach, 0)
	if _running > 0.0:
		cart_at = exit + Vector2(56 * (1.0 - _running / run_seconds), 0)
	_draw_cart(cart_at)
	MinigameArt.vignette(self, size)
	draw_news()
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	var left := 1.0 - _clock / _limit
	var bar := Rect2(Vector2(40, size.y - 16), Vector2(size.x - 80, 10))
	draw_rect(bar, Color(0, 0, 0, 0.55))
	var sand := Color(0.95, 0.75, 0.3) if left > 0.3 else Color(0.95, 0.35, 0.2)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(left, 0.0, 1.0), 10)), sand)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.55), size.x, "Le wagonnet déraille !", 28)


func _draw_rail(rect: Rect2, mask: int, lit: bool) -> void:
	var center := rect.get_center()
	var half := rect.size.x / 2
	var iron := Color(1.0, 0.85, 0.45) if lit else Color(0.75, 0.68, 0.55)
	for side: int in [N, E, S, W]:
		if not mask & side:
			continue
		var dir: Vector2 = {N: Vector2.UP, E: Vector2.RIGHT, S: Vector2.DOWN, W: Vector2.LEFT}[side]
		var normal := Vector2(-dir.y, dir.x)
		for k in 3:
			var at := center + dir * half * (0.25 + 0.3 * k)
			draw_line(
				at - normal * half * 0.42, at + normal * half * 0.42, Color(0.4, 0.28, 0.16), 5.0
			)
		for gauge: float in [-0.25, 0.25]:
			draw_line(
				center + normal * half * gauge,
				center + dir * half + normal * half * gauge,
				iron,
				4.0
			)
	draw_circle(center, half * 0.28, Color(0.4, 0.28, 0.16))


func _draw_rocks(rect: Rect2) -> void:
	var center := rect.get_center()
	var r := rect.size.x * 0.18
	for k in 4:
		var at := center + Vector2(cos(k * 1.7), sin(k * 1.7)) * r
		draw_circle(at, r, Color(0.45, 0.42, 0.4))
		draw_arc(at, r, 0, TAU, 12, Color(0.1, 0.09, 0.08), 2.0)


func _draw_cart(at: Vector2) -> void:
	var body := Rect2(at + Vector2(-22, -26), Vector2(44, 22))
	draw_rect(body, Color(0.45, 0.32, 0.2))
	draw_rect(body, Color(0.1, 0.07, 0.05), false, 3.0)
	draw_circle(at + Vector2(-12, -2), 6, Color(0.2, 0.2, 0.22))
	draw_circle(at + Vector2(12, -2), 6, Color(0.2, 0.2, 0.22))


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"cols": _cols,
		"rows": _rows,
		"entry": _entry,
		"exit": _exit,
		"turns": _turns.duplicate(),
		"connected": connected(),
		"bolted": _bolted.count(true),
		"rocks": _rocks.count(true),
		"size": size,
		"origin": get_global_rect().position,
	}
