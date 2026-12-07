extends TaskMinigame

const PATHS := [
	[Vector2(0.14, 0.56), Vector2(0.74, 0.56)],
	[Vector2(0.74, 0.5), Vector2(0.72, 0.3), Vector2(0.66, 0.14)],
	[Vector2(0.74, 0.62), Vector2(0.72, 0.8), Vector2(0.66, 0.94)],
]
const SAMPLES := 16
const TOLERANCE := 44.0
const LOOKAHEAD := 4
const WOOD := Color(0.36, 0.24, 0.14)
const IRON := Color(0.45, 0.46, 0.48)
const STRING := Color(0.8, 0.75, 0.6)
const GREASE := Color(0.95, 0.8, 0.35)

var _path := 0
var _reach := 0
var _points := PackedVector2Array()


func _init() -> void:
	instruction = "Suivez du doigt la ligne pointillée pour graisser chaque pièce."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_path = steps_total - steps_left
	_sample()


func _gui_input(event: InputEvent) -> void:
	if _path >= PATHS.size() or _points.is_empty():
		return
	var drawing: bool = (
		(event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT)
		or (event is InputEventMouseButton and event.pressed)
	)
	if not drawing:
		return
	var last := mini(_reach + LOOKAHEAD, _points.size() - 1)
	for i in range(last, _reach - 1, -1):
		if _points[i].distance_to(event.position) <= TOLERANCE:
			_reach = i
			break
	if _reach == _points.size() - 1:
		_path += 1
		_reach = 0
		stepped.emit()
		if _path >= PATHS.size():
			finished.emit()
		else:
			_sample()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _path < PATHS.size():
		_sample()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.4, 0.3, 0.22))
	var cloth := Rect2(Vector2(0.06, 0.08) * size, Vector2(0.78, 0.9) * size)
	MinigameArt.tile(self, cloth, MinigameArt.CLOTH, Color(0.55, 0.45, 0.34))
	var stock := Rect2(Vector2(0.1, 0.52) * size, Vector2(0.66, 0.08) * size)
	var butt := Rect2(Vector2(0.1, 0.5) * size, Vector2(0.12, 0.16) * size)
	for part in [stock, butt]:
		draw_rect(part.grow(4).grow_individual(0, 0, 4, 6), Color(0, 0, 0, 0.45))
	MinigameArt.tile(self, stock, MinigameArt.WOOD, WOOD.lightened(0.7))
	MinigameArt.tile(self, butt, MinigameArt.WOOD, WOOD.lightened(0.4))
	draw_rect(stock, MinigameArt.SHADOW, false, 2.0)
	var tip_up := PATHS[1][2] as Vector2 * size
	var tip_down := PATHS[2][2] as Vector2 * size
	var prow := Vector2(0.74, 0.56) * size
	var bow := PackedVector2Array([tip_up, prow, tip_down])
	draw_polyline(bow, MinigameArt.SHADOW, 16.0, true)
	draw_polyline(bow, IRON, 12.0, true)
	draw_polyline(bow, IRON.lightened(0.3), 3.0, true)
	draw_line(tip_up, Vector2(0.4, 0.56) * size, STRING, 2.0, true)
	draw_line(tip_down, Vector2(0.4, 0.56) * size, STRING, 2.0, true)
	for done in _path:
		var line := _scaled(done)
		draw_polyline(line, GREASE, 8.0, true)
	MinigameArt.shade(self, size, Vector2(0.45, 0.4) * size, size.x * 0.5)
	if _path >= PATHS.size() or _points.is_empty():
		return
	for i in _points.size():
		var color := GREASE if i <= _reach else Color(1, 1, 1, 0.55)
		draw_circle(_points[i], 6.0 if i <= _reach else 4.0, color)
	draw_circle(_points[0], 16.0, Color(GREASE, 0.5))


func dump_state() -> Dictionary:
	var at := get_global_rect().position
	var path := []
	for p in _points:
		path.append(at + p)
	return {"path": _path, "reach": _reach, "points": path}


func _scaled(index: int) -> PackedVector2Array:
	var line := PackedVector2Array()
	for p: Vector2 in PATHS[index]:
		line.append(p * size)
	return line


func _sample() -> void:
	_points.clear()
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var line := _scaled(_path)
	var curve := Curve2D.new()
	for p in line:
		curve.add_point(p)
	var length := curve.get_baked_length()
	for i in SAMPLES:
		_points.append(curve.sample_baked(length * i / (SAMPLES - 1)))
