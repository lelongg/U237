class_name InteriorCandles
extends Node

const REACH := 10.0
const MAX_LIT := 3
const PERIOD := 0.1
const FLICKER := 0.07

var _time := 0.0

var _candles: Array[FireLight] = []
var _rooms: Array[Vector2] = []
var _wait := 0.0


func add(candle: FireLight, room_half: Vector2) -> void:
	candle.visible = false
	_candles.append(candle)
	_rooms.append(room_half)


func _process(delta: float) -> void:
	_time += delta
	var wobble := sin(_time * 7.3) * 0.5 + sin(_time * 13.1 + 1.7) * 0.3 + sin(_time * 23.0) * 0.2
	RenderingServer.global_shader_parameter_set(&"interior_flicker", 1.0 + FLICKER * wobble)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = PERIOD
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var eye := camera.global_position
	if PhaseLighting.hearth_lit < PhaseLighting.HEARTH_ON:
		for candle in _candles:
			candle.visible = false
		return
	var ranked: Array = []
	for i in _candles.size():
		var candle := _candles[i]
		var distance := candle.global_position.distance_to(eye)
		if distance > REACH:
			continue
		var local := (candle.get_parent() as Node3D).to_local(eye)
		var inside := absf(local.x) < _rooms[i].x and absf(local.z) < _rooms[i].y
		ranked.append([0.0 if inside else distance, candle])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var lit := ranked.slice(0, MAX_LIT).map(func(entry: Array) -> FireLight: return entry[1])
	for candle in _candles:
		candle.visible = lit.has(candle)


func _ready() -> void:
	add_to_group("dumpable")


func dump_state() -> Dictionary:
	var lit := _candles.filter(func(c: FireLight) -> bool: return c.visible)
	return {
		"count": _candles.size(),
		"hearth_lit": snappedf(PhaseLighting.hearth_lit, 0.01),
		"lit_count": lit.size(),
		"lit":
		lit.map(func(c: FireLight) -> Array: return [c.global_position.x, c.global_position.z]),
	}
