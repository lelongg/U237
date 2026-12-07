extends TaskMinigame

const BACK := Color(0.15, 0.13, 0.11)
const WOOD := Color(0.5, 0.36, 0.2)
const SLAT := Color(0.32, 0.22, 0.12)
const WHEEL := Color(0.25, 0.18, 0.1)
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
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	var bed := Rect2(Vector2(size.x * 0.04, size.y * 0.62), Vector2(size.x * 0.36, size.y * 0.16))
	draw_rect(bed, WOOD.darkened(0.2))
	draw_circle(bed.position + Vector2(bed.size.x * 0.25, bed.size.y + 20), 34, WHEEL)
	draw_circle(bed.position + Vector2(bed.size.x * 0.75, bed.size.y + 20), 34, WHEEL)
	for i in _stacked:
		Crate.draw_box(self, _slot(i))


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
	Sfx.play(&"ui_click")


class Crate:
	extends Control

	signal missed

	static func draw_box(canvas: CanvasItem, at: Vector2) -> void:
		canvas.draw_rect(Rect2(at, CRATE), WOOD)
		canvas.draw_rect(Rect2(at, CRATE), SLAT, false, 4.0)
		canvas.draw_line(at, at + CRATE, SLAT, 4.0)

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
