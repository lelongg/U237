extends ScoreMinigame

const CART_HALF := 70.0
const LIVES := 3
const THROWS := [
	[380.0, -520.0], [480.0, -460.0], [300.0, -600.0], [540.0, -380.0], [430.0, -560.0]
]

@export var gravity := 900.0
@export var base_interval := 1.4
@export var interval_per_catch := 0.03
@export var min_interval := 0.55
@export var speed_per_catch := 0.012
@export var restart_seconds := 1.0

var _cart := -1.0
var _parcels: Array[Dictionary] = []
var _spawned := 0
var _next := 0.4
var _score := 0
var _lives := LIVES
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Glissez la charrette sous les colis lancés pour les rattraper."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func floor_y() -> float:
	return size.y - 40.0


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed or event is InputEventMouseMotion:
		_cart = clampf(event.position.x, CART_HALF + 120.0, size.x - CART_HALF)


func _process(delta: float) -> void:
	if _cart < 0.0 and size.x > 0.0:
		_cart = size.x * 0.6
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
		var throw: Array = THROWS[_spawned % THROWS.size()]
		var boost := 1.0 + speed_per_catch * _score
		_parcels.append(
			{
				"at": Vector2(60, size.y * 0.55),
				"v": Vector2(throw[0], throw[1]) * boost,
				"spin": 0.0
			}
		)
		_spawned += 1
		_next = maxf(min_interval, base_interval - interval_per_catch * _score)
	var landed: Array[Dictionary] = []
	for p in _parcels:
		p.v.y += gravity * (1.0 + speed_per_catch * _score) * delta
		p.at += p.v * delta
		p.spin += delta * 6.0
		if p.at.y >= floor_y() - 20.0 or p.at.x > size.x + 30.0:
			landed.append(p)
	for p in landed:
		_parcels.erase(p)
		if absf(p.at.x - _cart) <= CART_HALF and p.at.x <= size.x:
			_score += 1
			Sfx.play(&"task_hit")
			record(_score)
		else:
			_lives -= 1
			Sfx.play(&"task_miss")
	if _lives <= 0:
		_runs += 1
		_over = restart_seconds
		_parcels.clear()
		report()
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.38, 0.35, 0.33))
	MinigameArt.tile(
		self,
		Rect2(0, floor_y(), size.x, size.y - floor_y()),
		MinigameArt.COBBLES,
		Color(0.5, 0.45, 0.4)
	)
	draw_circle(Vector2(50, size.y * 0.55 + 20), 24, Color(0.48, 0.38, 0.32))
	draw_circle(Vector2(50, size.y * 0.55 - 14), 14, Color(0.75, 0.58, 0.45))
	for p in _parcels:
		draw_set_transform(p.at, p.spin)
		draw_rect(Rect2(-16, -12, 32, 24), Color(0.9, 0.7, 0.44))
		draw_rect(Rect2(-16, -12, 32, 24), Color(0.15, 0.09, 0.04), false, 3.0)
		draw_line(Vector2(0, -12), Vector2(0, 12), Color(0.3, 0.2, 0.1), 3.0)
		draw_set_transform(Vector2.ZERO)
	var cart := Rect2(_cart - CART_HALF, floor_y() - 40, CART_HALF * 2, 34)
	MinigameArt.tile(self, cart, MinigameArt.PLANKS, Color(1.0, 0.82, 0.58))
	draw_rect(cart, Color(0.15, 0.09, 0.04), false, 3.0)
	draw_circle(Vector2(cart.position.x + 18, floor_y()), 14, Color(0.25, 0.18, 0.1))
	draw_circle(Vector2(cart.end.x - 18, floor_y()), 14, Color(0.25, 0.18, 0.1))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	for k in LIVES:
		var color := Color(0.9, 0.8, 0.5) if k < _lives else Color(0.3, 0.3, 0.3, 0.7)
		draw_circle(Vector2(30 + k * 26, 44), 9, color)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(
			self, Vector2(0, size.y * 0.45), size.x, "Colis cassés ! On recommence", 26
		)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"lives": _lives,
		"runs": _runs,
		"cart": snappedf(_cart, 0.1),
	}


func _reset() -> void:
	_score = 0
	_lives = LIVES
	_spawned = 0
	_next = 0.4
	_parcels.clear()
