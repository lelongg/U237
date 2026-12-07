extends TaskMinigame

const WOOD := Color(0.5, 0.36, 0.2)
const CRATE := Vector2(96, 64)
const TOLERANCE := 40.0

var _left := 0
var _stacked := 0
var _dropped := 0
var _crate: Crate


func _init() -> void:
	instruction = "Glissez chaque caisse de la charrette sur la pile, bien d'aplomb."


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_stacked = steps_total - steps_left
	var pile := StackZone.new()
	pile.anchor_left = 0.75
	pile.anchor_right = 0.75
	pile.anchor_top = 0.0
	pile.anchor_bottom = 1.0
	pile.offset_left = -TOLERANCE
	pile.offset_right = TOLERANCE
	pile.dropped.connect(_on_dropped)
	add_child(pile)
	_spawn()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.55, 0.5, 0.45))
	MinigameArt.tile(
		self, Rect2(0, 0, size.x, size.y * 0.45), MinigameArt.PLASTER, Color(0.45, 0.4, 0.34)
	)
	var bed := Rect2(Vector2(size.x * 0.04, size.y * 0.62), Vector2(size.x * 0.36, size.y * 0.16))
	MinigameArt.tile(self, bed, MinigameArt.WOOD, Color(0.75, 0.6, 0.45))
	draw_rect(bed, MinigameArt.SHADOW, false, 3.0)
	for x in [0.25, 0.75]:
		var hub := bed.position + Vector2(bed.size.x * x, bed.size.y + 20)
		draw_circle(hub, 36, MinigameArt.SHADOW)
		draw_arc(hub, 30, 0, TAU, 24, Color(0.45, 0.32, 0.2), 8.0)
		for k in 4:
			draw_line(hub, hub + Vector2.from_angle(k * PI / 4) * 30, Color(0.4, 0.28, 0.16), 4.0)
	var floor_y := size.y - 6
	draw_rect(Rect2(size.x * 0.6, floor_y, size.x * 0.3, 6), MinigameArt.SHADOW)
	for i in _stacked:
		Crate.draw_box(self, _slot(i))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.2), size.x * 0.6)


func dump_state() -> Dictionary:
	var at := get_global_rect().position
	return {
		"left": _left,
		"dropped": _dropped,
		"crate": _crate.get_global_rect().get_center() if _crate else Vector2.ZERO,
		"target": at + _slot(_stacked) + CRATE / 2,
	}


func _slot(index: int) -> Vector2:
	var base := Vector2(size.x * 0.75 - CRATE.x / 2, size.y - CRATE.y - 6)
	return base - Vector2(0, index * (CRATE.y - 4))


func _spawn() -> void:
	if _left <= 0:
		return
	_crate = Crate.new()
	_crate.anchor_left = 0.22
	_crate.anchor_right = 0.22
	_crate.anchor_top = 0.62
	_crate.anchor_bottom = 0.62
	_crate.offset_left = -CRATE.x / 2
	_crate.offset_right = CRATE.x / 2
	_crate.offset_top = -CRATE.y
	_crate.offset_bottom = 0
	_crate.missed.connect(_on_missed)
	add_child(_crate)


func _on_dropped() -> void:
	if _crate == null:
		return
	_crate.queue_free()
	_crate = null
	_stacked += 1
	_left -= 1
	queue_redraw()
	stepped.emit()
	if _left == 0:
		finished.emit()
	else:
		_spawn()


func _on_missed() -> void:
	_dropped += 1
	Sfx.play(&"task_miss")


class Crate:
	extends Control

	signal missed

	static func draw_box(canvas: CanvasItem, at: Vector2) -> void:
		var rect := Rect2(at, CRATE)
		MinigameArt.tile(canvas, rect, MinigameArt.PLANKS, Color(0.85, 0.7, 0.5))
		canvas.draw_rect(rect, MinigameArt.SHADOW, false, 4.0)
		canvas.draw_line(at + Vector2(4, 4), at + CRATE - Vector2(4, 4), Color(0.3, 0.2, 0.12), 5.0)
		canvas.draw_rect(
			Rect2(at + Vector2(0, CRATE.y - 6), Vector2(CRATE.x, 6)), Color(0, 0, 0, 0.35)
		)

	func _draw() -> void:
		draw_box(self, Vector2.ZERO)

	func _get_drag_data(_at: Vector2) -> Variant:
		var holder := Control.new()
		var ghost := Crate.new()
		ghost.size = size
		ghost.position = -size / 2
		holder.add_child(ghost)
		set_drag_preview(holder)
		modulate.a = 0.25
		return self

	func _notification(what: int) -> void:
		if what == NOTIFICATION_DRAG_END and modulate.a < 1.0:
			modulate.a = 1.0
			if not get_viewport().gui_is_drag_successful():
				missed.emit()


class StackZone:
	extends Control

	signal dropped

	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		return data is Crate

	func _drop_data(_at: Vector2, _data: Variant) -> void:
		dropped.emit()
