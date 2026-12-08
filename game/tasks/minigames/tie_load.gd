extends TaskMinigame

const HOOKS := [0.2, 0.4, 0.6, 0.8]
const ORDER := [1, 3, 0, 2]
const ROPE := Color(0.72, 0.6, 0.38)

@export var start_delay := 1.0
@export var sway_speed := 2.2
@export var tolerance := 0.05

var _left := 0
var _round := 0
var _time := 0.0
var _tied: Array[int] = []
var _misses := 0
var _flash := 0.0


func _init() -> void:
	instruction = "Touchez quand la corde passe sur le crochet qui brille pour arrimer la charge."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_round = steps_total - steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	if _time < start_delay:
		return
	var hook: int = ORDER[_round % ORDER.size()]
	if absf(rope_x() - HOOKS[hook]) > tolerance:
		_misses += 1
		_flash = 0.4
		Sfx.play(&"task_miss")
		return
	_tied.append(hook)
	_round += 1
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()


func rope_x() -> float:
	return 0.5 + 0.38 * sin(sway_speed * maxf(0.0, _time - start_delay))


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.44, 0.4, 0.36))
	var load_rect := Rect2(size.x * 0.12, size.y * 0.12, size.x * 0.76, size.y * 0.5)
	for i in 4:
		var crate := Rect2(
			load_rect.position + Vector2(i * load_rect.size.x / 4, (i % 2) * 30),
			Vector2(load_rect.size.x / 4 - 6, load_rect.size.y - (i % 2) * 30)
		)
		MinigameArt.tile(self, crate, MinigameArt.PLANKS, Color(0.62, 0.46, 0.3))
		draw_rect(crate, MinigameArt.SHADOW, false, 3.0)
	var side := Rect2(0, size.y * 0.62, size.x, size.y * 0.2)
	MinigameArt.tile(self, side, MinigameArt.DARK_PLANKS, Color(0.6, 0.45, 0.3))
	var target: int = ORDER[_round % ORDER.size()]
	for i in HOOKS.size():
		var at := Vector2(HOOKS[i] * size.x, size.y * 0.72)
		if i in _tied:
			draw_line(at, Vector2(at.x, size.y * 0.12), ROPE, 6.0)
		if i == target and _left > 0:
			MinigameArt.glow(self, at, 60, Color(MinigameArt.CANDLE, 0.8))
		draw_arc(at, 14, 0, PI, 10, Color(0.75, 0.75, 0.78), 6.0, true)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.3), size.x * 0.6)
	if _left > 0:
		var end := Vector2(rope_x() * size.x, size.y * 0.68)
		draw_line(Vector2(size.x * 0.5, 0), end, ROPE, 7.0, true)
		draw_circle(end, 12, ROPE.darkened(0.2))
	if _flash > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.5), size.x, "Raté, la corde glisse", 22)
	var text := "Crochets arrimés : %d" % _tied.size()
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, text, 18)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"tied": _tied.size(),
		"misses": _misses,
		"rope_x": snappedf(rope_x(), 0.01),
		"target": ORDER[_round % ORDER.size()],
	}
