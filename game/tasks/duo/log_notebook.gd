extends DuoMinigame

const LOG_CENTER := Vector2(320, 180)
const RADIUS := 100.0
const BINS: Array[String] = ["Au feu", "Charpente", "Rebut"]
const FEATURES: Array = [
	["écorce lisse", "écorce rugueuse"],
	["peu de cernes", "beaucoup de cernes"],
	["cœur clair", "cœur sombre", "cœur noir"],
	["pas de champignon", "champignon sur l'écorce"],
]
const HEARTS: Array[Color] = [
	Color(0.88, 0.75, 0.52), Color(0.48, 0.32, 0.18), Color(0.07, 0.05, 0.04)
]
const PAPER := Color(0.86, 0.8, 0.66)
const INK := Color(0.22, 0.15, 0.1)


func _init() -> void:
	instruction = "L'un a les bûches, l'autre le carnet des règles : montrez, lisez, rangez."


func bin_rect(bin: int) -> Rect2:
	return Rect2(size.x - 190, 70 + bin * 80, 170, 66)


func _game_input(event: InputEvent) -> void:
	if guiding() or not event is InputEventMouseButton or not event.pressed:
		return
	var at: Vector2 = event.position
	for bin in BINS.size():
		if bin_rect(bin).has_point(at):
			send("sort", bin)
			return
	var distance := at.distance_to(LOG_CENTER) / RADIUS
	if distance > 1.15:
		return
	if distance > 0.8:
		send("show", 0)
	elif distance > 0.27:
		send("show", 1)
	else:
		send("show", 2)


func _draw_scene() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.38, 0.33, 0.28)
	)
	if guiding():
		_draw_notebook()
	else:
		_draw_log()
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(float(view.get("left", 0.0)) / 26.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))
	var count := (
		"Bûche %d sur %d" % [mini(int(view.get("sorted", 0)) + 1, 3), int(view.get("logs", 3))]
	)
	MinigameArt.caption(self, Vector2(16, 106), 140, count, 16)


func _condition(c: Array) -> String:
	return FEATURES[int(c[0])][int(c[1])]


func _draw_notebook() -> void:
	var page := Rect2(170, 62, 400, pad_top() - 72)
	draw_rect(page, PAPER)
	draw_rect(page, Color(0.45, 0.32, 0.2), false, 3.0)
	var lines: Array[String] = ["Dans l'ordre :"]
	for clause: Array in view.get("rules", []):
		var parts: PackedStringArray = []
		for c: Array in clause[0]:
			parts.append(_condition(c))
		lines.append("%s → %s" % [" et ".join(parts), BINS[int(clause[1])]])
	lines.append("Sinon → %s" % BINS[int(view.get("fallback", 0))])
	for k in lines.size():
		var y := page.position.y + 30 + k * 30
		_ink(Vector2(page.position.x + 14, y), page.size.x - 28, lines[k], 19 if k > 0 else 16)
	var column := Rect2(size.x - 200, 62, 190, pad_top() - 72)
	draw_rect(column, Color(0.1, 0.07, 0.05, 0.8))
	MinigameArt.caption(
		self, column.position + Vector2(0, 24), column.size.x, "On vous montre :", 16
	)
	var shown: Dictionary = view.get("shown", {})
	var row := 0
	for feature: int in shown:
		var text := _condition([feature, shown[feature]])
		MinigameArt.caption(
			self, column.position + Vector2(0, 54 + row * 26), column.size.x, text, 16
		)
		row += 1


func _ink(at: Vector2, width: float, text: String, font_size: int) -> void:
	var font := get_theme_default_font()
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, width, font_size, INK)


func _draw_log() -> void:
	var features: Array = view.get("log", [0, 0, 0, 0])
	var shown: Array = view.get("shown", [])
	var rough := int(features[0]) == 1
	var bark := PackedVector2Array()
	for k in 48:
		var wobble := (8.0 if k % 2 == 0 else -2.0) if rough else 0.0
		bark.append(LOG_CENTER + Vector2.from_angle(k * TAU / 48.0) * (RADIUS + 6 + wobble))
	draw_colored_polygon(bark, Color(0.32, 0.22, 0.13) if rough else Color(0.5, 0.36, 0.22))
	draw_circle(LOG_CENTER, RADIUS * 0.82, Color(0.8, 0.64, 0.42))
	var rings := 8 if int(features[1]) == 1 else 3
	for ring in rings:
		var radius := lerpf(RADIUS * 0.27, RADIUS * 0.78, (ring + 1.0) / rings)
		draw_arc(LOG_CENTER, radius, 0, TAU, 40, Color(0.58, 0.42, 0.26), 2.0)
	draw_circle(LOG_CENTER, RADIUS * 0.22, HEARTS[int(features[2])])
	if int(features[3]) == 1:
		for angle: float in [-2.2, -1.6, -1.0]:
			var at := LOG_CENTER + Vector2.from_angle(angle) * (RADIUS + 4)
			draw_circle(at, 11, Color(0.95, 0.93, 0.85))
			draw_circle(at + Vector2(0, 4), 5, Color(0.8, 0.75, 0.65))
	for feature: int in shown:
		var radius: float = [RADIUS + 14, RADIUS * 0.55, RADIUS * 0.24, RADIUS + 14][feature]
		draw_arc(LOG_CENTER, radius, 0, TAU, 40, Color(1, 0.85, 0.4, 0.8), 3.0)
	for bin in BINS.size():
		var rect := bin_rect(bin)
		draw_rect(rect, Color(0.16, 0.11, 0.07, 0.92))
		draw_rect(rect, Color(0.95, 0.75, 0.35), false, 3.0)
		MinigameArt.caption(self, rect.position + Vector2(0, 42), rect.size.x, BINS[bin], 22)
	var hint := "Touchez l'écorce, les cernes ou le cœur pour les montrer"
	MinigameArt.caption(self, Vector2(0, 302), size.x - 200, hint, 16)


func _sign_top() -> float:
	return 56.0


func _dump_view() -> Dictionary:
	return {"shown": view.get("shown", []).size(), "rules": view.get("rules", []).size()}
