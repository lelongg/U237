class_name CharacterSounds
extends Node3D

const TELEPORT_DISTANCE := 2.0

@export var human_stride := 0.8
@export var monster_stride := 1.6
@export var growl_min_seconds := 4.0
@export var growl_max_seconds := 9.0

var steps := 0
var growls := 0

var _travelled := 0.0
var _last_position := Vector3.ZERO
var _last_form := Character.Form.HUMAN
var _growl_left := 0.0
var _rng := RandomNumberGenerator.new()

@onready var character: Character = get_parent()
@onready var feet: AudioStreamPlayer3D = $Feet
@onready var voice: AudioStreamPlayer3D = $Voice


func _ready() -> void:
	_rng.randomize()
	_last_position = character.global_position
	_last_form = character.form
	set_process(DisplayServer.get_name() != "headless")
	_growl_left = _next_growl()


func _process(delta: float) -> void:
	_listen_steps()
	if character.form != _last_form:
		_last_form = character.form
		Sfx.play_on(voice, &"mue")
		if character.form == Character.Form.MONSTER:
			Sfx.play(&"scream")
		_growl_left = _next_growl()
	if character.alive and character.form == Character.Form.MONSTER:
		_growl_left -= delta
		if _growl_left <= 0.0:
			_growl_left = _next_growl()
			Sfx.play_on(voice, &"growl")
			growls += 1


func dump_extra() -> Dictionary:
	return {"steps": steps, "growls": growls}


func _listen_steps() -> void:
	var now := character.global_position
	var moved := Vector2(now.x - _last_position.x, now.z - _last_position.z).length()
	_last_position = now
	if moved > TELEPORT_DISTANCE or not character.alive:
		_travelled = 0.0
		return
	_travelled += moved
	var monster := character.form == Character.Form.MONSTER
	if _travelled < (monster_stride if monster else human_stride):
		return
	_travelled = 0.0
	steps += 1
	Sfx.play_on(feet, &"monster_step" if monster else &"step")


func _next_growl() -> float:
	return _rng.randf_range(growl_min_seconds, growl_max_seconds)
