extends TaskMinigame

const WINDOWS := [
	Vector2(0.2, 0.3),
	Vector2(0.5, 0.3),
	Vector2(0.8, 0.3),
	Vector2(0.2, 0.74),
	Vector2(0.5, 0.74),
	Vector2(0.8, 0.74),
]
const ORDER := [1, 3, 5, 0, 4, 2, 3, 1, 5, 2, 0, 4]
const WINDOW_SIZE := Vector2(120, 104)

@export var start_delay := 0.5
@export var interval := 0.8
@export var first_open := 1.4
@export var last_open := 0.9

var _left := 0
var _time := 0.0
var _shut := {}
var _slammed := 0
var _missed := 0
var _flash := 0.0
var _flash_at := Vector2.ZERO


func _init() -> void:
	instruction = "Les volets claquent au vent : touchez-les vite pour les refermer."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	for k in _open_now():
		var rect := _window_rect(ORDER[k % ORDER.size()])
		if rect.grow(16).has_point(event.position):
			_shut[k] = true
			_slammed += 1
			_flash = 0.35
			_flash_at = rect.get_center()
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()
			return


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()
	if _left <= 0:
		return
	var expired := 0
	var k := 0
	while _start(k) + _open_for(k) < _time:
		if not _shut.has(k):
			expired += 1
		k += 1
	if expired > _missed:
		Sfx.play(&"task_miss")
	_missed = expired


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.PLASTER, Color(0.5, 0.44, 0.36))
	var open: Array[int] = []
	for k in _open_now():
		open.append(ORDER[k % ORDER.size()])
	for i in WINDOWS.size():
		var rect := _window_rect(i)
		MinigameArt.tile(self, rect.grow(12), MinigameArt.WALL, Color(0.5, 0.46, 0.42))
		draw_rect(rect, Color(0.22, 0.13, 0.06))
		if i in open and _left > 0:
			MinigameArt.glow(self, rect.get_center(), 80, Color(MinigameArt.CANDLE, 0.5))
			for side in [-1, 1]:
				var x := rect.position.x - 34 if side < 0 else rect.end.x + 4
				var shutter := Rect2(x, rect.position.y - 4, 30, rect.size.y + 8)
				MinigameArt.tile(self, shutter, MinigameArt.PLANKS, Color(0.55, 0.36, 0.22))
				draw_rect(shutter, MinigameArt.SHADOW, false, 2.0)
		else:
			for half in 2:
				var leaf := Rect2(
					rect.position + Vector2(half * rect.size.x / 2, 0),
					Vector2(rect.size.x / 2, rect.size.y)
				)
				MinigameArt.tile(self, leaf, MinigameArt.PLANKS, Color(0.55, 0.36, 0.22))
				draw_rect(leaf, MinigameArt.SHADOW, false, 2.0)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.3), size.x * 0.55)
	if _flash > 0.0:
		MinigameArt.caption(self, _flash_at + Vector2(-100, -70), 200, "Clac !", 24)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Volets fermés : %d" % _slammed, 18)


func dump_state() -> Dictionary:
	var windows := []
	for i in WINDOWS.size():
		windows.append(get_global_rect().position + _window_rect(i).get_center())
	var open := []
	for k in _open_now():
		open.append(ORDER[k % ORDER.size()])
	return {"left": _left, "slammed": _slammed, "missed": _missed, "open": open, "windows": windows}


func _start(k: int) -> float:
	return start_delay + interval * k


func _open_for(k: int) -> float:
	return lerpf(first_open, last_open, clampf(k / 8.0, 0.0, 1.0))


func _open_now() -> Array[int]:
	var open: Array[int] = []
	var k := 0
	while _start(k) <= _time:
		if not _shut.has(k) and _time <= _start(k) + _open_for(k):
			open.append(k)
		k += 1
	return open


func _window_rect(i: int) -> Rect2:
	var center: Vector2 = WINDOWS[i] * size
	return Rect2(center - WINDOW_SIZE / 2, WINDOW_SIZE)
