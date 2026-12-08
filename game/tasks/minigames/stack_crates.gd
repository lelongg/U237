extends ScoreMinigame

const CRATE := 48.0
const ROPE := 80.0
const GROUND := 16.0
const DROP_GAP := 48.0

@export var base_swing := 1.6
@export var swing_per_crate := 0.08
@export var amplitude := 0.7
@export var gravity := 1400.0
@export var restart_seconds := 1.0

var _stack: Array[float] = []
var _phase := 0.0
var _falling := false
var _crate := Vector2.ZERO
var _crate_v := Vector2.ZERO
var _score := 0
var _runs := 0
var _over := 0.0
var _view := 0.0
var _lost: Array[Dictionary] = []


func _init() -> void:
	instruction = "Touchez pour lâcher la caisse : elle doit tenir sur la pile."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _score == 0 and _over <= 0.0:
		_reset()


func hook() -> Vector2:
	var pivot := Vector2(size.x * 0.5, 0)
	return pivot + Vector2.DOWN.rotated(sin(_phase) * amplitude) * ROPE


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or _falling:
		return
	if medal() >= 3:
		return
	var speed := base_swing + swing_per_crate * _score
	var angle := sin(_phase) * amplitude
	var omega := cos(_phase) * amplitude * speed
	_crate = hook() + Vector2(0, CRATE / 2)
	_crate_v = Vector2(-cos(angle), -sin(angle)) * omega * ROPE
	_falling = true
	Sfx.play(&"task_hit")


func _top_y() -> float:
	return size.y - GROUND - (_stack.size() - _view) * CRATE


func _visible_crates() -> int:
	return maxi(1, floori((size.y - GROUND - ROPE - CRATE - DROP_GAP) / CRATE))


func _tipping_level() -> int:
	var mass := 0.0
	for i in range(_stack.size() - 1, 0, -1):
		mass += _stack[i]
		var center := mass / (_stack.size() - i)
		if absf(center - _stack[i - 1]) > CRATE * 0.5:
			return i - 1
	return -1


func _topple(level: int) -> void:
	var lean := 0.0
	for i in range(level + 1, _stack.size()):
		lean += _stack[i] - _stack[level]
	var side := signf(lean) if lean != 0.0 else 1.0
	for i in range(level + 1, _stack.size()):
		var height := i - level
		(
			_lost
			. append(
				{
					"at": Vector2(_stack[i], size.y - GROUND - (i + 0.5 - _view) * CRATE),
					"v": Vector2(side * (90.0 + 40.0 * height), -40.0),
					"angle": 0.0,
					"spin": side * (1.5 + 0.4 * height),
				}
			)
		)
	_stack.resize(level + 1)


func _process(delta: float) -> void:
	var target := maxf(0.0, _stack.size() - _visible_crates())
	_view = lerpf(_view, target, minf(1.0, delta * 5.0))
	for piece in _lost:
		piece.at += piece.v * delta
		piece.v.y += gravity * delta
		piece.angle += piece.spin * delta
	_lost = _lost.filter(func(p: Dictionary) -> bool: return p.at.y < size.y + 200.0)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_phase += delta * (base_swing + swing_per_crate * _score)
	if not _falling:
		queue_redraw()
		return
	_crate_v.y += gravity * delta
	_crate += _crate_v * delta
	var below: float = _stack[-1]
	if absf(_crate.x - below) >= CRATE:
		if _crate.y - CRATE / 2 > size.y:
			_falling = false
			_fail()
	elif _crate.y + CRATE / 2 >= _top_y():
		_falling = false
		_stack.append(_crate.x)
		var level := _tipping_level()
		if level >= 0:
			_topple(level)
			_fail()
		else:
			_score += 1
			Sfx.play(&"task_hit")
			record(_score)
	queue_redraw()


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.33, 0.34, 0.38))
	draw_rect(Rect2(0, size.y - GROUND + _view * CRATE, size.x, 40), Color(0.2, 0.14, 0.1))
	for i in _stack.size():
		_draw_crate(Vector2(_stack[i], size.y - GROUND - (i + 0.5 - _view) * CRATE))
	for piece in _lost:
		_draw_crate(piece.at, piece.angle)
	var pivot := Vector2(size.x * 0.5, 0)
	draw_rect(Rect2(pivot + Vector2(-80, -4), Vector2(160, 12)), Color(0.55, 0.38, 0.22))
	if not _falling and _over <= 0.0:
		var at := hook()
		draw_line(pivot, at, Color(0.85, 0.72, 0.5), 3.0)
		_draw_crate(at + Vector2(0, CRATE / 2))
	elif _falling:
		draw_line(pivot, hook(), Color(0.85, 0.72, 0.5), 3.0)
		_draw_crate(_crate)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.4), size.x * 0.7)
	MinigameArt.caption(self, Vector2(16, 46), 120, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 80), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.5), size.x, "Ça tombe ! On recommence", 26)


func _draw_crate(center: Vector2, angle := 0.0) -> void:
	draw_set_transform(center, angle)
	var rect := Rect2(-Vector2.ONE * CRATE / 2, Vector2.ONE * CRATE)
	MinigameArt.tile(self, rect, MinigameArt.PLANKS, Color(0.95, 0.8, 0.6))
	draw_rect(rect, Color(0.18, 0.11, 0.05), false, 4.0)
	draw_line(rect.position, rect.end, Color(0.3, 0.19, 0.08), 3.0)
	draw_set_transform(Vector2.ZERO)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"height": _stack.size(),
		"falling": _falling,
	}


func _reset() -> void:
	_stack.clear()
	_stack.append(size.x * 0.5)
	_view = 0.0
	_phase = 0.0
	_falling = false
	_score = 0
