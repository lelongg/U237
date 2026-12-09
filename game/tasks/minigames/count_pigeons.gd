extends ScoreMinigame

enum Phase { FLIGHT, ANSWER }

const SEED := 7351
const BUTTON := Vector2(120, 76)
const ROOST := Vector2(118, 150)

@export var first_count := 3
@export var max_count := 15
@export var base_flight := 2.6
@export var flight_shrink := 0.95
@export var min_flight := 1.3
@export var answer_seconds := 4.0
@export var restart_seconds := 1.4
@export var crow_round := 4
@export var both_ways_round := 7

var _phase := Phase.FLIGHT
var _timer := 0.0
var _round := 0
var _count := 0
var _flight := 1.0
var _birds: Array[Dictionary] = []
var _offset := 0
var _score := 0
var _runs := 0
var _over := 0.0
var _picked := -1
var _flash := 0.0


func _init() -> void:
	instruction = "Comptez les pigeons qui s'envolent du beffroi, puis touchez le bon nombre."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if _phase != Phase.ANSWER:
		return
	var choice := button_at(event.position)
	if choice < 0:
		return
	_picked = choice
	if option(choice) != _count:
		_fail()
		return
	_score += 1
	_flash = 0.3
	Sfx.play(&"task_hit")
	record(_score)
	_round += 1
	_launch()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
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
	if _phase == Phase.FLIGHT and _timer >= _flight:
		_phase = Phase.ANSWER
		_timer = 0.0
	elif _phase == Phase.ANSWER and _timer >= answer_seconds:
		_picked = -1
		_fail()
	queue_redraw()


func option(index: int) -> int:
	return _count - _offset + index


func button_rect(index: int) -> Rect2:
	var center := Vector2(size.x * (0.35 + 0.15 * index) + 40.0, size.y * 0.62)
	return Rect2(center - BUTTON / 2.0, BUTTON)


func button_at(at: Vector2) -> int:
	for i in 3:
		if button_rect(i).grow(8).has_point(at):
			return i
	return -1


func bird_at(bird: Dictionary) -> Vector2:
	var t: float = _timer - bird.delay
	if _phase != Phase.FLIGHT or t < 0.0:
		return Vector2(-100, -100)
	var path: Vector2 = Vector2.from_angle(bird.angle) * bird.speed * t
	var start := ROOST
	if bird.back:
		start = Vector2(size.x + 30, ROOST.y - 60)
	return start + path + Vector2(0, sin(t * 7.0 + bird.wobble) * 10.0)


func _launch() -> void:
	seed_rolls(SEED + _round * 29)
	_count = mini(first_count + _round, max_count)
	_flight = maxf(min_flight, base_flight * pow(flight_shrink, _round))
	_birds.clear()
	var crows := 0
	if _round >= crow_round:
		crows = mini(1 + (_round - crow_round) / 2, 4)
	for i in _count + crows:
		var delay := roll() * _flight * 0.45
		var speed := (size.x if size.x > 0.0 else 780.0) / (_flight * 0.55) * (0.85 + 0.3 * roll())
		var angle := -0.2 + roll() * 0.28
		var back := _round >= both_ways_round and i % 3 == 1
		(
			_birds
			. append(
				{
					"delay": delay,
					"speed": speed,
					"angle": PI - angle if back else angle,
					"wobble": roll() * TAU,
					"crow": i >= _count,
					"back": back,
				}
			)
		)
	_offset = roll_index(3)
	if _round == crow_round:
		announce("Les corbeaux ne comptent pas !")
	elif _round == both_ways_round:
		announce("Des pigeons rentrent au beffroi !")
	_phase = Phase.FLIGHT
	_timer = 0.0
	_picked = -1


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func jump(level: int) -> void:
	_round = level
	_launch()


func _reset() -> void:
	_round = 0
	_score = 0
	_launch()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.46, 0.52, 0.62))
	MinigameArt.glow(self, Vector2(size.x * 0.75, size.y * 0.2), 260, Color(1, 0.9, 0.7, 0.35))
	_draw_belfry()
	for bird in _birds:
		_draw_bird(bird_at(bird), bird)
	if _phase == Phase.ANSWER or _over > 0.0:
		for i in 3:
			_draw_button(i)
	MinigameArt.vignette(self, size)
	draw_news()
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	var text := ""
	if _over > 0.0:
		text = "Il y en avait %d !" % _count
	elif _phase == Phase.ANSWER:
		text = "Combien de pigeons ?"
	MinigameArt.caption(self, Vector2(150, size.y - 24), size.x - 150, text, 26)


func _draw_belfry() -> void:
	var stone := Color(0.3, 0.27, 0.26)
	var tower := Rect2(ROOST.x - 60, ROOST.y - 30, 120, size.y - ROOST.y + 30)
	MinigameArt.tile(self, tower, MinigameArt.WALL, Color(0.55, 0.5, 0.48))
	draw_rect(tower, Color(0.08, 0.06, 0.05), false, 3.0)
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(ROOST.x - 72, ROOST.y - 30),
				Vector2(ROOST.x + 72, ROOST.y - 30),
				Vector2(ROOST.x, ROOST.y - 120),
			]
		),
		stone
	)
	draw_rect(Rect2(ROOST.x - 22, ROOST.y - 14, 44, 40), Color(0.06, 0.05, 0.05))
	draw_arc(Vector2(ROOST.x, ROOST.y - 14), 22, PI, TAU, 12, Color(0.06, 0.05, 0.05), 8.0)


func _draw_bird(at: Vector2, bird: Dictionary) -> void:
	if at.x < -50 or at.x > size.x + 50 or at.y < -50:
		return
	var flap := sin(_timer * 18.0 + bird.wobble) * 10.0
	var body := Color(0.92, 0.92, 0.95)
	var ink := Color(0.1, 0.1, 0.12)
	if bird.crow:
		body = Color(0.05, 0.05, 0.07)
		ink = Color(0.6, 0.6, 0.65)
	draw_line(at, at + Vector2(-24, -8 - flap), ink, 9.0)
	draw_line(at, at + Vector2(24, -8 - flap), ink, 9.0)
	draw_line(at, at + Vector2(-23, -8 - flap), body, 5.0)
	draw_line(at, at + Vector2(23, -8 - flap), body, 5.0)
	draw_circle(at, 9, ink)
	draw_circle(at, 7, body)


func _draw_button(index: int) -> void:
	var rect := button_rect(index)
	var fill := Color(0.24, 0.18, 0.13)
	if _over > 0.0 and option(index) == _count:
		fill = Color(0.55, 0.45, 0.15)
	elif _over > 0.0 and index == _picked:
		fill = Color(0.55, 0.15, 0.12)
	draw_rect(rect, fill)
	draw_rect(rect, Color(0.8, 0.62, 0.3), false, 3.0)
	MinigameArt.caption(self, rect.position + Vector2(0, 52), rect.size.x, str(option(index)), 40)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"phase": Phase.keys()[_phase],
		"count": _count,
		"offset": _offset,
		"flight": snappedf(_flight, 0.01),
		"size": size,
		"origin": get_global_rect().position,
	}
