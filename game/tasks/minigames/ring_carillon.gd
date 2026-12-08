extends TaskMinigame

const BELLS := [0.25, 0.5, 0.75]
const TUNE := [1, 0, 2, 1, 1, 2, 0, 1, 2, 0, 2, 1]
const BRONZE := Color(0.72, 0.5, 0.22)
const NOTE := Color(1.0, 0.86, 0.5)
const BELL_Y := 0.78
const TOP_Y := 0.08

@export var start_delay := 0.6
@export var interval := 0.75
@export var fall_seconds := 1.6
@export var window_seconds := 0.22

var _left := 0
var _time := 0.0
var _played := {}
var _hits := 0
var _misses := 0
var _ring := [0.0, 0.0, 0.0]
var _bad := [0.0, 0.0, 0.0]


func _init() -> void:
	instruction = "Touchez chaque cloche quand sa note l'atteint pour rejouer l'air."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	for bell in BELLS.size():
		if not _bell_rect(bell).grow(20).has_point(event.position):
			continue
		var k := _note_near(bell)
		if k < 0:
			_misses += 1
			_bad[bell] = 0.4
			Sfx.play(&"task_miss")
			return
		_played[k] = true
		_hits += 1
		_ring[bell] = 0.5
		_left -= 1
		stepped.emit()
		if _left == 0:
			finished.emit()
		return


func _process(delta: float) -> void:
	_time += delta
	for i in BELLS.size():
		_ring[i] = maxf(0.0, _ring[i] - delta)
		_bad[i] = maxf(0.0, _bad[i] - delta)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.34, 0.31, 0.29))
	var beam := Rect2(0, size.y * 0.56, size.x, 22)
	draw_rect(beam.grow(3), MinigameArt.SHADOW)
	MinigameArt.tile(self, beam, MinigameArt.DARK_PLANKS, Color(0.7, 0.52, 0.36))
	for bell in BELLS.size():
		var x: float = BELLS[bell] * size.x
		draw_line(Vector2(x, size.y * TOP_Y), Vector2(x, size.y * BELL_Y), Color(1, 1, 1, 0.08), 30)
	if _left > 0:
		var k := 0
		while _arrival(k) - fall_seconds <= _time:
			var late := _time - _arrival(k)
			if not _played.has(k) and late < 0.4:
				var bell: int = TUNE[k % TUNE.size()]
				var y := lerpf(size.y * TOP_Y, size.y * BELL_Y, 1.0 - (-late / fall_seconds))
				var at := Vector2(BELLS[bell] * size.x, y)
				MinigameArt.glow(self, at, 46, Color(NOTE, 0.5))
				draw_circle(at, 14, NOTE)
				draw_line(at + Vector2(12, 0), at + Vector2(12, -36), NOTE, 4)
			k += 1
	for bell in BELLS.size():
		_draw_bell(bell)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.7), size.x * 0.55)
	var text := "Notes justes : %d" % _hits
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, text, 18)


func dump_state() -> Dictionary:
	var bells := []
	for bell in BELLS.size():
		bells.append(get_global_rect().position + _bell_rect(bell).get_center())
	return {"left": _left, "hits": _hits, "misses": _misses, "bells": bells}


func _draw_bell(bell: int) -> void:
	var rect := _bell_rect(bell)
	var swing: float = sin(_ring[bell] * 30.0) * _ring[bell] * 0.3
	var top := Vector2(rect.get_center().x, rect.position.y)
	var down := Vector2.DOWN.rotated(swing)
	var side := down.orthogonal() * rect.size.x / 2
	var mouth := top + down * rect.size.y
	var shape := PackedVector2Array(
		[top + side * 0.45, mouth + side, mouth - side, top - side * 0.45]
	)
	var tint := BRONZE.lightened(0.5)
	if _bad[bell] > 0.0:
		tint = Color(0.9, 0.35, 0.25)
	MinigameArt.polygon(self, shape, MinigameArt.IRON, tint)
	draw_polyline(shape + PackedVector2Array([shape[0]]), BRONZE.darkened(0.45), 3.0, true)
	if _ring[bell] > 0.0:
		MinigameArt.glow(self, rect.get_center(), 110, Color(MinigameArt.CANDLE, _ring[bell]))


func _arrival(k: int) -> float:
	return start_delay + fall_seconds + interval * k


func _note_near(bell: int) -> int:
	var k := 0
	while _arrival(k) - window_seconds <= _time:
		if (
			not _played.has(k)
			and TUNE[k % TUNE.size()] == bell
			and absf(_arrival(k) - _time) <= window_seconds
		):
			return k
		k += 1
	return -1


func _bell_rect(bell: int) -> Rect2:
	var center := Vector2(BELLS[bell] * size.x, size.y * BELL_Y)
	return Rect2(center - Vector2(55, 45), Vector2(110, 90))
