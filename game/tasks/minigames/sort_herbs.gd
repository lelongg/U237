extends ScoreMinigame

const LIVES := 3
const SWIPE := 50.0
const SEED := 3313
const KINDS := ["Remèdes", "Poisons", "Racines", "Champignons"]
const DIRS := [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN, Vector2.UP]
const UNLOCK := [0, 0, 6, 14]
const NEWS := ["", "", "Racines : glissez vers le bas", "Champignons : glissez vers le haut"]
const SHUFFLE_FROM := 24

@export var base_time := 2.0
@export var time_per_sort := 0.05
@export var min_time := 0.7
@export var restart_seconds := 1.0

var _herb := 0
var _timer := 0.0
var _press := Vector2.ZERO
var _pressed := false
var _fly := 0.0
var _fly_dir := Vector2.ZERO
var _fly_good := false
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _kind := 0
var _shown := 1
var _swapped := false


func _init() -> void:
	instruction = "Glissez chaque herbe vers son tas : remèdes à gauche, poisons à droite."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func poison() -> bool:
	return _kind == 1


func _target_dir() -> Vector2:
	var dir: Vector2 = DIRS[_kind]
	return -dir if _swapped and _kind < 2 else dir


func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		_pressed = true
		_press = event.position
		return
	if not _pressed or _over > 0.0 or _fly > 0.0 or medal() >= 3:
		return
	_pressed = false
	var swipe: Vector2 = event.position - _press
	if swipe.length() < SWIPE:
		return
	var dir := (
		Vector2(signf(swipe.x), 0) if absf(swipe.x) >= absf(swipe.y) else Vector2(0, signf(swipe.y))
	)
	_sorted(dir, dir == _target_dir())


func _sorted(direction: Vector2, good: bool) -> void:
	_fly = 0.3
	_fly_dir = direction
	_fly_good = good
	if good:
		_score += 1
		Sfx.play(&"task_hit")
		record(_score)
	else:
		_lives -= 1
		Sfx.play(&"task_miss")


func _process(delta: float) -> void:
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if _fly > 0.0:
		_fly -= delta
		if _fly <= 0.0:
			_next()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_timer -= delta
	if _timer <= 0.0:
		_sorted(Vector2.ZERO, false)
	queue_redraw()


func _next() -> void:
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		report()
		return
	_herb += 1
	_timer = maxf(min_time, base_time - time_per_sort * _score)
	_pick_kind()


func _pick_kind() -> void:
	var unlocked := 0
	for k in UNLOCK.size():
		if _score >= UNLOCK[k]:
			unlocked = k + 1
	if unlocked <= 2:
		_kind = 1 if (_herb * 7 + 3) % 5 < 2 else 0
	else:
		_kind = roll_index(unlocked)
	if unlocked - 1 > _shown:
		_shown = unlocked - 1
		_kind = _shown
		announce(NEWS[_kind])
	if _score >= SHUFFLE_FROM and _herb % 5 == 0:
		_swapped = not _swapped
		announce("Les tas de remèdes et de poisons changent de place !")


func jump(level: int) -> void:
	_over = 0.0
	_reset()
	_score = level
	_shown = 1
	for k in UNLOCK.size():
		if level > UNLOCK[k]:
			_shown = maxi(_shown, k)
	_pick_kind()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WOOD, Color(0.45, 0.35, 0.26))
	var left := Rect2(20, 70, 170, size.y - 90)
	var right := Rect2(size.x - 190, 70, 170, size.y - 90)
	var piles := [left, right] if not _swapped else [right, left]
	_draw_pile(piles[0], Color(0.2, 0.35, 0.2, 0.6), KINDS[0])
	_draw_pile(piles[1], Color(0.35, 0.2, 0.4, 0.6), KINDS[1])
	if _shown >= 2:
		_draw_pile(
			Rect2(size.x / 2 - 110, size.y - 44, 220, 44), Color(0.4, 0.28, 0.15, 0.7), KINDS[2]
		)
	if _shown >= 3:
		_draw_pile(Rect2(size.x / 2 - 110, 62, 220, 40), Color(0.45, 0.4, 0.3, 0.7), KINDS[3])
	var center := size * Vector2(0.5, 0.58)
	if _fly > 0.0:
		center += _fly_dir * (0.3 - _fly) * 1400.0
	if _over <= 0.0:
		MinigameArt.glow(self, center, 120, Color(MinigameArt.CANDLE, 0.4))
		draw_circle(center, 56, Color(0.85, 0.78, 0.6))
		if _kind == 2:
			_draw_root(center)
		elif _kind == 3:
			_draw_mushroom(center)
		elif poison():
			for k in 5:
				var petal := center + Vector2.from_angle(k * TAU / 5) * 20
				draw_circle(petal, 14, Color(0.55, 0.25, 0.65))
			draw_circle(center, 9, Color(0.95, 0.85, 0.3))
		else:
			for k in 3:
				var leaf := center + Vector2.from_angle(-PI / 2 + (k - 1) * 0.7) * 22
				draw_circle(leaf, 16, Color(0.3, 0.6, 0.25))
			draw_line(center, center + Vector2(0, 34), Color(0.25, 0.4, 0.15), 4.0)
		var timer_max := maxf(min_time, base_time - time_per_sort * _score)
		draw_arc(
			center,
			66,
			-PI / 2,
			-PI / 2 + TAU * clampf(_timer / timer_max, 0.0, 1.0),
			40,
			Color(1, 0.85, 0.4),
			5.0
		)
	if _fly > 0.0 and not _fly_good:
		MinigameArt.caption(
			self,
			Vector2(0, size.y * 0.35),
			size.x,
			"Mauvais tas !" if _fly_dir != Vector2.ZERO else "Trop lent !",
			24
		)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.5), size.x, "Officine en désordre ! On recommence", 26
		)
	draw_news()


func _draw_pile(rect: Rect2, color: Color, label: String) -> void:
	draw_rect(rect, color)
	MinigameArt.caption(self, Vector2(rect.position.x, rect.end.y - 12), rect.size.x, label, 20)


func _draw_root(center: Vector2) -> void:
	var brown := Color(0.55, 0.35, 0.18)
	draw_line(center + Vector2(0, -30), center + Vector2(0, 30), brown, 10.0)
	for k in 4:
		var side := -1.0 if k % 2 == 0 else 1.0
		var y := -12.0 + k * 12.0
		draw_line(center + Vector2(0, y), center + Vector2(side * 26, y + 16), brown, 5.0)
	draw_circle(center + Vector2(0, -34), 9, Color(0.3, 0.55, 0.25))


func _draw_mushroom(center: Vector2) -> void:
	draw_rect(Rect2(center + Vector2(-8, -6), Vector2(16, 36)), Color(0.92, 0.88, 0.8))
	draw_circle(center + Vector2(0, -8), 30, Color(0.75, 0.5, 0.3))
	draw_rect(Rect2(center + Vector2(-32, -8), Vector2(64, 34)), Color(0.85, 0.78, 0.6))
	draw_rect(Rect2(center + Vector2(-8, -8), Vector2(16, 38)), Color(0.92, 0.88, 0.8))
	for k in 3:
		draw_circle(center + Vector2(-14 + k * 14, -20 + (k % 2) * 6), 4, Color(0.95, 0.9, 0.8))


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"herb": _herb,
		"poison": poison(),
		"kind": KINDS[_kind],
		"swapped": _swapped,
	}


func _reset() -> void:
	_herb = 0
	_score = 0
	_lives = LIVES
	_timer = base_time
	_fly = 0.0
	_kind = 0
	_shown = 1
	_swapped = false
	seed_rolls(SEED + _runs * 41)
