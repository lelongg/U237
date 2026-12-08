extends TaskMinigame

const BRONZE := Color(0.6, 0.45, 0.22)
const OIL := Color(0.95, 0.8, 0.35)
const SWING := 0.6

@export var period := 1.6
@export var window_seconds := 0.14

var _left := 0
var _time := 0.0
var _misses := 0
var _flash := 0.0
var _good := false


func _init() -> void:
	instruction = "La cloche se balance : touchez quand elle passe au plus bas pour huiler l'axe."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	_flash = 0.4
	_good = _off_center() <= window_seconds
	if not _good:
		_misses += 1
		Sfx.play(&"task_miss")
		return
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.36, 0.33, 0.3))
	var arch := Rect2(size.x * 0.68, size.y * 0.2, size.x * 0.2, size.y * 0.6)
	draw_rect(arch, Color(0.1, 0.12, 0.18))
	draw_circle(
		Vector2(arch.get_center().x, arch.position.y), arch.size.x / 2, Color(0.1, 0.12, 0.18)
	)
	var axle := Vector2(size.x / 2, size.y * 0.16)
	var beam := Rect2(Vector2(size.x * 0.2, axle.y - 12), Vector2(size.x * 0.6, 24))
	draw_rect(beam.grow(3), MinigameArt.SHADOW)
	MinigameArt.tile(self, beam, MinigameArt.DARK_PLANKS, Color(0.7, 0.52, 0.36))
	var angle := _angle()
	var down := Vector2.DOWN.rotated(angle)
	var mouth := axle + down * size.y * 0.62
	var side := down.orthogonal() * 70
	var bell := PackedVector2Array(
		[axle + down * 30 + side * 0.4, mouth + side, mouth - side, axle + down * 30 - side * 0.4]
	)
	MinigameArt.polygon(self, bell, MinigameArt.IRON, BRONZE.lightened(0.5))
	var lip := PackedVector2Array([mouth + side * 1.05, mouth - side * 1.05])
	draw_polyline(lip, BRONZE.darkened(0.3), 10.0, true)
	draw_line(axle + down * 40 + side * 0.2, mouth + side * 0.55, Color(1, 0.85, 0.55, 0.35), 6.0)
	draw_polyline(bell + PackedVector2Array([bell[0]]), BRONZE.darkened(0.4), 3.0, true)
	draw_circle(axle, 14, OIL if _off_center() <= window_seconds else Color(0.4, 0.4, 0.42))
	draw_arc(axle, 26, 0, TAU, 24, Color(1, 1, 1, 0.3), 2.0)
	MinigameArt.shade(self, size, axle, size.x * 0.4)
	if _flash > 0.0:
		var color := OIL if _good else Color(0.9, 0.25, 0.15)
		draw_circle(axle, 40, Color(color, _flash))


func dump_state() -> Dictionary:
	return {"left": _left, "misses": _misses, "off_center": snappedf(_off_center(), 0.01)}


func _angle() -> float:
	return SWING * sin(TAU * _time / period)


func _off_center() -> float:
	var half := period / 2
	var phase := fmod(_time, half)
	return minf(phase, half - phase)
