extends ScoreMinigame

const TARGETS := [0.5, 0.7, 0.35, 0.8, 0.6, 0.45, 0.75, 0.4]
const LIVES := 3
const SEED := 5821
const LIQUIDS := [
	{"name": "Remède", "color": Color(0.35, 0.8, 0.4), "flow": 1.0, "accel": 1.0, "drip": 8.0},
	{"name": "Sirop", "color": Color(0.9, 0.6, 0.15), "flow": 0.6, "accel": 0.6, "drip": 2.2},
	{"name": "Eau-de-vie", "color": Color(0.4, 0.65, 1.0), "flow": 1.9, "accel": 3.0, "drip": 25.0},
	{"name": "Élixir", "color": Color(0.9, 0.25, 0.3), "flow": 1.1, "accel": 1.5, "drip": 8.0},
]
const UNLOCK := [0, 3, 6, 9]
const NEWS := [
	"",
	"Le sirop coule lentement et longtemps",
	"L'eau-de-vie file vite",
	"L'élixir coule par à-coups"
]
const PULSE_RATE := 5.0
const PULSE := 0.7

@export var base_flow := 0.45
@export var flow_per_dose := 0.03
@export var accel := 3.0
@export var base_half := 0.08
@export var shrink := 0.92
@export var min_half := 0.025
@export var restart_seconds := 1.0

var _level := 0.0
var _rate := 0.0
var _holding := false
var _poured := false
var _vial := 0
var _half := 0.0
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0
var _verdict := 0.0
var _good := false
var _liquid := 0
var _time := 0.0
var _shown := 0


func _init() -> void:
	instruction = "Doigt posé : ça verse. Lâchez pour finir dans la bande dorée."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_half = base_half
	seed_rolls(SEED)


func target() -> float:
	return TARGETS[_vial % TARGETS.size()]


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_holding = event.pressed and _over <= 0.0 and _verdict <= 0.0 and medal() < 3


func _process(delta: float) -> void:
	if _verdict > 0.0:
		_verdict -= delta
		if _verdict <= 0.0:
			_next_vial()
		queue_redraw()
		return
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	var liquid: Dictionary = LIQUIDS[_liquid]
	_time += delta
	var flow: float = (base_flow + flow_per_dose * _score) * liquid.flow
	if _liquid == 3:
		flow *= 1.0 + PULSE * sin(_time * PULSE_RATE)
	if _holding:
		_poured = true
		_rate = move_toward(_rate, flow, accel * liquid.accel * flow * delta)
	else:
		_rate *= exp(-float(liquid.drip) * delta)
	_level += _rate * delta
	if _level >= 1.0:
		_judge()
	elif _poured and not _holding and _rate < 0.01:
		_judge()
	queue_redraw()


func _judge() -> void:
	_holding = false
	_rate = 0.0
	_good = absf(_level - target()) <= _half
	_verdict = 0.6
	if _good:
		_score += 1
		_half = maxf(min_half, _half * shrink)
		Sfx.play(&"task_hit")
		record(_score)
	else:
		_lives -= 1
		Sfx.play(&"task_miss")


func _next_vial() -> void:
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		report()
		return
	_vial += 1
	_level = 0.0
	_poured = false
	_pick_liquid()


func jump(level: int) -> void:
	_reset()
	_score = level
	_shown = 0
	for k in UNLOCK.size():
		if level > UNLOCK[k]:
			_shown = k
	_pick_liquid()


func _pick_liquid() -> void:
	var unlocked := 0
	for k in UNLOCK.size():
		if _score >= UNLOCK[k]:
			unlocked = k + 1
	_liquid = 0 if _score == 0 else roll_index(unlocked)
	if unlocked - 1 > _shown:
		_shown = unlocked - 1
		_liquid = _shown
		announce(NEWS[_liquid])
	_time = 0.0


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.PLANKS, Color(0.42, 0.36, 0.3)
	)
	var vial := Rect2(size.x * 0.5 - 60, 70, 120, size.y - 100)
	MinigameArt.glow(self, vial.get_center(), 200, Color(0.5, 0.9, 0.5, 0.25))
	draw_rect(vial.grow(6), Color(0.15, 0.12, 0.1))
	draw_rect(vial, Color(0.75, 0.85, 0.8, 0.25))
	var fill := vial.size.y * clampf(_level, 0.0, 1.0)
	draw_rect(
		Rect2(vial.position.x, vial.end.y - fill, vial.size.x, fill),
		Color(LIQUIDS[_liquid].color, 0.85)
	)
	var ty := vial.end.y - target() * vial.size.y
	var band_h := _half * vial.size.y
	draw_rect(
		Rect2(vial.position.x - 14, ty - band_h, vial.size.x + 28, band_h * 2),
		Color(1.0, 0.8, 0.3, 0.35)
	)
	draw_line(
		Vector2(vial.position.x - 14, ty), Vector2(vial.end.x + 14, ty), Color(1.0, 0.85, 0.4), 2.0
	)
	if _rate > 0.01:
		draw_line(
			Vector2(vial.get_center().x, 20),
			Vector2(vial.get_center().x, vial.end.y - fill),
			LIQUIDS[_liquid].color,
			4.0 + _rate * 10.0
		)
	draw_rect(Rect2(vial.get_center().x - 50, 4, 100, 24), Color(0.45, 0.3, 0.2))
	if _verdict > 0.0:
		var text := "Juste !" if _good else "Raté"
		MinigameArt.caption(self, Vector2(vial.end.x + 20, ty + 8), 200, text, 28)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), 200, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 80), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 104), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	MinigameArt.caption(self, Vector2(vial.end.x + 20, 100), 220, LIQUIDS[_liquid].name, 22)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.5), size.x, "Plus de fioles ! On recommence", 26
		)
	draw_news()


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"level": snappedf(_level, 0.001),
		"target": target(),
		"half": snappedf(_half, 0.001),
		"liquid": LIQUIDS[_liquid].name,
	}


func _reset() -> void:
	_vial = 0
	_level = 0.0
	_rate = 0.0
	_poured = false
	_half = base_half
	seed_rolls(SEED)
	_score = 0
	_lives = LIVES
	_liquid = 0
	_shown = 0
	_time = 0.0
	seed_rolls(SEED + _runs * 61)
