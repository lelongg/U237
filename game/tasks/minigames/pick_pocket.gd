extends TaskMinigame

const PURSE_HOME := Vector2(0.66, 0.6)
const SACK := Vector2(0.16, 0.72)
const COAT := Color(0.32, 0.22, 0.3)
const SKIN := Color(0.78, 0.62, 0.48)
const PURSE := Color(0.55, 0.38, 0.2)
const GRAB_RADIUS := 60.0

@export var start_delay := 0.5
@export var away_seconds := 1.6
@export var watch_seconds := 1.0
@export var warn_seconds := 0.35

var _left := 0
var _time := 0.0
var _grabbing := false
var _purse := Vector2.ZERO
var _stolen := 0
var _caught := 0
var _flash := 0.0
var _flash_good := true


func _init() -> void:
	instruction = "Quand le bourgeois regarde ailleurs, glissez sa bourse jusqu'à votre sac."
	mouse_filter = Control.MOUSE_FILTER_STOP


func begin(steps_left: int, _steps_total: int) -> void:
	_left = steps_left


func _gui_input(event: InputEvent) -> void:
	if _left <= 0 or size.x <= 0.0:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_grabbing = event.position.distance_to(_purse_pos()) <= GRAB_RADIUS
			if _grabbing:
				_purse = event.position / size
		elif _grabbing:
			_grabbing = false
			if event.position.distance_to(SACK * size) <= 90.0:
				_steal()
			_purse = Vector2.ZERO
	elif event is InputEventMouseMotion and _grabbing:
		_purse = event.position / size


func _process(delta: float) -> void:
	_time += delta
	_flash = maxf(0.0, _flash - delta)
	if _grabbing and watching():
		_grabbing = false
		_purse = Vector2.ZERO
		_caught += 1
		_flash = 0.6
		_flash_good = false
		Sfx.play(&"task_miss")
	queue_redraw()


func watching() -> bool:
	var t := _time - start_delay
	if t < 0.0:
		return true
	return fmod(t, away_seconds + watch_seconds) >= away_seconds


func _draw() -> void:
	MinigameArt.tile(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.42, 0.38, 0.34))
	var street := Rect2(0, size.y * 0.82, size.x, size.y * 0.18)
	MinigameArt.tile(self, street, MinigameArt.COBBLES, Color(0.5, 0.45, 0.4))
	MinigameArt.shade(self, size, Vector2(size.x * 0.6, size.y * 0.2), size.x * 0.55)
	_draw_burgher(Vector2(size.x * 0.7, size.y * 0.82))
	_draw_sack(SACK * size)
	if _left > 0:
		_draw_purse(_purse_pos())
	var text := ""
	if _flash > 0.0:
		text = "Dans le sac !" if _flash_good else "Pris la main dans le sac !"
	elif _left > 0:
		text = "Il regarde !" if watching() else ("Attention…" if _warning() else "Maintenant !")
	MinigameArt.caption(self, Vector2(0, 30), size.x, text, 22)
	MinigameArt.caption(self, Vector2(0, size.y - 8), size.x, "Bourses : %d" % _stolen, 18)


func dump_state() -> Dictionary:
	return {
		"left": _left,
		"stolen": _stolen,
		"caught": _caught,
		"watching": watching(),
		"grabbing": _grabbing,
		"purse": get_global_rect().position + _purse_pos(),
		"sack": get_global_rect().position + SACK * size,
	}


func _warning() -> bool:
	var t := _time - start_delay
	var phase := fmod(t, away_seconds + watch_seconds)
	return t >= 0.0 and phase < away_seconds and phase >= away_seconds - warn_seconds


func _purse_pos() -> Vector2:
	return (_purse if _grabbing else PURSE_HOME) * size


func _steal() -> void:
	_stolen += 1
	_flash = 0.5
	_flash_good = true
	_left -= 1
	stepped.emit()
	if _left == 0:
		finished.emit()


func _draw_burgher(feet: Vector2) -> void:
	var body := PackedVector2Array(
		[
			feet + Vector2(-60, 0),
			feet + Vector2(-48, -190),
			feet + Vector2(48, -190),
			feet + Vector2(60, 0)
		]
	)
	draw_colored_polygon(body, COAT)
	var head := feet + Vector2(0, -225)
	draw_circle(head, 36, SKIN)
	draw_rect(Rect2(head + Vector2(-40, -40), Vector2(80, 14)), MinigameArt.SHADOW)
	draw_rect(Rect2(head + Vector2(-26, -72), Vector2(52, 34)), MinigameArt.SHADOW)
	var look := 1.0 if not watching() else -1.0
	var eye_color := Color(0.95, 0.3, 0.2) if watching() else MinigameArt.SHADOW
	for side in [-1, 1]:
		draw_circle(head + Vector2(side * 12 + look * 10, -4), 4, eye_color)
	if _warning():
		MinigameArt.glow(self, head, 70, Color(1, 0.6, 0.2, 0.35))


func _draw_sack(at: Vector2) -> void:
	draw_circle(at + Vector2(4, 6), 52, Color(0, 0, 0, 0.45))
	MinigameArt.polygon(
		self,
		PackedVector2Array(
			[
				at + Vector2(-50, 40),
				at + Vector2(-40, -30),
				at + Vector2(40, -30),
				at + Vector2(50, 40)
			]
		),
		MinigameArt.CLOTH,
		Color(0.8, 0.7, 0.55)
	)
	draw_line(at + Vector2(-40, -30), at + Vector2(40, -30), MinigameArt.SHADOW, 4.0)


func _draw_purse(at: Vector2) -> void:
	draw_circle(at + Vector2(3, 5), 22, Color(0, 0, 0, 0.45))
	draw_circle(at, 22, PURSE)
	draw_line(at + Vector2(-10, -18), at + Vector2(10, -18), PURSE.darkened(0.4), 4.0)
	draw_circle(at + Vector2(-6, -6), 6, PURSE.lightened(0.25))
