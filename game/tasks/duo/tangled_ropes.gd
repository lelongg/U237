extends DuoMinigame

const ROPE := Color(0.82, 0.68, 0.45)
const ROPE_EDGE := Color(0.3, 0.2, 0.1)
const WATER := Color(0.3, 0.55, 0.8)
const RATS := Color(0.4, 0.38, 0.36)
const LANTERN := 95.0
const SLANT := 0.035
const PIECE := 8.0
const SPAN := 520.0

var _lantern := Vector2(-1, -1)


func _init() -> void:
	instruction = "Le guide suit les cordes dans le nœud, l'autre ne voit que les bouts : laquelle tirer ?"


func lane_x(lane: int) -> float:
	var ropes: int = view.get("ropes", 3)
	return size.x * 0.5 + (lane - (ropes - 1) * 0.5) * SPAN / maxi(ropes, 1)


func rope_rect(rope: int) -> Rect2:
	return Rect2(lane_x(rope) - 40, 80, 80, 200)


func _game_input(event: InputEvent) -> void:
	if guiding():
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			if event is InputEventMouseMotion and event.button_mask == 0:
				return
			_lantern = event.position
		return
	if event is InputEventMouseButton and event.pressed:
		for rope in int(view.get("ropes", 0)):
			if rope_rect(rope).has_point(event.position):
				send("pull", rope)
				return


func _draw_scene() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.38, 0.36, 0.34))
	if guiding():
		_draw_tangle()
	else:
		_draw_rim()
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(float(view.get("left", 0.0)) / 14.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))


func _tangle_rect() -> Rect2:
	return Rect2(0, 78, size.x, pad_top() - 78 - 40)


func _draw_tangle() -> void:
	var area := _tangle_rect()
	draw_rect(
		Rect2(size.x * 0.5 - SPAN * 0.5 - 30, area.position.y - 6, SPAN + 60, area.size.y + 44),
		Color(0.04, 0.03, 0.03, 0.85)
	)
	var ropes: int = view.get("ropes", 3)
	var dark: bool = view.get("dark", false)
	if _lantern.x < 0.0:
		_lantern = area.get_center()
	for top in ropes:
		var points := _rope_path(top, area)
		for k in points.size() - 1:
			_draw_piece(points[k], points[k + 1], dark)
	if dark:
		MinigameArt.glow(self, _lantern, LANTERN, Color(1.0, 0.8, 0.45, 0.35))
	for lane in ropes:
		var peg := Vector2(lane_x(lane), area.position.y)
		draw_circle(peg, 13, Color(0.45, 0.3, 0.18))
		MinigameArt.caption(self, peg + Vector2(-20, 6), 40, str(lane + 1), 16)
	var full: Array = view.get("full", [])
	for lane in ropes:
		var at := Vector2(lane_x(lane), area.end.y + 18)
		var color := WATER if lane in full else RATS
		draw_colored_polygon(
			PackedVector2Array(
				[
					at + Vector2(-20, -16),
					at + Vector2(20, -16),
					at + Vector2(15, 18),
					at + Vector2(-15, 18)
				]
			),
			color
		)
		if lane not in full:
			draw_circle(at + Vector2(0, -16), 7, Color(0.25, 0.22, 0.2))
			draw_circle(at + Vector2(4, -20), 2, Color(0.9, 0.3, 0.2))


func _rope_path(top: int, area: Rect2) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2(lane_x(top), area.position.y)])
	var lane := top
	for cross: Array in view.get("crossings", []):
		var height := float(cross[0])
		var left := int(cross[1])
		if lane != left and lane != left + 1:
			continue
		var next := left + 1 if lane == left else left
		points.append(Vector2(lane_x(lane), area.position.y + (height - SLANT) * area.size.y))
		points.append(Vector2(lane_x(next), area.position.y + (height + SLANT) * area.size.y))
		lane = next
	points.append(Vector2(lane_x(lane), area.end.y))
	return points


func _draw_piece(from: Vector2, to: Vector2, dark: bool) -> void:
	if not dark:
		draw_line(from, to, ROPE_EDGE, 7)
		draw_line(from, to, ROPE, 4)
		return
	var steps := maxi(1, ceili(from.distance_to(to) / PIECE))
	for k in steps:
		var a := from.lerp(to, k / float(steps))
		var b := from.lerp(to, (k + 1) / float(steps))
		var light := clampf((LANTERN - a.distance_to(_lantern)) / (LANTERN * 0.35), 0.0, 1.0)
		if light > 0.0:
			draw_line(a, b, Color(ROPE_EDGE, light), 7)
			draw_line(a, b, Color(ROPE, light), 4)


func _draw_rim() -> void:
	var beam := Rect2(size.x * 0.5 - SPAN * 0.5 - 40, 74, SPAN + 80, 16)
	draw_rect(Rect2(beam.position.x, 92, beam.size.x, 150), Color(0.03, 0.03, 0.03))
	MinigameArt.tile(self, beam, MinigameArt.WOOD, Color(0.75, 0.55, 0.38))
	var pulled: Array = view.get("pulled", [])
	for rope in int(view.get("ropes", 0)):
		var x := lane_x(rope)
		var length := 70.0 if rope in pulled else 150.0
		draw_line(Vector2(x, 90), Vector2(x, 90 + length), ROPE_EDGE, 8)
		draw_line(Vector2(x, 90), Vector2(x, 90 + length), ROPE, 5)
		draw_circle(Vector2(x, 90 + length), 9, ROPE_EDGE)
		MinigameArt.caption(self, Vector2(x - 20, 266), 40, str(rope + 1), 22)
	if int(view.get("wanted", 1)) > 1:
		MinigameArt.caption(self, Vector2(0, 64), size.x, "Deux seaux à remonter, dans l'ordre", 18)


func _sign_top() -> float:
	return size.y - 60.0


func _dump_view() -> Dictionary:
	return {"ropes": view.get("ropes", 0), "pulled": view.get("pulled", []).size()}
