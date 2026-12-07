extends TaskMinigame

const SPOTS := [
	Vector2(0.18, 0.3),
	Vector2(0.42, 0.65),
	Vector2(0.62, 0.28),
	Vector2(0.82, 0.62),
	Vector2(0.1, 0.78),
]
const COBBLE := Color(0.27, 0.25, 0.23)
const JOINT := Color(0.15, 0.14, 0.13)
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
	rng.seed = 4242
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
	draw_rect(Rect2(Vector2.ZERO, size), JOINT)
	var stone := Vector2(56, 40)
	for row in ceili(size.y / stone.y) + 1:
		var shift := 0.0 if row % 2 == 0 else stone.x / 2
		for col in ceili(size.x / stone.x) + 1:
			var at := Vector2(col * stone.x - shift, row * stone.y)
			var tint := 0.04 * ((row * 7 + col * 3) % 4)
			draw_rect(Rect2(at + Vector2(3, 3), stone - Vector2(6, 6)), COBBLE.lightened(tint))
	for pile in _piles:
		var dirt: float = pile["dirt"]
		if dirt <= 0.0:
			continue
		var center: Vector2 = pile["spot"] * size
		var count := ceili(pile["specks"].size() * dirt)
		for k in count:
			var speck: Array = pile["specks"][k]
			var color := STRAW if speck[2] else DIRT
			draw_circle(center + speck[0], speck[1], color)


func dump_state() -> Dictionary:
	var spots := []
	for pile in _piles:
		if pile["dirt"] > 0.0:
			spots.append(get_global_rect().position + pile["spot"] * size)
	return {"left": spots.size(), "spots": spots}
