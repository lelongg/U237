extends TaskMinigame

const ZONES := [Vector2(0.62, 0.8), Vector2(0.7, 0.86), Vector2(0.55, 0.7), Vector2(0.74, 0.88)]
const STEEL := Color(0.55, 0.56, 0.6)
const GOOD := Color(0.45, 0.75, 0.35)

@export var fill_seconds := 1.3

var _left := 0
var _round := 0
var _holding := false
var _tension := 0.0
var _armed := 0
var _misses := 0
var _flash := 0.0
var _flash_good := true


func _init() -> void:
	instruction = "Appuyez pour tendre le ressort et relâchez dans la zone verte."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_round = steps_total - steps_left


func _gui_input(event: InputEvent) -> void:
	if _left <= 0:
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if event.pressed:
		_holding = true
		_tension = 0.0
	elif _holding:
		_holding = false
		_release()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if _holding:
		_tension += delta / fill_seconds
		if _tension >= 1.0:
			_holding = false
			_fail()
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.ROCK, Color(0.46, 0.42, 0.38))
	var ground := Rect2(0, size.y * 0.62, size.x, size.y * 0.38)
	MinigameArt.tile(self, ground, MinigameArt.COBBLES, Color(0.4, 0.36, 0.32))
	MinigameArt.glow(
		self, Vector2(size.x * 0.12, size.y * 0.2), 160, Color(MinigameArt.CANDLE, 0.5)
	)
	_draw_trap(Vector2(size.x * 0.42, size.y * 0.7))
	_draw_gauge(Rect2(size.x * 0.78, size.y * 0.1, 48, size.y * 0.74))
	MinigameArt.shade(self, size, Vector2(size.x * 0.12, size.y * 0.2), size.x * 0.75)
	if _flash > 0.0:
		var text := "Clac, armé !" if _flash_good else "Raté, le ressort lâche"
		MinigameArt.caption(self, Vector2(0, size.y * 0.3), size.x * 0.7, text, 24)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Pièges armés : %d" % _armed, 18)


func dump_state() -> Dictionary:
	var zone := _zone()
	return {
		"left": _left,
		"armed": _armed,
		"misses": _misses,
		"tension": snappedf(_tension, 0.01),
		"zone": [zone.x, zone.y],
	}


func _release() -> void:
	var zone := _zone()
	if _tension < zone.x or _tension > zone.y:
		_fail()
		return
	_armed += 1
	_round += 1
	_tension = 0.0
	_flash = 0.6
	_flash_good = true
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _fail() -> void:
	_misses += 1
	_tension = 0.0
	_flash = 0.6
	_flash_good = false
	Sfx.play(&"task_miss")


func _zone() -> Vector2:
	return ZONES[_round % ZONES.size()]


func _draw_trap(center: Vector2) -> void:
	var open := _tension if _holding else (1.0 if _flash > 0.0 and _flash_good else 0.0)
	draw_circle(center + Vector2(6, 10), 120, Color(0, 0, 0, 0.35))
	var plate := Rect2(center - Vector2(36, 14), Vector2(72, 28))
	MinigameArt.tile(self, plate, MinigameArt.IRON, STEEL)
	for side in [-1, 1]:
		var angle: float = lerpf(0.15, 1.45, open) * side
		var hinge := center + Vector2(0, 6)
		var jaw := PackedVector2Array()
		for i in 9:
			var a: float = -PI / 2 + angle + side * (PI / 2) * i / 8.0
			jaw.append(hinge + Vector2.from_angle(a) * Vector2(110, 70))
		draw_polyline(jaw, STEEL.darkened(0.3), 10.0, true)
		draw_polyline(jaw, STEEL.lightened(0.2), 4.0, true)
		for i in range(1, 8, 2):
			var tip := jaw[i]
			var inward := (hinge - tip).normalized() * 16
			draw_colored_polygon(
				PackedVector2Array(
					[tip - inward.orthogonal() * 0.4, tip + inward, tip + inward.orthogonal() * 0.4]
				),
				STEEL.lightened(0.3)
			)
	var spring := center + Vector2(-150, 10)
	var coils := 8
	var length := lerpf(110.0, 40.0, open)
	var line := PackedVector2Array()
	for i in coils * 2 + 1:
		line.append(spring + Vector2(length * i / (coils * 2.0), 12 if i % 2 else -12))
	draw_polyline(line, STEEL.lightened(0.1), 4.0, true)


func _draw_gauge(rect: Rect2) -> void:
	draw_rect(rect.grow(4), MinigameArt.SHADOW)
	MinigameArt.tile(self, rect, MinigameArt.DARK_PLANKS, Color(0.5, 0.4, 0.3))
	var zone := _zone()
	var green := Rect2(
		rect.position.x,
		rect.end.y - rect.size.y * zone.y,
		rect.size.x,
		rect.size.y * (zone.y - zone.x)
	)
	draw_rect(green, Color(GOOD, 0.75))
	var level := rect.end.y - rect.size.y * clampf(_tension, 0.0, 1.0)
	draw_rect(
		Rect2(rect.position.x, level, rect.size.x, rect.end.y - level),
		Color(MinigameArt.CANDLE, 0.45)
	)
	draw_line(Vector2(rect.position.x - 10, level), Vector2(rect.end.x + 10, level), Color.WHITE, 4)
	draw_rect(rect, Color(0.08, 0.05, 0.03), false, 3.0)
