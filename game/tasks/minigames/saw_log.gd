extends ScoreMinigame

const LIVES := 3
const SPAN := 0.32

@export var base_beat := 0.9
@export var beat_per_stroke := 0.02
@export var min_beat := 0.38
@export var restart_seconds := 1.0

var _side := 1
var _timer := 0.0
var _saw := 0.0
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _cut := 0.0
var _flash := 0.0
var _miss := 0.0


func _init() -> void:
	instruction = "Glissez la scie d'un bout à l'autre avant que la marque ne s'éteigne."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_timer = base_beat


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed or event is InputEventMouseMotion:
		_saw = clampf((event.position.x / size.x - 0.5) / SPAN, -1.0, 1.0)


func beat() -> float:
	return maxf(min_beat, base_beat - beat_per_stroke * _score)


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	_miss = maxf(0.0, _miss - delta)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	if _saw * _side >= 0.9:
		_score += 1
		_cut = fmod(_cut + 0.04, 1.0)
		_side = -_side
		_timer = beat()
		_flash = 0.15
		Sfx.play(&"task_hit")
		record(_score)
		queue_redraw()
		return
	_timer -= delta
	if _timer <= 0.0:
		_lives -= 1
		_miss = 0.4
		Sfx.play(&"task_miss")
		_timer = beat()
		if _lives <= 0:
			_runs += 1
			_over = restart_seconds
			report()
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.42, 0.36, 0.3)
	)
	var center := size * Vector2(0.5, 0.62)
	var piece := Rect2(center - Vector2(90, 60), Vector2(180, 120))
	MinigameArt.tile(self, piece, MinigameArt.BARK, Color(0.65, 0.5, 0.36))
	draw_line(
		Vector2(center.x, piece.position.y),
		Vector2(center.x, piece.position.y + piece.size.y * (0.2 + _cut * 0.7)),
		Color(0.15, 0.1, 0.05),
		4.0
	)
	var reach := size.x * SPAN
	for side: int in [-1, 1]:
		var at := Vector2(center.x + side * reach, center.y - 70)
		var active := side == _side and _over <= 0.0
		var glow := clampf(_timer / beat(), 0.0, 1.0) if active else 0.2
		var color := Color(1.0, 0.8, 0.3, glow) if _miss <= 0.0 else Color(1, 0.3, 0.2, 0.8)
		draw_circle(at, 26, color)
	var blade_x := center.x + _saw * reach
	var blade := Rect2(blade_x - 150, center.y - 84, 300, 28)
	draw_rect(blade, Color(0.75, 0.77, 0.8))
	for k in 15:
		var x := blade.position.x + k * 20.0
		draw_colored_polygon(
			PackedVector2Array(
				[
					Vector2(x, blade.end.y),
					Vector2(x + 10, blade.end.y + 10),
					Vector2(x + 20, blade.end.y)
				]
			),
			Color(0.6, 0.62, 0.66)
		)
	draw_rect(Rect2(blade.end.x, blade.position.y - 10, 40, 48), Color(0.45, 0.3, 0.18))
	if _flash > 0.0:
		MinigameArt.glow(
			self, Vector2(center.x, piece.position.y), 80, Color(1.0, 0.8, 0.5, _flash * 4)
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
			self, Vector2(0, size.y * 0.3), size.x, "La scie coince ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"saw": snappedf(_saw, 0.01),
		"side": _side,
	}


func _reset() -> void:
	_score = 0
	_lives = LIVES
	_side = 1
	_timer = base_beat
