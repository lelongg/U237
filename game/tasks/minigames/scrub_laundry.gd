extends TaskMinigame

const STAINS := [Vector2(0.32, 0.4), Vector2(0.62, 0.34), Vector2(0.48, 0.68)]
const LINEN := Color(0.86, 0.84, 0.76)
const MUD := Color(0.36, 0.26, 0.16)
const STAIN_RADIUS := 56.0

@export var rub_pixels := 700.0

var _left := 0
var _dirt: Array[float] = []
var _last := Vector2.INF
var _washed := 0
var _bubbles: Array[Vector2] = []


func _init() -> void:
	instruction = "Frottez chaque tache du bout du doigt jusqu'à ce qu'elle parte."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	for i in STAINS.size():
		_dirt.append(1.0 if i >= steps_total - steps_left else 0.0)


func _gui_input(event: InputEvent) -> void:
	if _left <= 0:
		return
	if event is InputEventMouseButton:
		_last = event.position if event.pressed else Vector2.INF
		return
	if not (event is InputEventMouseMotion and _last != Vector2.INF):
		return
	var moved: float = event.position.distance_to(_last)
	_last = event.position
	for i in STAINS.size():
		if _dirt[i] <= 0.0 or event.position.distance_to(_stain_pos(i)) > STAIN_RADIUS + 20:
			continue
		_dirt[i] = maxf(0.0, _dirt[i] - moved / rub_pixels)
		_bubbles.append(event.position)
		if _bubbles.size() > 24:
			_bubbles.pop_front()
		if _dirt[i] <= 0.0:
			_washed += 1
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()
		return


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.46, 0.44, 0.42))
	var tub := Rect2(size.x * 0.12, size.y * 0.08, size.x * 0.76, size.y * 0.86)
	MinigameArt.tile(self, tub, MinigameArt.PLANKS, Color(0.55, 0.4, 0.28))
	var water := tub.grow(-18)
	draw_rect(water, Color(0.25, 0.35, 0.4))
	var sheet := water.grow(-24)
	draw_rect(Rect2(sheet.position + Vector2(6, 8), sheet.size), Color(0, 0, 0, 0.3))
	MinigameArt.tile(self, sheet, MinigameArt.CLOTH, LINEN)
	for i in STAINS.size():
		if _dirt[i] > 0.0:
			var at := _stain_pos(i)
			draw_circle(
				at, STAIN_RADIUS * (0.4 + 0.6 * _dirt[i]), Color(MUD, 0.85 * _dirt[i] + 0.1)
			)
			draw_circle(at + Vector2(18, -10), 20 * _dirt[i], Color(MUD.darkened(0.3), _dirt[i]))
	for bubble in _bubbles:
		draw_arc(bubble, 8, 0, TAU, 10, Color(1, 1, 1, 0.6), 2.0, true)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.3), size.x * 0.6)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Taches parties : %d" % _washed, 18)


func dump_state() -> Dictionary:
	var stains := []
	for i in STAINS.size():
		stains.append(get_global_rect().position + _stain_pos(i))
	var dirt := []
	for value in _dirt:
		dirt.append(snappedf(value, 0.01))
	return {"left": _left, "washed": _washed, "dirt": dirt, "stains": stains}


func _stain_pos(i: int) -> Vector2:
	return STAINS[i] * size
