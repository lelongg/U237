extends ScoreMinigame

const BOWL_HALF := 60.0
const LIVES := 3
const EMBER_EVERY := 4

@export var base_fall := 170.0
@export var fall_per_catch := 7.0
@export var base_interval := 0.9
@export var interval_per_catch := 0.02
@export var min_interval := 0.35
@export var restart_seconds := 1.0

var _bowl := -1.0
var _flakes: Array[Dictionary] = []
var _spawned := 0
var _next := 0.4
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _flash := 0.0
var _time := 0.0


func _init() -> void:
	instruction = "Glissez la coupe pour recueillir les cendres grises. Évitez les braises rouges."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed or event is InputEventMouseMotion:
		_bowl = clampf(event.position.x, BOWL_HALF, size.x - BOWL_HALF)


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	if _bowl < 0.0 and size.x > 0.0:
		_bowl = size.x * 0.5
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_next -= delta
	if _next <= 0.0:
		_spawn()
	var rim := bowl_y()
	var landed: Array[Dictionary] = []
	for flake in _flakes:
		flake.at.y += flake.speed * delta
		if flake.at.y >= rim:
			landed.append(flake)
	for flake in landed:
		_flakes.erase(flake)
		_land(flake)
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		_flakes.clear()
		report()
	queue_redraw()


func bowl_y() -> float:
	return size.y - 46.0


func _land(flake: Dictionary) -> void:
	var caught := absf(flake.at.x - _bowl) <= BOWL_HALF
	if flake.ember:
		if caught:
			_lives -= 1
			_flash = 0.3
			Sfx.play(&"task_miss")
		return
	if caught:
		_score += 1
		Sfx.play(&"task_hit")
		record(_score)
	else:
		_lives -= 1
		Sfx.play(&"task_miss")


func _spawn() -> void:
	var x := fposmod(_spawned * 0.618 + 0.13, 1.0) * (size.x - 2 * BOWL_HALF) + BOWL_HALF
	var ember := _spawned % EMBER_EVERY == EMBER_EVERY - 1
	_flakes.append(
		{
			"at": Vector2(x, -10),
			"speed": base_fall + fall_per_catch * _score,
			"ember": ember,
			"seed": _spawned
		}
	)
	_spawned += 1
	_next = maxf(min_interval, base_interval - interval_per_catch * _score)


func _reset() -> void:
	_score = 0
	_lives = LIVES
	_spawned = 0
	_next = 0.4
	_flakes.clear()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.DARK_PLANKS, Color(0.36, 0.32, 0.3)
	)
	for flake in _flakes:
		var wobble := sin(_time * 5.0 + flake.seed) * 4.0
		var at: Vector2 = flake.at + Vector2(wobble, 0)
		if flake.ember:
			MinigameArt.glow(self, at, 40, Color(1.0, 0.35, 0.1, 0.7))
			draw_circle(at, 8, Color(1.0, 0.45, 0.15))
			draw_circle(at, 4, Color(1.0, 0.85, 0.4))
		else:
			draw_circle(at, 12, Color(0.12, 0.1, 0.09))
			draw_circle(at, 9, Color(0.82, 0.8, 0.77))
			draw_circle(at + Vector2(-2, -2), 4, Color(0.97, 0.96, 0.94))
	var rim := bowl_y()
	var bowl := PackedVector2Array(
		[
			Vector2(_bowl - BOWL_HALF, rim),
			Vector2(_bowl + BOWL_HALF, rim),
			Vector2(_bowl + BOWL_HALF * 0.7, rim + 30),
			Vector2(_bowl - BOWL_HALF * 0.7, rim + 30),
		]
	)
	MinigameArt.glow(self, Vector2(_bowl, rim), 120, Color(MinigameArt.CANDLE, 0.35))
	draw_colored_polygon(bowl, Color(0.78, 0.58, 0.3) if _flash <= 0.0 else Color(0.9, 0.3, 0.2))
	draw_line(bowl[0], bowl[1], Color(0.85, 0.68, 0.35), 4.0)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.45), size.x, "Coupe renversée ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"bowl": snappedf(_bowl, 0.1),
		"spawned": _spawned,
	}
