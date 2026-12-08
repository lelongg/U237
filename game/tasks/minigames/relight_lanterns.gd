extends TaskMinigame

const LANTERNS := [
	Vector2(0.15, 0.3),
	Vector2(0.38, 0.7),
	Vector2(0.55, 0.25),
	Vector2(0.75, 0.65),
	Vector2(0.88, 0.3)
]
const ORDER := [2, 0, 4, 1, 3]
const STREET := Color(0.16, 0.15, 0.14)
const FLAME := Color(1.0, 0.75, 0.35)
const RADIUS := 46.0

@export var dark_seconds := 2.5
@export var pause_seconds := 0.4

var _left := 0
var _turn := 0
var _dark := -1
var _dark_for := 0.0
var _pause := 0.0
var _missed := 0
var _time := 0.0


func _init() -> void:
	instruction = "Une lanterne s'éteint : touchez-la vite pour la rallumer."
	step_sound = &"ignite"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_turn = steps_total - steps_left
	_pause = pause_seconds


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _dark < 0:
		return
	if (LANTERNS[_dark] as Vector2 * size).distance_to(event.position) > RADIUS * 1.3:
		return
	_dark = -1
	_left -= 1
	_pause = pause_seconds
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_time += delta
	if _left <= 0:
		queue_redraw()
		return
	if _dark >= 0:
		_dark_for += delta
		if _dark_for >= dark_seconds:
			_missed += 1
			_dark = -1
			_pause = pause_seconds
	elif _pause > 0.0:
		_pause -= delta
		if _pause <= 0.0:
			_dark = ORDER[_turn % ORDER.size()]
			_turn += 1
			_dark_for = 0.0
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.16, 0.17, 0.22))
	var road := PackedVector2Array()
	for p: Vector2 in LANTERNS:
		road.append(p * size)
	draw_polyline(road, Color(0, 0, 0, 0.35), 54.0, true)
	draw_polyline(road, STREET, 40.0, true)
	MinigameArt.vignette(self, size)
	for i in LANTERNS.size():
		var at: Vector2 = LANTERNS[i] * size
		var lit := i != _dark
		if lit:
			var flicker := 0.85 + 0.15 * sin(_time * 11.0 + i * 3.0)
			MinigameArt.glow(self, at, RADIUS * 2.6 * flicker, Color(FLAME, 0.45))
		draw_line(at - Vector2(0, 20), at - Vector2(0, 36), Color(0.12, 0.1, 0.09), 4.0)
		draw_rect(Rect2(at - Vector2(17, 23), Vector2(34, 46)), MinigameArt.SHADOW)
		MinigameArt.tile(
			self,
			Rect2(at - Vector2(14, 20), Vector2(28, 40)),
			MinigameArt.IRON,
			Color(0.4, 0.36, 0.32)
		)
		draw_colored_polygon(
			PackedVector2Array(
				[at + Vector2(-18, -20), at + Vector2(0, -32), at + Vector2(18, -20)]
			),
			Color(0.15, 0.12, 0.1)
		)
		draw_rect(
			Rect2(at - Vector2(9, 14), Vector2(18, 28)), FLAME if lit else Color(0.1, 0.1, 0.12)
		)
		if not lit:
			draw_arc(at, RADIUS, 0, TAU, 32, Color(1, 1, 1, 0.5 + 0.4 * sin(_time * 8.0)), 3.0)


func dump_state() -> Dictionary:
	var centers := []
	for p: Vector2 in LANTERNS:
		centers.append(get_global_rect().position + p * size)
	return {"left": _left, "dark": _dark, "missed": _missed, "lanterns": centers}
