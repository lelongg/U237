extends ScoreMinigame

enum Phase { LOOK, DARK, FIND }

const SEED := 9157
const COLS := 6
const ROWS := 2
const TOP := 96.0
const COATS := [
	Color(0.7, 0.2, 0.18),
	Color(0.22, 0.42, 0.7),
	Color(0.3, 0.55, 0.25),
	Color(0.75, 0.6, 0.2),
	Color(0.5, 0.3, 0.6),
	Color(0.85, 0.82, 0.75),
]
const HATS := [
	Color(0.12, 0.1, 0.1), Color(0.6, 0.15, 0.12), Color(0.85, 0.75, 0.4), Color(0.2, 0.4, 0.3)
]
const BODY := Vector2(50, 72)

@export var first_count := 4
@export var max_count := 10
@export var base_look := 3.2
@export var look_shrink := 0.93
@export var min_look := 1.5
@export var dark_seconds := 0.7
@export var find_seconds := 5.0
@export var restart_seconds := 1.5
@export var swap_round := 5
@export var newcomer_round := 8

var _phase := Phase.LOOK
var _timer := 0.0
var _round := 0
var _people: Array[Dictionary] = []
var _free := 0
var _changed := 0
var _kind := 0
var _partner := -1
var _picked := -1
var _score := 0
var _runs := 0
var _over := 0.0
var _flash := 0.0


func _init() -> void:
	instruction = "Retenez la place : à la nuit, quelqu'un change. Touchez-le."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	if _phase != Phase.FIND:
		return
	var index := person_at(event.position)
	if index < 0:
		return
	_picked = index
	if index != _changed and index != _partner:
		_fail()
		return
	_score += 1
	_flash = 0.4
	Sfx.play(&"task_hit")
	record(_score)
	_round += 1
	_deal()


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
	match _phase:
		Phase.LOOK:
			if _timer >= look_seconds():
				_phase = Phase.DARK
				_timer = 0.0
		Phase.DARK:
			if _timer >= dark_seconds * 0.5 and not _people[_changed].done:
				_apply_change()
			if _timer >= dark_seconds:
				_phase = Phase.FIND
				_timer = 0.0
		Phase.FIND:
			if _timer >= find_seconds:
				_picked = -1
				_fail()
	queue_redraw()


func look_seconds() -> float:
	return maxf(min_look, base_look * pow(look_shrink, _round))


func cell_foot(cell: int) -> Vector2:
	var width := (size.x - 60.0) / (COLS + 0.5)
	var row := floori(cell / float(COLS))
	var height := (size.y - TOP - 20.0) / ROWS
	return Vector2(30.0 + (cell % COLS + 0.5 + 0.5 * row) * width, TOP + (row + 1) * height - 8.0)


func person_at(at: Vector2) -> int:
	for i in range(_people.size() - 1, -1, -1):
		var foot := cell_foot(_people[i].cell)
		var rect := Rect2(foot - Vector2(BODY.x / 2, BODY.y + 24), BODY + Vector2(0, 24))
		if rect.grow(8).has_point(at):
			return i
	return -1


func _deal() -> void:
	seed_rolls(SEED + _round * 37)
	var count := mini(first_count + _round, max_count)
	var cells: Array[int] = []
	for i in COLS * ROWS:
		cells.append(i)
	for i in range(cells.size() - 1, 0, -1):
		var j := roll_index(i + 1)
		var swap := cells[i]
		cells[i] = cells[j]
		cells[j] = swap
	_people.clear()
	for k in count:
		(
			_people
			. append(
				{
					"cell": cells[k],
					"coat": roll_index(COATS.size()),
					"hat": roll_index(HATS.size()),
					"done": false,
				}
			)
		)
	_free = cells[count]
	_changed = roll_index(count)
	var kinds := 3 + (1 if _round >= swap_round else 0) + (1 if _round >= newcomer_round else 0)
	_kind = roll_index(kinds)
	_people[_changed]["shift"] = roll_index(COATS.size() - 1)
	_partner = -1
	if _kind == 3:
		_partner = (_changed + 1 + _people[_changed].shift % (count - 1)) % count
	if _round == swap_round:
		announce("Deux villageois peuvent échanger leur place !")
	elif _round == newcomer_round:
		announce("Un inconnu peut se glisser sur la place !")
	_phase = Phase.LOOK
	_timer = 0.0
	_picked = -1


func _apply_change() -> void:
	var person: Dictionary = _people[_changed]
	person.done = true
	match _kind:
		0:
			person.cell = _free
		1:
			person.hat = (person.hat + 1 + person.shift % (HATS.size() - 1)) % HATS.size()
		2:
			person.coat = (person.coat + 1 + person.shift) % COATS.size()
		3:
			var cell: int = person.cell
			person.cell = _people[_partner].cell
			_people[_partner].cell = cell
		_:
			_people.append(
				{
					"cell": _free,
					"coat": person.shift,
					"hat": person.shift % HATS.size(),
					"done": true
				}
			)
			_changed = _people.size() - 1


func _fail() -> void:
	_runs += 1
	_over = restart_seconds
	Sfx.play(&"task_miss")
	report()


func jump(level: int) -> void:
	_round = level
	_deal()


func _reset() -> void:
	_round = 0
	_score = 0
	_deal()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.5, 0.46, 0.4)
	)
	MinigameArt.glow(self, size * Vector2(0.5, 0.55), 420, Color(MinigameArt.CANDLE, 0.25))
	var order := range(_people.size())
	order.sort_custom(func(a: int, b: int) -> bool: return _people[a].cell < _people[b].cell)
	for i: int in order:
		_draw_person(i)
	if _phase == Phase.DARK and _over <= 0.0:
		var dark := sin(clampf(_timer / dark_seconds, 0.0, 1.0) * PI)
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.01, 0.01, 0.03, dark))
	MinigameArt.vignette(self, size)
	draw_news()
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	var text := ""
	if _over > 0.0:
		text = "C'était lui !" if _picked >= 0 else "Trop tard !"
	elif _phase == Phase.LOOK:
		text = "Regardez bien…"
	elif _phase == Phase.FIND:
		text = "Qui a changé ?"
	MinigameArt.caption(self, Vector2(0, 86), size.x, text, 24)


func _draw_person(index: int) -> void:
	var person: Dictionary = _people[index]
	var foot := cell_foot(person.cell)
	var coat: Color = COATS[person.coat]
	var ink := Color(0.06, 0.05, 0.04)
	var body := PackedVector2Array(
		[
			foot + Vector2(-BODY.x / 2, 0),
			foot + Vector2(BODY.x / 2, 0),
			foot + Vector2(BODY.x * 0.3, -BODY.y * 0.72),
			foot + Vector2(-BODY.x * 0.3, -BODY.y * 0.72),
		]
	)
	if _over > 0.0 and (index == _changed or index == _partner):
		MinigameArt.glow(self, foot - Vector2(0, BODY.y * 0.5), 90, Color(1, 0.9, 0.5, 0.8))
	draw_colored_polygon(body, coat)
	body.append(body[0])
	draw_polyline(body, ink, 3.0)
	var head := foot - Vector2(0, BODY.y * 0.72 + 16)
	draw_circle(head, 18, Color(0.88, 0.72, 0.58))
	draw_arc(head, 18, 0, TAU, 20, ink, 3.0)
	var hat: Color = HATS[person.hat]
	draw_rect(Rect2(head + Vector2(-26, -14), Vector2(52, 8)), hat)
	draw_rect(Rect2(head + Vector2(-16, -36), Vector2(32, 24)), hat)
	draw_rect(Rect2(head + Vector2(-16, -36), Vector2(32, 24)), ink, false, 2.0)
	if _over > 0.0 and index == _picked and index != _changed and index != _partner:
		draw_arc(foot - Vector2(0, BODY.y * 0.5), 64, 0, TAU, 32, Color(0.95, 0.2, 0.15), 4.0)


func dump_state() -> Dictionary:
	var changed: Vector2 = (
		cell_foot(_people[_changed].cell) if not _people.is_empty() else Vector2.ZERO
	)
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"round": _round,
		"count": _people.size(),
		"phase": Phase.keys()[_phase],
		"changed": _changed,
		"kind": _kind,
		"changed_at": get_global_rect().position + changed,
		"size": size,
		"origin": get_global_rect().position,
	}
