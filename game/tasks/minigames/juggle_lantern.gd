extends ScoreMinigame

const RADIUS := 34.0
const HIT_RADIUS := 80.0
const BRASS := Color(0.78, 0.6, 0.3)
const WIND_FROM := 10
const SECOND_FROM := 20
const SMALL_FROM := 30

@export var base_gravity := 900.0
@export var gravity_per_hit := 45.0
@export var kick_speed := 560.0
@export var side_kick := 7.0
@export var restart_seconds := 1.0
@export var wind_strength := 220.0
@export var wind_rate := 1.3
@export var small_scale := 0.7

var _lanterns: Array[Dictionary] = []
var _time := 0.0
var _score := 0
var _runs := 0
var _broken := 0.0
var _shards: Array[Dictionary] = []
var _flash := 0.0


func _init() -> void:
	instruction = "Touchez les lanternes pour les relancer : ne les laissez pas tomber !"
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _score == 0 and _broken <= 0.0:
		_reset()


func _gui_input(event: InputEvent) -> void:
	var at := tap_at(event)
	if at == Vector2.INF or _broken > 0.0:
		return
	var reach := HIT_RADIUS * (small_scale if _score >= SMALL_FROM else 1.0)
	var target := {}
	for lantern in _lanterns:
		if lantern.pos.distance_to(at) <= reach:
			if target.is_empty() or lantern.pos.y > target.pos.y:
				target = lantern
	if target.is_empty():
		return
	target.vel = Vector2((target.pos.x - at.x) * side_kick, -kick_speed)
	_score += 1
	_flash = 0.15
	Sfx.play(&"task_hit")
	record(_score)
	if _score == WIND_FROM:
		announce("Le vent se lève !")
	elif _score == SMALL_FROM:
		announce("Lanternes plus petites !")
	if _score == SECOND_FROM and _lanterns.size() == 1:
		announce("Une seconde lanterne !")
		var x := size.x * (0.2 if target.pos.x > size.x / 2 else 0.8)
		_lanterns.append({"pos": Vector2(x, size.y * 0.25), "vel": Vector2.ZERO})


func wind() -> float:
	return wind_strength * sin(_time * wind_rate) if _score >= WIND_FROM else 0.0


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
	if medal() >= 3 or size.x <= 0.0:
		queue_redraw()
		return
	_time += delta
	var gravity := base_gravity + gravity_per_hit * _score
	var push := wind()
	for lantern in _lanterns:
		lantern.vel += Vector2(push, gravity) * delta
		lantern.pos += lantern.vel * delta
		if lantern.pos.x < RADIUS or lantern.pos.x > size.x - RADIUS:
			lantern.pos.x = clampf(lantern.pos.x, RADIUS, size.x - RADIUS)
			lantern.vel.x = -lantern.vel.x * 0.8
		if lantern.pos.y < RADIUS:
			lantern.pos.y = RADIUS
			lantern.vel.y = absf(lantern.vel.y) * 0.5
	for lantern in _lanterns:
		if lantern.pos.y > size.y - RADIUS:
			_break(lantern.pos)
			break
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.42, 0.39, 0.36)
	)
	var ground := Rect2(0, size.y - 14, size.x, 14)
	draw_rect(ground, Color(0.12, 0.08, 0.05))
	var scale := small_scale if _score >= SMALL_FROM else 1.0
	if _broken <= 0.0 and size.x > 0.0:
		for lantern in _lanterns:
			var at: Vector2 = lantern.pos
			MinigameArt.glow(self, at, 140, Color(MinigameArt.CANDLE, 0.75))
			var shadow_w := 50.0 * clampf(1.0 - (size.y - at.y) / size.y, 0.2, 1.0)
			draw_rect(Rect2(at.x - shadow_w / 2, size.y - 18, shadow_w, 6), Color(0, 0, 0, 0.4))
			_draw_lantern(at, lantern.vel, scale)
	for shard in _shards:
		draw_circle(shard.at, 4, Color(1.0, 0.85, 0.5, maxf(0.0, _broken)))
	var light: Vector2 = _lanterns[0].pos if _lanterns else size / 2
	MinigameArt.shade(self, size, light, size.x * (0.9 if _lanterns.size() > 1 else 0.7))
	if _score >= WIND_FROM and _broken <= 0.0:
		_draw_wind()
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _broken > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.45), size.x, "Crac ! On recommence", 26)
	draw_news()


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"broken": _broken > 0.0,
		"lantern": get_global_rect().position + (_lanterns[0].pos if _lanterns else Vector2.ZERO),
		"lanterns": _lanterns.size(),
		"wind": snappedf(wind(), 0.1),
		"size": size,
		"origin": get_global_rect().position,
	}


func _reset() -> void:
	_lanterns = [{"pos": Vector2(size.x * 0.5, size.y * 0.3), "vel": Vector2.ZERO}]
	_time = 0.0
	_score = 0
	_shards.clear()


func jump(value: int) -> void:
	_broken = 0.0
	_reset()
	_score = value
	record(value)
	if value >= SECOND_FROM:
		_lanterns.append({"pos": Vector2(size.x * 0.2, size.y * 0.25), "vel": Vector2.ZERO})


func _break(at: Vector2) -> void:
	_runs += 1
	report()
	_broken = restart_seconds
	Sfx.play(&"task_miss")
	for i in 10:
		var v := Vector2((i - 4.5) * 50.0, -300.0 - (i % 3) * 120.0)
		_shards.append({"at": at, "v": v})


func _draw_wind() -> void:
	var push := wind() / wind_strength
	var y := 104.0
	var mid := size.x / 2
	var tip := Vector2(mid + push * 120.0, y)
	var color := Color(0.85, 0.9, 1.0, 0.25 + 0.6 * absf(push))
	for k in 3:
		var dy := (k - 1) * 12.0
		draw_line(Vector2(mid, y + dy), tip + Vector2(0, dy), color, 3.0)
	if absf(push) > 0.1:
		var back := Vector2(-signf(push) * 14.0, 0)
		draw_line(tip, tip + back + Vector2(0, -10), color, 3.0)
		draw_line(tip, tip + back + Vector2(0, 10), color, 3.0)
	MinigameArt.caption(self, Vector2(mid - 60, y + 34), 120, "Vent", 16)


func _draw_lantern(at: Vector2, vel: Vector2, scale: float) -> void:
	var tilt := clampf(vel.x / 900.0, -0.5, 0.5)
	draw_set_transform(at, tilt, Vector2.ONE * scale)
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
