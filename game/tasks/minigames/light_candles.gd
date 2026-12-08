extends TaskMinigame

const CANDLES := [0.14, 0.32, 0.5, 0.68, 0.86]
const SEQUENCE := [2, 0, 4, 1, 3, 0, 2, 4, 1, 3, 2, 0, 3, 1, 4]
const WAX := Color(0.9, 0.85, 0.72)
const FLAME := Color(1.0, 0.75, 0.35)
const TAP_RADIUS := 60.0

enum Phase { SHOW, INPUT, PAUSE }

@export var start_delay := 0.5
@export var flare_seconds := 0.45
@export var gap_seconds := 0.15
@export var pause_seconds := 0.6

var _left := 0
var _round := 0
var _phase := Phase.SHOW
var _clock := 0.0
var _typed := 0
var _misses := 0
var _lit := -1
var _lit_for := 0.0
var _wrong := 0.0


func _init() -> void:
	instruction = "Regardez l'ordre des cierges qui s'embrasent, puis touchez-les dans le même ordre."
	step_sound = &"ignite"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_round = steps_total - steps_left
	_start_round(start_delay)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _phase != Phase.INPUT:
		return
	var candle := _candle_at(event.position)
	if candle < 0:
		return
	_lit = candle
	_lit_for = 0.25
	if candle != _order()[_typed]:
		_misses += 1
		_wrong = 0.5
		Sfx.play(&"task_miss")
		_start_round(pause_seconds)
		return
	_typed += 1
	if _typed < _order().size():
		return
	_left -= 1
	_round += 1
	stepped.emit()
	if _left == 0:
		_phase = Phase.PAUSE
		finished.emit()
		return
	_start_round(pause_seconds)


func _process(delta: float) -> void:
	_lit_for = maxf(0.0, _lit_for - delta)
	_wrong = maxf(0.0, _wrong - delta)
	if _left > 0 and _phase == Phase.SHOW:
		_clock += delta
		var slot := flare_seconds + gap_seconds
		var index := floori(_clock / slot)
		if _clock < 0.0:
			_lit = -1
		elif index >= _order().size():
			_phase = Phase.INPUT
			_lit = -1
		else:
			_lit = _order()[index] if fmod(_clock, slot) < flare_seconds else -1
			_lit_for = 0.05
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.3, 0.27, 0.25))
	var altar := Rect2(size.x * 0.06, size.y * 0.72, size.x * 0.88, size.y * 0.28)
	MinigameArt.tile(self, altar, MinigameArt.DARK_PLANKS, Color(0.55, 0.42, 0.3))
	MinigameArt.tile(
		self,
		Rect2(altar.position, Vector2(altar.size.x, 14)),
		MinigameArt.CLOTH,
		Color(0.6, 0.2, 0.18)
	)
	MinigameArt.vignette(self, size)
	for i in CANDLES.size():
		_draw_candle(i)
	var text := "Regardez…" if _phase == Phase.SHOW else "À vous !"
	if _wrong > 0.0:
		text = "Mauvais ordre, on recommence"
	if _left > 0:
		MinigameArt.caption(self, Vector2(0, 30), size.x, text, 22)


func dump_state() -> Dictionary:
	var centers := []
	for i in CANDLES.size():
		centers.append(get_global_rect().position + _candle_center(i))
	return {
		"left": _left,
		"round": _round,
		"phase": Phase.keys()[_phase],
		"order": _order(),
		"typed": _typed,
		"misses": _misses,
		"candles": centers,
	}


func _order() -> Array:
	var length := 3 + mini(_round, 3)
	var order := []
	for i in length:
		order.append(SEQUENCE[(_round * 3 + i) % SEQUENCE.size()])
	return order


func _start_round(delay: float) -> void:
	_phase = Phase.SHOW
	_clock = -delay
	_typed = 0


func _candle_center(i: int) -> Vector2:
	return Vector2(CANDLES[i] * size.x, size.y * 0.55)


func _candle_at(at: Vector2) -> int:
	for i in CANDLES.size():
		if at.distance_to(_candle_center(i)) <= TAP_RADIUS:
			return i
	return -1


func _draw_candle(i: int) -> void:
	var base := Vector2(CANDLES[i] * size.x, size.y * 0.72)
	var body := Rect2(base + Vector2(-14, -size.y * 0.3), Vector2(28, size.y * 0.3))
	draw_rect(body.grow(3), MinigameArt.SHADOW)
	draw_rect(body, WAX.darkened(0.05 * (i % 2)))
	draw_line(
		body.position + Vector2(6, 4),
		body.position + Vector2(6, body.size.y - 4),
		WAX.lightened(0.3),
		3.0
	)
	var wick := body.position + Vector2(14, 0)
	draw_line(wick, wick + Vector2(0, -8), MinigameArt.SHADOW, 2.0)
	var lit := _lit == i and _lit_for > 0.0
	if lit:
		MinigameArt.glow(self, wick + Vector2(0, -20), 110, Color(FLAME, 0.6))
		draw_colored_polygon(
			PackedVector2Array(
				[wick + Vector2(-8, -8), wick + Vector2(0, -38), wick + Vector2(8, -8)]
			),
			FLAME
		)
		draw_circle(wick + Vector2(0, -14), 5, Color(1, 0.95, 0.8))
