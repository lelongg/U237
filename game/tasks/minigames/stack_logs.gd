extends ScoreMinigame

const WEIGHTS := [1.0, 1.4, 0.8, 1.8, 1.2, 0.6, 1.6]
const LIMIT := 1.6
const HALF := 300.0

@export var base_speed := 0.8
@export var speed_per_log := 0.05
@export var restart_seconds := 1.2

var _logs: Array[Vector2] = []
var _hand := -1.0
var _dir := 1.0
var _torque := 0.0
var _tilt := 0.0
var _score := 0
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Touchez pour poser la bûche : le chevalet doit rester en équilibre."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func weight() -> float:
	return WEIGHTS[_score % WEIGHTS.size()]


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	_logs.append(Vector2(_hand, weight()))
	_torque += _hand * weight()
	Sfx.play(&"task_hit")
	if absf(_torque) > LIMIT:
		_runs += 1
		_over = restart_seconds
		Sfx.play(&"task_miss")
		report()
		return
	_score += 1
	record(_score)


func _process(delta: float) -> void:
	var target := clampf(_torque / LIMIT, -1.0, 1.0) * 0.3
	if _over > 0.0:
		target = signf(_torque) * 0.7
	_tilt = move_toward(_tilt, target, delta * 1.5)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_hand += _dir * (base_speed + speed_per_log * _score) * delta
	if _hand > 1.0:
		_hand = 1.0
		_dir = -1.0
	elif _hand < -1.0:
		_hand = -1.0
		_dir = 1.0
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.34, 0.31, 0.3))
	var pivot := Vector2(size.x * 0.5, size.y - 70)
	draw_colored_polygon(
		PackedVector2Array([pivot, pivot + Vector2(-40, 60), pivot + Vector2(40, 60)]),
		Color(0.55, 0.38, 0.22)
	)
	draw_set_transform(pivot, _tilt)
	MinigameArt.tile(
		self, Rect2(-HALF, -16, HALF * 2, 16), MinigameArt.PLANKS, Color(0.7, 0.55, 0.4)
	)
	var stacks := {}
	for piece in _logs:
		var slot := roundi(piece.x * 10.0)
		var level: int = stacks.get(slot, 0)
		stacks[slot] = level + 1
		_draw_log(Vector2(piece.x * HALF, -30 - level * 26), piece.y)
	draw_set_transform(Vector2.ZERO)
	if _over <= 0.0:
		var at := Vector2(pivot.x + _hand * HALF, 60)
		draw_line(Vector2(at.x, 0), at, Color(0.85, 0.72, 0.5), 3.0)
		_draw_log(at + Vector2(0, 14), weight())
	var gauge := Rect2(size.x * 0.5 - 150, 100, 300, 10)
	draw_rect(gauge, Color(0, 0, 0, 0.5))
	var mark := gauge.get_center().x + clampf(_torque / LIMIT, -1.0, 1.0) * 150.0
	draw_rect(Rect2(mark - 4, 94, 8, 22), Color(1.0, 0.8, 0.35))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.45), size.x, "Tout dégringole ! On recommence", 26
		)


func _draw_log(at: Vector2, heavy: float) -> void:
	var half := 26.0 + heavy * 14.0
	var rect := Rect2(at - Vector2(half, 12), Vector2(half * 2, 24))
	MinigameArt.tile(self, rect, MinigameArt.BARK, Color(1.0, 0.82, 0.6))
	draw_rect(rect, Color(0.15, 0.09, 0.04), false, 2.0)
	draw_circle(Vector2(rect.end.x, at.y), 12, Color(0.85, 0.7, 0.45))


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"hand": snappedf(_hand, 0.001),
		"torque": snappedf(_torque, 0.001),
	}


func _reset() -> void:
	_logs.clear()
	_torque = 0.0
	_hand = -1.0
	_dir = 1.0
	_score = 0
