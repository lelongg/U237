extends ScoreMinigame

const LIMIT := 0.45
const BUMPS := [0.9, 1.4, 0.7, 1.1, 1.6, 0.8]

@export var bump_strength := 0.4
@export var weight := 2.0
@export var restoring := 1.2
@export var damping := 1.4
@export var harder_per_second := 0.04
@export var restart_seconds := 1.0

var _tilt := 0.0
var _spin := 0.0
var _load := 0.0
var _target := 0.0
var _bump_time := 0.0
var _bumps := 0
var _held := 0.0
var _runs := 0
var _over := 0.0
var _road := 0.0


func _init() -> void:
	instruction = "Glissez le doigt pour déplacer la charge : la charrette ne doit pas verser."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed or event is InputEventMouseMotion:
		_target = clampf((event.position.x / size.x - 0.5) * 2.0, -1.0, 1.0)


func _process(delta: float) -> void:
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var hard := 1.0 + harder_per_second * _held
	_road += delta * 220.0 * hard
	_load = move_toward(_load, _target, delta * 3.0)
	_bump_time += delta * hard
	var kick := 0.0
	if _bump_time >= BUMPS[_bumps % BUMPS.size()]:
		_bump_time = 0.0
		_bumps += 1
		kick = bump_strength * hard * (1.0 if _bumps % 3 != 0 else -1.0)
	_spin += kick + (restoring * sin(_tilt) + weight * _load - damping * _spin) * delta
	_tilt += _spin * delta
	_held += delta
	if absf(_tilt) > LIMIT:
		_runs += 1
		_over = restart_seconds
		Sfx.play(&"task_miss")
		report()
	else:
		record(floori(_held))
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.3, 0.34))
	var ground := size.y - 60.0
	MinigameArt.tile(self, Rect2(0, ground, size.x, 60), MinigameArt.COBBLES, Color(0.5, 0.45, 0.4))
	for k in 8:
		var x := fposmod(k * 130.0 - _road, size.x + 130.0) - 65.0
		draw_circle(Vector2(x, ground + 4), 10, Color(0.3, 0.27, 0.24))
	var center := Vector2(size.x * 0.5, ground - 60)
	var angle := _tilt if _over <= 0.0 else signf(_tilt) * 1.2
	draw_set_transform(center, angle)
	MinigameArt.tile(self, Rect2(-160, -10, 320, 40), MinigameArt.PLANKS, Color(0.7, 0.55, 0.38))
	draw_rect(Rect2(-160, -10, 320, 40), Color(0.3, 0.2, 0.1), false, 3.0)
	var crate := Rect2(_load * 120.0 - 40, -80, 80, 70)
	MinigameArt.tile(self, crate, MinigameArt.DARK_PLANKS, Color(0.8, 0.65, 0.48))
	draw_rect(crate, Color(0.25, 0.16, 0.08), false, 3.0)
	draw_circle(Vector2(0, 44), 30, Color(0.25, 0.18, 0.1))
	draw_circle(Vector2(0, 44), 8, Color(0.5, 0.4, 0.25))
	draw_set_transform(Vector2.ZERO)
	var gauge := Rect2(size.x * 0.5 - 150, 90, 300, 10)
	draw_rect(gauge, Color(0, 0, 0, 0.5))
	var mark := gauge.get_center().x + clampf(_tilt / LIMIT, -1.0, 1.0) * 150.0
	draw_rect(
		Rect2(mark - 4, 84, 8, 22),
		Color(1.0, 0.8, 0.35) if absf(_tilt) < LIMIT * 0.7 else Color(1, 0.3, 0.2)
	)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, "%.1f s" % _held, 36)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d s" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.35), size.x, "Versée ! On recommence", 26)


func dump_state() -> Dictionary:
	return {
		"held": snappedf(_held, 0.1),
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"tilt": snappedf(_tilt, 0.001),
		"load": snappedf(_load, 0.01),
	}


func _reset() -> void:
	_tilt = 0.0
	_spin = 0.0
	_bump_time = 0.0
	_bumps = 0
	_held = 0.0
