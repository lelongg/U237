extends TaskMinigame

const SPOTS := [0.42, 0.62, 0.82]
const ORDER := [1, 2, 0, 2, 1, 0]
const PILE := Vector2(0.12, 0.72)
const CEILING_Y := 0.22
const FLOOR_Y := 0.9
const TIMBER := Color(0.62, 0.44, 0.26)

@export var start_delay := 0.5
@export var crack_seconds := 2.6
@export var pause_seconds := 0.5

var _left := 0
var _time := 0.0
var _crack := 0
var _crack_at := 0.0
var _props: Array[int] = []
var _dragging := false
var _hand := Vector2.ZERO
var _shored := 0
var _collapses := 0
var _dust := 0.0


func _init() -> void:
	instruction = "Le plafond craque : glissez un étai sous la fissure avant l'éboulement."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left
	_crack_at = start_delay


func _gui_input(event: InputEvent) -> void:
	if _left <= 0 or size.x <= 0.0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = event.position.distance_to(PILE * size) <= 90.0
			_hand = event.position
		elif _dragging:
			_dragging = false
			_drop(event.position)
	elif event is InputEventMouseMotion and _dragging:
		_hand = event.position


func _process(delta: float) -> void:
	_time += delta
	_dust = maxf(0.0, _dust - delta)
	if _left > 0 and _time >= _crack_at + crack_seconds:
		_collapses += 1
		_dust = 0.8
		Sfx.play(&"task_miss")
		_next_crack()
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.ROCK, Color(0.4, 0.37, 0.34))
	var floor_rect := Rect2(0, size.y * FLOOR_Y, size.x, size.y * (1.0 - FLOOR_Y))
	MinigameArt.tile(self, floor_rect, MinigameArt.COBBLES, Color(0.35, 0.3, 0.27))
	var ceiling := Rect2(size.x * 0.3, size.y * CEILING_Y - 22, size.x * 0.68, 22)
	MinigameArt.tile(self, ceiling, MinigameArt.DARK_PLANKS, Color(0.6, 0.45, 0.32))
	MinigameArt.glow(
		self, Vector2(size.x * 0.12, size.y * 0.3), 170, Color(MinigameArt.CANDLE, 0.55)
	)
	for i in SPOTS.size():
		if i in _props:
			_draw_prop(
				Vector2(SPOTS[i] * size.x, size.y * CEILING_Y), size.y * (FLOOR_Y - CEILING_Y)
			)
	if _left > 0 and _time >= _crack_at:
		_draw_crack(SPOTS[_spot()] * size.x, clampf((_time - _crack_at) / crack_seconds, 0.0, 1.0))
	for i in 4:
		var log_at := PILE * size + Vector2(-60 + i * 8, 40 - i * 22)
		draw_line(log_at, log_at + Vector2(110, 0), TIMBER.darkened(0.2 * (i % 2)), 18)
	if _dragging:
		_draw_prop(_hand - Vector2(0, 90), 180)
	if _dust > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.6, 0.55, 0.5, _dust * 0.5))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.4), size.x * 0.75)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Étais posés : %d" % _shored, 18)


func dump_state() -> Dictionary:
	var spots := []
	for x in SPOTS:
		spots.append(get_global_rect().position + Vector2(x * size.x, size.y * 0.6))
	return {
		"left": _left,
		"shored": _shored,
		"collapses": _collapses,
		"crack": _spot() if _time >= _crack_at else -1,
		"pile": get_global_rect().position + PILE * size,
		"spots": spots,
	}


func _drop(at: Vector2) -> void:
	if _time < _crack_at:
		return
	var x: float = SPOTS[_spot()] * size.x
	if absf(at.x - x) > 70.0 or at.y < size.y * CEILING_Y:
		Sfx.play(&"task_miss")
		return
	_props.append(_spot())
	_shored += 1
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()
		return
	_next_crack()


func _next_crack() -> void:
	_crack += 1
	_crack_at = _time + pause_seconds
	_props.erase(_spot())


func _spot() -> int:
	return ORDER[_crack % ORDER.size()]


func _draw_prop(top: Vector2, height: float) -> void:
	var post := Rect2(top.x - 12, top.y, 24, height)
	draw_rect(post.grow(3), MinigameArt.SHADOW)
	MinigameArt.tile(self, post, MinigameArt.WOOD, TIMBER.lightened(0.3))
	var cap := Rect2(top.x - 40, top.y, 80, 14)
	MinigameArt.tile(self, cap, MinigameArt.WOOD, TIMBER.lightened(0.2))


func _draw_crack(x: float, grow: float) -> void:
	var y := size.y * CEILING_Y
	var line := PackedVector2Array([Vector2(x - 20 - 60 * grow, y - 4)])
	for i in 6:
		line.append(
			Vector2(x - 60 * grow + 120 * grow * (i + 1) / 6.0, y - 4 + (10 if i % 2 else -6))
		)
	MinigameArt.glow(self, Vector2(x, y), 90 + 60 * grow, Color(0.9, 0.3, 0.15, 0.25 + 0.4 * grow))
	draw_polyline(line, Color(0.05, 0.03, 0.02), 5.0 + 5.0 * grow, true)
	draw_polyline(line, Color(1.0, 0.75, 0.45), 2.0, true)
	for i in int(grow * 6):
		var fall := fmod(_time * 1.4 + i * 0.17, 1.0)
		draw_circle(
			Vector2(x - 40 + i * 16, y + fall * size.y * 0.6), 3, Color(0.7, 0.65, 0.58, 1.0 - fall)
		)
	if grow > 0.6:
		MinigameArt.caption(self, Vector2(x - 100, y + 60), 200, "Ça craque !", 20)
