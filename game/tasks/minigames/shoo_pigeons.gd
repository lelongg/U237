extends TaskMinigame

const PERCHES := [0.14, 0.32, 0.5, 0.68, 0.86]
const ORDER := [2, 0, 4, 1, 3, 2, 4, 0, 3, 1]
const FEATHER := Color(0.6, 0.6, 0.66)
const BEAM_Y := 0.5

@export var start_delay := 0.4
@export var interval := 0.9
@export var stay_seconds := 2.4
@export var swipe_pixels := 24.0

var _left := 0
var _time := 0.0
var _gone := {}
var _flying: Array[Dictionary] = []
var _shooed := 0
var _soiled := 0
var _press_at := Vector2.ZERO
var _pressed := false


func _init() -> void:
	instruction = "Balayez du doigt les pigeons posés sur la poutre avant qu'ils salissent la cloche."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if _left <= 0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_pressed = event.pressed
		_press_at = event.position
	elif event is InputEventMouseMotion and _pressed:
		if event.position.distance_to(_press_at) < swipe_pixels:
			return
		for k in _perched():
			var at := _perch_pos(ORDER[k % ORDER.size()])
			if _segment_distance(at, _press_at, event.position) <= 46.0:
				_shoo(k, at, (event.position - _press_at).normalized())
				if _left <= 0:
					return
		_press_at = event.position


func _process(delta: float) -> void:
	_time += delta
	for bird in _flying:
		bird.at += bird.dir * 700.0 * delta + Vector2(0, -240) * delta
		bird.age += delta
	_flying = _flying.filter(func(bird: Dictionary) -> bool: return bird.age < 1.0)
	if _left > 0:
		var k := 0
		while _land(k) + stay_seconds < _time:
			if not _gone.has(k):
				_gone[k] = false
				_soiled += 1
				Sfx.play(&"task_miss")
			k += 1
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.34, 0.31, 0.29))
	var opening := Rect2(size.x * 0.08, size.y * 0.06, size.x * 0.84, size.y * 0.36)
	draw_rect(opening, Color(0.2, 0.24, 0.32))
	var bell_top := Vector2(size.x / 2, size.y * BEAM_Y + 20)
	var bell := PackedVector2Array(
		[
			bell_top + Vector2(-50, 10),
			bell_top + Vector2(-130, 210),
			bell_top + Vector2(130, 210),
			bell_top + Vector2(50, 10),
		]
	)
	MinigameArt.polygon(self, bell, MinigameArt.IRON, Color(0.86, 0.68, 0.42))
	for i in _soiled:
		var spot := bell_top + Vector2(-60 + (i * 47) % 120, 60 + (i * 31) % 110)
		draw_circle(spot, 7, Color(0.92, 0.9, 0.84))
	var beam := Rect2(0, size.y * BEAM_Y, size.x, 24)
	draw_rect(beam.grow(3), MinigameArt.SHADOW)
	MinigameArt.tile(self, beam, MinigameArt.DARK_PLANKS, Color(0.7, 0.52, 0.36))
	if _left > 0:
		for k in _perched():
			var drop := clampf((_time - _land(k)) / 0.25, 0.0, 1.0)
			var at := _perch_pos(ORDER[k % ORDER.size()]) + Vector2(0, -80 * (1.0 - drop))
			_draw_pigeon(at, 1.0)
	for bird in _flying:
		_draw_pigeon(bird.at, 1.0 - bird.age)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.25), size.x * 0.6)
	var text := "Pigeons chassés : %d" % _shooed
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, text, 18)


func dump_state() -> Dictionary:
	var perches := []
	for i in PERCHES.size():
		perches.append(get_global_rect().position + _perch_pos(i))
	var perched := []
	for k in _perched():
		perched.append(ORDER[k % ORDER.size()])
	return {
		"left": _left,
		"shooed": _shooed,
		"soiled": _soiled,
		"perched": perched,
		"perches": perches,
	}


func _shoo(k: int, at: Vector2, dir: Vector2) -> void:
	_gone[k] = true
	_flying.append({"at": at, "dir": dir, "age": 0.0})
	_shooed += 1
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _draw_pigeon(at: Vector2, alpha: float) -> void:
	var body := Color(FEATHER, alpha)
	draw_circle(at + Vector2(3, 4), 22, Color(0, 0, 0, 0.4 * alpha))
	draw_circle(at, 22, body)
	draw_circle(at + Vector2(18, -18), 12, body.lightened(0.1))
	draw_circle(at + Vector2(22, -20), 3, Color(0.1, 0.05, 0.02, alpha))
	var beak := PackedVector2Array(
		[at + Vector2(28, -18), at + Vector2(38, -14), at + Vector2(28, -12)]
	)
	draw_colored_polygon(beak, Color(0.8, 0.6, 0.3, alpha))
	var wing := PackedVector2Array(
		[at + Vector2(-20, -4), at + Vector2(10, -6), at + Vector2(-14, 14)]
	)
	draw_colored_polygon(wing, Color(0.42, 0.44, 0.52, alpha))


func _land(k: int) -> float:
	return start_delay + interval * k


func _perched() -> Array[int]:
	var perched: Array[int] = []
	var k := 0
	while _land(k) <= _time:
		if not _gone.has(k):
			perched.append(k)
		k += 1
	return perched


func _perch_pos(i: int) -> Vector2:
	return Vector2(PERCHES[i] * size.x, size.y * BEAM_Y - 20)


func _segment_distance(point: Vector2, from: Vector2, to: Vector2) -> float:
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, from, to))
