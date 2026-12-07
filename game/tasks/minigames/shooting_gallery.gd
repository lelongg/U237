extends TaskMinigame

const WINDOWS := [
	Vector2(0.2, 0.3),
	Vector2(0.5, 0.3),
	Vector2(0.8, 0.3),
	Vector2(0.2, 0.74),
	Vector2(0.5, 0.74),
	Vector2(0.8, 0.74),
]
const ORDER := [4, 0, 2, 5, 1, 3, 2, 4, 0, 5, 3, 1]
const RATS := [true, false, true, true, false, true, false, true, true, false, true, true]
const WINDOW_SIZE := Vector2(120, 104)
const FUR := Color(0.32, 0.27, 0.24)
const CLOAK := Color(0.42, 0.3, 0.2)
const SKIN := Color(0.78, 0.62, 0.48)
const EYE := Color(1.0, 0.3, 0.15)

@export var start_delay := 0.5
@export var period := 1.1
@export var first_show := 1.0
@export var last_show := 0.6

var _left := 0
var _time := 0.0
var _hidden_pop := -1
var _hits := 0
var _misses := 0
var _flash := 0.0
var _flash_at := Vector2.ZERO
var _flash_good := true


func _init() -> void:
	instruction = "Tirez les rats aux fenêtres, épargnez les villageois !"
	step_sound = &"shot"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	var pop := _pop()
	if pop < 0 or not _window_rect(ORDER[pop % ORDER.size()]).has_point(event.position):
		return
	_hidden_pop = pop
	_flash = 0.5
	_flash_at = _window_rect(ORDER[pop % ORDER.size()]).get_center()
	_flash_good = RATS[pop % RATS.size()]
	if not _flash_good:
		_misses += 1
		Sfx.play(&"task_miss")
		return
	_hits += 1
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.PLASTER, Color(0.5, 0.43, 0.35))
	var pop := _pop()
	for i in WINDOWS.size():
		var rect := _window_rect(i)
		MinigameArt.tile(self, rect.grow(12), MinigameArt.WALL, Color(0.5, 0.46, 0.42))
		draw_rect(rect, Color(0.22, 0.13, 0.06))
		MinigameArt.glow(
			self, rect.get_center() + Vector2(0, 20), 70, Color(MinigameArt.CANDLE, 0.45)
		)
		if pop >= 0 and ORDER[pop % ORDER.size()] == i and _left > 0:
			_draw_figure(rect, RATS[pop % RATS.size()], _rise(pop))
		for side in [-1, 1]:
			var shutter := Rect2(
				rect.position.x + (rect.size.x if side > 0 else -30),
				rect.position.y,
				30,
				rect.size.y
			)
			MinigameArt.tile(self, shutter, MinigameArt.PLANKS, Color(0.55, 0.36, 0.22))
			draw_rect(shutter, MinigameArt.SHADOW, false, 2.0)
		var sill := Rect2(rect.position.x - 8, rect.end.y, rect.size.x + 16, 12)
		MinigameArt.tile(self, sill, MinigameArt.DARK_PLANKS, Color(0.6, 0.48, 0.36))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.35), size.x * 0.55)
	if _flash > 0.0:
		var color := Color(1.0, 0.85, 0.4) if _flash_good else Color(0.95, 0.25, 0.15)
		draw_arc(_flash_at, 40 + (0.5 - _flash) * 80, 0, TAU, 32, Color(color, _flash * 2), 6.0)
		var text := "Touché !" if _flash_good else "Pas lui !"
		MinigameArt.caption(self, _flash_at + Vector2(-100, -70), 200, text, 24)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Rats : %d" % _hits, 18)


func dump_state() -> Dictionary:
	var pop := _pop()
	var window: int = ORDER[pop % ORDER.size()] if pop >= 0 else -1
	var windows := []
	for i in WINDOWS.size():
		windows.append(get_global_rect().position + _window_rect(i).get_center())
	return {
		"left": _left,
		"pop": pop,
		"window": window,
		"rat": RATS[pop % RATS.size()] if pop >= 0 else false,
		"hits": _hits,
		"misses": _misses,
		"windows": windows,
	}


func _pop() -> int:
	var since := _time - start_delay
	if since < 0.0:
		return -1
	var pop := int(since / period)
	if pop == _hidden_pop or since - pop * period > _show(pop):
		return -1
	return pop


func _show(pop: int) -> float:
	return lerpf(first_show, last_show, clampf(pop / 8.0, 0.0, 1.0))


func _rise(pop: int) -> float:
	var t := _time - start_delay - pop * period
	return clampf(minf(t, _show(pop) - t) / 0.12, 0.0, 1.0)


func _window_rect(i: int) -> Rect2:
	var center: Vector2 = WINDOWS[i] * size
	return Rect2(center - WINDOW_SIZE / 2, WINDOW_SIZE)


func _draw_figure(rect: Rect2, rat: bool, rise: float) -> void:
	if rise <= 0.0:
		return
	draw_set_transform(Vector2(rect.get_center().x, rect.end.y), 0.0, Vector2(1.0, rise))
	var base := Vector2.ZERO
	var head := base + Vector2(0, -rect.size.y * 0.62)
	if rat:
		draw_colored_polygon(
			PackedVector2Array(
				[
					base + Vector2(-46, 0),
					head + Vector2(-24, 18),
					head + Vector2(24, 18),
					base + Vector2(46, 0)
				]
			),
			FUR.darkened(0.2)
		)
		draw_circle(head, 28, FUR)
		draw_colored_polygon(
			PackedVector2Array(
				[head + Vector2(-20, 6), head + Vector2(0, 40), head + Vector2(20, 6)]
			),
			FUR
		)
		for side in [-1, 1]:
			draw_circle(head + Vector2(22 * side, -22), 12, FUR.lightened(0.15))
			draw_circle(head + Vector2(10 * side, -4), 5, EYE)
		MinigameArt.glow(self, head, 50, Color(EYE, 0.25))
	else:
		draw_colored_polygon(
			PackedVector2Array(
				[
					base + Vector2(-44, 0),
					head + Vector2(-26, 24),
					head + Vector2(26, 24),
					base + Vector2(44, 0)
				]
			),
			CLOAK
		)
		draw_circle(head, 24, SKIN)
		draw_arc(head + Vector2(0, -4), 28, PI, TAU, 16, CLOAK.darkened(0.3), 12.0)
		for side in [-1, 1]:
			draw_circle(head + Vector2(9 * side, -2), 3, MinigameArt.SHADOW)
		draw_arc(head + Vector2(0, 8), 8, 0.2, PI - 0.2, 8, MinigameArt.SHADOW, 2.0)
	draw_set_transform(Vector2.ZERO)
