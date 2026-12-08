extends TaskMinigame

const SPOTS := 5
const ROGUE := Color(0.62, 0.58, 0.7)
const BEAM := Color(1.0, 0.82, 0.45)

@export var beam_speed := 1.3
@export var beam_half_width := 0.1
@export var hop_seconds := 0.3

var _left := 0
var _time := 0.0
var _spot := 0
var _hop_to := -1
var _hop_time := 0.0
var _spotted := 0
var _flash := 0.0


func _init() -> void:
	instruction = "Touchez pour filer à l'ombre suivante quand la lanterne regarde ailleurs."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed) or _left <= 0 or _hop_to >= 0:
		return
	_hop_to = mini(_spot + 1, SPOTS - 1)
	_hop_time = 0.0


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	if _hop_to >= 0:
		_hop_time += delta
		if _hop_time >= hop_seconds:
			_arrive()
	queue_redraw()


func beam_x() -> float:
	return 0.5 + 0.42 * sin(_time * beam_speed)


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.COBBLES, Color(0.22, 0.22, 0.28))
	MinigameArt.tile(
		self, Rect2(0, 0, size.x, size.y * 0.45), MinigameArt.WALL, Color(0.25, 0.24, 0.3)
	)
	for i in SPOTS:
		var center := _spot_center(i)
		draw_circle(center, 46, Color(0, 0, 0, 0.55))
		MinigameArt.tile(
			self,
			Rect2(center + Vector2(-40, -150), Vector2(80, 110)),
			MinigameArt.PLANKS,
			Color(0.3, 0.24, 0.2)
		)
	var lamp := Vector2(beam_x() * size.x, size.y * 0.62)
	MinigameArt.glow(self, lamp, beam_half_width * size.x * 1.6, Color(BEAM, 0.55))
	MinigameArt.vignette(self, size)
	var at := _spot_center(_spot)
	if _hop_to >= 0:
		at = at.lerp(_spot_center(_hop_to), _hop_time / hop_seconds)
	draw_circle(at + Vector2(0, -20), 16, ROGUE)
	draw_colored_polygon(
		PackedVector2Array([at + Vector2(-20, 10), at + Vector2(0, -10), at + Vector2(20, 10)]),
		ROGUE
	)
	var text := "Repéré ! Retour à l'ombre" if _flash > 0.0 else ""
	MinigameArt.caption(self, Vector2(0, 30), size.x, text, 22)
	MinigameArt.caption(
		self, Vector2(0, size.y - 8), size.x, "Ombres franchies : %d / %d" % [_spot, SPOTS - 1], 18
	)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"spot": _spot,
		"spotted": _spotted,
		"beam_x": snappedf(beam_x(), 0.01),
		"hopping": _hop_to >= 0,
	}


func _spot_center(i: int) -> Vector2:
	return Vector2((0.1 + 0.2 * i) * size.x, size.y * 0.7)


func _arrive() -> void:
	var target := _hop_to
	_hop_to = -1
	if absf(beam_x() - (0.1 + 0.2 * target)) < beam_half_width:
		_spotted += 1
		_flash = 0.6
		Sfx.play(&"task_miss")
		return
	_spot = target
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()
