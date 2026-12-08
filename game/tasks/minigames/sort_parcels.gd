extends TaskMinigame

const KINDS := [0, 1, 1, 0, 1, 0, 0, 1]
const PAPER := Color(0.78, 0.68, 0.5)
const PLAGUE := Color(0.7, 0.12, 0.1)
const WAX := Color(0.35, 0.2, 0.45)

@export var swipe_pixels := 90.0

var _left := 0
var _index := 0
var _press := Vector2.ZERO
var _pressed := false
var _offset := 0.0
var _sorted := 0
var _mistakes := 0
var _flash := 0.0
var _flash_good := true
var _fly := 0.0
var _fly_dir := 0.0


func _init() -> void:
	instruction = "Glissez : croix rouge au lazaret (gauche), sceau violet au marché (droite)."
	step_sound = &"task_hit"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_index = steps_total - steps_left


func _gui_input(event: InputEvent) -> void:
	if _left <= 0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
			_press = event.position
		elif _pressed:
			_pressed = false
			var dx: float = event.position.x - _press.x
			_offset = 0.0
			if absf(dx) >= swipe_pixels:
				_sort(-1 if dx < 0.0 else 1)
	elif event is InputEventMouseMotion and _pressed:
		_offset = clampf(event.position.x - _press.x, -200.0, 200.0)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_fly = maxf(0.0, _fly - delta)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.48, 0.44, 0.4))
	var bed := Rect2(size.x * 0.3, size.y * 0.2, size.x * 0.4, size.y * 0.7)
	MinigameArt.tile(self, bed, MinigameArt.PLANKS, Color(0.62, 0.46, 0.3))
	draw_rect(bed, MinigameArt.SHADOW, false, 4.0)
	_draw_door(Rect2(size.x * 0.02, size.y * 0.2, size.x * 0.2, size.y * 0.7), "Lazaret", PLAGUE)
	_draw_door(Rect2(size.x * 0.78, size.y * 0.2, size.x * 0.2, size.y * 0.7), "Marché", WAX)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.3), size.x * 0.6)
	if _fly > 0.0:
		var gone := size * Vector2(0.5, 0.55) + Vector2(_fly_dir * (0.4 - _fly) * 1400.0, 0)
		_draw_parcel(gone, KINDS[(_index - 1) % KINDS.size()])
	if _left > 0:
		_draw_parcel(size * Vector2(0.5, 0.55) + Vector2(_offset, 0), KINDS[_index % KINDS.size()])
	if _flash > 0.0:
		var text := "Bien rangé !" if _flash_good else "Pas là !"
		MinigameArt.caption(self, Vector2(0, size.y * 0.16), size.x, text, 24)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Colis triés : %d" % _sorted, 18)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"sorted": _sorted,
		"mistakes": _mistakes,
		"kind": KINDS[_index % KINDS.size()],
		"parcel": get_global_rect().position + size * Vector2(0.5, 0.55),
	}


func _sort(direction: int) -> void:
	var wants := -1 if KINDS[_index % KINDS.size()] == 0 else 1
	if direction != wants:
		_mistakes += 1
		_flash = 0.6
		_flash_good = false
		Sfx.play(&"task_miss")
		return
	_sorted += 1
	_index += 1
	_flash = 0.6
	_flash_good = true
	_fly = 0.4
	_fly_dir = direction
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _draw_door(rect: Rect2, title: String, color: Color) -> void:
	MinigameArt.tile(self, rect, MinigameArt.DARK_PLANKS, Color(0.55, 0.42, 0.3))
	draw_rect(rect, MinigameArt.SHADOW, false, 4.0)
	draw_circle(rect.get_center() + Vector2(0, -40), 26, color)
	MinigameArt.caption(
		self, Vector2(rect.position.x, rect.get_center().y + 40), rect.size.x, title, 18
	)


func _draw_parcel(center: Vector2, kind: int) -> void:
	var box := Rect2(center - Vector2(80, 60), Vector2(160, 120))
	draw_rect(Rect2(box.position + Vector2(6, 8), box.size), Color(0, 0, 0, 0.45))
	MinigameArt.tile(self, box, MinigameArt.CLOTH, PAPER)
	draw_line(
		Vector2(center.x, box.position.y), Vector2(center.x, box.end.y), Color(0.5, 0.36, 0.2), 6.0
	)
	draw_line(
		Vector2(box.position.x, center.y), Vector2(box.end.x, center.y), Color(0.5, 0.36, 0.2), 6.0
	)
	if kind == 0:
		draw_line(center + Vector2(-26, 0), center + Vector2(26, 0), PLAGUE, 14.0)
		draw_line(center + Vector2(0, -26), center + Vector2(0, 26), PLAGUE, 14.0)
	else:
		draw_circle(center, 24, WAX)
		draw_circle(center, 14, WAX.lightened(0.25))
