extends ScoreMinigame

enum Phase { SHOW, INPUT, PAUSE }

const BELLS := [
	Color(0.85, 0.42, 0.25), Color(0.35, 0.7, 0.55), Color(0.6, 0.7, 0.9), Color(0.95, 0.78, 0.3)
]
const SEED := 6007
const LENGTH := 40
const RADIUS := 56.0

@export var first_length := 3
@export var lead_seconds := 0.7
@export var base_period := 0.75
@export var period_shrink := 0.93
@export var min_period := 0.32
@export var pause_seconds := 0.6
@export var idle_seconds := 4.0
@export var restart_seconds := 1.3

var _sequence: Array[int] = []
var _phase := Phase.SHOW
var _timer := 0.0
var _round := 0
var _typed := 0
var _lit := -1
var _lit_time := 0.0
var _score := 0
var _runs := 0
var _over := 0.0
var _wrong := -1


func _init() -> void:
	instruction = "Écoutez la volée, puis rejouez-la dans le même ordre."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	seed_rolls(SEED)
	for i in LENGTH:
		_sequence.append(roll_index(BELLS.size()))
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if _phase != Phase.INPUT:
		return
	var bell := bell_at(event.position)
	if bell < 0:
		return
	_ring(bell, 0.25)
	_timer = 0.0
	if bell != _sequence[_typed]:
		_wrong = bell
		_fail()
		return
	_typed += 1
	if _typed >= length():
		_score += 1
		record(_score)
		_round += 1
		_phase = Phase.PAUSE
		_timer = 0.0


func _process(delta: float) -> void:
	_lit_time = maxf(0.0, _lit_time - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_timer += delta
	match _phase:
		Phase.SHOW:
			var note := floori((_timer - lead_seconds) / period())
			if note >= length():
				_phase = Phase.INPUT
				_timer = 0.0
				_typed = 0
			elif note >= 0 and _timer - lead_seconds - note * period() < delta:
				_ring(_sequence[note], period() * 0.7)
		Phase.INPUT:
			if _timer >= idle_seconds:
				_wrong = -1
				_fail()
		Phase.PAUSE:
			if _timer >= pause_seconds:
				_phase = Phase.SHOW
				_timer = 0.0
	queue_redraw()


func length() -> int:
	return mini(first_length + _round, LENGTH)


func period() -> float:
	return maxf(min_period, base_period * pow(period_shrink, _round))


func bell_center(index: int) -> Vector2:
	return Vector2(size.x * (0.2 + 0.2 * index), size.y * 0.6)


func bell_at(at: Vector2) -> int:
	for i in BELLS.size():
		if bell_center(i).distance_to(at) <= RADIUS + 14.0:
			return i
	return -1


func _ring(bell: int, seconds: float) -> void:
	_lit = bell
	_lit_time = seconds
	Sfx.play(&"bell")


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func _reset() -> void:
	_round = 0
	_score = 0
	_typed = 0
	_wrong = -1
	_phase = Phase.SHOW
	_timer = 0.0


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.4, 0.33, 0.28)
	)
	draw_rect(Rect2(0, size.y * 0.6 - RADIUS - 46, size.x, 14), Color(0.3, 0.2, 0.12))
	for i in BELLS.size():
		var lit := _lit == i and _lit_time > 0.0
		_draw_bell(bell_center(i), BELLS[i], lit, i == _wrong and _over > 0.0)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	var text := ""
	if _over > 0.0:
		text = "Fausse note !" if _wrong >= 0 else "Trop lent !"
	elif _phase == Phase.SHOW:
		text = "Écoutez…"
	elif _phase == Phase.INPUT:
		text = "À vous : %d / %d" % [_typed, length()]
	MinigameArt.caption(self, Vector2(0, size.y - 22), size.x, text, 26)


func _draw_bell(at: Vector2, metal: Color, lit: bool, wrong: bool) -> void:
	var swing := 0.25 if lit else 0.0
	if lit:
		MinigameArt.glow(self, at, 120, Color(metal.lightened(0.3), 0.7))
	draw_line(at + Vector2(0, -RADIUS - 40), at + Vector2(0, -RADIUS), Color(0.2, 0.14, 0.1), 6.0)
	draw_set_transform(at + Vector2(0, -RADIUS), swing)
	var shape := PackedVector2Array(
		[
			Vector2(-24, 0),
			Vector2(24, 0),
			Vector2(34, RADIUS),
			Vector2(54, RADIUS * 1.6),
			Vector2(-54, RADIUS * 1.6),
			Vector2(-34, RADIUS),
		]
	)
	var body := metal.lightened(0.35) if lit else metal.darkened(0.15)
	draw_colored_polygon(shape, body)
	shape.append(shape[0])
	draw_polyline(shape, Color(0.08, 0.06, 0.05), 4.0)
	draw_circle(Vector2(0, RADIUS * 1.6), 12, Color(0.15, 0.12, 0.1))
	draw_set_transform(Vector2.ZERO)
	if wrong:
		draw_arc(at + Vector2(0, 10), RADIUS + 24, 0, TAU, 32, Color(0.95, 0.2, 0.15), 5.0)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"phase": Phase.keys()[_phase],
		"typed": _typed,
		"length": length(),
		"sequence": _sequence.slice(0, length()),
		"size": size,
		"origin": get_global_rect().position,
	}
