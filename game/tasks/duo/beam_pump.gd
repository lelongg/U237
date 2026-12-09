extends DuoMinigame

const PIVOT := Vector2(390, 112)
const ARM := 250.0
const TILT := 0.32
const PIPE_Y := 200.0
const PIPE_LEFT := 240.0
const PIPE_RIGHT := 540.0
const SLOTS := 6
const WATER := Color(0.35, 0.6, 0.85)

var _pressing := false


func _init() -> void:
	instruction = "Pompez chacun à votre tour ; celui qui attend bouche les fuites du tuyau."


func side() -> float:
	return float(view.get("side", -1.0))


func press_rect() -> Rect2:
	return Rect2(20 if side() < 0 else 580, 104, 180, 100)


func leak_at(slot: int) -> Vector2:
	return Vector2(lerpf(PIPE_LEFT, PIPE_RIGHT, (slot + 0.5) / SLOTS), PIPE_Y)


func _game_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton:
		return
	var press := event as InputEventMouseButton
	if press.pressed:
		if press_rect().has_point(press.position):
			_pressing = true
			send("press", true)
			return
		for slot: int in view.get("leaks", []):
			if press.position.distance_to(leak_at(slot)) < 34:
				send("plug", slot)
				return
	elif _pressing:
		_pressing = false
		send("press", false)


func _draw_scene() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.4, 0.38, 0.36))
	_draw_pipe()
	_draw_beam()
	_draw_tank()
	_draw_button()
	var bar := Rect2(16, 76, 140, 8)
	draw_rect(bar, Color(0, 0, 0, 0.6))
	var share := clampf(float(view.get("left", 0.0)) / 14.0, 0.0, 1.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, bar.size.y)), Color(0.9, 0.7, 0.3))
	var cadence := float(view.get("cadence", -1.0))
	if cadence >= 0.0:
		var rope := Rect2(16, 92, 140, 6)
		draw_rect(rope, Color(0, 0, 0, 0.6))
		draw_rect(
			Rect2(rope.position, Vector2(rope.size.x * cadence, rope.size.y)),
			Color(0.85, 0.75, 0.55).lerp(Color(0.95, 0.3, 0.2), 1.0 - cadence)
		)
		MinigameArt.caption(self, Vector2(16, 114), 140, "Corde", 14)


func _draw_pipe() -> void:
	draw_rect(
		Rect2(PIPE_LEFT - 20, PIPE_Y - 12, PIPE_RIGHT - PIPE_LEFT + 40, 24), Color(0.22, 0.2, 0.2)
	)
	draw_rect(
		Rect2(PIPE_LEFT - 20, PIPE_Y - 8, PIPE_RIGHT - PIPE_LEFT + 40, 16), Color(0.45, 0.42, 0.4)
	)
	draw_line(
		Vector2(PIVOT.x, PIVOT.y + 20), Vector2(PIVOT.x, PIPE_Y - 8), Color(0.3, 0.28, 0.27), 16
	)
	var mine: bool = view.get("turn", false)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.015)
	for slot: int in view.get("leaks", []):
		var at := leak_at(slot)
		for k in 5:
			var drop := (
				at + Vector2((k - 2) * 7.0, -18.0 - fmod(Time.get_ticks_msec() * 0.08 + k * 9, 30))
			)
			draw_circle(drop, 4, WATER)
		draw_circle(at, 12, Color(0.1, 0.1, 0.12))
		if not mine:
			draw_arc(at, 26 + pulse * 6, 0, TAU, 24, Color(1, 0.85, 0.4), 3)


func _draw_beam() -> void:
	var tilt := float(view.get("beam", 0.0)) * TILT
	var direction := Vector2.from_angle(PI - tilt)
	var left := PIVOT + direction * ARM
	var right := PIVOT - direction * ARM
	draw_rect(Rect2(PIVOT.x - 14, PIVOT.y, 28, PIPE_Y - PIVOT.y - 8), Color(0.35, 0.25, 0.15))
	draw_line(left, right, Color(0.2, 0.13, 0.07), 18)
	draw_line(left, right, Color(0.55, 0.38, 0.22), 12)
	draw_circle(PIVOT, 12, Color(0.3, 0.3, 0.32))
	for end: Vector2 in [left, right]:
		var own := (end.x < PIVOT.x) == (side() < 0)
		draw_circle(end, 16, Color(0.95, 0.75, 0.35) if own else Color(0.4, 0.3, 0.2))
		draw_arc(end, 16, 0, TAU, 20, Color(0.15, 0.1, 0.05), 3)


func _draw_tank() -> void:
	var tank := Rect2(PIVOT.x - 50, PIPE_Y + 14, 100, 0)
	tank.size.y = maxf(10.0, pad_top() - tank.position.y - 6)
	draw_rect(tank, Color(0.15, 0.12, 0.1))
	var water := clampf(float(view.get("water", 0.0)), 0.0, 1.0)
	var height := (tank.size.y - 4) * water
	draw_rect(Rect2(tank.position.x + 2, tank.end.y - 2 - height, tank.size.x - 4, height), WATER)
	draw_rect(tank, Color(0.6, 0.5, 0.35), false, 3.0)


func _draw_button() -> void:
	var rect := press_rect()
	var mine: bool = view.get("turn", false)
	var stuck: bool = view.get("stuck", false)
	var color := Color(0.16, 0.11, 0.07, 0.92)
	if mine:
		color = Color(0.55, 0.4, 0.18) if not view.get("held", false) else Color(0.8, 0.6, 0.25)
	draw_rect(rect, color)
	draw_rect(rect, Color(0.95, 0.75, 0.35) if mine else Color(0.4, 0.3, 0.2), false, 3.0)
	var label := "Appuyez !" if mine else "Attendez"
	if mine and stuck:
		label = "Grippée : maintenez"
		var share := float(view.get("hold_share", 0.0)) if view.get("held", false) else 0.0
		var bar := Rect2(
			rect.position + Vector2(14, rect.size.y - 18), Vector2(rect.size.x - 28, 8)
		)
		draw_rect(bar, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * share, 8)), Color(1, 0.85, 0.4))
	MinigameArt.caption(
		self, rect.position + Vector2(0, 56), rect.size.x, label, 22 if mine else 18
	)


func _sign_top() -> float:
	return 150.0


func _dump_view() -> Dictionary:
	return {
		"water": view.get("water", 0.0),
		"turn": view.get("turn", false),
		"leaks": view.get("leaks", []).size(),
		"pressing": _pressing,
	}
