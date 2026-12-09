extends ScoreMinigame

const SIDES := [2, 3, 3, 4, 4, 5, 5, 6, 6, 7]
const TOP := 78.0
const BOTTOM := 26.0
const SEED := 4111

@export var base_gap := 0.15
@export var gap_shrink := 0.87
@export var min_gap := 0.03
@export var base_seconds := 6.0
@export var seconds_shrink := 0.95
@export var min_seconds := 3.0
@export var restart_seconds := 1.2
@export var shading_round := 5
@export var saturation_round := 9

var _round := 0
var _odd := 0
var _hue := 0.0
var _gap := 0.0
var _clock := 0.0
var _limit := 1.0
var _score := 0
var _runs := 0
var _over := 0.0
var _flash := 0.0
var _wrong := -1


func _init() -> void:
	instruction = "Un seul carreau n'a pas la même teinte que les autres : touchez-le."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	var index := pane_at(event.position)
	if index < 0:
		return
	if index != _odd:
		_wrong = index
		_fail()
		return
	_score += 1
	_flash = 0.3
	Sfx.play(&"task_hit")
	record(_score)
	_round += 1
	_deal()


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
	_clock += delta
	if _clock >= _limit:
		_wrong = -1
		_fail()
	queue_redraw()


func side() -> int:
	return SIDES[mini(_round, SIDES.size() - 1)]


func window() -> Rect2:
	var edge := size.y - TOP - BOTTOM
	return Rect2(Vector2((size.x - edge) / 2.0, TOP), Vector2(edge, edge))


func pane_rect(index: int) -> Rect2:
	var n := side()
	var w := window()
	var step := w.size.x / n
	return Rect2(
		w.position + Vector2(index % n, floori(index / float(n))) * step, Vector2(step, step)
	)


func pane_at(at: Vector2) -> int:
	for i in side() * side():
		if pane_rect(i).has_point(at):
			return i
	return -1


func pane_color(index: int) -> Color:
	var odd := index == _odd
	var hue := _hue + (_gap if odd and _round < saturation_round else 0.0)
	var saturation := 0.75
	if odd and _round >= saturation_round:
		saturation -= absf(_gap) * 2.5
	var value := 0.85
	if _round >= shading_round:
		value -= 0.12 * fposmod(index * 0.618 + _round * 0.31, 1.0)
	return Color.from_hsv(fposmod(hue, 1.0), saturation, value)


func _deal() -> void:
	seed_rolls(SEED + _round * 53)
	_hue = roll()
	_odd = roll_index(side() * side())
	_gap = maxf(min_gap, base_gap * pow(gap_shrink, _round))
	if roll() < 0.5:
		_gap = -_gap
	_clock = 0.0
	_limit = maxf(min_seconds, base_seconds * pow(seconds_shrink, _round))
	if _round == shading_round:
		announce("Les carreaux s'assombrissent : fiez-vous à la teinte !")
	elif _round == saturation_round:
		announce("Cette fois, l'intrus est plus pâle !")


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
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.42, 0.4, 0.38))
	var w := window()
	var lead := Color(0.08, 0.07, 0.07)
	draw_rect(w.grow(16), Color(0.5, 0.46, 0.4))
	draw_rect(w.grow(16), Color(0.2, 0.18, 0.16), false, 3.0)
	draw_rect(w.grow(4), lead)
	for i in side() * side():
		var pane := pane_rect(i)
		draw_rect(pane, pane_color(i))
		draw_rect(
			Rect2(pane.position + Vector2(3, 3), Vector2(pane.size.x * 0.35, 4)),
			Color(1, 1, 1, 0.25)
		)
		draw_rect(pane, lead, false, 3.0)
	MinigameArt.glow(self, w.get_center(), w.size.x * 0.8, Color(MinigameArt.CANDLE, 0.12))
	if _over > 0.0:
		var odd := pane_rect(_odd)
		draw_rect(odd.grow(-2), Color(1, 0.95, 0.6), false, 5.0)
		if _wrong >= 0:
			var bad := pane_rect(_wrong).grow(-6)
			draw_line(bad.position, bad.end, Color(0.95, 0.2, 0.15), 5.0)
			draw_line(
				Vector2(bad.end.x, bad.position.y),
				Vector2(bad.position.x, bad.end.y),
				Color(0.95, 0.2, 0.15),
				5.0
			)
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
		var text := "Raté !" if _wrong >= 0 else "Trop tard !"
		MinigameArt.caption(self, Vector2(0, size.y * 0.55), window().position.x - 16, text, 30)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"side": side(),
		"odd": _odd,
		"gap": snappedf(_gap, 0.001),
		"clock": snappedf(_clock, 0.01),
		"limit": snappedf(_limit, 0.01),
		"size": size,
		"origin": get_global_rect().position,
	}
