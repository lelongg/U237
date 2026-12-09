extends DuoMinigame

const LOG_RADIUS := 105.0
const BANDS: Array[Vector2] = [Vector2(0.12, 0.34), Vector2(0.42, 0.62), Vector2(0.72, 0.94)]
const HARDNESS: Array[String] = [
	"Bois tendre : frapper doux", "Bois moyen : frapper moyen", "Bois dur : frapper fort"
]
const GAUGE := Rect2(470, 110, 280, 34)

var _time := 0.0
var _seen := -1.0


func _init() -> void:
	instruction = "L'un voit le fil du bois et pose le coin, l'autre frappe à la force qu'on lui dit."


func log_center() -> Vector2:
	return Vector2(260, 96 + LOG_RADIUS)


func needle() -> float:
	var period := float(view.get("period", 2.2))
	return 0.5 - 0.5 * cos(_time * TAU / period)


func _tick_view(delta: float) -> void:
	var time := float(view.get("time", 0.0))
	if not is_equal_approx(time, _seen):
		_seen = time
		_time = time
	elif playing():
		_time += delta


func _game_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	var at: Vector2 = event.position
	if at.y > pad_top() - 4:
		return
	if guiding():
		var local := (at - log_center()) / LOG_RADIUS
		if local.length() <= 1.0:
			send("place", [snappedf(local.x, 0.01), snappedf(local.y, 0.01)])
	else:
		send("strike", snappedf(_time, 0.01))


func _draw_scene() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.36, 0.33, 0.3)
	)
	if guiding():
		_draw_end_grain()
	else:
		_draw_block()
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(float(view.get("left", 0.0)) / 14.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))
	if int(view.get("needed", 1)) > 1:
		var text := "Coin %d sur %d" % [int(view.get("done", 0)) + 1, int(view.get("needed", 1))]
		MinigameArt.caption(self, Vector2(16, 104), 160, text, 18)


func _draw_end_grain() -> void:
	var center := log_center()
	MinigameArt.polygon(
		self, _circle(center, LOG_RADIUS + 10), MinigameArt.BARK, Color(0.6, 0.45, 0.3)
	)
	draw_circle(center, LOG_RADIUS, Color(0.82, 0.66, 0.44))
	for ring in 5:
		var radius := LOG_RADIUS * (0.15 + ring * 0.18)
		draw_arc(center, radius, 0, TAU, 40, Color(0.62, 0.46, 0.28), 2.0)
	var direction := Vector2.from_angle(float(view.get("angle", 0.0)))
	var reach := direction * LOG_RADIUS * 0.85
	draw_line(center - reach, center + reach, Color(0.18, 0.1, 0.05), 5)
	draw_line(center - reach * 0.7, center + reach * 0.7, Color(0.1, 0.05, 0.02), 2)
	for knot: Array in view.get("knots", []):
		var at := center + Vector2(knot[0], knot[1]) * LOG_RADIUS
		draw_circle(at, 0.17 * LOG_RADIUS, Color(0.38, 0.24, 0.12))
		draw_circle(at, 0.1 * LOG_RADIUS, Color(0.26, 0.15, 0.07))
		draw_arc(at, 0.17 * LOG_RADIUS, 0, TAU, 20, Color(0.2, 0.12, 0.05), 2)
	_draw_wedge_mark(center)
	var force := int(view.get("force", 1))
	MinigameArt.caption(self, Vector2(GAUGE.position.x, 96), GAUGE.size.x, "Dureté", 18)
	_draw_gauge(force)
	MinigameArt.caption(self, Vector2(GAUGE.position.x, 186), GAUGE.size.x, HARDNESS[force], 22)
	var slip := float(view.get("slip", -1.0))
	if slip >= 0.0 and not view.get("wedge", []).is_empty():
		MinigameArt.caption(
			self, Vector2(GAUGE.position.x, 220), GAUGE.size.x, "Le coin glisse…", 18
		)
		var bar := Rect2(GAUGE.position.x + 60, 232, GAUGE.size.x - 120, 8)
		draw_rect(bar, Color(0, 0, 0, 0.6))
		draw_rect(
			Rect2(bar.position, Vector2(bar.size.x * clampf(slip / 2.4, 0, 1), 8)),
			Color(0.95, 0.4, 0.2)
		)
	if view.get("wedge", []).is_empty():
		MinigameArt.caption(
			self,
			Vector2(GAUGE.position.x - 20, 266),
			GAUGE.size.x + 40,
			"Touchez la fente pour poser le coin",
			17
		)


func _draw_wedge_mark(center: Vector2) -> void:
	var wedge: Array = view.get("wedge", [])
	if wedge.is_empty():
		return
	var at := center + Vector2(wedge[0], wedge[1]) * LOG_RADIUS
	var along := Vector2.from_angle(float(view.get("angle", 0.0))) * 16.0
	var across := along.orthogonal() * 0.35
	draw_colored_polygon(
		PackedVector2Array(
			[at - along - across, at + along - across, at + along + across, at - along + across]
		),
		Color(0.72, 0.74, 0.78)
	)
	draw_polyline(
		PackedVector2Array(
			[
				at - along - across,
				at + along - across,
				at + along + across,
				at - along + across,
				at - along - across
			]
		),
		Color(0.15, 0.15, 0.17),
		2.0
	)


func _draw_gauge(force: int) -> void:
	draw_rect(GAUGE, Color(0.1, 0.07, 0.05, 0.9))
	if force >= 0:
		var band := BANDS[force]
		var rect := Rect2(
			GAUGE.position.x + band.x * GAUGE.size.x,
			GAUGE.position.y,
			(band.y - band.x) * GAUGE.size.x,
			GAUGE.size.y
		)
		draw_rect(rect, Color(0.45, 0.85, 0.4, 0.8))
	draw_rect(GAUGE, Color(0.9, 0.8, 0.6), false, 2.0)
	var names: Array[String] = ["doux", "moyen", "fort"]
	for k in BANDS.size():
		var mid := (BANDS[k].x + BANDS[k].y) * 0.5
		MinigameArt.caption(
			self,
			Vector2(GAUGE.position.x + mid * GAUGE.size.x - 40, GAUGE.end.y + 20),
			80,
			names[k],
			15
		)


func _draw_block() -> void:
	var block := Rect2(110, 230, 240, pad_top() - 236)
	MinigameArt.tile(self, block, MinigameArt.WOOD, Color(0.55, 0.4, 0.28))
	var log_rect := Rect2(130, 120, 200, 110)
	MinigameArt.tile(self, log_rect, MinigameArt.BARK, Color(0.6, 0.45, 0.3))
	draw_rect(log_rect, Color(0.2, 0.12, 0.06), false, 3.0)
	var top := Vector2(log_rect.get_center().x, log_rect.position.y)
	if view.get("wedge", []).is_empty():
		MinigameArt.caption(
			self, Vector2(log_rect.position.x, 104), log_rect.size.x, "Pas encore de coin", 17
		)
	else:
		draw_colored_polygon(
			PackedVector2Array(
				[top + Vector2(-16, -46), top + Vector2(16, -46), top + Vector2(0, 14)]
			),
			Color(0.72, 0.74, 0.78)
		)
	var struck: bool = view.get("struck", false)
	var head := top + Vector2(70, -70 if not struck else -54)
	draw_line(head, head + Vector2(110, 60), Color(0.5, 0.34, 0.2), 10)
	draw_rect(Rect2(head - Vector2(30, 18), Vector2(60, 36)), Color(0.3, 0.3, 0.33))
	MinigameArt.caption(self, Vector2(GAUGE.position.x, 96), GAUGE.size.x, "Force de la masse", 18)
	_draw_gauge(-1)
	var x := GAUGE.position.x + needle() * GAUGE.size.x
	draw_line(
		Vector2(x, GAUGE.position.y - 8), Vector2(x, GAUGE.end.y + 8), Color(1.0, 0.9, 0.6), 5
	)
	MinigameArt.caption(
		self, Vector2(GAUGE.position.x, 214), GAUGE.size.x, "Touchez pour frapper", 20
	)


func _circle(center: Vector2, radius: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k in 32:
		points.append(center + Vector2.from_angle(k * TAU / 32.0) * radius)
	return points


func _sign_top() -> float:
	return 250.0


func _dump_view() -> Dictionary:
	return {"needle": snappedf(needle(), 0.01), "wedge": not view.get("wedge", []).is_empty()}
