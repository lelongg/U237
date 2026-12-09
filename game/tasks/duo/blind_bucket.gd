extends DuoMinigame

const SHAFT_WIDTH := 200.0
const WATER := Color(0.16, 0.3, 0.42)
const STONE := Color(0.42, 0.4, 0.38)
const GOOD := Color(0.95, 0.78, 0.35)
const DULL := Color(0.45, 0.4, 0.34)
const BUTTON := Vector2(190, 96)

var _wheel := 0.0
var _held := 0


func _init() -> void:
	instruction = "Le guide voit le fond du puits, l'autre tient la corde sans rien voir."


func _tick_view(delta: float) -> void:
	_wheel += float(view.get("crank", 0)) * delta * 4.0


func up_button() -> Rect2:
	return Rect2(size.x - BUTTON.x - 30, 70, BUTTON.x, BUTTON.y)


func down_button() -> Rect2:
	return Rect2(size.x - BUTTON.x - 30, 70 + BUTTON.y + 16, BUTTON.x, BUTTON.y)


func _game_input(event: InputEvent) -> void:
	if guiding() or not event is InputEventMouseButton:
		return
	var press := event as InputEventMouseButton
	var wanted := 0
	if press.pressed:
		if up_button().has_point(press.position):
			wanted = -1
		elif down_button().has_point(press.position):
			wanted = 1
	if wanted != _held:
		_held = wanted
		send("crank", wanted)


func _draw_scene() -> void:
	if guiding():
		_draw_shaft()
	else:
		_draw_mouth()
	var left: float = view.get("left", 0.0)
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(left / 24.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))


func _shaft_y(depth: float) -> float:
	var top := 56.0
	var bottom := pad_top() - 16.0
	return top + depth / 12.0 * (bottom - top)


func _draw_shaft() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.36, 0.34, 0.32))
	var cx := size.x * 0.5
	var top := _shaft_y(0.0)
	var bottom := _shaft_y(12.0)
	var shaft := Rect2(cx - SHAFT_WIDTH * 0.5, top, SHAFT_WIDTH, bottom - top)
	draw_rect(shaft, Color(0.05, 0.04, 0.035))
	var surface := _shaft_y(float(view.get("surface", 8.0)))
	draw_rect(Rect2(shaft.position.x, surface, shaft.size.x, bottom - surface), WATER)
	draw_line(
		Vector2(shaft.position.x, surface), Vector2(shaft.end.x, surface), Color(0.5, 0.7, 0.85), 2
	)
	var bat_depth: float = view.get("bat_depth", -1.0)
	if bat_depth >= 0.0:
		var band := _shaft_y(bat_depth)
		var active: bool = view.get("bats", -1.0) >= 0.0
		var color := Color(0.75, 0.3, 0.3, 0.9) if active else Color(0.6, 0.5, 0.5, 0.25)
		for k in 7:
			var x := (
				shaft.position.x
				+ 18
				+ k * 27
				+ (sin(Time.get_ticks_msec() * 0.01 + k) * 6 if active else 0.0)
			)
			_draw_bat(Vector2(x, band + (k % 2) * 8 - 4), color)
	for stone: Array in view.get("stones", []):
		var y := _shaft_y(stone[0])
		var x := shaft.position.x if stone[1] < 0 else shaft.end.x
		var dir := 1.0 if stone[1] < 0 else -1.0
		draw_colored_polygon(
			PackedVector2Array([Vector2(x, y - 16), Vector2(x + dir * 56, y), Vector2(x, y + 16)]),
			STONE
		)
	var carried := false
	for item: Array in view.get("objects", []):
		if item.size() > 2 and item[2]:
			carried = item[1]
			continue
		var at := Vector2(cx + 30, _shaft_y(item[0]))
		if item[1]:
			MinigameArt.glow(self, at, 40, Color(1.0, 0.8, 0.4, 0.6))
		_draw_bucket(at, GOOD if item[1] else DULL)
	var hook := Vector2(
		cx + float(view.get("swing", 0.0)) * 70.0, _shaft_y(float(view.get("depth", 0.0)))
	)
	draw_line(Vector2(cx, top - 10), hook, Color(0.75, 0.62, 0.42), 3)
	draw_arc(hook + Vector2(0, 8), 8, 0.0, PI, 10, Color(0.8, 0.8, 0.82), 3)
	if view.get("hooked", false):
		_draw_bucket(hook + Vector2(0, 22), GOOD if carried else DULL)
	draw_rect(
		Rect2(cx - SHAFT_WIDTH * 0.5 - 30, top - 14, SHAFT_WIDTH + 60, 14), Color(0.5, 0.45, 0.4)
	)


func _draw_bat(at: Vector2, color: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array(
			[
				at + Vector2(-10, -4),
				at + Vector2(-3, 0),
				at,
				at + Vector2(3, 0),
				at + Vector2(10, -4),
				at + Vector2(0, 5)
			]
		),
		color
	)


func _draw_bucket(at: Vector2, color: Color) -> void:
	draw_colored_polygon(
		PackedVector2Array(
			[
				at + Vector2(-14, -12),
				at + Vector2(14, -12),
				at + Vector2(10, 12),
				at + Vector2(-10, 12)
			]
		),
		color
	)
	draw_arc(at + Vector2(0, -12), 12, PI, TAU, 10, color.darkened(0.3), 2)


func _draw_mouth() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.4, 0.38, 0.35)
	)
	var center := Vector2(size.x * 0.36, size.y * 0.55)
	draw_circle(center, 120, Color(0.42, 0.4, 0.38))
	draw_circle(center, 98, Color(0.02, 0.02, 0.02))
	MinigameArt.glow(self, center, 90, Color(0.2, 0.3, 0.4, 0.25))
	var crank: int = view.get("crank", 0)
	var sway := sin(Time.get_ticks_msec() * 0.006) * (6.0 if crank != 0 else 1.5)
	draw_line(center + Vector2(0, -150), center + Vector2(sway, 0), Color(0.75, 0.62, 0.42), 4)
	var wheel := center + Vector2(-170, -40)
	draw_circle(wheel, 40, Color(0.35, 0.24, 0.14))
	for k in 4:
		var a := _wheel + k * PI * 0.5
		draw_line(wheel, wheel + Vector2(cos(a), sin(a)) * 38, Color(0.6, 0.45, 0.28), 5)
	var tug: float = view.get("tug", INF)
	if view.get("hooked", false):
		var text := "Ça accroche ! Remontez" if tug < 1.5 else "Le seau pèse au bout de la corde"
		MinigameArt.caption(self, Vector2(0, size.y - 46), size.x * 0.72, text, 22)
	_draw_button(up_button(), "Enrouler", -1, crank == -1)
	_draw_button(down_button(), "Dérouler", 1, crank == 1)


func _draw_button(rect: Rect2, text: String, direction: int, lit: bool) -> void:
	draw_rect(rect, Color(0.95, 0.75, 0.35) if lit else Color(0.16, 0.11, 0.07, 0.92))
	draw_rect(rect, Color(0.85, 0.66, 0.32), false, 3.0)
	var middle := Vector2(rect.position.x + 40, rect.get_center().y)
	var tip := middle + Vector2(0, 16 * direction)
	var base := middle - Vector2(0, 12 * direction)
	draw_colored_polygon(
		PackedVector2Array([tip, base + Vector2(-16, 0), base + Vector2(16, 0)]), MinigameArt.INK
	)
	var text_at := Vector2(rect.position.x + 64, rect.get_center().y + 7)
	MinigameArt.caption(self, text_at, rect.size.x - 72, text, 20)


func _dump_view() -> Dictionary:
	return {
		"crank": view.get("crank", 0),
		"hooked": view.get("hooked", false),
		"depth": view.get("depth", -1.0),
	}
