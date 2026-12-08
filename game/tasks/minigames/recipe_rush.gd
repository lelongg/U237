extends TaskMinigame

const JARS := [
	["Sauge", Color(0.45, 0.62, 0.35)],
	["Soufre", Color(0.85, 0.75, 0.25)],
	["Sang de sangsue", Color(0.6, 0.12, 0.12)],
	["Cendre", Color(0.55, 0.55, 0.58)],
]
const RECIPES := [[0, 2, 1], [3, 1, 2], [2, 0, 3, 1], [1, 3, 0, 2]]
const SMOKE := Color(0.4, 0.85, 0.3)

@export var show_seconds := 2.0

var _left := 0
var _round := 0
var _poured: Array[int] = []
var _shown := 0.0
var _smoke := 0.0
var _mistakes := 0
var _brewed := 0


func _init() -> void:
	instruction = "Retenez la recette, puis touchez les bocaux dans le même ordre."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_round = steps_total - steps_left
	_shown = show_seconds


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0 or _shown > 0.0:
		return
	for jar in JARS.size():
		if not _jar_rect(jar).grow(10).has_point(event.position):
			continue
		var recipe: Array = RECIPES[_round % RECIPES.size()]
		if recipe[_poured.size()] != jar:
			_mistakes += 1
			_smoke = 0.9
			_poured.clear()
			_shown = show_seconds
			Sfx.play(&"task_miss")
			return
		_poured.append(jar)
		Sfx.play(&"task_hit")
		if _poured.size() == recipe.size():
			_poured.clear()
			_brewed += 1
			_round += 1
			_shown = show_seconds
			_left -= 1
			stepped.emit()
			if _left == 0:
				finished.emit()
		return


func _process(delta: float) -> void:
	_shown = maxf(0.0, _shown - delta)
	_smoke = maxf(0.0, _smoke - delta)
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.42, 0.38, 0.34))
	var shelf := Rect2(0, size.y * 0.5, size.x, 18)
	MinigameArt.tile(self, shelf, MinigameArt.DARK_PLANKS, Color(0.6, 0.48, 0.36))
	for jar in JARS.size():
		_draw_jar(jar)
	var pot := Vector2(size.x * 0.5, size.y * 0.84)
	var bowl := PackedVector2Array(
		[
			pot + Vector2(-90, -50),
			pot + Vector2(90, -50),
			pot + Vector2(60, 10),
			pot + Vector2(-60, 10)
		]
	)
	MinigameArt.polygon(self, bowl, MinigameArt.IRON, Color(0.5, 0.5, 0.52))
	var brew := Color(0.3, 0.22, 0.14)
	for jar in _poured:
		brew = brew.lerp(JARS[jar][1], 0.5)
	draw_rect(Rect2(pot + Vector2(-84, -50), Vector2(168, 12)), brew)
	MinigameArt.glow(self, pot + Vector2(0, -60), 120, Color(MinigameArt.CANDLE, 0.4))
	if _smoke > 0.0:
		for i in 6:
			var rise := (1.0 - _smoke) * 120 + i * 18
			draw_circle(pot + Vector2(-50 + i * 20, -70 - rise), 26, Color(SMOKE, _smoke * 0.5))
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.4), size.x * 0.6)
	_draw_recipe()
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Fioles prêtes : %d" % _brewed, 18)


func dump_state() -> Dictionary:
	var jars := []
	for jar in JARS.size():
		jars.append(get_global_rect().position + _jar_rect(jar).get_center())
	return {
		"left": _left,
		"brewed": _brewed,
		"mistakes": _mistakes,
		"showing": _shown > 0.0,
		"recipe": RECIPES[_round % RECIPES.size()],
		"jars": jars,
	}


func _draw_recipe() -> void:
	var card := Rect2(size.x * 0.22, size.y * 0.04, size.x * 0.56, size.y * 0.16)
	MinigameArt.tile(self, card, MinigameArt.PLASTER, Color(0.85, 0.78, 0.62))
	draw_rect(card, MinigameArt.INK, false, 2.0)
	var recipe: Array = RECIPES[_round % RECIPES.size()]
	var step := card.size.x / (recipe.size() + 1)
	for i in recipe.size():
		var at := card.position + Vector2(step * (i + 1), card.size.y / 2)
		if _shown > 0.0:
			draw_circle(at, 20, JARS[recipe[i]][1])
			draw_circle(at, 20, MinigameArt.INK, false, 2.0)
		elif i < _poured.size():
			draw_circle(at, 14, JARS[recipe[i]][1])
		else:
			MinigameArt.caption(self, at + Vector2(-20, 12), 40, "?", 26)


func _draw_jar(jar: int) -> void:
	var rect := _jar_rect(jar)
	var color: Color = JARS[jar][1]
	draw_rect(Rect2(rect.position + Vector2(5, 7), rect.size), Color(0, 0, 0, 0.4))
	draw_rect(rect, Color(0.6, 0.68, 0.62, 0.55))
	draw_rect(Rect2(rect.position + Vector2(8, 34), rect.size - Vector2(16, 42)), color)
	var lid := Rect2(rect.position + Vector2(-6, -12), Vector2(rect.size.x + 12, 16))
	MinigameArt.tile(self, lid, MinigameArt.WOOD, Color(0.62, 0.44, 0.26))
	draw_rect(rect, Color(0.85, 0.92, 0.85, 0.6), false, 2.0)
	MinigameArt.caption(
		self, Vector2(rect.position.x - 30, rect.end.y + 26), rect.size.x + 60, JARS[jar][0], 15
	)


func _jar_rect(jar: int) -> Rect2:
	var center := Vector2((0.2 + 0.2 * jar) * size.x, size.y * 0.5 - 56)
	return Rect2(center - Vector2(40, 52), Vector2(80, 104))
