extends TaskMinigame

const SPOTS := [
	Vector2(0.18, 0.3),
	Vector2(0.42, 0.65),
	Vector2(0.62, 0.28),
	Vector2(0.82, 0.62),
	Vector2(0.1, 0.78),
]
const DIRT := Color(0.33, 0.24, 0.15)
const STRAW := Color(0.7, 0.58, 0.3)
const SPOT_RADIUS := 62.0

@export var scrub_length := 420.0

var _piles: Array[Dictionary] = []


func _init() -> void:
	instruction = "Frottez du doigt chaque tas de saletés jusqu'à ce que les pavés soient propres."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 if Harness.fixed_seed() else randi()
	for i in range(steps_total - steps_left, steps_total):
		var specks := []
		for k in 26:
			var offset := (
				Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(0, SPOT_RADIUS * 0.8)
			)
			specks.append([offset, rng.randf_range(5, 12), rng.randf() < 0.3])
		_piles.append({"spot": SPOTS[i % SPOTS.size()], "dirt": 1.0, "specks": specks})


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		return
	var rub: float = event.relative.length() / scrub_length
	for pile in _piles.duplicate():
		if pile["dirt"] <= 0.0:
			continue
		var center: Vector2 = pile["spot"] * size
		if center.distance_to(event.position) > SPOT_RADIUS * 1.2:
			continue
		pile["dirt"] = maxf(0.0, pile["dirt"] - rub)
		if pile["dirt"] <= 0.0:
			stepped.emit()
			if _piles.all(func(p: Dictionary) -> bool: return p["dirt"] <= 0.0):
				finished.emit()
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(
		self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.7, 0.66, 0.6), 1.4
	)
	for pile in _piles:
		var dirt: float = pile["dirt"]
		if dirt <= 0.0:
			continue
		var center: Vector2 = pile["spot"] * size
		draw_circle(center, SPOT_RADIUS * 0.8 * dirt, Color(0.15, 0.1, 0.05, 0.35 * dirt))
		var count := ceili(pile["specks"].size() * dirt)
		for k in count:
			var speck: Array = pile["specks"][k]
			var color := STRAW if speck[2] else DIRT
			draw_circle(center + speck[0] + Vector2(2, 3), speck[1], Color(0, 0, 0, 0.35))
			draw_circle(center + speck[0], speck[1], color)
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.35), size.x * 0.6)


func dump_state() -> Dictionary:
	var spots := []
	for pile in _piles:
		if pile["dirt"] > 0.0:
			spots.append(get_global_rect().position + pile["spot"] * size)
	return {"left": spots.size(), "spots": spots}
