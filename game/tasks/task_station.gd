class_name TaskStation
extends Node3D

const POST_SIZE := Vector3(0.5, 1.2, 0.5)
const SOLO_COLOR := Color(0.75, 0.65, 0.35)
const SHARED_COLOR := Color(0.35, 0.6, 0.8)
const LABEL_HEIGHT := 1.9

var station_id := ""
var title := ""
var workers_needed := 1

var _label: Label3D


func setup(id: String, station_title: String, needed: int) -> void:
	station_id = id
	title = station_title
	workers_needed = needed
	name = "Station_%s" % id
	var post := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = POST_SIZE
	var material := StandardMaterial3D.new()
	material.albedo_color = SHARED_COLOR if needed > 1 else SOLO_COLOR
	box.material = material
	post.mesh = box
	post.position.y = POST_SIZE.y / 2
	add_child(post)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.position.y = LABEL_HEIGHT
	_label.font_size = 40
	_label.outline_size = 8
	_label.text = station_title + ("\n(à deux)" if needed > 1 else "")
	add_child(_label)


func highlight(on: bool) -> void:
	_label.modulate = Color(1, 0.9, 0.4) if on else Color(1, 1, 1, 0.6)
