extends DuoMinigame

const RADIUS := 80.0
const TRAVEL := 120.0
const ARM := 260.0
const HEIGHT_PIXELS := 40.0
const ZONE := 0.36

var _holding := false
var _sent := -1


func _init() -> void:
	instruction = "Grande scie à deux : tirez vers vous à votre tour, lâchez quand l'autre tire."


func log_center() -> Vector2:
	var wobble := sin(Time.get_ticks_msec() * 0.03) * 8.0 if view.get("rolling", 0.0) > 0.0 else 0.0
	return Vector2(size.x * 0.5 + wobble, 104 + RADIUS)


func blade_y() -> float:
	return log_center().y - RADIUS + float(view.get("cut", 0.0)) * RADIUS * 2.0


func side() -> float:
	return float(view.get("side", -1.0))


func handle_at(seat_side: float) -> Vector2:
	var heights: Array = view.get("heights", [0.0, 0.0])
	var height: float = heights[0 if seat_side < 0 else 1]
	var x := size.x * 0.5 + float(view.get("saw", 0.0)) * TRAVEL + seat_side * ARM
	return Vector2(x, blade_y() - height * HEIGHT_PIXELS * 0.6)


func _in_zone(at: Vector2) -> bool:
	return at.x < size.x * ZONE if side() < 0 else at.x > size.x * (1.0 - ZONE)


func _game_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var press := event as InputEventMouseButton
		if press.pressed and press.position.y < pad_top() - 4:
			if _in_zone(press.position):
				_holding = true
				send("hold", true)
				_send_pull(press.position)
			elif press.position.distance_to(log_center()) < RADIUS + 20:
				send("wedge", true)
		elif not press.pressed and _holding:
			_holding = false
			send("hold", false)
	elif event is InputEventMouseMotion and _holding:
		if Engine.get_process_frames() != _sent:
			_send_pull(event.position)


func _send_pull(at: Vector2) -> void:
	_sent = Engine.get_process_frames()
	var target := (at.x - size.x * 0.5 - side() * ARM) / TRAVEL
	var height := clampf((blade_y() - at.y) / HEIGHT_PIXELS, -1.0, 1.0)
	send("pull", [snappedf(target, 0.01), snappedf(height, 0.01)])


func _draw_scene() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.4, 0.34, 0.28)
	)
	var center := log_center()
	MinigameArt.polygon(self, _circle(center, RADIUS + 8), MinigameArt.BARK, Color(0.6, 0.45, 0.32))
	draw_circle(center, RADIUS, Color(0.78, 0.62, 0.42))
	for ring in 4:
		draw_arc(center, RADIUS * (0.25 + ring * 0.2), 0, TAU, 32, Color(0.6, 0.45, 0.28), 2.0)
	var top := center.y - RADIUS
	var knot: float = view.get("knot", -1.0)
	if knot >= 0.0:
		var knot_at := Vector2(center.x, top + (knot + 0.1) * RADIUS * 2)
		draw_circle(knot_at, 16, Color(0.32, 0.2, 0.1))
		draw_arc(knot_at, 16, 0, TAU, 16, Color(0.2, 0.12, 0.05), 3)
	var nail: Array = view.get("nail", [])
	if nail:
		var nail_at := Vector2(
			center.x + float(nail[1]) * 14, top + (float(nail[0]) + 0.07) * RADIUS * 2
		)
		draw_line(nail_at + Vector2(-12, 0), nail_at + Vector2(12, 0), Color(0.7, 0.72, 0.76), 4)
		draw_circle(nail_at + Vector2(-12 * float(nail[1]) * -1, 0), 5, Color(0.8, 0.82, 0.85))
	for k in 12:
		var y := top + k * RADIUS * 2 / 12.0
		draw_line(Vector2(center.x, y), Vector2(center.x, y + 6), Color(1, 1, 1, 0.35), 1.5)
	var depth := blade_y()
	var drift: float = view.get("drift", 0.0)
	draw_line(
		Vector2(center.x, top), Vector2(center.x + drift * 40.0, depth), Color(0.12, 0.08, 0.04), 5
	)
	_draw_blade()
	if view.get("rolling", 0.0) > 0.0:
		var text := (
			"La bûche roule !" if view.get("turn", false) else "La bûche roule : touchez-la !"
		)
		MinigameArt.caption(self, Vector2(0, pad_top() - 12), size.x, text, 22)


func _draw_blade() -> void:
	var left := handle_at(-1.0)
	var right := handle_at(1.0)
	draw_line(left, right, Color(0.75, 0.77, 0.8), 10)
	var teeth := 24
	for k in teeth:
		var a := left.lerp(right, k / float(teeth))
		var b := left.lerp(right, (k + 1) / float(teeth))
		var mid := (a + b) * 0.5 + Vector2(0, 9)
		draw_colored_polygon(
			PackedVector2Array([a + Vector2(0, 4), mid, b + Vector2(0, 4)]), Color(0.6, 0.62, 0.66)
		)
	for seat_side: float in [-1.0, 1.0]:
		var at := handle_at(seat_side)
		var mine := is_equal_approx(seat_side, side())
		var active: bool = view.get("turn", false) == mine
		if active:
			var share: float = view.get("beat", 0.0)
			draw_arc(at, 34, -PI * 0.5, -PI * 0.5 + TAU * share, 32, Color(1.0, 0.8, 0.3), 5)
		draw_rect(Rect2(at - Vector2(14, 26), Vector2(28, 52)), Color(0.45, 0.3, 0.18))
		draw_rect(
			Rect2(at - Vector2(14, 26), Vector2(28, 52)),
			Color(0.95, 0.75, 0.35) if mine else Color(0.2, 0.13, 0.07),
			false,
			3
		)


func _circle(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in 32:
		points.append(center + Vector2.from_angle(k * TAU / 32.0) * radius)
	return points


func _dump_view() -> Dictionary:
	return {
		"saw": view.get("saw", 0.0),
		"turn": view.get("turn", false),
		"cut": view.get("cut", 0.0),
		"drift": view.get("drift", 0.0),
		"holding": _holding,
	}
