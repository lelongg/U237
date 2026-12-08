extends ScoreMinigame

const HIT_RADIUS := 36.0
const ESCAPES := 3
const SEED := 4111
const SKY_TOP := Color(0.16, 0.12, 0.2)
const SKY_LOW := Color(0.55, 0.32, 0.2)

@export var base_speed := 200.0
@export var speed_per_hit := 11.0
@export var base_interval := 1.0
@export var interval_per_hit := 0.03
@export var min_interval := 0.32
@export var pair_from := 8
@export var swoop_per_hit := 2.5
@export var max_swoop := 55.0
@export var dove_from := 5
@export var dove_chance := 0.22
@export var restart_seconds := 1.0

var _crows: Array[Dictionary] = []
var _feathers: Array[Dictionary] = []
var _spawned := 0
var _next := 0.3
var _score := 0
var _escaped := 0
var _runs := 0
var _over := 0.0
var _aim := Vector2(-100, -100)
var _aim_flash := 0.0
var _time := 0.0
var _doves_hit := 0


func _init() -> void:
	seed_rolls(SEED)
	instruction = "Abattez les corbeaux, épargnez les colombes : trois fautes et c'est fini."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0:
		return
	_aim = event.position
	_aim_flash = 0.2
	Sfx.play(&"shot")
	var target := -1
	var nearest := HIT_RADIUS
	for i in _crows.size():
		var d: float = _crows[i].at.distance_to(event.position)
		if d <= nearest:
			nearest = d
			target = i
	if target < 0:
		return
	var crow: Dictionary = _crows[target]
	_crows.remove_at(target)
	for k in 8:
		var v := Vector2(cos(k * 0.8) * 120.0, -80.0 - (k % 3) * 60.0)
		_feathers.append({"at": crow.at, "v": v, "life": 0.8, "dove": crow.dove})
	if crow.dove:
		_doves_hit += 1
		_fault()
		return
	_score += 1
	Sfx.play(&"task_hit")
	record(_score)


func _process(delta: float) -> void:
	_time += delta
	_aim_flash = maxf(0.0, _aim_flash - delta)
	for f in _feathers:
		f.at += f.v * delta
		f.v.y += 260.0 * delta
		f.life -= delta
	_feathers = _feathers.filter(func(f: Dictionary) -> bool: return f.life > 0.0)
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if medal() >= 3 or size.x <= 0.0:
		queue_redraw()
		return
	_next -= delta
	if _next <= 0.0:
		_spawn()
	for crow in _crows:
		crow.at.x += crow.dir * crow.speed * delta
		crow.phase += crow.wave * delta
		crow.at.y = crow.lane + sin(crow.phase) * crow.swoop
	var gone := _crows.filter(
		func(c: Dictionary) -> bool: return c.at.x < -40.0 or c.at.x > size.x + 40.0
	)
	for crow in gone:
		_crows.erase(crow)
		if not crow.dove:
			_fault()
	queue_redraw()


func _draw() -> void:
	var bands := 8
	for i in bands:
		var y := size.y * i / bands
		draw_rect(
			Rect2(0, y, size.x, size.y / bands + 1), SKY_TOP.lerp(SKY_LOW, float(i) / (bands - 1))
		)
	MinigameArt.glow(self, Vector2(size.x * 0.75, size.y * 0.9), 220, Color(1.0, 0.5, 0.25, 0.5))
	var roof_color := Color(0.06, 0.04, 0.04)
	var x := 0.0
	var i := 0
	while x < size.x:
		var h := size.y * (0.8 - 0.06 * (i % 3))
		draw_rect(Rect2(x, h, 81, size.y - h), roof_color)
		draw_colored_polygon(
			PackedVector2Array([Vector2(x, h), Vector2(x + 40, h - 34), Vector2(x + 80, h)]),
			roof_color
		)
		x += 80.0
		i += 1
	for crow in _crows:
		_draw_crow(crow)
	for f in _feathers:
		var tint := Color(0.95, 0.93, 0.88) if f.dove else Color(0.05, 0.05, 0.07)
		draw_line(f.at, f.at + Vector2(6, -3), Color(tint, f.life), 3.0)
	if _aim_flash > 0.0:
		draw_arc(_aim, 26, 0, TAU, 24, Color(1, 0.9, 0.7, _aim_flash * 4.0), 3.0)
		draw_line(
			_aim - Vector2(36, 0), _aim + Vector2(36, 0), Color(1, 0.9, 0.7, _aim_flash * 4.0)
		)
		draw_line(
			_aim - Vector2(0, 36), _aim + Vector2(0, 36), Color(1, 0.9, 0.7, _aim_flash * 4.0)
		)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in ESCAPES:
		var color := Color(0.9, 0.25, 0.2) if k < _escaped else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.45), size.x, "Envolés ! On recommence", 26)


func dump_state() -> Dictionary:
	var crows: Array = []
	for crow in _crows:
		crows.append(get_global_rect().position + crow.at)
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"escaped": _escaped,
		"runs": _runs,
		"doves_hit": _doves_hit,
		"crows": crows,
		"spawned": _spawned,
	}


func _spawn() -> void:
	var count := 2 if _score >= pair_from and roll() < 0.35 else 1
	for k in count:
		_add_crow()
	_next = maxf(min_interval, base_interval - interval_per_hit * _score) * (0.8 + roll() * 0.5)


func _add_crow() -> void:
	var dir := 1.0 if roll() < 0.5 else -1.0
	var start := -30.0 if dir > 0.0 else size.x + 30.0
	var swoop := minf(max_swoop, swoop_per_hit * _score) * roll()
	var lane := size.y * (0.28 + roll() * 0.22)
	var speed := (base_speed + speed_per_hit * _score) * (0.85 + roll() * 0.35)
	var phase := roll() * TAU
	var wave := 2.0 + roll() * 2.5
	var dove := _score >= dove_from and roll() < dove_chance
	(
		_crows
		. append(
			{
				"at": Vector2(start, lane + sin(phase) * swoop),
				"lane": lane,
				"swoop": swoop,
				"phase": phase,
				"wave": wave,
				"dir": dir,
				"speed": speed,
				"seed": _spawned,
				"dove": dove,
			}
		)
	)
	_spawned += 1


func _fault() -> void:
	_escaped += 1
	Sfx.play(&"task_miss")
	if _escaped >= ESCAPES:
		_runs += 1
		_over = restart_seconds
		_crows.clear()
		report()


func _reset() -> void:
	_score = 0
	_escaped = 0
	_spawned = 0
	_next = 0.3
	_crows.clear()
	seed_rolls(SEED + _runs * 97)


func _draw_crow(crow: Dictionary) -> void:
	var flap := sin(_time * 14.0 + crow.seed) * 14.0
	var dir: float = crow.dir
	var at: Vector2 = crow.at
	var body := Color(0.94, 0.92, 0.86) if crow.dove else Color(0.04, 0.03, 0.05)
	draw_colored_polygon(
		PackedVector2Array(
			[
				at + Vector2(-22 * dir, 0),
				at + Vector2(-6 * dir, -6),
				at + Vector2(18 * dir, -3),
				at + Vector2(28 * dir, 2),
				at + Vector2(16 * dir, 6),
				at + Vector2(-6 * dir, 6),
			]
		),
		body
	)
	draw_colored_polygon(
		PackedVector2Array(
			[
				at + Vector2(-8 * dir, -2),
				at + Vector2(10 * dir, -2),
				at + Vector2(-4 * dir, -26 - flap)
			]
		),
		body
	)
	draw_colored_polygon(
		PackedVector2Array(
			[at + Vector2(28 * dir, 0), at + Vector2(36 * dir, 3), at + Vector2(27 * dir, 5)]
		),
		Color(0.7, 0.55, 0.2)
	)
	draw_circle(at + Vector2(20 * dir, -1), 2.0, Color(1.0, 0.8, 0.3))
