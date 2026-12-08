extends ScoreMinigame

const WORLD := 2400.0
const START_HEIGHT := 70.0
const MAX_SPEED := 1500.0

@export var gravity := 900.0
@export var flat_ratio := 0.6
@export var min_skip_speed := 180.0
@export var bounce := 0.55
@export var drag := 0.8
@export var restart_seconds := 1.2

var _press := Vector2.ZERO
var _press_time := 0.0
var _clock := 0.0
var _flying := false
var _stone := Vector2.ZERO
var _stone_v := Vector2.ZERO
var _skips := 0
var _throws := 0
var _score := 0
var _runs := 0
var _over := 0.0
var _rings: Array[Dictionary] = []
var _verdict := 0.0


func _init() -> void:
	instruction = "Lancez d'un glissé vif et rasant : assez de ricochets pour passer la bouée."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func needed() -> int:
	return 1 + _throws / 2


func water_y() -> float:
	return size.y * 0.62


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _flying or _over > 0.0 or _verdict > 0.0 or medal() >= 3:
		return
	if event.pressed:
		_press = event.position
		_press_time = _clock
		return
	var swipe: Vector2 = event.position - _press
	var seconds := maxf(_clock - _press_time, 1.0 / 30.0)
	if swipe.x < 30.0:
		return
	_stone_v = (swipe / seconds * 0.5).limit_length(MAX_SPEED)
	_stone = Vector2(0, -START_HEIGHT)
	_skips = 0
	_flying = true
	Sfx.play(&"task_hit")


func _process(delta: float) -> void:
	_clock += delta
	for r in _rings:
		r.life -= delta
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r.life > 0.0)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if _verdict > 0.0:
		_verdict -= delta
		queue_redraw()
		return
	if not _flying or size.x <= 0.0:
		queue_redraw()
		return
	_stone_v.y += gravity * delta
	_stone += _stone_v * delta
	if _stone.y >= 0.0:
		_rings.append({"x": _stone.x, "life": 0.8})
		if _stone_v.x > min_skip_speed and _stone_v.y < _stone_v.x * flat_ratio:
			_stone.y = 0.0
			_stone_v = Vector2(_stone_v.x * drag, -_stone_v.y * bounce)
			_skips += 1
			_score += 1
			Sfx.play(&"task_hit")
			record(_score)
		else:
			_land()
	elif _stone.x > WORLD:
		_land()
	queue_redraw()


func _land() -> void:
	_flying = false
	_verdict = 0.6
	if _skips >= needed():
		_throws += 1
		return
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func _draw() -> void:
	var scale := size.x / WORLD
	draw_rect(Rect2(Vector2.ZERO, Vector2(size.x, water_y())), Color(0.42, 0.4, 0.45))
	draw_rect(Rect2(0, water_y(), size.x, size.y - water_y()), Color(0.12, 0.2, 0.26))
	MinigameArt.tile(
		self, Rect2(0, water_y() - 60, 70, 60), MinigameArt.WALL, Color(0.5, 0.46, 0.42)
	)
	for r in _rings:
		var at := Vector2(40 + r.x * scale, water_y())
		draw_arc(at, (0.8 - r.life) * 40 + 6, PI, TAU, 16, Color(0.8, 0.9, 1.0, r.life), 2.0)
	var buoy := Vector2(40 + _buoy_x() * scale, water_y() - 8)
	draw_circle(buoy, 12, Color(0.85, 0.3, 0.2))
	draw_line(buoy, buoy + Vector2(0, -30), Color(0.3, 0.2, 0.1), 3.0)
	if _flying:
		draw_circle(Vector2(40 + _stone.x * scale, water_y() + _stone.y), 8, Color(0.6, 0.6, 0.62))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	MinigameArt.caption(self, Vector2(0, 80), size.x, "Ricochets voulus : %d" % needed(), 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.9), size.x, "Plouf ! On recommence", 26)


func _buoy_x() -> float:
	return minf(WORLD * 0.9, 300.0 + needed() * 280.0)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"throws": _throws,
		"skips": _skips,
		"needed": needed(),
		"flying": _flying,
	}


func _reset() -> void:
	_score = 0
	_throws = 0
	_skips = 0
	_flying = false
