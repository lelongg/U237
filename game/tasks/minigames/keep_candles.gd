extends ScoreMinigame

const RATES := [0.16, 0.22, 0.13, 0.25, 0.19]
const WAX := Color(0.92, 0.86, 0.7)

@export var speedup := 0.045
@export var restart_seconds := 1.0

var _flames: Array[float] = []
var _held := 0.0
var _runs := 0
var _over := 0.0
var _out := -1
var _lit := -1
var _lit_flash := 0.0
var _time := 0.0


func _init() -> void:
	instruction = "Touchez un cierge pour raviver sa flamme : aucun ne doit s'éteindre."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	var i := clampi(floori(event.position.x / size.x * RATES.size()), 0, RATES.size() - 1)
	_flames[i] = 1.0
	_lit = i
	_lit_flash = 0.25
	Sfx.play(&"ignite")


func _process(delta: float) -> void:
	_time += delta
	_lit_flash = maxf(0.0, _lit_flash - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	for i in _flames.size():
		_flames[i] -= RATES[i] * (1.0 + speedup * _held) * delta
		if _flames[i] <= 0.0:
			_flames[i] = 0.0
			_out = i
	if _out >= 0:
		_runs += 1
		_over = restart_seconds
		Sfx.play(&"task_miss")
		report()
	else:
		_held += delta
		record(floori(_held))
	queue_redraw()


func candle_x(i: int) -> float:
	return size.x * (i + 0.5) / RATES.size()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.34, 0.31, 0.3))
	var altar := Rect2(0, size.y * 0.78, size.x, size.y * 0.22)
	MinigameArt.tile(self, altar, MinigameArt.WOOD, Color(0.45, 0.32, 0.22))
	draw_rect(Rect2(altar.position, Vector2(size.x, 6)), Color(0.2, 0.13, 0.08))
	for i in _flames.size():
		var x := candle_x(i)
		var top := size.y * 0.5
		var flame := _flames[i]
		if flame > 0.0:
			var color := Color(1.0, 0.5, 0.15).lerp(Color(1.0, 0.85, 0.45), flame)
			MinigameArt.glow(self, Vector2(x, top - 20), 60 + 90 * flame, Color(color, 0.6))
		draw_rect(Rect2(x - 16, top, 32, altar.position.y - top), WAX)
		draw_rect(Rect2(x - 16, top, 8, altar.position.y - top), WAX.darkened(0.15))
		draw_line(Vector2(x, top), Vector2(x, top - 10), Color(0.1, 0.08, 0.06), 3.0)
		if flame > 0.0:
			var h := 18.0 + 40.0 * flame
			var sway := sin(_time * 9.0 + i * 1.7) * 3.0 * flame
			var tip := Vector2(x + sway, top - 10 - h)
			var flame_color := Color(1.0, 0.6, 0.2).lerp(Color(1.0, 0.92, 0.6), flame)
			draw_colored_polygon(
				PackedVector2Array(
					[
						Vector2(x - 9 * flame - 3, top - 12),
						tip,
						Vector2(x + 9 * flame + 3, top - 12),
						Vector2(x, top - 4),
					]
				),
				flame_color
			)
		elif _out == i:
			draw_line(
				Vector2(x, top - 14), Vector2(x + 8, top - 50), Color(0.7, 0.7, 0.7, 0.6), 3.0
			)
		if _lit == i and _lit_flash > 0.0:
			draw_arc(
				Vector2(x, top - 30), 40, 0, TAU, 24, Color(1, 0.9, 0.6, _lit_flash * 3.0), 3.0
			)
		draw_rect(Rect2(x - 26, altar.position.y + 14, 52 * _flames[i], 6), Color(1.0, 0.75, 0.3))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, "%.1f s" % _held, 36)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d s" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.3), size.x, "Éteint ! On recommence", 26)


func dump_state() -> Dictionary:
	return {
		"held": snappedf(_held, 0.1),
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"flames": _flames.map(func(f: float) -> float: return snappedf(f, 0.01)),
		"origin": get_global_rect().position,
	}


func _reset() -> void:
	_flames.clear()
	for i in RATES.size():
		_flames.append(1.0)
	_held = 0.0
	_out = -1
