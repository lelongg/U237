extends ScoreMinigame

const DISTANCES := [0.55, 0.75, 0.45, 0.85, 0.65, 0.5, 0.9, 0.7]
const LIVES := 3
const HAND := Vector2(90, 230)

@export var gravity := 900.0
@export var power := 5.0
@export var max_pull := 160.0
@export var base_half := 46.0
@export var shrink := 0.94
@export var min_half := 18.0
@export var restart_seconds := 1.0

var _target := 0
var _half := 0.0
var _pulling := false
var _pull := Vector2.ZERO
var _press := Vector2.ZERO
var _charge := Vector2.ZERO
var _charge_v := Vector2.ZERO
var _flying := false
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _blast := 0.0
var _blast_at := Vector2.ZERO
var _blast_good := false


func _init() -> void:
	instruction = "Tirez le doigt vers l'arrière puis lâchez : la mèche doit tomber dans la fissure."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_half = base_half


func ground_y() -> float:
	return size.y - 40.0


func target_x() -> float:
	return HAND.x + DISTANCES[_target % DISTANCES.size()] * (size.x - HAND.x - 40.0)


func _gui_input(event: InputEvent) -> void:
	if _over > 0.0 or _flying or medal() >= 3:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pulling = true
			_press = event.position
			_pull = Vector2.ZERO
		elif _pulling:
			_pulling = false
			if _pull.length() > 12.0:
				_flying = true
				_charge = HAND
				_charge_v = -_pull * power
				Sfx.play(&"task_hit")
	elif event is InputEventMouseMotion and _pulling:
		_pull = (event.position - _press).limit_length(max_pull)


func _process(delta: float) -> void:
	_blast = maxf(0.0, _blast - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0:
		queue_redraw()
		return
	if _flying:
		_charge_v.y += gravity * delta
		_charge += _charge_v * delta
		if _charge.y >= ground_y() or _charge.x > size.x + 20.0 or _charge.x < -20.0:
			_land()
	queue_redraw()


func _land() -> void:
	_flying = false
	_blast = 0.5
	_blast_at = Vector2(_charge.x, ground_y())
	_blast_good = absf(_charge.x - target_x()) <= _half
	if _blast_good:
		_score += 1
		_target += 1
		_half = maxf(min_half, _half * shrink)
		Sfx.play(&"attack")
		record(_score)
		return
	_lives -= 1
	Sfx.play(&"task_miss")
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		report()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.ROCK, Color(0.35, 0.31, 0.28))
	var floor_y := ground_y()
	MinigameArt.tile(
		self, Rect2(0, floor_y, size.x, size.y - floor_y), MinigameArt.WOOD, Color(0.62, 0.46, 0.3)
	)
	var tx := target_x()
	draw_rect(Rect2(tx - _half, floor_y - 4, _half * 2, 18), Color(0.05, 0.03, 0.02))
	MinigameArt.glow(self, Vector2(tx, floor_y), _half * 2.4, Color(1.0, 0.8, 0.35, 0.35))
	draw_line(
		Vector2(tx - _half, floor_y - 6),
		Vector2(tx + _half, floor_y - 6),
		Color(1.0, 0.8, 0.35),
		3.0
	)
	draw_circle(HAND + Vector2(-30, 20), 26, Color(0.5, 0.4, 0.32))
	draw_circle(HAND + Vector2(-30, -16), 16, Color(0.75, 0.58, 0.45))
	if _pulling and _pull.length() > 12.0:
		var v := -_pull * power
		var p := HAND
		for k in 12:
			v.y += gravity * 0.05
			p += v * 0.05
			draw_circle(p, 3, Color(1, 0.95, 0.8, 0.6 - k * 0.04))
	if _flying:
		draw_rect(Rect2(_charge - Vector2(6, 14), Vector2(12, 28)), Color(0.75, 0.15, 0.1))
		MinigameArt.glow(self, _charge + Vector2(0, -16), 30, Color(1.0, 0.7, 0.2, 0.9))
	elif _over <= 0.0:
		draw_rect(Rect2(HAND - Vector2(6, 14), Vector2(12, 28)), Color(0.75, 0.15, 0.1))
	if _blast > 0.0:
		var color := (
			Color(1.0, 0.75, 0.3, _blast * 2) if _blast_good else Color(0.6, 0.6, 0.6, _blast * 2)
		)
		MinigameArt.glow(self, _blast_at, 140 * (1.2 - _blast), color)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.4), size.x, "Plus de mèches ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"target": snappedf(target_x(), 0.1),
		"half": snappedf(_half, 0.1),
		"flying": _flying,
	}


func _reset() -> void:
	_target = 0
	_half = base_half
	_score = 0
	_lives = LIVES
	_flying = false
	_pulling = false
