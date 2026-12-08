extends ScoreMinigame

const ZONE := 0.26
const GRACE := 1.0

@export var lift := 2.6
@export var fall := 1.8
@export var base_pace := 0.5
@export var pace_per_second := 0.03
@export var restart_seconds := 1.0

var _zone := 0.6
var _zone_v := 0.0
var _phase := 0.0
var _held := 0.0
var _out := 0.0
var _holding := false
var _runs := 0
var _over := 0.0


func _init() -> void:
	instruction = "Doigt posé : la corde monte. Gardez la cloche dans le cadre doré."
	step_sound = &"task_ring"
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_holding = event.pressed


func target() -> float:
	return 0.5 + 0.3 * sin(_phase * 1.7) + 0.12 * sin(_phase * 4.3 + 1.0)


func _process(delta: float) -> void:
	if _over > 0.0:
		_over -= delta
		if _over <= 0.0:
			_reset()
		queue_redraw()
		return
	if size.x <= 0.0 or medal() >= 3:
		queue_redraw()
		return
	_zone_v += (lift if _holding else -fall) * delta
	_zone_v = clampf(_zone_v, -1.2, 1.2)
	_zone += _zone_v * delta
	if _zone < ZONE / 2 or _zone > 1.0 - ZONE / 2:
		_zone = clampf(_zone, ZONE / 2, 1.0 - ZONE / 2)
		_zone_v = 0.0
	_phase += delta * (base_pace + pace_per_second * _held)
	_held += delta
	if absf(target() - _zone) > ZONE / 2:
		_out += delta
		if _out > GRACE:
			_runs += 1
			_over = restart_seconds
			Sfx.play(&"task_miss")
			report()
			return
	else:
		_out = 0.0
	record(floori(_held))
	queue_redraw()


func _draw() -> void:
	MinigameArt.backdrop(self, Rect2(Vector2.ZERO, size), MinigameArt.WALL, Color(0.32, 0.3, 0.32))
	var track := Rect2(size.x * 0.5 - 50, 20, 100, size.y - 40)
	MinigameArt.tile(self, track, MinigameArt.DARK_PLANKS, Color(0.3, 0.22, 0.16))
	var zy := track.end.y - _zone * track.size.y
	var zh := ZONE * track.size.y
	var zone_color := Color(1.0, 0.8, 0.35, 0.45) if _out <= 0.0 else Color(1.0, 0.35, 0.2, 0.5)
	draw_rect(Rect2(track.position.x - 8, zy - zh / 2, track.size.x + 16, zh), zone_color)
	draw_rect(
		Rect2(track.position.x - 8, zy - zh / 2, track.size.x + 16, zh),
		Color(1, 0.9, 0.6),
		false,
		3.0
	)
	var by := track.end.y - target() * track.size.y
	MinigameArt.glow(self, Vector2(track.get_center().x, by), 80, Color(MinigameArt.CANDLE, 0.6))
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(track.get_center().x - 14, by - 18),
				Vector2(track.get_center().x + 14, by - 18),
				Vector2(track.get_center().x + 26, by + 14),
				Vector2(track.get_center().x - 26, by + 14),
			]
		),
		Color(0.75, 0.55, 0.25)
	)
	var rope_x := size.x * 0.75
	draw_line(Vector2(rope_x, 0), Vector2(rope_x, size.y), Color(0.6, 0.48, 0.3), 10.0)
	var grip := Vector2(rope_x, size.y * 0.6)
	draw_circle(grip, 22, Color(0.75, 0.58, 0.45) if _holding else Color(0.75, 0.58, 0.45, 0.45))
	MinigameArt.vignette(self, size)
	MinigameArt.caption(self, Vector2(0, 46), 260, "%.1f s" % _held, 36)
	MinigameArt.caption(self, Vector2(16, 80), 160, "Record %d s" % best, 18)
	draw_medals(Vector2(size.x - 236, 14), 220)
	if _over > 0.0:
		MinigameArt.caption(self, Vector2(0, size.y * 0.5), size.x, "Lâchée ! On recommence", 26)


func dump_state() -> Dictionary:
	return {
		"held": snappedf(_held, 0.1),
		"best": best,
		"medal": medal(),
		"runs": _runs,
		"zone": snappedf(_zone, 0.001),
		"target": snappedf(target(), 0.001),
		"out": snappedf(_out, 0.01),
	}


func _reset() -> void:
	_phase = 0.0
	_zone = target()
	_zone_v = 0.0
	_held = 0.0
	_out = 0.0
