extends ScoreMinigame

const GRACE := 0.5
const PRINT_EVERY := 0.18

@export var base_radius := 60.0
@export var min_radius := 34.0
@export var shrink_per_second := 0.8
@export var base_pace := 0.55
@export var pace_per_second := 0.035
@export var restart_seconds := 1.0

var _phase := 0.0
var _held := 0.0
var _lost := 0.0
var _following := false
var _finger := Vector2(-100, -100)
var _touching := false
var _runs := 0
var _over := 0.0
var _prints: Array[Dictionary] = []
var _print_time := 0.0


func _init() -> void:
	instruction = "Posez le doigt sur la trace et suivez-la sans la perdre."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_touching = event.pressed
		_finger = event.position
	elif event is InputEventMouseMotion:
		_finger = event.position


func _process(delta: float) -> void:
	for p in _prints:
		p.life -= delta * 0.4
	_prints = _prints.filter(func(p: Dictionary) -> bool: return p.life > 0.0)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var on := _touching and _finger.distance_to(marker()) <= _radius()
	if not _following:
		if on:
			_following = true
		queue_redraw()
		return
	_phase += delta * (base_pace + pace_per_second * _held)
	_held += delta
	_lost = 0.0 if on else _lost + delta
	_print_time += delta
	if _print_time >= PRINT_EVERY:
		_print_time = 0.0
		_prints.append({"at": marker(), "life": 1.0, "left": _prints.size() % 2 == 0})
	if _lost > GRACE:
		_runs += 1
		_over = restart_seconds
		Sfx.play(&"task_miss")
		report()
	else:
		record(floori(_held))
	queue_redraw()


func marker() -> Vector2:
	var center := size * Vector2(0.5, 0.56)
	return (
		center + Vector2(sin(_phase * 1.3) * size.x * 0.36, sin(_phase * 2.1 + 0.6) * size.y * 0.3)
	)


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.ROCK, Color(0.42, 0.36, 0.3))
	for p in _prints:
		var side := Vector2(6, 0) if p.left else Vector2(-6, 0)
		var color := Color(0.1, 0.06, 0.03, p.life * 0.8)
		draw_circle(p.at + side, 7, color)
		for k in 3:
			draw_circle(p.at + side + Vector2(-6 + k * 6, -10), 3, color)
	var at := marker()
	var lost := _lost > 0.0 and _following
	var ring := Color(1.0, 0.3, 0.2) if lost else Color(1.0, 0.85, 0.5)
	MinigameArt.glow(self, at, _radius() * 2.4, Color(ring, 0.5))
	draw_arc(at, _radius(), 0, TAU, 40, ring, 3.0, true)
	draw_circle(at, 9, ring)
	if _touching:
		draw_circle(_finger, 14, Color(1, 1, 1, 0.35))
	MinigameArt.shade(self, size, at, size.x * 0.6)
	MinigameArt.caption(self, Vector2(0, 46), size.x, "%.1f s" % _held, 36)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d s" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.45), size.x, "Piste perdue ! On recommence", 26
		)
	elif not _following:
		MinigameArt.caption(
			self, Vector2(at.x - 160, at.y + _radius() + 30), 320, "Posez le doigt ici", 20
		)


func dump_state() -> Dictionary:
	return {
		"held": snappedf(_held, 0.1),
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"following": _following,
		"marker": get_global_rect().position + marker(),
		"lost": snappedf(_lost, 0.01),
	}


func _radius() -> float:
	return maxf(min_radius, base_radius - shrink_per_second * _held)


func _reset() -> void:
	_phase = 0.0
	_held = 0.0
	_lost = 0.0
	_following = false
	_prints.clear()
