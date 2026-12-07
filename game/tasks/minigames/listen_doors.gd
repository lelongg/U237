extends TaskMinigame

const DOORS := 3
const TALKING := [1, 0, 2, 1, 2]
const WORDS := [
	"« ...le pain a encore augmenté... »",
	"« ...la vieille Berthe tousse depuis hier... »",
	"« ...ferme bien ta porte ce soir... »",
]
const WALL := Color(0.3, 0.27, 0.22)
const DOOR := Color(0.32, 0.2, 0.11)
const WAVE := Color(0.95, 0.85, 0.6)

@export var listen_seconds := 1.2
@export var result_seconds := 1.0

var _round := 0
var _left := 0
var _door := -1
var _held := 0.0
var _result := 0.0
var _result_text := ""
var _misses := 0
var _time := 0.0


func _init() -> void:
	instruction = "Posez le doigt sur une porte et écoutez : trouvez celle où l'on parle."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_round = steps_total - steps_left


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_door = _door_at(event.position) if event.pressed else -1
		_held = 0.0
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var door := _door_at(event.position)
		if door != _door:
			_door = door
			_held = 0.0


func _process(delta: float) -> void:
	_time += delta
	if _result > 0.0:
		_result -= delta
	elif _door >= 0 and _left > 0:
		_held += delta
		if _held >= listen_seconds:
			_listened()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), WALL)
	for row in 8:
		draw_line(
			Vector2(0, row * size.y / 8), Vector2(size.x, row * size.y / 8), WALL.darkened(0.3), 2.0
		)
	for i in DOORS:
		var rect := _door_rect(i)
		draw_rect(rect, DOOR)
		draw_rect(rect, DOOR.darkened(0.4), false, 4.0)
		draw_circle(
			rect.position + Vector2(rect.size.x * 0.8, rect.size.y * 0.55), 6, Color(0.6, 0.55, 0.4)
		)
		if i == _door and _result <= 0.0 and _left > 0:
			var loud := 1.0 if i == _talking() else 0.25
			for k in 3:
				var phase := fmod(_time * 1.5 + k / 3.0, 1.0)
				var ring := WAVE
				ring.a = (1.0 - phase) * 0.7 * loud
				draw_arc(rect.get_center(), 30 + phase * 90 * loud, 0, TAU, 32, ring, 3.0)
			draw_arc(
				rect.get_center(),
				24,
				-PI / 2,
				-PI / 2 + TAU * _held / listen_seconds,
				24,
				WAVE,
				6.0
			)
	if _result > 0.0:
		var font := get_theme_default_font()
		draw_string(
			font,
			Vector2(0, size.y * 0.12),
			_result_text,
			HORIZONTAL_ALIGNMENT_CENTER,
			size.x,
			22,
			WAVE
		)


func dump_state() -> Dictionary:
	var centers := []
	for i in DOORS:
		centers.append(get_global_rect().position + _door_rect(i).get_center())
	return {
		"left": _left, "talking": _talking(), "doors": centers, "misses": _misses, "door": _door
	}


func _talking() -> int:
	return TALKING[_round % TALKING.size()]


func _door_rect(i: int) -> Rect2:
	var width := size.x / (DOORS * 2 + 1)
	return Rect2(Vector2(width * (1 + i * 2), size.y * 0.22), Vector2(width, size.y * 0.72))


func _door_at(at: Vector2) -> int:
	for i in DOORS:
		if _door_rect(i).has_point(at):
			return i
	return -1


func _listened() -> void:
	_held = 0.0
	_result = result_seconds
	if _door != _talking():
		_misses += 1
		_result_text = "... rien."
		return
	_result_text = WORDS[_round % WORDS.size()]
	_left -= 1
	_round += 1
	_door = -1
	stepped.emit()
	if _left == 0:
		finished.emit()
