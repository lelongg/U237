class_name InteriorCandles
extends Node

const REACH := 10.0
const MAX_HOUSES := 2
const PERIOD := 0.1
const FLICKER := 0.07
const FADE_SECONDS := 0.8

var _time := 0.0

var _candles: Array[FireLight] = []
var _rooms: Array[Vector2] = []
var _energy: Array[float] = []
var _fade: Array[float] = []
var _wanted: Array[bool] = []
var _wait := 0.0


func add(candle: FireLight, room_half: Vector2) -> void:
	candle.visible = false
	_candles.append(candle)
	_rooms.append(room_half)
	_energy.append(candle.light_energy)
	_fade.append(0.0)
	_wanted.append(false)


func _process(delta: float) -> void:
	_time += delta
	var wobble := sin(_time * 7.3) * 0.5 + sin(_time * 13.1 + 1.7) * 0.3 + sin(_time * 23.0) * 0.2
	RenderingServer.global_shader_parameter_set(&"interior_flicker", 1.0 + FLICKER * wobble)
	_fade_lights(delta)
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = PERIOD
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	if PhaseLighting.hearth_lit < PhaseLighting.HEARTH_ON:
		_wanted.fill(false)
		return
	var eye := _focus(camera)
	var houses := {}
	for i in _candles.size():
		var body := _candles[i].get_parent() as Node3D
		var local := body.to_local(eye)
		var inside := absf(local.x) < _rooms[i].x and absf(local.z) < _rooms[i].y
		var distance := 0.0 if inside else body.global_position.distance_to(eye)
		if distance <= REACH:
			houses[body] = minf(houses.get(body, INF), distance)
	var ranked := houses.keys()
	ranked.sort_custom(func(a: Node3D, b: Node3D) -> bool: return houses[a] < houses[b])
	ranked = ranked.slice(0, MAX_HOUSES)
	for i in _candles.size():
		_wanted[i] = ranked.has(_candles[i].get_parent())


func _focus(camera: Camera3D) -> Vector3:
	for node in get_tree().get_nodes_in_group(Character.GROUP):
		var input := node.get_node_or_null("PlayerInput")
		if input and input.is_multiplayer_authority() and (node as Character).alive:
			return (node as Node3D).global_position
	return camera.global_position


func _fade_lights(delta: float) -> void:
	var step := delta / FADE_SECONDS
	for i in _candles.size():
		var target := 1.0 if _wanted[i] else 0.0
		if is_equal_approx(_fade[i], target):
			continue
		_fade[i] = move_toward(_fade[i], target, step)
		_candles[i].visible = _fade[i] > 0.0
		_candles[i].set_level(_energy[i] * _fade[i])


func _ready() -> void:
	add_to_group("dumpable")


func dump_state() -> Dictionary:
	var lit := _candles.filter(func(c: FireLight) -> bool: return c.visible)
	var camera := get_viewport().get_camera_3d()
	var nearest: Node3D = null
	if camera:
		var eye := _focus(camera)
		for c in _candles:
			var body := c.get_parent() as Node3D
			if (
				nearest == null
				or body.global_position.distance_to(eye) < nearest.global_position.distance_to(eye)
			):
				nearest = body
	return {
		"nearest_lit":
		(
			nearest != null
			and _candles.all(
				func(c: FireLight) -> bool: return c.get_parent() != nearest or c.visible
			)
		),
		"count": _candles.size(),
		"hearth_lit": snappedf(PhaseLighting.hearth_lit, 0.01),
		"lit_count": lit.size(),
		"wanted": _wanted.count(true),
		"lit":
		lit.map(func(c: FireLight) -> Array: return [c.global_position.x, c.global_position.z]),
	}
