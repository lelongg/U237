extends DuoMinigame

const MAP_X := 390.0
const MAP_SCALE := 120.0
const MAP_BOTTOM := 262.0
const MAP_UNIT := 44.0
const ROAD_FAR := 96.0
const ROAD_NEAR := 262.0
const LANTERN := 90.0
const STONE := Color(0.22, 0.2, 0.2)
const WALKER := Color(0.6, 0.3, 0.2)

var _braking := false
var _lantern := Vector2.ZERO


func _init() -> void:
	instruction = "Le guide voit la rue d'en haut, le cocher ne voit que deux pas dans la brume."


func left_rect() -> Rect2:
	return Rect2(14, 150, 150, 84)


func right_rect() -> Rect2:
	return Rect2(size.x - 164, 150, 150, 84)


func brake_rect() -> Rect2:
	return Rect2(14, 246, 150, 60)


func _game_input(event: InputEvent) -> void:
	if guiding() or not event is InputEventMouseButton:
		return
	var press := event as InputEventMouseButton
	if press.pressed:
		if left_rect().has_point(press.position):
			send("lane", -1)
		elif right_rect().has_point(press.position):
			send("lane", 1)
		elif brake_rect().has_point(press.position):
			_braking = true
			send("brake", true)
	elif _braking:
		_braking = false
		send("brake", false)


func _tick_view(_delta: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	var ahead := 0.6 + 1.9 * (1.0 + sin(t * 1.5))
	_lantern = Vector2(MAP_X + sin(t * 2.3) * 90.0, MAP_BOTTOM - ahead * MAP_UNIT)


func _draw_scene() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.36, 0.36, 0.38))
	if guiding():
		_draw_map()
	else:
		_draw_fog_road()
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(float(view.get("progress", 0.0)), 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))
	MinigameArt.caption(self, Vector2(16, 104), 140, "Trajet", 14)


func _map_at(ahead: float, x: float) -> Vector2:
	return Vector2(MAP_X + x * MAP_SCALE, MAP_BOTTOM - ahead * MAP_UNIT)


func _lit(at: Vector2) -> bool:
	return not view.get("night", false) or at.distance_to(_lantern) < LANTERN


func _draw_map() -> void:
	var top := MAP_BOTTOM - float(view.get("ahead", 4.5)) * MAP_UNIT
	var night: bool = view.get("night", false)
	var ground := Color(0.08, 0.08, 0.1) if night else Color(0.28, 0.27, 0.26)
	draw_rect(Rect2(MAP_X - 170, top - 10, 340, MAP_BOTTOM - top + 30), Color(0.12, 0.1, 0.09))
	draw_rect(Rect2(MAP_X - 150, top - 10, 300, MAP_BOTTOM - top + 30), ground)
	if night:
		MinigameArt.glow(self, _lantern, LANTERN, Color(1.0, 0.82, 0.45, 0.4))
	for lane: int in [-1, 1]:
		var lx := MAP_X + lane * 0.33 * MAP_SCALE
		for k in 10:
			var y := top + k * 22.0
			if _lit(Vector2(lx, y)):
				draw_line(Vector2(lx, y), Vector2(lx, y + 10), Color(1, 1, 1, 0.25), 2)
	for rut: Array in view.get("ruts", []):
		var at := _map_at(float(rut[0]), 0.0)
		if _lit(at):
			draw_rect(Rect2(at.x - 140, at.y - 6, 280, 12), Color(0.35, 0.24, 0.12))
			var tip := at + Vector2(float(rut[1]) * 60, 0)
			draw_line(at, tip, Color(0.95, 0.75, 0.35), 4)
			draw_circle(tip, 6, Color(0.95, 0.75, 0.35))
	if view.has("fork"):
		_draw_fork(float(view["fork"]))
	for item: Array in view.get("obstacles", []):
		var at := _map_at(float(item[0]), float(item[1]))
		if not _lit(at):
			continue
		if item[2] == "walker":
			draw_circle(at, 13, WALKER)
			draw_circle(at + Vector2(0, -6), 6, Color(0.95, 0.85, 0.7))
		else:
			draw_circle(at, 13, STONE)
			draw_arc(at, 13, 0, TAU, 16, Color(0.2, 0.2, 0.22), 3)
	var cart := _map_at(0.0, float(view.get("x", 0.0)))
	draw_rect(Rect2(cart - Vector2(16, 20), Vector2(32, 40)), Color(0.65, 0.45, 0.25))
	draw_rect(Rect2(cart - Vector2(16, 20), Vector2(32, 40)), Color(0.95, 0.75, 0.35), false, 3.0)


func _draw_fork(ahead: float) -> void:
	var at := _map_at(ahead, 0.0)
	var side := int(view.get("fork_side", 0))
	draw_rect(Rect2(at.x - 8, at.y - 60, 16, 60), Color(0.12, 0.1, 0.09))
	for branch: int in [-1, 1]:
		var door := at + Vector2(branch * 150, -40)
		if not _lit(door):
			continue
		var color := Color(0.95, 0.75, 0.35) if branch == side else Color(0.3, 0.25, 0.2)
		draw_rect(Rect2(door - Vector2(18, 24), Vector2(36, 48)), color)
		if branch == side:
			MinigameArt.caption(self, door + Vector2(-60, -30), 120, "Client", 16)


func _road_at(ahead: float, x: float) -> Vector2:
	var t := clampf(ahead / float(view.get("fog", 0.75)), 0.0, 1.0)
	var y := lerpf(ROAD_NEAR, ROAD_FAR, sqrt(t))
	var half := lerpf(200.0, 70.0, sqrt(t))
	return Vector2(size.x * 0.5 + (x - float(view.get("x", 0.0))) * half, y)


func _draw_fog_road() -> void:
	var cx := size.x * 0.5
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(cx - 90, ROAD_FAR),
				Vector2(cx + 90, ROAD_FAR),
				Vector2(cx + 260, ROAD_NEAR + 40),
				Vector2(cx - 260, ROAD_NEAR + 40)
			]
		),
		Color(0.32, 0.3, 0.28)
	)
	if view.has("fork"):
		var at := _road_at(float(view["fork"]), 0.0)
		draw_rect(Rect2(at.x - 30, at.y - 40, 60, 40), Color(0.15, 0.13, 0.12))
		MinigameArt.caption(self, at + Vector2(-120, -46), 240, "Un carrefour !", 18)
	var items: Array = view.get("obstacles", []).duplicate()
	items.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for item: Array in items:
		var ahead := float(item[0])
		var at := _road_at(maxf(ahead, 0.0), float(item[1]))
		var scale := lerpf(1.6, 0.6, clampf(ahead / float(view.get("fog", 0.75)), 0, 1))
		if item[2] == "walker":
			draw_rect(Rect2(at - Vector2(10, 46) * scale, Vector2(20, 46) * scale), WALKER)
			draw_circle(at - Vector2(0, 54) * scale, 9 * scale, Color(0.95, 0.85, 0.7))
		else:
			draw_rect(Rect2(at - Vector2(10, 40) * scale, Vector2(20, 40) * scale), STONE)
	for band in 4:
		var y := ROAD_FAR - 30 + band * 24.0
		draw_rect(Rect2(170, y, size.x - 340, 24), Color(0.78, 0.8, 0.82, 0.6 - band * 0.15))
	var cart := Vector2(cx, ROAD_NEAR + 20)
	draw_rect(Rect2(cart - Vector2(60, 34), Vector2(120, 40)), Color(0.55, 0.38, 0.22))
	draw_rect(Rect2(cart - Vector2(60, 34), Vector2(120, 40)), Color(0.25, 0.15, 0.08), false, 3.0)
	for wheel: int in [-1, 1]:
		draw_circle(cart + Vector2(wheel * 64, 4), 16, Color(0.25, 0.17, 0.1))
	_draw_button(left_rect(), "Gauche", false)
	_draw_button(right_rect(), "Droite", false)
	_draw_button(brake_rect(), "Frein", view.get("braking", false))


func _draw_button(rect: Rect2, text: String, lit: bool) -> void:
	draw_rect(rect, Color(0.6, 0.42, 0.2) if lit else Color(0.16, 0.11, 0.07, 0.92))
	draw_rect(rect, Color(0.95, 0.75, 0.35), false, 3.0)
	MinigameArt.caption(
		self, rect.position + Vector2(0, rect.size.y * 0.5 + 9), rect.size.x, text, 24
	)


func _sign_top() -> float:
	return 60.0


func _dump_view() -> Dictionary:
	return {"x": view.get("x", 0.0), "seen": view.get("obstacles", []).size(), "braking": _braking}
