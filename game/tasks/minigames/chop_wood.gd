extends TaskMinigame

const BARK := Color(0.35, 0.24, 0.14)
const CRACK := Color(0.2, 0.12, 0.06)
const MIN_SWIPE := 140.0
const MAX_TILT := 0.45

var _left := 0
var _split := 0.0
var _press := Vector2.INF
var _weak := 0


func _init() -> void:
	instruction = "Abattez la hache : glissez vite du haut vers le bas, le long de la fente."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_press = event.position
		return
	if _press == Vector2.INF or _left <= 0:
		return
	var swipe: Vector2 = event.position - _press
	_press = Vector2.INF
	var tilt := absf(swipe.angle_to(Vector2.DOWN))
	if swipe.length() < MIN_SWIPE or tilt > MAX_TILT:
		_weak += 1
		Sfx.play(&"task_miss")
		return
	_split = 0.4
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_split = maxf(0.0, _split - delta)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.45, 0.42, 0.38))
	var center := Vector2(size.x / 2, size.y * 0.62)
	var block := Rect2(center + Vector2(-150, 40), Vector2(300, size.y * 0.3))
	MinigameArt.tile(self, block, MinigameArt.BARK, Color(0.7, 0.6, 0.5))
	draw_rect(Rect2(block.position, Vector2(block.size.x, 10)), Color(0.55, 0.42, 0.28))
	if _left > 0:
		var gap := 60.0 * _split / 0.4
		for side: float in [-1.0, 1.0]:
			var half := center + Vector2(side * (gap + 45), 0)
			var outer := Rect2(half + Vector2(-45, -110), Vector2(90, 150))
			MinigameArt.tile(self, outer, MinigameArt.BARK)
			MinigameArt.tile(self, outer.grow(-9), MinigameArt.WOOD, Color(1.0, 0.82, 0.6))
		draw_line(center + Vector2(0, -100), center + Vector2(0, 30), CRACK, 4.0)
		for k in 6:
			var y := size.y * 0.06 + k * 18.0
			draw_line(
				Vector2(center.x, y), Vector2(center.x, y + 9), Color(MinigameArt.INK, 0.5), 3.0
			)
		draw_colored_polygon(
			PackedVector2Array(
				[
					Vector2(center.x - 10, size.y * 0.3),
					Vector2(center.x + 10, size.y * 0.3),
					Vector2(center.x, size.y * 0.3 + 16)
				]
			),
			Color(MinigameArt.INK, 0.6)
		)
	MinigameArt.shade(self, size, center + Vector2(0, -80), size.x * 0.5)


func dump_state() -> Dictionary:
	return {"left": _left, "weak": _weak}
