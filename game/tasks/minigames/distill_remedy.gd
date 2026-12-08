extends TaskMinigame

const BAND := Vector2(0.55, 0.78)
const GLOW := Color(0.55, 0.82, 0.38)
const GLASS := Color(0.6, 0.68, 0.6, 0.5)
const HOT := Color(0.95, 0.45, 0.15)
const GAUGE_BACK := Color(0.12, 0.1, 0.08)

@export var heat_rate := 0.5
@export var cool_rate := 0.35
@export var seconds_per_drop := 1.0

var heat := 0.2
var heating := false
var _drops_left := 0
var _drops_total := 1
var _in_band := 0.0
var _boil_flash := 0.0
var _boils := 0
var _time := 0.0


func _init() -> void:
	instruction = "Maintenez pour chauffer, relâchez pour refroidir : l'aiguille dans le vert."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_drops_left = steps_left
	_drops_total = maxi(1, steps_total)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		heating = event.pressed


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		heating = false


func _process(delta: float) -> void:
	_time += delta
	_boil_flash = maxf(0.0, _boil_flash - delta)
	if _drops_left <= 0:
		return
	heat = clampf(heat + (heat_rate if heating else -cool_rate) * delta, 0.0, 1.0)
	if heat >= 1.0:
		_boils += 1
		_boil_flash = 0.6
		_in_band = 0.0
		heat = 0.35
	elif heat >= BAND.x and heat <= BAND.y:
		_in_band += delta
		if _in_band >= seconds_per_drop:
			_in_band = 0.0
			_drops_left -= 1
			stepped.emit()
			if _drops_left == 0:
				finished.emit()
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.42, 0.38, 0.34))
	var bench := Rect2(0, size.y * 0.88, size.x, size.y * 0.12)
	MinigameArt.tile(self, bench, MinigameArt.DARK_PLANKS, Color(0.6, 0.48, 0.36))
	draw_line(bench.position, bench.position + Vector2(size.x, 0), MinigameArt.SHADOW, 4.0)
	var base := Vector2(size.x * 0.4, size.y * 0.88)
	MinigameArt.glow(self, base + Vector2(0, -30), 90 + 90 * heat, Color(HOT, 0.25 + 0.3 * heat))
	var flame := 0.25 + heat * 0.9
	for i in 3:
		var wobble := sin(_time * 9.0 + i * 2.0) * 4.0
		var tip := base + Vector2(-20 + i * 20 + wobble, -50 * flame - 10 * (i % 2))
		var points := PackedVector2Array(
			[base + Vector2(-34 + i * 20, 0), tip, base + Vector2(-6 + i * 20, 0)]
		)
		draw_colored_polygon(points, HOT.lerp(Color(1, 0.85, 0.4), 0.5 * (i % 2)))
	var flask := base + Vector2(0, -120)
	var liquid := GLOW
	liquid.a = 0.35 + heat * 0.5
	MinigameArt.glow(self, flask, 150, Color(GLOW, 0.1 + heat * 0.25))
	draw_circle(flask, 66, GLASS)
	draw_circle(flask + Vector2(0, 8), 56, liquid)
	draw_arc(flask, 66, 0, TAU, 40, Color(0.85, 0.95, 0.85, 0.5), 2.0, true)
	draw_arc(flask, 52, PI * 1.1, PI * 1.45, 10, Color(1, 1, 1, 0.45), 5.0, true)
	if _boil_flash > 0.0:
		draw_circle(flask, 80, Color(1, 0.4, 0.2, _boil_flash))
	draw_rect(Rect2(flask + Vector2(-14, -130), Vector2(28, 70)), GLASS)
	draw_line(flask + Vector2(0, -130), flask + Vector2(150, -100), GLASS, 10.0)
	var drip := flask + Vector2(150, -100)
	draw_line(drip, drip + Vector2(0, 60), GLASS, 6.0)
	var vial := drip + Vector2(0, 120)
	draw_rect(Rect2(vial - Vector2(24, 50), Vector2(48, 70)), GLASS)
	var filled := 1.0 - float(_drops_left) / _drops_total
	draw_rect(Rect2(vial + Vector2(-20, 16 - 62 * filled), Vector2(40, 62 * filled)), GLOW)
	MinigameArt.shade(self, size, flask, size.x * 0.45)
	_draw_gauge(Vector2(size.x * 0.82, size.y * 0.62), 90.0)


func dump_state() -> Dictionary:
	return {"heat": snappedf(heat, 0.01), "left": _drops_left, "boils": _boils, "heating": heating}


func _draw_gauge(center: Vector2, radius: float) -> void:
	var start := PI * 0.85
	var span := PI * 1.3
	draw_circle(center, radius + 16, MinigameArt.SHADOW)
	draw_arc(center, radius + 14, 0, TAU, 48, Color(0.55, 0.42, 0.25), 4.0, true)
	draw_arc(center, radius, start, start + span, 40, GAUGE_BACK, 18.0)
	draw_arc(center, radius, start + span * BAND.x, start + span * BAND.y, 16, GLOW, 18.0)
	draw_arc(center, radius, start + span * 0.92, start + span, 8, HOT, 18.0)
	var needle := Vector2.from_angle(start + span * heat) * (radius - 4)
	draw_line(center, center + needle, Color(0.95, 0.92, 0.85), 4.0, true)
	draw_circle(center, 8, Color(0.95, 0.92, 0.85))
