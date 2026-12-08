extends TaskMinigame

const KEYS := [
	[0, 2, 1, 2],
	[2, 0, 2, 1],
	[1, 1, 0, 2],
	[2, 1, 2, 0],
	[0, 1, 2, 1],
	[1, 2, 0, 0],
	[2, 2, 1, 0],
	[0, 0, 2, 2],
]
const ANSWERS := [2, 0, 3, 1, 2, 3]
const SLOTS := [0.2, 0.4, 0.6, 0.8]
const BRASS := Color(0.78, 0.6, 0.3)
const TOOTH := 14.0

var _left := 0
var _round := 0
var _misses := 0
var _flash := 0.0
var _flash_good := true
var _flash_slot := 0


func _init() -> void:
	instruction = "Trouvez la clé dont les dents épousent la serrure."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_round = steps_total - steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0:
		return
	var slot := _slot_at(event.position)
	if slot < 0:
		return
	_flash = 0.4
	_flash_slot = slot
	_flash_good = slot == answer()
	if not _flash_good:
		_misses += 1
		Sfx.play(&"task_miss")
		return
	_left -= 1
	_round += 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	queue_redraw()


func answer() -> int:
	return ANSWERS[_round % ANSWERS.size()]


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.5, 0.4, 0.3))
	var plate := Rect2(size.x * 0.38, size.y * 0.06, size.x * 0.24, size.y * 0.4)
	draw_rect(plate.grow(4), MinigameArt.SHADOW)
	MinigameArt.tile(self, plate, MinigameArt.IRON, Color(0.5, 0.48, 0.46))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.2), size.x * 0.55)
	if _left > 0:
		_draw_lock(plate.get_center(), _key(answer()))
		for i in SLOTS.size():
			var lift := -8.0 if _flash > 0.0 and i == _flash_slot else 0.0
			_draw_key(
				_slot_center(i) + Vector2(0, lift), _key(i), i == _flash_slot and _flash > 0.0
			)
	if _flash > 0.0:
		var text := "Ça tourne !" if _flash_good else "Elle bloque"
		MinigameArt.caption(self, Vector2(0, size.y * 0.52), size.x, text, 22)


func dump_state() -> Dictionary:
	var centers := []
	for i in SLOTS.size():
		centers.append(get_global_rect().position + _slot_center(i))
	return {"left": _left, "round": _round, "answer": answer(), "misses": _misses, "keys": centers}


func _key(i: int) -> Array:
	return KEYS[(_round * 3 + i) % KEYS.size()]


func _slot_center(i: int) -> Vector2:
	return Vector2(SLOTS[i] * size.x, size.y * 0.78)


func _slot_at(at: Vector2) -> int:
	for i in SLOTS.size():
		if absf(at.x - _slot_center(i).x) < 70 and absf(at.y - _slot_center(i).y) < 80:
			return i
	return -1


func _draw_lock(center: Vector2, teeth: Array) -> void:
	draw_circle(center + Vector2(0, -30), 16, MinigameArt.SHADOW)
	var slot := Rect2(center + Vector2(-8, -30), Vector2(16, 60))
	draw_rect(slot, MinigameArt.SHADOW)
	for t in teeth.size():
		var notch := Rect2(center + Vector2(8, -24 + t * 14), Vector2(6 + teeth[t] * TOOTH, 10))
		draw_rect(notch, Color(MinigameArt.CANDLE, 0.85))


func _draw_key(at: Vector2, teeth: Array, lit: bool) -> void:
	var color := BRASS.lightened(0.25) if lit else BRASS
	draw_circle(at + Vector2(3, -46), 24, Color(0, 0, 0, 0.4))
	draw_arc(at + Vector2(0, -50), 20, 0, TAU, 24, color, 8.0, true)
	draw_rect(Rect2(at + Vector2(-5, -30), Vector2(10, 90)), color)
	for t in teeth.size():
		draw_rect(Rect2(at + Vector2(5, 14 + t * 12), Vector2(4 + teeth[t] * TOOTH, 9)), color)
