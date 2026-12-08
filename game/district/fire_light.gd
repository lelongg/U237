class_name FireLight
extends OmniLight3D

@export var flicker := 0.22
@export var speed := 9.0

var level := 1.0
var lit := true

var _noise := FastNoiseLite.new()
var _time := 0.0


func _ready() -> void:
	_noise.frequency = 0.9
	_time = global_position.x * 13.0 + global_position.z * 7.0
	level = light_energy


func set_level(value: float) -> void:
	level = value
	_update()


func _process(delta: float) -> void:
	_time += delta * speed
	_update()


func _update() -> void:
	var wobble := _noise.get_noise_1d(_time) + 0.35 * _noise.get_noise_1d(_time * 3.1 + 50.0)
	light_energy = level * (1.0 + flicker * wobble) if lit else 0.0
