extends TaskMinigame

const DOORS := 3
const TALKING := [1, 0, 2, 1, 2]
const WORDS := [
	"« ...le pain a encore augmenté... »",
	"« ...la vieille Berthe tousse depuis hier... »",
	"« ...ferme bien ta porte ce soir... »",
]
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
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.PLASTER, Color(0.5, 0.44, 0.36))
	var street := Rect2(0, size.y * 0.94, size.x, size.y * 0.06)
	MinigameArt.tile(self, street, MinigameArt.COBBLES, Color(0.45, 0.4, 0.36))
	for i in DOORS:
		var rect := _door_rect(i)
		var frame := rect.grow_individual(10, 10, 10, 0)
		MinigameArt.tile(self, frame, MinigameArt.WALL, Color(0.5, 0.46, 0.42))
		draw_rect(rect.grow(3), MinigameArt.SHADOW)
		MinigameArt.tile(self, rect, MinigameArt.PLANKS, Color(0.62, 0.42, 0.26))
		for y in [0.18, 0.78]:
			var band := Rect2(rect.position.x, rect.position.y + rect.size.y * y, rect.size.x, 10)
			MinigameArt.tile(self, band, MinigameArt.IRON, Color(0.45, 0.42, 0.4))
		draw_circle(
			rect.position + Vector2(rect.size.x * 0.8, rect.size.y * 0.55),
			7,
			Color(0.55, 0.45, 0.3)
		)
		var lit := i == (_round + 1) % DOORS
		var window := Rect2(rect.get_center().x - 12, rect.position.y + rect.size.y * 0.3, 24, 18)
		draw_rect(window, Color(MinigameArt.CANDLE, 0.7) if lit else MinigameArt.SHADOW)
		if lit:
			MinigameArt.glow(self, window.get_center(), 50, Color(MinigameArt.CANDLE, 0.3))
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
	MinigameArt.shade(self, size, Vector2(size.x * 0.5, size.y * 0.1), size.x * 0.55)
	if _result > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.12), size.x, _result_text, 22)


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
