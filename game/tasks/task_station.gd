class_name TaskStation
extends Node3D

const LABEL_HEIGHT := 2.1

var station_id := ""
var title := ""
var workers_needed := 1

var _label: Label3D


func setup(id: String, station_title: String, needed: int) -> void:
	station_id = id
	title = station_title
	workers_needed = needed
	name = "Station_%s" % id
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = LABEL_HEIGHT
	_label.font_size = 40
	_label.outline_size = 8
	_label.text = station_title + ("\n(à deux)" if needed > 1 else "")
	add_child(_label)


func highlight(on: bool) -> void:
	_label.visible = on
