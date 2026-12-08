extends ScoreMinigame

const BLOCK_H := 34.0
const VISIBLE_BLOCKS := 5
const SAND := Color(0.62, 0.5, 0.32)

@export var base_width := 220.0
@export var base_speed := 220.0
@export var speed_per_block := 14.0
@export var restart_seconds := 1.0

var _tower: Array[Vector2] = []
var _x := 0.0
var _dir := 1.0
var _width := 0.0
var _score := 0
var _runs := 0
var _over := 0.0
var _falling: Array[Dictionary] = []
var _view := 0.0


func _init() -> void:
	instruction = "Touchez pour lâcher le sac : ce qui dépasse tombe."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _score == 0 and _over <= 0.0:
		_reset()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _over > 0.0 or medal() >= 3:
		return
	var top: Vector2 = _tower[-1]
	var left := maxf(_x - _width / 2, top.x - top.y / 2)
	var right := minf(_x + _width / 2, top.x + top.y / 2)
	var level := _tower.size()
	if right <= left:
		_falling.append({"x": _x, "w": _width, "level": level, "drop": 0.0})
		_runs += 1
		_over = restart_seconds
		Sfx.play(&"task_miss")
		report()
		return
	if _x - _width / 2 < left:
		_falling.append(
			{
				"x": (_x - _width / 2 + left) / 2,
				"w": left - (_x - _width / 2),
				"level": level,
				"drop": 0.0
			}
		)
	if _x + _width / 2 > right:
		_falling.append(
			{
				"x": (right + _x + _width / 2) / 2,
				"w": _x + _width / 2 - right,
				"level": level,
				"drop": 0.0
			}
		)
	_width = right - left
	_tower.append(Vector2((left + right) / 2, _width))
	_score += 1
	Sfx.play(&"task_hit")
	record(_score)
	_x = 0.0 if _score % 2 == 0 else size.x
	_dir = 1.0 if _score % 2 == 0 else -1.0


func _process(delta: float) -> void:
	for piece in _falling:
		piece.drop += delta * 500.0
	_falling = _falling.filter(func(p: Dictionary) -> bool: return p.drop < 600.0)
	_view = lerpf(_view, maxf(0.0, _tower.size() - VISIBLE_BLOCKS), minf(1.0, delta * 6.0))
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_x += _dir * (base_speed + speed_per_block * _score) * delta
	if _x > size.x:
		_x = size.x
		_dir = -1.0
	elif _x < 0.0:
		_x = 0.0
		_dir = 1.0
	queue_redraw()


func _level_y(level: float) -> float:
	return size.y - 20.0 - (level - _view + 1.0) * BLOCK_H


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.3, 0.29, 0.3))
	draw_rect(Rect2(0, _level_y(-1.0) + BLOCK_H, size.x, 40), Color(0.15, 0.11, 0.08))
	for level in _tower.size():
		var block: Vector2 = _tower[level]
		_draw_bag(block.x, block.y, _level_y(level))
	for piece in _falling:
		_draw_bag(piece.x, piece.w, _level_y(piece.level) + piece.drop, 0.7)
	if _over <= 0.0:
		var y := _level_y(_tower.size())
		MinigameArt.glow(self, Vector2(_x, y), 120, Color(MinigameArt.CANDLE, 0.35))
		draw_line(Vector2(_x, 0), Vector2(_x, y), Color(0.85, 0.72, 0.5), 3.0)
		_draw_bag(_x, _width, y)
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), size.x, str(_score), 40)
	MinigameArt.caption(self, Vector2(16, 24), 160, "Record %d" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.4), size.x, "À côté ! On recommence", 26)


func _draw_bag(x: float, w: float, y: float, alpha := 1.0) -> void:
	var rect := Rect2(x - w / 2, y, w, BLOCK_H - 3)
	MinigameArt.tile(self, rect, MinigameArt.CLOTH, Color(SAND, alpha))
	draw_rect(rect, Color(0.12, 0.08, 0.04, alpha), false, 3.0)
	draw_line(
		rect.position + Vector2(0, rect.size.y / 2),
		rect.end - Vector2(0, rect.size.y / 2),
		Color(0.35, 0.25, 0.12, alpha * 0.6),
		2.0
	)


func dump_state() -> Dictionary:
	return {
		"score": _score,
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"x": snappedf(_x, 0.1),
		"width": snappedf(_width, 0.1),
		"height": _tower.size(),
	}


func _reset() -> void:
	_tower.clear()
	_tower.append(Vector2(size.x / 2, base_width))
	_width = base_width
	_x = 0.0
	_dir = 1.0
	_score = 0
	_view = 0.0
