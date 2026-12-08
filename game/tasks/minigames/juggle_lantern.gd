extends TaskMinigame

const RADIUS := 34.0
const HIT_RADIUS := 80.0
const STEP_EVERY := 5
const BRASS := Color(0.78, 0.6, 0.3)

@export var base_gravity := 900.0
@export var gravity_per_hit := 45.0
@export var kick_speed := 560.0
@export var side_kick := 7.0
@export var restart_seconds := 1.0

var _left := 0
var _total := 1
var _pos := Vector2.ZERO
var _vel := Vector2.ZERO
var _score := 0
var _best := 0
var _runs := 0
var _broken := 0.0
var _shards: Array[Dictionary] = []
var _flash := 0.0


func _init() -> void:
	instruction = "Touchez la lanterne pour la relancer : ne la laissez pas tomber !"
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_total = maxi(1, steps_total)
	_best = (steps_total - steps_left) * STEP_EVERY


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _pos == Vector2.ZERO:
		_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0 or _broken > 0.0:
		return
	if event.position.distance_to(_pos) > HIT_RADIUS:
		return
	_vel = Vector2((_pos.x - event.position.x) * side_kick, -kick_speed)
	_score += 1
	_flash = 0.15
	Sfx.play(&"task_hit")
	if _score > _best:
		_best = _score
		while _left > 0 and _best >= (_total - _left + 1) * STEP_EVERY:
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta)
	for shard in _shards:
		shard.at += shard.v * delta
		shard.v.y += base_gravity * delta
	if _broken > 0.0:
		_broken -= delta
		if _broken <= 0.0:
			_reset()
		queue_redraw()
		return
	if _left <= 0 or size.x <= 0.0:
		queue_redraw()
		return
	_vel.y += (base_gravity + gravity_per_hit * _score) * delta
	_pos += _vel * delta
	if _pos.x < RADIUS or _pos.x > size.x - RADIUS:
		_pos.x = clampf(_pos.x, RADIUS, size.x - RADIUS)
		_vel.x = -_vel.x * 0.8
	if _pos.y < RADIUS:
		_pos.y = RADIUS
		_vel.y = absf(_vel.y) * 0.5
	if _pos.y > size.y - RADIUS:
		_break()
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.42, 0.39, 0.36))
	var ground := Rect2(0, size.y - 14, size.x, 14)
	draw_rect(ground, Color(0.12, 0.08, 0.05))
	if _broken <= 0.0 and size.x > 0.0:
		MinigameArt.glow(self, _pos, 140, Color(MinigameArt.CANDLE, 0.75))
		var shadow_w := 50.0 * clampf(1.0 - (size.y - _pos.y) / size.y, 0.2, 1.0)
		draw_rect(Rect2(_pos.x - shadow_w / 2, size.y - 18, shadow_w, 6), Color(0, 0, 0, 0.4))
		_draw_lantern(_pos)
	for shard in _shards:
		draw_circle(shard.at, 4, Color(1.0, 0.85, 0.5, maxf(0.0, _broken)))
	MinigameArt.shade(self, size, _pos, size.x * 0.7)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	var text := "Record : %d   (objectif %d)" % [_best, _total * STEP_EVERY]
	MinigameArt.caption(self, Vector2(0, size.y - 22), size.x, text, 18)
	if _broken > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.45), size.x, "Crac ! On recommence", 26)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"score": _score,
		"best": _best,
		"runs": _runs,
		"broken": _broken > 0.0,
		"lantern": get_global_rect().position + _pos,
		"vy": snappedf(_vel.y, 0.1),
		"size": size,
		"origin": get_global_rect().position,
	}


func _reset() -> void:
	_pos = Vector2(size.x * 0.5, size.y * 0.3)
	_vel = Vector2.ZERO
	_score = 0
	_shards.clear()


func _break() -> void:
	_runs += 1
	_broken = restart_seconds
	Sfx.play(&"task_miss")
	for i in 10:
		var v := Vector2((i - 4.5) * 50.0, -300.0 - (i % 3) * 120.0)
		_shards.append({"at": _pos, "v": v})


func _draw_lantern(at: Vector2) -> void:
	var tilt := clampf(_vel.x / 900.0, -0.5, 0.5)
	draw_set_transform(at, tilt)
	var body := Rect2(Vector2(-22, -26), Vector2(44, 52))
	draw_rect(body, Color(1.0, 0.82, 0.45, 0.9 if _flash <= 0.0 else 1.0))
	draw_circle(Vector2(0, 2), 10, Color(1.0, 0.95, 0.75))
	draw_rect(body, BRASS.darkened(0.3), false, 4.0)
	for x in [-11, 0, 11]:
		draw_line(Vector2(x, -26), Vector2(x, 26), BRASS.darkened(0.4), 2.0)
	draw_rect(Rect2(Vector2(-28, -34), Vector2(56, 10)), BRASS)
	draw_rect(Rect2(Vector2(-28, 24), Vector2(56, 10)), BRASS)
	draw_arc(Vector2(0, -38), 12, PI, TAU, 10, BRASS, 4.0, true)
	draw_set_transform(Vector2.ZERO)
