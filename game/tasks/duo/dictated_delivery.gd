extends DuoMinigame

const SEALS := [
	Color(0.82, 0.18, 0.14), Color(0.3, 0.62, 0.3), Color(0.25, 0.42, 0.85), Color(0.88, 0.66, 0.2)
]
const DOOR_NAMES := ["Boulanger", "Forgeron", "Apothicaire", "Tonnelier"]
const PARCEL := Vector2(84, 64)
const DOOR := Vector2(150, 92)
const GENTLE_SPEED := 380.0
const PAPER := Color(0.74, 0.62, 0.45)

var _drag := -1
var _drag_at := Vector2.ZERO
var _trail: Array = []


func _init() -> void:
	instruction = "Le guide lit la commande, l'autre porte le bon colis à la bonne porte."


func parcel_center(index: int) -> Vector2:
	var gap := (size.x - 40.0) / 6.0
	return Vector2(20 + gap * (index + 0.5), 128)


func door_rect(index: int) -> Rect2:
	var gap := (size.x - 4 * DOOR.x) / 5.0
	return Rect2(gap + index * (DOOR.x + gap), size.y - DOOR.y - 8, DOOR.x, DOOR.y)


func _game_input(event: InputEvent) -> void:
	if guiding():
		return
	if event is InputEventMouseButton:
		var press := event as InputEventMouseButton
		if press.pressed:
			_drag = _parcel_at(press.position)
			_drag_at = press.position
			_trail = [[press.position, Time.get_ticks_msec()]]
		elif _drag >= 0:
			_release(press.position)
	elif event is InputEventMouseMotion and _drag >= 0:
		_drag_at = event.position
		_trail.append([event.position, Time.get_ticks_msec()])
		if _trail.size() > 6:
			_trail.pop_front()


func _release(at: Vector2) -> void:
	var parcel := _drag
	_drag = -1
	for i in 4:
		if door_rect(i).grow(10).has_point(at):
			send("deliver", [parcel, i, _speed() < GENTLE_SPEED])
			return


func _speed() -> float:
	if _trail.size() < 2:
		return 0.0
	var first: Array = _trail.front()
	var last: Array = _trail.back()
	var seconds := maxf((int(last[1]) - int(first[1])) / 1000.0, 0.016)
	return (last[0] as Vector2).distance_to(first[0]) / seconds


func _parcel_at(at: Vector2) -> int:
	for i in view.get("parcels", []).size():
		if Rect2(parcel_center(i) - PARCEL * 0.5, PARCEL).grow(8).has_point(at):
			return i
	return -1


func _draw_scene() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.42, 0.38, 0.34)
	)
	if guiding():
		_draw_order()
	else:
		_draw_street()
	var left: float = view.get("left", 0.0)
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(left / 13.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))


func _draw_order() -> void:
	var card := Rect2(size.x * 0.5 - 190, 52, 380, pad_top() - 62)
	MinigameArt.tile(self, card, MinigameArt.PLASTER, Color(0.95, 0.88, 0.72))
	draw_rect(card, Color(0.3, 0.2, 0.1), false, 3.0)
	var door_name: String = DOOR_NAMES[int(view.get("door", 0))]
	var title := "%s attend :" % door_name
	if view.get("changed", false):
		title = "%s se ravise :" % door_name
	MinigameArt.caption(self, card.position + Vector2(0, 30), card.size.x, title, 22)
	var parcel_at := card.position + Vector2(card.size.x * 0.5, card.size.y * 0.5 + 14)
	_draw_parcel(parcel_at, 1.5, view.get("order", []))
	if view.get("fragile", false):
		var stamp := Rect2(card.end.x - 120, card.end.y - 44, 104, 32)
		draw_rect(stamp, Color(0.75, 0.15, 0.1), false, 3.0)
		MinigameArt.caption(self, stamp.position + Vector2(0, 23), stamp.size.x, "Fragile", 20)


func _draw_street() -> void:
	var cart := Rect2(12, 82, size.x - 24, 92)
	MinigameArt.tile(self, cart, MinigameArt.PLANKS, Color(0.7, 0.55, 0.4))
	draw_rect(cart, Color(0.25, 0.16, 0.08), false, 3.0)
	var parcels: Array = view.get("parcels", [])
	for i in parcels.size():
		if i != _drag:
			_draw_parcel(parcel_center(i), 1.0, parcels[i])
	var lit := int(view.get("door", -1))
	for i in 4:
		var rect := door_rect(i)
		if i == lit:
			MinigameArt.glow(self, rect.get_center(), 110, Color(1.0, 0.75, 0.35, 0.55))
		MinigameArt.tile(self, rect, MinigameArt.DARK_PLANKS, Color(0.8, 0.6, 0.42))
		draw_rect(rect, Color(0.95, 0.75, 0.35) if i == lit else Color(0.2, 0.13, 0.07), false, 4.0)
		MinigameArt.caption(self, rect.position + Vector2(0, 30), rect.size.x, DOOR_NAMES[i], 18)
	if _drag >= 0 and _drag < parcels.size():
		_draw_parcel(_drag_at, 1.1, parcels[_drag])


func _draw_parcel(center: Vector2, scale_by: float, traits: Array) -> void:
	var half := PARCEL * 0.5 * scale_by
	var box := Rect2(center - half, half * 2)
	MinigameArt.tile(self, box, MinigameArt.CLOTH, PAPER)
	draw_rect(box, Color(0.3, 0.2, 0.1), false, 2.0)
	var strings := int(traits[2]) + 1 if traits.size() > 2 else 1
	for k in strings:
		var offset := (k - (strings - 1) * 0.5) * 8.0 * scale_by
		var string := Color(0.93, 0.86, 0.68)
		draw_line(
			Vector2(center.x + offset, box.position.y),
			Vector2(center.x + offset, box.end.y),
			string,
			3.0
		)
		draw_line(
			Vector2(box.position.x, center.y + offset),
			Vector2(box.end.x, center.y + offset),
			string,
			3.0
		)
	if traits.is_empty():
		return
	var radius := 15.0 * scale_by
	draw_circle(center, radius, SEALS[int(traits[0])])
	draw_arc(center, radius, 0, TAU, 20, Color(0, 0, 0, 0.5), 2.0)
	if traits.size() > 1:
		_draw_mark(center, radius * 0.6, int(traits[1]))


func _draw_mark(center: Vector2, radius: float, shape: int) -> void:
	var ink := Color(0.98, 0.94, 0.86)
	match shape:
		0:
			draw_arc(center, radius, 0, TAU, 16, ink, 3.0)
		1:
			draw_line(
				center + Vector2(-radius, -radius), center + Vector2(radius, radius), ink, 3.0
			)
			draw_line(
				center + Vector2(-radius, radius), center + Vector2(radius, -radius), ink, 3.0
			)
		_:
			var star := PackedVector2Array()
			for k in 10:
				var r := radius if k % 2 == 0 else radius * 0.45
				var a := -PI * 0.5 + k * PI / 5.0
				star.append(center + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(star, ink)


func _sign_top() -> float:
	return 178.0


func _dump_view() -> Dictionary:
	return {"door": view.get("door", -1), "dragging": _drag}
