extends DuoMinigame

const FLOOR := 262.0
const UNIT := 100.0
const WHEEL := 64.0
const WHEEL_X := 300.0
const MUD := Color(0.36, 0.26, 0.16)
const GOOD := Color(0.45, 0.85, 0.4)

var _pressing := false
var _lever := 0.0


func _init() -> void:
	instruction = "L'un tient le levier sans voir la roue, l'autre la voit et glisse la cale au bon moment."


func action_rect() -> Rect2:
	return Rect2(size.x - 210, 104, 190, 110)


func _game_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var press := event as InputEventMouseButton
	if guiding():
		if press.pressed and action_rect().has_point(press.position):
			send("wedge", true)
		return
	if press.pressed and action_rect().has_point(press.position):
		_pressing = true
		send("lift", true)
	elif not press.pressed and _pressing:
		_pressing = false
		send("lift", false)


func _tick_view(delta: float) -> void:
	var target := 1.0 if view.get("lifting", false) else 0.0
	_lever = move_toward(_lever, target, delta * 3.0)
	if not playing() and _pressing:
		_pressing = false
		send("lift", false)


func _draw_scene() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.42, 0.38, 0.32)
	)
	if guiding():
		_draw_wheel()
	else:
		_draw_lever()
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(float(view.get("left", 0.0)) / 15.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))
	if int(view.get("needed", 1)) > 1:
		var text := "Roue %d sur %d" % [int(view.get("done", 0)) + 1, int(view.get("needed", 1))]
		MinigameArt.caption(self, Vector2(16, 104), 160, text, 18)


func _draw_wheel() -> void:
	var gap := float(view.get("gap", 0.0))
	var wedge := float(view.get("size", 0.6))
	var fit := float(view.get("fit", 0.18))
	var bottom := FLOOR - gap * UNIT
	var center := Vector2(WHEEL_X, bottom - WHEEL)
	draw_rect(Rect2(0, FLOOR - 40, size.x, pad_top() - FLOOR + 30), MUD)
	draw_rect(Rect2(WHEEL_X - 90, FLOOR - 40, 180, 40), Color(0.2, 0.14, 0.08))
	draw_rect(Rect2(WHEEL_X - 220, center.y - 20, 150, 18), Color(0.5, 0.35, 0.2))
	draw_circle(center, WHEEL, Color(0.3, 0.2, 0.12))
	draw_circle(center, WHEEL - 10, Color(0.55, 0.4, 0.25))
	for k in 8:
		var spoke := Vector2.from_angle(k * TAU / 8.0) * (WHEEL - 10)
		draw_line(center, center + spoke, Color(0.3, 0.2, 0.12), 6)
	draw_circle(center, 12, Color(0.25, 0.25, 0.27))
	var ruler := WHEEL_X + 120.0
	draw_line(Vector2(ruler, FLOOR), Vector2(ruler, FLOOR - 130), Color(0.9, 0.85, 0.7), 3)
	var low := FLOOR - wedge * UNIT
	var high := FLOOR - (wedge + fit) * UNIT
	draw_rect(Rect2(ruler - 10, high, 20, low - high), Color(GOOD, 0.75))
	draw_line(Vector2(ruler - 24, bottom), Vector2(ruler + 24, bottom), Color(1, 1, 1), 4)
	var ok := gap >= wedge and gap <= wedge + fit
	var shake := sin(Time.get_ticks_msec() * 0.06) * 8.0 if view.get("bounce", false) else 0.0
	var tip := Vector2(WHEEL_X - 150 + shake, FLOOR)
	draw_colored_polygon(
		PackedVector2Array(
			[tip, tip + Vector2(70, 0), tip + Vector2(70, -wedge * UNIT), tip + Vector2(0, -12)]
		),
		Color(0.75, 0.58, 0.36)
	)
	var rect := action_rect()
	draw_rect(rect, Color(0.25, 0.45, 0.2) if ok else Color(0.16, 0.11, 0.07, 0.92))
	draw_rect(rect, Color(0.95, 0.75, 0.35), false, 3.0)
	MinigameArt.caption(self, rect.position + Vector2(0, 66), rect.size.x, "Caler", 32)


func _draw_lever() -> void:
	draw_rect(Rect2(0, FLOOR - 40, size.x, pad_top() - FLOOR + 30), MUD)
	var cart := Rect2(150, 130, 260, 90)
	MinigameArt.tile(self, cart, MinigameArt.WOOD, Color(0.7, 0.52, 0.36))
	draw_rect(cart, Color(0.2, 0.13, 0.07), false, 4.0)
	var pivot := Vector2(330, FLOOR - 30)
	var angle := lerpf(-0.12, 0.42, _lever)
	var handle := pivot + Vector2.from_angle(PI - angle) * -220.0
	draw_line(pivot + (pivot - handle) * 0.25, handle, Color(0.45, 0.3, 0.18), 14)
	draw_circle(pivot, 12, Color(0.3, 0.3, 0.32))
	var strain := float(view.get("strain", 0.0))
	var gauge := Rect2(80, 110, 26, 150)
	draw_rect(gauge, Color(0, 0, 0, 0.6))
	var color := Color(0.9, 0.75, 0.3).lerp(Color(0.95, 0.25, 0.15), strain)
	var filled := gauge.size.y * clampf(strain, 0.0, 1.0)
	draw_rect(Rect2(gauge.position.x, gauge.end.y - filled, gauge.size.x, filled), color)
	draw_rect(gauge, Color(0.9, 0.8, 0.6), false, 2.0)
	MinigameArt.caption(self, Vector2(40, 280), 110, "Bras", 16)
	if strain > 0.7:
		var crack := Vector2(handle.lerp(pivot, 0.4))
		draw_line(crack + Vector2(-8, -8), crack + Vector2(8, 8), Color(0.95, 0.3, 0.2), 3)
	var rect := action_rect()
	var lifting: bool = view.get("lifting", false)
	draw_rect(rect, Color(0.6, 0.42, 0.2) if lifting else Color(0.16, 0.11, 0.07, 0.92))
	draw_rect(rect, Color(0.95, 0.75, 0.35), false, 3.0)
	var label := "Je soulève" if lifting else "Tenir pour lever"
	MinigameArt.caption(self, rect.position + Vector2(0, 62), rect.size.x, label, 20)


func _sign_top() -> float:
	return 120.0


func _dump_view() -> Dictionary:
	return {
		"gap": view.get("gap", -1.0),
		"strain": view.get("strain", -1.0),
		"lifting": view.get("lifting", false),
		"pressing": _pressing,
	}
