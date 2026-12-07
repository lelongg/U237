extends TaskMinigame

const SLOTS := [
	Vector2(0.38, 0.3),
	Vector2(0.5, 0.25),
	Vector2(0.62, 0.3),
	Vector2(0.38, 0.68),
	Vector2(0.5, 0.75),
	Vector2(0.62, 0.68),
]
const PATTERN := [true, false, true, false, false, true]
const WOOD := Color(0.17, 0.12, 0.08)
const WOOD_LINE := Color(0.11, 0.08, 0.05)

var _stones: Array[OreStone] = []
var _chest: SortZone
var _heap: SortZone
var _mistakes := 0


func _init() -> void:
	instruction = "Les pierres qui luisent au coffre de plomb, les autres au tas."


func begin(steps_left: int, steps_total: int) -> void:
	_chest = SortZone.new(true, "Coffre de plomb")
	_chest.anchor_left = 0.02
	_chest.anchor_right = 0.27
	_chest.anchor_top = 0.15
	_chest.anchor_bottom = 0.98
	add_child(_chest)
	_heap = SortZone.new(false, "Tas de cailloux")
	_heap.anchor_left = 0.73
	_heap.anchor_right = 0.98
	_heap.anchor_top = 0.15
	_heap.anchor_bottom = 0.98
	add_child(_heap)
	for zone: SortZone in [_chest, _heap]:
		zone.dropped.connect(_on_dropped.bind(zone))
	_chest.stored = steps_total - steps_left
	var first := steps_total - steps_left
	for i in steps_left:
		var slot := (first + i) % SLOTS.size()
		var stone := OreStone.new(PATTERN[slot], slot)
		stone.anchor_left = SLOTS[slot].x
		stone.anchor_right = SLOTS[slot].x
		stone.anchor_top = SLOTS[slot].y
		stone.anchor_bottom = SLOTS[slot].y
		stone.offset_left = -OreStone.SIZE / 2
		stone.offset_top = -OreStone.SIZE / 2
		stone.offset_right = OreStone.SIZE / 2
		stone.offset_bottom = OreStone.SIZE / 2
		add_child(stone)
		_stones.append(stone)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WOOD)
	var plank := size.y / 5.0
	for i in range(1, 5):
		draw_line(Vector2(0, plank * i), Vector2(size.x, plank * i), WOOD_LINE, 2.0)


func dump_state() -> Dictionary:
	var stones := []
	for stone in _stones:
		stones.append({"lueur": stone.lueur, "at": stone.get_global_rect().get_center()})
	return {
		"left": _stones.size(),
		"mistakes": _mistakes,
		"chest": _chest.get_global_rect().get_center() if _chest else Vector2.ZERO,
		"heap": _heap.get_global_rect().get_center() if _heap else Vector2.ZERO,
		"stones": stones,
	}


func _on_dropped(stone: OreStone, zone: SortZone) -> void:
	if stone not in _stones:
		return
	if stone.lueur != zone.wants_lueur:
		_mistakes += 1
		zone.flash(false)
		Sfx.play(&"ui_click")
		return
	zone.flash(true)
	zone.stored += 1
	_stones.erase(stone)
	stone.queue_free()
	stepped.emit()
	if _stones.is_empty():
		finished.emit()


class OreStone:
	extends Control

	const SIZE := 84.0
	const GLOW := Color(0.62, 0.84, 1.0)
	const LUEUR_ROCK := Color(0.27, 0.29, 0.31)
	const PLAIN_ROCK := Color(0.42, 0.33, 0.24)
	const POINTS := 10

	var lueur := false
	var _outline := PackedVector2Array()
	var _veins: Array[PackedVector2Array] = []
	var _time := 0.0

	func _init(is_lueur: bool, shape_seed: int) -> void:
		lueur = is_lueur
		mouse_filter = Control.MOUSE_FILTER_STOP
		custom_minimum_size = Vector2(SIZE, SIZE)
		var rng := RandomNumberGenerator.new()
		rng.seed = shape_seed * 7919 + 13
		var center := Vector2(SIZE, SIZE) / 2
		for i in POINTS:
			var angle := TAU * i / POINTS + rng.randf_range(-0.2, 0.2)
			var radius := SIZE * rng.randf_range(0.3, 0.42)
			_outline.append(center + Vector2.from_angle(angle) * radius * Vector2(1.0, 0.85))
		for v in 3:
			var vein := PackedVector2Array()
			var p := center + Vector2(rng.randf_range(-14, 14), rng.randf_range(-12, 12))
			for k in 3:
				vein.append(p)
				p += Vector2(rng.randf_range(-10, 10), rng.randf_range(-8, 8))
			_veins.append(vein)

	func _process(delta: float) -> void:
		if lueur:
			_time += delta
			queue_redraw()

	func _draw() -> void:
		var center := Vector2(SIZE, SIZE) / 2
		if lueur:
			var pulse := 0.5 + 0.5 * sin(_time * 3.0)
			for ring in 3:
				var glow := GLOW
				glow.a = (0.1 + 0.06 * pulse) * (3 - ring) / 3.0
				draw_circle(center, SIZE * (0.42 + 0.06 * ring), glow)
		var rock := LUEUR_ROCK if lueur else PLAIN_ROCK
		draw_colored_polygon(_outline, rock.darkened(0.35))
		var top := PackedVector2Array()
		for p in _outline:
			top.append(center + (p - center) * 0.8 + Vector2(-3, -4))
		draw_colored_polygon(top, rock)
		var closed := _outline.duplicate()
		closed.append(_outline[0])
		draw_polyline(closed, rock.darkened(0.6), 2.0, true)
		if lueur:
			for vein in _veins:
				draw_polyline(vein, GLOW, 3.0, true)

	func _get_drag_data(_at: Vector2) -> Variant:
		var holder := Control.new()
		var ghost := OreStone.new(lueur, 0)
		ghost._outline = _outline
		ghost._veins = _veins
		ghost.position = -Vector2(SIZE, SIZE) / 2
		holder.add_child(ghost)
		set_drag_preview(holder)
		modulate.a = 0.25
		return self

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END:
			modulate.a = 1.0


class SortZone:
	extends Control

	signal dropped(stone: OreStone)

	const LEAD := Color(0.3, 0.33, 0.37)
	const HEAP := Color(0.36, 0.28, 0.2)
	const GOOD := Color(0.62, 0.84, 1.0, 0.35)
	const BAD := Color(0.9, 0.2, 0.15, 0.4)
	const FLASH_SECONDS := 0.35

	var wants_lueur := false
	var stored := 0:
		set(value):
			stored = value
			queue_redraw()
	var _caption := ""
	var _flash := 0.0
	var _flash_good := true

	func _init(lueur: bool, caption: String) -> void:
		wants_lueur = lueur
		_caption = caption
		mouse_filter = Control.MOUSE_FILTER_STOP

	func flash(good: bool) -> void:
		_flash = FLASH_SECONDS
		_flash_good = good
		queue_redraw()

	func _process(delta: float) -> void:
		if _flash > 0.0:
			_flash -= delta
			queue_redraw()

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is OreStone

	func _drop_data(_at: Vector2, data: Variant) -> void:
		dropped.emit(data)

	func _draw() -> void:
		var font := get_theme_default_font()
		var font_size := 17
		var box := Rect2(Vector2(8, size.y * 0.25), Vector2(size.x - 16, size.y * 0.6))
		if wants_lueur:
			draw_rect(box, LEAD.darkened(0.3))
			draw_rect(box.grow(-10), Color(0.06, 0.07, 0.08))
			for i in mini(stored, 8):
				var spot := (
					box.position + Vector2(28 + (i % 4) * 38, box.size.y - 28 - (i / 4) * 24)
				)
				draw_circle(spot, 14, OreStone.GLOW * Color(1, 1, 1, 0.6))
			var lid := Rect2(box.position + Vector2(-4, -26), Vector2(box.size.x + 8, 20))
			draw_rect(lid, LEAD)
			for x in [box.position.x + 10, box.end.x - 10]:
				for y in [box.position.y + 8, box.end.y - 8]:
					draw_circle(Vector2(x, y), 4, LEAD.lightened(0.3))
			draw_rect(box, LEAD.lightened(0.15), false, 3.0)
		else:
			var base := Vector2(size.x / 2, box.end.y)
			for i in 9 + stored:
				var row := i % 3
				var spot := base + Vector2((i * 37 % 120) - 60, -row * 22 - 10)
				draw_circle(spot, 22 - row * 3, HEAP.darkened(0.1 * (i % 3)))
		if _flash > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), GOOD if _flash_good else BAD)
		draw_string(
			font,
			Vector2(0, size.y - 6),
			_caption,
			HORIZONTAL_ALIGNMENT_CENTER,
			size.x,
			font_size,
			Color(0.9, 0.85, 0.75)
		)
