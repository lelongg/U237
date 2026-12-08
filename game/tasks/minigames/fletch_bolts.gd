extends TaskMinigame

const TARGET := PI * 1.5
const SHAFT := Color(0.55, 0.4, 0.24)
const FEATHER := Color(0.85, 0.82, 0.74)
const GLUE := Color(1.0, 0.8, 0.35)
const HEAD := Color(0.5, 0.5, 0.52)

@export var first_speed := 3.0
@export var speed_step := 0.6
@export var first_zone := 0.45
@export var zone_step := 0.05

var _left := 0
var _total := 1
var _glued := 0
var _misses := 0
var _turn := 0.0
var _flash := 0.0
var _flash_good := true


func _init() -> void:
	instruction = "Touchez quand la plume passe sur l'encoche dorée pour la coller droite."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_total = maxi(1, steps_total)
	_glued = steps_total - steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	_flash = 0.4
	_flash_good = in_zone()
	_turn = 0.0
	if not _flash_good:
		_misses += 1
		Sfx.play(&"task_miss")
		return
	_glued += 1
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	if _left > 0:
		_turn += delta * _speed()
	queue_redraw()


func in_zone() -> bool:
	return absf(angle_difference(_angle(), TARGET)) <= _zone()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.5, 0.4, 0.3))
	var bench := Rect2(0, size.y * 0.55, size.x * 0.58, size.y * 0.45)
	MinigameArt.tile(self, bench, MinigameArt.WOOD, Color(0.62, 0.48, 0.34))
	draw_line(bench.position, bench.position + Vector2(bench.size.x, 0), MinigameArt.SHADOW, 4.0)
	_draw_bolt(Vector2(size.x * 0.06, size.y * 0.42), size.x * 0.46)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.2), size.x * 0.55)
	_draw_dial(Vector2(size.x * 0.78, size.y * 0.5), minf(size.y * 0.36, 120.0))
	MinigameArt.caption(
		self, Vector2(0, size.y - 10), size.x * 0.58, "Plumes : %d / %d" % [_glued, _total], 18
	)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"glued": _glued,
		"misses": _misses,
		"angle": snappedf(_angle(), 0.01),
		"in_zone": in_zone(),
	}


func _speed() -> float:
	return first_speed + speed_step * _glued


func _zone() -> float:
	return maxf(0.15, first_zone - zone_step * _glued)


func _angle() -> float:
	return fposmod(_turn, TAU)


func _draw_bolt(at: Vector2, length: float) -> void:
	draw_line(at + Vector2(6, 8), at + Vector2(length + 6, 8), Color(0, 0, 0, 0.45), 12.0)
	draw_line(at, at + Vector2(length, 0), SHAFT, 10.0)
	draw_line(at + Vector2(0, -3), at + Vector2(length, -3), SHAFT.lightened(0.25), 2.0)
	var tip := at + Vector2(length, 0)
	draw_colored_polygon(
		PackedVector2Array([tip + Vector2(0, -12), tip + Vector2(34, 0), tip + Vector2(0, 12)]),
		HEAD
	)
	for i in _glued:
		var base := at + Vector2(14 + i * 22, 0)
		var up := -1.0 if i % 2 == 0 else 1.0
		draw_colored_polygon(
			PackedVector2Array(
				[
					base,
					base + Vector2(30, 0),
					base + Vector2(20, 26 * up),
					base + Vector2(-4, 22 * up)
				]
			),
			FEATHER.darkened(0.08 * (i % 3))
		)
		draw_line(base, base + Vector2(30, 0), FEATHER.darkened(0.4), 2.0)


func _draw_dial(center: Vector2, radius: float) -> void:
	draw_circle(center + Vector2(6, 8), radius + 10, Color(0, 0, 0, 0.5))
	draw_circle(center, radius + 10, Color(0.2, 0.14, 0.09))
	MinigameArt.glow(self, center, radius * 1.3, Color(MinigameArt.CANDLE, 0.18))
	draw_arc(center, radius, TARGET - _zone(), TARGET + _zone(), 16, GLUE, 16.0)
	draw_arc(center, radius, 0, TAU, 48, Color(0.55, 0.42, 0.25), 3.0, true)
	draw_circle(center, radius * 0.22, SHAFT)
	draw_circle(center, radius * 0.22, SHAFT.darkened(0.4), false, 3.0)
	if _flash > 0.0:
		var color := GLUE if _flash_good else Color(0.95, 0.25, 0.15)
		draw_arc(center, radius + 18, 0, TAU, 48, Color(color, _flash * 2.0), 6.0)
		var text := "Bien droite !" if _flash_good else "De travers !"
		MinigameArt.caption(self, center + Vector2(-110, -radius - 30), 220, text, 22)
	if _left <= 0:
		return
	var dir := Vector2.from_angle(_angle())
	var side := dir.orthogonal()
	var root := center + dir * radius * 0.25
	var tip := center + dir * radius * 0.95
	draw_colored_polygon(PackedVector2Array([root, tip + side * 14, tip, tip - side * 4]), FEATHER)
	draw_line(root, tip, FEATHER.darkened(0.4), 2.0)
