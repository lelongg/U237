extends TaskMinigame

const ITEMS := [
	[0.3, true],
	[0.7, true],
	[0.5, false],
	[0.2, true],
	[0.8, true],
	[0.45, false],
	[0.6, true],
	[0.35, true],
	[0.75, false],
	[0.15, true],
	[0.55, true],
	[0.85, true],
]
const HERB := Color(0.45, 0.62, 0.3)
const MUSHROOM := Color(0.62, 0.3, 0.42)
const STONE := Color(0.55, 0.52, 0.48)

@export var start_delay := 0.5
@export var interval := 0.9
@export var fall_seconds := 1.6
@export var catch_half_width := 70.0

var mortar_x := 0.5
var _left := 0
var _time := 0.0
var _landed := 0
var _caught := 0
var _rotten := 0
var _flash := 0.0
var _flash_good := true


func _init() -> void:
	instruction = "Glissez le mortier sous les herbes qui tombent, évitez les champignons pourris."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	var press: bool = event is InputEventMouseButton and event.pressed
	var hold: bool = event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT
	if (press or hold) and size.x > 0.0:
		mortar_x = clampf(event.position.x / size.x, 0.05, 0.95)


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	while _left > 0 and _time >= _land_time(_landed):
		_land(ITEMS[_landed % ITEMS.size()])
		_landed += 1
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.PLASTER, Color(0.45, 0.4, 0.33))
	var table := Rect2(0, size.y * 0.9, size.x, size.y * 0.1)
	MinigameArt.tile(self, table, MinigameArt.DARK_PLANKS, Color(0.6, 0.48, 0.36))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.15), size.x * 0.55)
	if _left > 0:
		for k in range(_landed, _landed + 3):
			var t := _time - (_land_time(k) - fall_seconds)
			if t >= 0.0:
				var item: Array = ITEMS[k % ITEMS.size()]
				_draw_item(Vector2(item[0] * size.x, _bowl_y() * t / fall_seconds), item[1])
	_draw_mortar(Vector2(mortar_x * size.x, _bowl_y()))
	if _flash > 0.0:
		var text := "Dans le mortier !" if _flash_good else "Pourri !"
		MinigameArt.caption(self, Vector2(mortar_x * size.x - 120, _bowl_y() - 70), 240, text, 22)
	MinigameArt.caption(self, Vector2(0, 26), size.x, "Herbes : %d" % _caught, 18)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"caught": _caught,
		"rotten": _rotten,
		"landed": _landed,
		"mortar_x": snappedf(mortar_x, 0.01),
	}


func _land_time(k: int) -> float:
	return start_delay + interval * k + fall_seconds


func _bowl_y() -> float:
	return size.y * 0.8


func _land(item: Array) -> void:
	if absf(item[0] - mortar_x) * size.x > catch_half_width:
		return
	_flash = 0.5
	_flash_good = item[1]
	if not _flash_good:
		_rotten += 1
		Sfx.play(&"task_miss")
		return
	_caught += 1
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _draw_item(at: Vector2, good: bool) -> void:
	if good:
		for k in 3:
			var leaf := Vector2.from_angle(-PI / 2 + (k - 1) * 0.6) * 22
			draw_line(at, at + leaf, HERB.darkened(0.3), 3.0)
			draw_circle(at + leaf, 8, HERB.lightened(0.1 * k))
	else:
		draw_rect(Rect2(at + Vector2(-5, 0), Vector2(10, 16)), Color(0.85, 0.8, 0.7))
		draw_arc(at, 18, PI, TAU, 12, MUSHROOM, 12.0)
		draw_circle(at + Vector2(-6, -8), 3, Color(0.9, 0.9, 0.8))


func _draw_mortar(at: Vector2) -> void:
	var bowl := PackedVector2Array(
		[at + Vector2(-62, -10), at + Vector2(62, -10), at + Vector2(44, 40), at + Vector2(-44, 40)]
	)
	var shadow := PackedVector2Array()
	for p in bowl:
		shadow.append(p + Vector2(5, 6))
	draw_colored_polygon(shadow, Color(0, 0, 0, 0.45))
	MinigameArt.polygon(self, bowl, MinigameArt.ROCK, STONE.lightened(0.5))
	draw_line(at + Vector2(-62, -10), at + Vector2(62, -10), STONE.lightened(0.3), 4.0)
	draw_line(at + Vector2(30, -12), at + Vector2(70, -60), Color(0.5, 0.36, 0.22), 10.0)
