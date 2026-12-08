extends TaskMinigame

const WOOD := Color(0.5, 0.34, 0.2)
const STRING := Color(0.85, 0.8, 0.65)
const IRON := Color(0.5, 0.5, 0.52)
const NEXT := Color(1.0, 0.8, 0.35)

@export var gain := 0.14
@export var decay := 0.25

var tension := 0.0
var _left := 0
var _last_side := 0
var _cocked := 0
var _crank := 0.0
var _flash := 0.0


func _init() -> void:
	instruction = "Tapez à gauche, à droite, à gauche… le plus vite possible pour bander l'arbalète !"
	step_sound = &"shot"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	var side := -1 if event.position.x < size.x / 2 else 1
	if side == _last_side:
		return
	_last_side = side
	tension += gain
	_crank += 0.9
	if tension < 1.0:
		return
	tension = 0.0
	_cocked += 1
	_flash = 0.5
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if _left > 0:
		tension = maxf(0.0, tension - decay * delta)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.4, 0.36, 0.32))
	var bench := Rect2(size.x * 0.25, size.y * 0.1, size.x * 0.5, size.y * 0.9)
	MinigameArt.tile(self, bench, MinigameArt.DARK_PLANKS, Color(0.6, 0.48, 0.36))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.3), size.x * 0.5)
	var center := Vector2(size.x * 0.5, size.y * 0.5)
	_draw_crossbow(center)
	for side in [-1, 1]:
		_draw_crank(Vector2(size.x * (0.5 + 0.36 * side), size.y * 0.55), side)
	var gauge := Rect2(size.x * 0.3, size.y * 0.9, size.x * 0.4, 14)
	draw_rect(gauge, MinigameArt.SHADOW)
	draw_rect(Rect2(gauge.position, Vector2(gauge.size.x * tension, gauge.size.y)), NEXT)
	if _flash > 0.0:
		MinigameArt.caption(self, center + Vector2(-100, -size.y * 0.36), 200, "Clac !", 28)
	MinigameArt.caption(self, Vector2(0, 26), size.x, "Arbalètes bandées : %d" % _cocked, 18)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"tension": snappedf(tension, 0.01),
		"cocked": _cocked,
		"last_side": _last_side,
	}


func _draw_crossbow(center: Vector2) -> void:
	var stock := Rect2(center + Vector2(-14, -40), Vector2(28, size.y * 0.42))
	draw_rect(stock.grow(3), MinigameArt.SHADOW)
	MinigameArt.tile(self, stock, MinigameArt.WOOD, WOOD.lightened(0.6))
	var prow := center + Vector2(0, -40)
	var reach := 150.0
	var tips := [prow + Vector2(-reach, 20), prow + Vector2(reach, 20)]
	for tip: Vector2 in tips:
		draw_line(prow, tip, MinigameArt.SHADOW, 14.0)
		draw_line(prow, tip, IRON, 10.0)
	var nock := prow + Vector2(0, 30 + tension * size.y * 0.3)
	for tip: Vector2 in tips:
		draw_line(tip, nock, STRING, 2.0, true)
	draw_circle(nock, 6, IRON.lightened(0.3))


func _draw_crank(at: Vector2, side: int) -> void:
	var expected := _last_side != side
	MinigameArt.glow(self, at, 90, Color(NEXT, 0.35 if expected else 0.08))
	draw_circle(at, 44, MinigameArt.SHADOW)
	draw_arc(at, 40, 0, TAU, 32, IRON, 8.0, true)
	var arm := Vector2.from_angle(_crank * side) * 36
	draw_line(at, at + arm, IRON.lightened(0.2), 8.0)
	draw_circle(at + arm, 10, WOOD.lightened(0.3))
	MinigameArt.caption(self, at + Vector2(-80, 74), 160, "Gauche" if side < 0 else "Droite", 18)
