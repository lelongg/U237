extends ScoreMinigame

const CALM := [2.2, 1.4, 3.0, 1.8, 2.6, 1.2, 2.0]
const PULL_SECONDS := 1.1
const QUICK_FROM := 5
const GUARD_FROM := 10
const SKIN := Color(0.86, 0.68, 0.54)
const COAT := Color(0.42, 0.3, 0.52)
const DARK := Color(0.1, 0.07, 0.06)
const PURSE := Color(0.72, 0.5, 0.22)

@export var warn_seconds := 0.6
@export var quick_warn_seconds := 0.32
@export var look_seconds := 1.0
@export var faster_per_purse := 0.04
@export var guard_speed := 170.0
@export var restart_seconds := 1.2

var _state := 0
var _timer := 0.0
var _cycle := 0
var _pull := 0.0
var _holding := false
var _score := 0
var _runs := 0
var _over := 0.0
var _coin_flash := 0.0
var _guard_x := -1.0
var _caught_by := ""


func _init() -> void:
	instruction = "Doigt posé : vous tirez la bourse. Lâchez dès qu'il se retourne !"
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_holding = event.pressed


func jump(level: int) -> void:
	_over = 0.0
	_reset()
	_score = level


func _process(delta: float) -> void:
	_coin_flash = maxf(0.0, _coin_flash - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var pace := 1.0 + faster_per_purse * _score
	_timer -= delta * pace
	if _timer <= 0.0:
		_state = (_state + 1) % 3
		if _state == 0:
			_cycle += 1
			if _score >= GUARD_FROM and _cycle % 2 == 0 and _guard_x < 0.0:
				_guard_x = 0.0
		_timer = [CALM[_cycle % CALM.size()], _warn_time(), look_seconds][_state]
	if _guard_x >= 0.0:
		_guard_x += guard_speed * delta
		if _guard_x > size.x:
			_guard_x = -1.0
	if _holding and (_state == 2 or _guard_watching()):
		_caught_by = "guard" if _state != 2 else "victim"
		_runs += 1
		_over = restart_seconds
		Sfx.play(&"task_miss")
		report()
		queue_redraw()
		return
	if _holding:
		_pull += delta / PULL_SECONDS
		if _pull >= 1.0:
			_pull = 0.0
			_score += 1
			_coin_flash = 0.4
			Sfx.play(&"task_hit")
			record(_score)
			if _score == QUICK_FROM:
				announce("Il se méfie : il se retourne plus vite !")
			elif _score == GUARD_FROM:
				announce("Une ronde du guet passe : lâchez quand il regarde !")
	queue_redraw()


func _warn_time() -> float:
	return quick_warn_seconds if _score >= QUICK_FROM else warn_seconds


func _guard_watching() -> bool:
	return _guard_x > size.x * 0.25 and _guard_x < size.x * 0.75


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.4, 0.37, 0.33)
	)
	MinigameArt.tile(
		self, Rect2(0, 0, size.x, size.y * 0.42), MinigameArt.DARK_PLANKS, Color(0.3, 0.24, 0.2)
	)
	draw_rect(Rect2(0, size.y * 0.42, size.x, 6), Color(0.12, 0.09, 0.07))
	if _guard_x >= 0.0:
		_draw_guard(Vector2(_guard_x, size.y * 0.42))
	var turn := 0.0
	if _state == 1:
		turn = 0.45
	elif _state == 2 or (_over > 0.0 and _caught_by == "victim"):
		turn = 1.0
	var feet := Vector2(size.x * 0.4, size.y - 12)
	_draw_victim(feet, turn)
	var purse := feet + Vector2(70 + _pull * 110, -size.y * 0.36)
	_draw_purse(purse)
	_draw_hand(purse)
	_draw_eye(Vector2(size.x * 0.78, 100))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		var text := (
			"Le guet vous a vu ! On recommence"
			if _caught_by == "guard"
			else "Pris la main dans le sac ! On recommence"
		)
		MinigameArt.caption(self, Vector2(0, size.y * 0.55), size.x, text, 24)
	draw_news()


func _draw_victim(feet: Vector2, turn: float) -> void:
	var hip := feet + Vector2(0, -size.y * 0.36)
	var shoulder := hip + Vector2(0, -size.y * 0.24)
	draw_rect(Rect2(hip + Vector2(-34, 0), Vector2(26, feet.y - hip.y)), DARK)
	draw_rect(Rect2(hip + Vector2(8, 0), Vector2(26, feet.y - hip.y)), DARK)
	draw_colored_polygon(
		PackedVector2Array(
			[
				shoulder + Vector2(-56, 0),
				shoulder + Vector2(56, 0),
				hip + Vector2(66, 34),
				hip + Vector2(-66, 34),
			]
		),
		COAT
	)
	draw_rect(Rect2(hip + Vector2(-62, -8), Vector2(124, 14)), Color(0.25, 0.16, 0.08))
	var head := shoulder + Vector2(0, -34)
	draw_circle(head, 32, Color(0.35, 0.24, 0.15))
	if turn > 0.0:
		var face := head + Vector2(-26 * turn, 4)
		draw_circle(face, 10 + 20 * turn, SKIN)
		draw_circle(face + Vector2(-10 * turn, -4), 4, DARK)
		if turn >= 1.0:
			draw_circle(face + Vector2(8, -4), 4, DARK)
			draw_line(face + Vector2(-8, 12), face + Vector2(8, 12), DARK, 3.0)
	draw_rect(Rect2(head + Vector2(-48, -26), Vector2(96, 10)), DARK)
	draw_rect(Rect2(head + Vector2(-28, -58), Vector2(56, 34)), DARK)
	if _state == 0 and _over <= 0.0:
		var bob := sin(_timer * 6.0) * 4.0
		MinigameArt.caption(self, head + Vector2(40, 10 + bob), 60, "♪", 30)
	elif _state == 1:
		MinigameArt.caption(self, head + Vector2(-170, 10), 120, "Hm ?", 30)


func _draw_purse(at: Vector2) -> void:
	if _coin_flash > 0.0:
		MinigameArt.glow(self, at, 100, Color(1.0, 0.85, 0.3, _coin_flash * 2.0))
	draw_line(at + Vector2(-70 - _pull * 110, -10), at + Vector2(0, -26), Color(0.3, 0.2, 0.1), 3.0)
	draw_circle(at, 30, DARK)
	draw_circle(at, 27, PURSE)
	draw_circle(at + Vector2(-8, -8), 8, PURSE.lightened(0.3))
	draw_rect(Rect2(at + Vector2(-12, -34), Vector2(24, 10)), PURSE.darkened(0.35))
	draw_arc(at, 40, -PI / 2, -PI / 2 + TAU * _pull, 32, Color(1.0, 0.85, 0.35), 5.0)


func _draw_hand(purse: Vector2) -> void:
	var reach := purse + Vector2(36, 0) if _holding else purse + Vector2(130, 30)
	var color := SKIN if _holding else Color(SKIN, 0.55)
	draw_line(Vector2(size.x + 10, reach.y + 40), reach, Color(0.2, 0.17, 0.15), 26.0)
	draw_circle(reach, 18, color)
	for k in 3:
		draw_line(reach + Vector2(-10, -8 + k * 8), reach + Vector2(-26, -10 + k * 9), color, 6.0)


func _draw_eye(at: Vector2) -> void:
	var danger := _state == 2 or _guard_watching()
	var color := Color(0.95, 0.3, 0.2) if danger else Color(0.95, 0.8, 0.3)
	if _state == 0 and not danger:
		draw_line(at + Vector2(-26, 0), at + Vector2(26, 0), Color(0.8, 0.8, 0.75, 0.7), 4.0)
		return
	var open := 1.0 if danger else 0.5
	var lid := PackedVector2Array()
	for k in 17:
		var x := -26.0 + k * 52.0 / 16.0
		lid.append(at + Vector2(x, -sqrt(maxf(0.0, 1.0 - pow(x / 26.0, 2))) * 16 * open))
	for k in 17:
		var x := 26.0 - k * 52.0 / 16.0
		lid.append(at + Vector2(x, sqrt(maxf(0.0, 1.0 - pow(x / 26.0, 2))) * 16 * open))
	draw_colored_polygon(lid, Color(0.95, 0.93, 0.88))
	draw_circle(at, 9 * open + 2, color)
	draw_circle(at, 4, DARK)


func _draw_guard(at: Vector2) -> void:
	var color := Color(0.18, 0.22, 0.3)
	draw_rect(Rect2(at + Vector2(-16, -70), Vector2(32, 70)), color)
	draw_circle(at + Vector2(0, -84), 16, SKIN.darkened(0.2))
	draw_rect(Rect2(at + Vector2(-18, -104), Vector2(36, 12)), Color(0.5, 0.5, 0.55))
	draw_line(at + Vector2(24, 0), at + Vector2(24, -120), Color(0.4, 0.3, 0.2), 4.0)
	draw_colored_polygon(
		PackedVector2Array(
			[at + Vector2(18, -120), at + Vector2(30, -120), at + Vector2(24, -138)]
		),
		Color(0.7, 0.7, 0.75)
	)
	if _guard_watching():
		MinigameArt.caption(self, at + Vector2(-40, -150), 80, "!", 30)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"state": _state,
		"pull": snappedf(_pull, 0.01),
		"holding": _holding,
		"guard": _guard_x >= 0.0,
		"caught_by": _caught_by,
	}


func _reset() -> void:
	_state = 0
	_cycle = 0
	_timer = CALM[0]
	_pull = 0.0
	_score = 0
	_guard_x = -1.0
	_caught_by = ""
