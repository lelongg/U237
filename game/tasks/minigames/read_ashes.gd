extends TaskMinigame

const RUNES := [
	[Vector2(-0.5, 0.6), Vector2(0, -0.6), Vector2(0.5, 0.6)],
	[Vector2(-0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5), Vector2(0.5, -0.5)],
	[Vector2(0, -0.6), Vector2(0, 0.6), Vector2(-0.4, 0.1), Vector2(0.4, 0.1)],
	[Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)],
	[Vector2(-0.6, 0), Vector2(0, -0.6), Vector2(0.6, 0), Vector2(0, 0.6), Vector2(-0.6, 0)],
]
const SEQUENCE := [2, 0, 4, 1, 3]
const ASH := Color(0.3, 0.28, 0.26)
const EMBER := Color(0.95, 0.45, 0.15)
const GLOW := Color(0.62, 0.84, 1.0)
const CHOICES := 3
const CHOICE_SIZE := Vector2(130, 130)

@export var show_seconds := 1.4

var _round := 0
var _left := 0
var _shown := 0.0
var _choices: Array[RuneChoice] = []
var _mistakes := 0
var _time := 0.0


func _init() -> void:
	instruction = "Un signe apparaît dans les cendres : retrouvez-le parmi les trois."


func begin(steps_left: int, steps_total: int) -> void:
	_left = steps_left
	_round = steps_total - steps_left
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	row.anchor_left = 0.0
	row.anchor_right = 1.0
	row.anchor_top = 0.58
	row.anchor_bottom = 0.98
	add_child(row)
	for i in CHOICES:
		var choice := RuneChoice.new()
		choice.custom_minimum_size = CHOICE_SIZE
		choice.pressed.connect(_on_choice.bind(choice))
		row.add_child(choice)
		_choices.append(choice)
	_show_sign()


func _process(delta: float) -> void:
	_time += delta
	if _shown > 0.0:
		_shown -= delta
		if _shown <= 0.0:
			_reveal_choices()
	queue_redraw()


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.CLOTH, Color(0.32, 0.24, 0.2))
	var center := Vector2(size.x / 2, size.y * 0.3)
	MinigameArt.glow(self, center, 220, Color(EMBER, 0.22))
	draw_circle(center + Vector2(6, 10), 124, Color(0, 0, 0, 0.6))
	draw_circle(center, 120, Color(0.3, 0.22, 0.14))
	draw_arc(center, 116, PI * 1.05, PI * 1.6, 16, Color(0.75, 0.55, 0.3, 0.6), 4.0, true)
	draw_circle(center, 104, ASH.darkened(0.25))
	for i in 24:
		var speck := center + Vector2.from_angle(i * 1.7) * ((i * 53) % 96)
		draw_circle(speck, 3 + i % 4, ASH.lightened(0.1 * (i % 3)))
	for i in 14:
		var spot := center + Vector2.from_angle(i * 2.4) * (30 + (i * 37) % 70)
		var pulse := 0.5 + 0.5 * sin(_time * 3.0 + i)
		draw_circle(spot, 4 + 2 * pulse, EMBER * Color(1, 1, 1, 0.4 + 0.4 * pulse))
	if _shown > 0.0 and _left > 0:
		var glow := GLOW
		glow.a = clampf(_shown / show_seconds * 1.5, 0.0, 1.0)
		MinigameArt.glow(self, center, 130, Color(GLOW, glow.a * 0.4))
		RuneChoice.draw_rune(self, RUNES[_target()], center, 70.0, glow, 7.0)
	MinigameArt.shade(self, size, center, size.x * 0.4)


func dump_state() -> Dictionary:
	var answer := -1
	for i in _choices.size():
		if _choices[i].rune == _target():
			answer = i
	var centers := []
	for choice in _choices:
		centers.append(choice.get_global_rect().get_center())
	return {
		"left": _left,
		"showing": _shown > 0.0,
		"answer": answer,
		"choices": centers,
		"mistakes": _mistakes,
	}


func _target() -> int:
	return SEQUENCE[_round % SEQUENCE.size()]


func _show_sign() -> void:
	_shown = show_seconds
	for choice in _choices:
		choice.disabled = true
		choice.rune = -1


func _reveal_choices() -> void:
	var options: Array[int] = [_target()]
	var other := (_target() + 1 + _round) % RUNES.size()
	while options.size() < CHOICES:
		if other not in options:
			options.append(other)
		other = (other + 2) % RUNES.size()
	var shift := _round % CHOICES
	for i in CHOICES:
		_choices[i].rune = options[(i + shift) % CHOICES]
		_choices[i].disabled = false


func _on_choice(choice: RuneChoice) -> void:
	if choice.disabled or _left <= 0:
		return
	if choice.rune != _target():
		_mistakes += 1
		Sfx.play(&"task_miss")
		_round += 1
		_show_sign()
		return
	_left -= 1
	_round += 1
	stepped.emit()
	if _left == 0:
		for c in _choices:
			c.disabled = true
		finished.emit()
		return
	_show_sign()


class RuneChoice:
	extends Button

	var rune := -1:
		set(value):
			rune = value
			queue_redraw()

	func _init() -> void:
		focus_mode = Control.FOCUS_NONE

	func _draw() -> void:
		if rune < 0:
			return
		var color := Color(0.9, 0.85, 0.75) if not disabled else Color(0.5, 0.5, 0.5)
		draw_rune(self, RUNES[rune], size / 2, size.x * 0.32, color, 6.0)

	static func draw_rune(
		canvas: CanvasItem,
		points: Array,
		center: Vector2,
		extent: float,
		color: Color,
		width: float
	) -> void:
		var line := PackedVector2Array()
		for p: Vector2 in points:
			line.append(center + p * extent)
		canvas.draw_polyline(line, color, width, true)
