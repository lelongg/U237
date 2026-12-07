class_name TaskMinigame
extends Control

signal stepped
signal finished

var instruction := ""
var step_sound := &"task_hit"


func begin(_steps_left: int, _steps_total: int) -> void:
	pass


func dump_state() -> Dictionary:
	return {}
