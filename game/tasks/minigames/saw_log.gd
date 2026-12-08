extends TaskMinigame

const BARK := Color(0.45, 0.32, 0.2)
const STEEL := Color(0.62, 0.64, 0.68)

@export var stroke_pixels := 120.0
@export var strokes_per_log := 4

var _left := 0
var _sawing := false
var _last_x := 0.0
var _travel := 0.0
var _direction := 0
var _strokes := 0
var _cut := 0
var _saw_x := 0.0
var _dust: Array[Dictionary] = []


func _init() -> void:
	instruction = "Faites aller et venir la scie du doigt, en grands gestes, pour couper la bûche."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if _left <= 0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_sawing = event.pressed and absf(event.position.y - size.y * 0.42) < 110.0
		_last_x = event.position.x
		_travel = 0.0
		_direction = 0
		return
	if not (event is InputEventMouseMotion and _sawing):
		return
	var dx: float = event.position.x - _last_x
	_last_x = event.position.x
	_saw_x = clampf(_saw_x + dx, -160.0, 160.0)
	var direction := int(signf(dx))
	if direction == 0:
		return
	if direction != _direction:
		_direction = direction
		_travel = 0.0
	_travel += absf(dx)
	if _travel >= stroke_pixels:
		_travel = -INF
		_stroke()


func _process(delta: float) -> void:
	for grain in _dust:
		grain.at += grain.v * delta
		grain.v.y += 600.0 * delta
		grain.age += delta
	_dust = _dust.filter(func(grain: Dictionary) -> bool: return grain.age < 0.8)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.44, 0.4, 0.36))
	var cut := Vector2(size.x * 0.5, size.y * 0.62)
	for side in [-1, 1]:
		var trestle := Rect2(cut.x + side * 220 - 14, cut.y, 28, size.y * 0.36)
		MinigameArt.tile(self, trestle, MinigameArt.WOOD, Color(0.6, 0.45, 0.3))
	var log_rect := Rect2(size.x * 0.12, cut.y - 50, size.x * 0.76, 100)
	draw_rect(Rect2(log_rect.position + Vector2(6, 8), log_rect.size), Color(0, 0, 0, 0.4))
	MinigameArt.tile(self, log_rect, MinigameArt.BARK, BARK.lightened(0.4))
	var depth := float(_strokes) / strokes_per_log
	draw_rect(
		Rect2(cut.x - 4, log_rect.position.y, 8, log_rect.size.y * depth), Color(0.1, 0.06, 0.03)
	)
	var blade_y := log_rect.position.y + log_rect.size.y * depth - 10
	var blade := Rect2(cut.x - 200 + _saw_x, blade_y - 30, 400, 40)
	MinigameArt.tile(self, blade, MinigameArt.IRON, STEEL)
	for i in 20:
		var tooth := Vector2(blade.position.x + i * 20, blade.end.y)
		draw_colored_polygon(
			PackedVector2Array([tooth, tooth + Vector2(10, 10), tooth + Vector2(20, 0)]), STEEL
		)
	var handle := Rect2(blade.end.x, blade.position.y - 20, 60, 70)
	MinigameArt.tile(self, handle, MinigameArt.WOOD, Color(0.7, 0.5, 0.3))
	for grain in _dust:
		draw_circle(grain.at, 4, Color(0.85, 0.7, 0.45, 1.0 - grain.age))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.35), size.x * 0.6)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Bûches coupées : %d" % _cut, 18)


func dump_state() -> Dictionary:
	return {"left": _left, "cut": _cut, "strokes": _strokes}


func _stroke() -> void:
	_strokes += 1
	Sfx.play(&"task_hit")
	for i in 6:
		var at := Vector2(size.x * 0.5, size.y * 0.62)
		_dust.append({"at": at, "v": Vector2((i - 2.5) * 60.0, -200.0 - i * 20.0), "age": 0.0})
	if _strokes < strokes_per_log:
		return
	_strokes = 0
	_cut += 1
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()
