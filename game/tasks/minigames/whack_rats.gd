extends TaskMinigame

const HOLES := [
	Vector2(0.2, 0.42),
	Vector2(0.8, 0.42),
	Vector2(0.32, 0.8),
	Vector2(0.68, 0.8),
	Vector2(0.5, 0.88),
]
const ORDER := [0, 3, 1, 4, 2, 1, 0, 3, 4, 2]
const FUR := Color(0.36, 0.3, 0.27)

@export var start_delay := 1.0
@export var interval := 0.75
@export var stay_seconds := 1.1

var _left := 0
var _time := 0.0
var _hit := {}
var _bonked := 0
var _escaped := 0
var _stars: Array[Dictionary] = []


func _init() -> void:
	instruction = "Des rats sortent des trous autour du puits : touchez-les pour les renvoyer."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	for k in _out_now():
		var at := _hole_pos(ORDER[k % ORDER.size()]) + Vector2(0, -24)
		if event.position.distance_to(at) <= 60.0:
			_hit[k] = true
			_bonked += 1
			_stars.append({"at": at, "age": 0.0})
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()
			return


func _process(delta: float) -> void:
	_time += delta
	for star in _stars:
		star.age += delta
	_stars = _stars.filter(func(star: Dictionary) -> bool: return star.age < 0.5)
	if _left > 0:
		var gone := 0
		var k := 0
		while _start(k) + stay_seconds < _time:
			if not _hit.has(k):
				gone += 1
			k += 1
		if gone > _escaped:
			Sfx.play(&"task_miss")
		_escaped = gone
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.46, 0.43, 0.4))
	var well := Vector2(size.x * 0.5, size.y * 0.4)
	draw_circle(well + Vector2(6, 10), 110, Color(0, 0, 0, 0.4))
	draw_circle(well, 110, Color(0.62, 0.6, 0.56))
	draw_circle(well, 84, Color(0.04, 0.05, 0.06))
	draw_arc(well, 97, 0, TAU, 40, Color(0.45, 0.43, 0.4), 6.0, true)
	var out := []
	for k in _out_now():
		out.append(ORDER[k % ORDER.size()])
	for i in HOLES.size():
		var at := _hole_pos(i)
		draw_circle(at, 34, Color(0.05, 0.04, 0.03))
		if i in out and _left > 0:
			_draw_rat(at + Vector2(0, -24))
	for star in _stars:
		MinigameArt.caption(self, star.at + Vector2(-60, -40 - star.age * 60), 120, "Paf !", 22)
	MinigameArt.shade(self, size, well, size.x * 0.6)
	var text := "Rats chassés : %d" % _bonked
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, text, 18)


func dump_state() -> Dictionary:
	var holes := []
	for i in HOLES.size():
		holes.append(get_global_rect().position + _hole_pos(i) + Vector2(0, -24))
	var out := []
	for k in _out_now():
		out.append(ORDER[k % ORDER.size()])
	return {"left": _left, "bonked": _bonked, "escaped": _escaped, "out": out, "holes": holes}


func _draw_rat(at: Vector2) -> void:
	draw_circle(at + Vector2(0, 10), 30, FUR)
	draw_circle(at + Vector2(0, -16), 20, FUR.lightened(0.1))
	for side in [-1, 1]:
		draw_circle(at + Vector2(side * 16, -32), 9, Color(0.75, 0.55, 0.5))
		draw_circle(at + Vector2(side * 7, -18), 4, Color(0.9, 0.2, 0.15))
	draw_circle(at + Vector2(0, -4), 4, Color(0.85, 0.6, 0.6))


func _start(k: int) -> float:
	return start_delay + interval * k


func _out_now() -> Array[int]:
	var out: Array[int] = []
	var k := 0
	while _start(k) <= _time:
		if not _hit.has(k) and _time <= _start(k) + stay_seconds:
			out.append(k)
		k += 1
	return out


func _hole_pos(i: int) -> Vector2:
	return HOLES[i] * size
