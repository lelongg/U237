class_name ScoreMinigame
extends TaskMinigame

signal scored(value: int)

const MEDAL_COLORS := [
	Color(0.5, 0.45, 0.4), Color(0.8, 0.5, 0.25), Color(0.82, 0.84, 0.88), Color(1.0, 0.8, 0.25)
]

var game_id := ""
var best := 0
var thresholds: Array = [1, 2, 3]

var _reported := 0
var _rng_state := 1
var _news := ""
var _news_time := 0.0
var _seed_offset := 0 if Harness.fixed_seed() else randi()


func setup(id: String, previous_best: int) -> void:
	game_id = id
	thresholds = MinigameCatalog.medals(id)
	best = previous_best
	_reported = previous_best


func medal() -> int:
	return MinigameCatalog.medal_of(game_id, best)


func record(value: int) -> void:
	if value <= best:
		return
	var before := medal()
	best = value
	if medal() > before:
		Sfx.play(&"task_ring")
		report()
		if medal() >= 3:
			finished.emit()


func report() -> void:
	if best > _reported:
		_reported = best
		scored.emit(best)


func draw_medals(at: Vector2, width: float) -> void:
	var top: float = thresholds[2] * 1.15
	var bar := Rect2(at, Vector2(width, 10))
	draw_rect(bar, Color(0, 0, 0, 0.55))
	draw_rect(Rect2(at, Vector2(width * clampf(best / top, 0.0, 1.0), 10)), MEDAL_COLORS[medal()])
	for i in 3:
		var x: float = at.x + width * thresholds[i] / top
		var reached := best >= int(thresholds[i])
		var color: Color = MEDAL_COLORS[i + 1] if reached else MEDAL_COLORS[0]
		draw_circle(Vector2(x, at.y + 5), 11, Color(0, 0, 0, 0.6))
		draw_circle(Vector2(x, at.y + 5), 8, color)
		MinigameArt.caption(self, Vector2(x - 30, at.y + 36), 60, str(thresholds[i]), 14)


func jump(_level: int) -> void:
	pass


func announce(text: String) -> void:
	_news = text
	_news_time = 2.2
	Sfx.play(&"ui_notice")


func draw_news() -> void:
	_news_time = maxf(0.0, _news_time - get_process_delta_time())
	if _news_time <= 0.0:
		return
	var alpha := clampf(_news_time / 0.4, 0.0, 1.0)
	var band := Rect2(0, 0, size.x, 38)
	draw_rect(band, Color(0.05, 0.03, 0.02, 0.85 * alpha))
	draw_rect(Rect2(0, 36, size.x, 2), Color(0.8, 0.62, 0.3, alpha))
	MinigameArt.caption(self, Vector2(0, 27), size.x, _news, 24)


func tap_at(event: InputEvent) -> Vector2:
	if event is InputEventScreenTouch and event.pressed:
		return event.position
	if event is InputEventMouseButton and event.pressed:
		if event.device != InputEvent.DEVICE_ID_EMULATION:
			return event.position
	return Vector2.INF


func seed_rolls(value: int) -> void:
	_rng_state = (value + _seed_offset) & 0x7fffffff


func roll() -> float:
	_rng_state = (_rng_state * 1103515245 + 12345) & 0x7fffffff
	return _rng_state / 2147483648.0


func roll_index(count: int) -> int:
	return mini(floori(roll() * count), count - 1)


func dump_medals() -> Dictionary:
	return {"best": best, "medal": medal(), "reported": _reported}
