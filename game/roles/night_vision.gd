class_name NightVision
extends CanvasLayer

const SHADER := preload("res://roles/night_vision.gdshader")

var active := false

var _filter := ColorRect.new()


func _ready() -> void:
	name = "NightVision"
	layer = 1
	add_to_group("dumpable")
	_filter.name = "Filter"
	_filter.set_anchors_preset(Control.PRESET_FULL_RECT)
	_filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var material := ShaderMaterial.new()
	material.shader = SHADER
	_filter.material = material
	_filter.visible = false
	add_child(_filter)


func update(viewer: Character, unlocked: bool) -> void:
	active = unlocked and viewer != null and viewer.alive and viewer.form == Character.Form.MONSTER
	_filter.visible = active


func dump_state() -> Dictionary:
	return {"active": active}
