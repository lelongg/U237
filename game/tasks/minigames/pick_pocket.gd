extends ScoreMinigame

const CALM := [2.2, 1.4, 3.0, 1.8, 2.6, 1.2, 2.0]
const PULL_SECONDS := 1.1

@export var warn_seconds := 0.6
@export var look_seconds := 1.0
@export var faster_per_purse := 0.04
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


func _init() -> void:
	instruction = "Gardez le doigt posé pour tirer la bourse. Lâchez quand il se retourne !"
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_reset()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_holding = event.pressed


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
		_timer = [CALM[_cycle % CALM.size()], warn_seconds, look_seconds][_state]
	if _holding and _state == 2:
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
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.36, 0.33, 0.3)
	)
	var body := Vector2(size.x * 0.42, size.y * 0.15)
	var turn := 0.0
	if _state == 1:
		turn = 0.35
	elif _state == 2 or _over > 0.0:
		turn = 1.0
	var coat := Rect2(body, Vector2(180, size.y))
	MinigameArt.tile(self, coat, MinigameArt.CLOTH, Color(0.55, 0.46, 0.7))
	var head := body + Vector2(90, -8)
	draw_circle(head, 46, Color(0.45, 0.33, 0.22))
	if turn > 0.0:
		var face := head + Vector2(-40 * turn, 6)
		draw_circle(face, 26 * turn + 6, Color(0.85, 0.68, 0.55))
		draw_circle(face + Vector2(-8 * turn, -4), 4, Color(0.1, 0.05, 0.05))
	if _state == 1:
		MinigameArt.caption(self, head + Vector2(-60, -48), 120, "Hm ?", 26)
	elif _state == 2:
		MinigameArt.caption(self, head + Vector2(-60, -48), 120, "!", 40)
	var pocket := body + Vector2(120, size.y * 0.5)
	draw_rect(Rect2(pocket, Vector2(60, 50)), Color(0.22, 0.19, 0.3))
	var purse := pocket + Vector2(30, 20 + _pull * 90)
	draw_circle(purse, 20, Color(0.55, 0.38, 0.18))
	draw_circle(purse + Vector2(0, -16), 7, Color(0.4, 0.26, 0.12))
	var hand := purse + Vector2(40, 16)
	draw_circle(hand, 18, Color(0.75, 0.58, 0.45) if _holding else Color(0.75, 0.58, 0.45, 0.5))
	if _coin_flash > 0.0:
		MinigameArt.glow(self, purse, 90, Color(1.0, 0.85, 0.3, _coin_flash * 2.0))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.9), size.x, "Pris la main dans le sac ! On recommence", 24
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"state": _state,
		"pull": snappedf(_pull, 0.01),
		"holding": _holding,
	}


func _reset() -> void:
	_state = 0
	_cycle = 0
	_timer = CALM[0]
	_pull = 0.0
	_score = 0
