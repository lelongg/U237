extends ScoreMinigame

enum Phase { SHOW, SHUFFLE, CHOOSE, REVEAL }

const SEED := 8803
const CUP := Vector2(96, 104)

@export var show_seconds := 1.1
@export var first_swaps := 4
@export var swaps_per_round := 1
@export var base_swap := 0.5
@export var swap_shrink := 0.9
@export var min_swap := 0.17
@export var choose_seconds := 5.0
@export var reveal_seconds := 0.6
@export var restart_seconds := 1.4
@export var feint_round := 6

var _phase := Phase.SHOW
var _timer := 0.0
var _round := 0
var _cups := 3
var _slot_cup: Array[int] = []
var _coin_cup := 0
var _swaps: Array[Vector2i] = []
var _feints: Array[bool] = []
var _swap := 0
var _picked := -1
var _score := 0
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Suivez le gobelet qui cache la pièce, puis touchez-le."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if _phase != Phase.CHOOSE:
		return
	var slot := slot_at(event.position)
	if slot < 0:
		return
	_picked = slot
	if _slot_cup[slot] != _coin_cup:
		_fail()
		return
	_score += 1
	Sfx.play(&"task_hit")
	record(_score)
	_phase = Phase.REVEAL
	_timer = 0.0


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
	_timer += delta
	match _phase:
		Phase.SHOW:
			if _timer >= show_seconds:
				_phase = Phase.SHUFFLE
				_timer = 0.0
		Phase.SHUFFLE:
			if _timer >= swap_seconds():
				var pair := _swaps[_swap]
				if not _feints[_swap]:
					var cup := _slot_cup[pair.x]
					_slot_cup[pair.x] = _slot_cup[pair.y]
					_slot_cup[pair.y] = cup
				_swap += 1
				_timer = 0.0
				Sfx.play(&"task_hit")
				if _swap >= _swaps.size():
					_phase = Phase.CHOOSE
		Phase.CHOOSE:
			if _timer >= choose_seconds:
				_picked = -1
				_fail()
		Phase.REVEAL:
			if _timer >= reveal_seconds:
				_round += 1
				_deal()
	queue_redraw()


func swap_seconds() -> float:
	return maxf(min_swap, base_swap * pow(swap_shrink, _round))


func slot_x(slot: int) -> float:
	return size.x * (slot + 1.0) / (_cups + 1.0)


func base_y() -> float:
	return size.y * 0.8


func slot_at(at: Vector2) -> int:
	for slot in _cups:
		var rect := Rect2(Vector2(slot_x(slot) - CUP.x / 2, base_y() - CUP.y), CUP)
		if rect.grow(12).has_point(at):
			return slot
	return -1


func cup_position(cup: int) -> Vector2:
	var slot := _slot_cup.find(cup)
	var at := Vector2(slot_x(slot), base_y())
	if _phase != Phase.SHUFFLE or _swap >= _swaps.size():
		return at
	var pair := _swaps[_swap]
	if slot != pair.x and slot != pair.y:
		return at
	var other := pair.y if slot == pair.x else pair.x
	var t := smoothstep(0.0, 1.0, clampf(_timer / swap_seconds(), 0.0, 1.0))
	var x := lerpf(slot_x(slot), slot_x(other), t)
	if _feints[_swap]:
		x = lerpf(slot_x(slot), slot_x(other), sin(t * PI) * 0.45)
	var lift := sin(t * PI) * 46.0 * (1.0 if slot == pair.x else -0.35)
	return Vector2(x, base_y() - lift)


func _deal() -> void:
	seed_rolls(SEED + _round * 41)
	_cups = 3 if _round < 4 else (4 if _round < 8 else 5)
	_slot_cup.clear()
	for i in _cups:
		_slot_cup.append(i)
	_coin_cup = roll_index(_cups)
	_swaps.clear()
	_feints.clear()
	for k in first_swaps + swaps_per_round * _round:
		var a := roll_index(_cups)
		var b := (a + 1 + roll_index(_cups - 1)) % _cups
		_swaps.append(Vector2i(a, b))
		_feints.append(_round >= feint_round and roll() < 0.3)
	if _round == 4:
		announce("Un gobelet de plus !")
	elif _round == feint_round:
		announce("Méfiez-vous des fausses passes !")
	elif _round == 8:
		announce("Cinq gobelets !")
	_swap = 0
	_phase = Phase.SHOW
	_timer = 0.0
	_picked = -1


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
	_deal()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLASTER, Color(0.45, 0.38, 0.32)
	)
	var table := Rect2(0, base_y() - 8, size.x, size.y - base_y() + 8)
	MinigameArt.backdrop(self, table, MinigameArt.WOOD, Color(0.5, 0.36, 0.24))
	MinigameArt.glow(self, Vector2(size.x / 2, base_y()), 300, Color(MinigameArt.CANDLE, 0.35))
	var open := _phase == Phase.SHOW or _phase == Phase.REVEAL or _over > 0.0
	var coin_at := cup_position(_coin_cup)
	if open:
		draw_circle(coin_at + Vector2(0, -14), 16, Color(0.95, 0.78, 0.25))
		draw_arc(coin_at + Vector2(0, -14), 16, 0, TAU, 20, Color(0.45, 0.3, 0.08), 3.0)
	for cup in _cups:
		var at := cup_position(cup)
		var lift := 0.0
		if _phase == Phase.SHOW and cup == _coin_cup:
			lift = 70.0
		elif open and (cup == _coin_cup or (_picked >= 0 and _slot_cup[_picked] == cup)):
			lift = 70.0
		_draw_cup(at - Vector2(0, lift), _picked >= 0 and _slot_cup[_picked] == cup)
	MinigameArt.vignette(self, size)
	draw_news()
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	var text := ""
	if _over > 0.0:
		text = "Perdu, elle était là !" if _picked >= 0 else "Trop tard !"
	elif _phase == Phase.CHOOSE:
		text = "Où est la pièce ?"
	MinigameArt.caption(self, Vector2(0, 100), size.x, text, 28)


func _draw_cup(bottom: Vector2, picked: bool) -> void:
	var shape := PackedVector2Array(
		[
			bottom + Vector2(-CUP.x / 2, 0),
			bottom + Vector2(CUP.x / 2, 0),
			bottom + Vector2(CUP.x * 0.32, -CUP.y),
			bottom + Vector2(-CUP.x * 0.32, -CUP.y),
		]
	)
	var leather := Color(0.55, 0.3, 0.16) if not picked else Color(0.68, 0.4, 0.2)
	draw_colored_polygon(shape, leather)
	draw_rect(Rect2(bottom + Vector2(-CUP.x / 2, -16), Vector2(CUP.x, 10)), leather.darkened(0.3))
	draw_rect(
		Rect2(bottom + Vector2(-CUP.x * 0.32, -CUP.y), Vector2(CUP.x * 0.64, 10)),
		leather.lightened(0.2)
	)
	shape.append(shape[0])
	draw_polyline(shape, Color(0.08, 0.05, 0.03), 4.0)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"cups": _cups,
		"phase": Phase.keys()[_phase],
		"coin_slot": _slot_cup.find(_coin_cup),
		"swaps": _swaps.size(),
		"size": size,
		"origin": get_global_rect().position,
	}
