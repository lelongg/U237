extends Node3D

const CRATE := preload("res://assets/crate.glb")
const PILLAR := preload("res://assets/pillar.glb")


func _ready() -> void:
	_box("Floor", Vector3(0, -0.25, 0), Vector3(20, 0.5, 20), Color(0.35, 0.5, 0.3))
	_box("WallNorth", Vector3(0, 1.5, -10), Vector3(20, 3, 0.5), Color(0.7, 0.65, 0.55))
	_box("WallSouth", Vector3(0, 1.5, 10), Vector3(20, 3, 0.5), Color(0.7, 0.65, 0.55))
	_box("WallEast", Vector3(10, 1.5, 0), Vector3(0.5, 3, 20), Color(0.7, 0.65, 0.55))
	_box("WallWest", Vector3(-10, 1.5, 0), Vector3(0.5, 3, 20), Color(0.7, 0.65, 0.55))
	for p in [Vector3(-3, 0, -3), Vector3(-2, 0, -4.2), Vector3(4, 0, -2), Vector3(2.5, 0, 3)]:
		_prop(CRATE, "Crate", p, Vector3(0.5, 0.5, 0.5), 0.5)
	for p in [Vector3(-5, 0, 2), Vector3(5, 0, -6), Vector3(-6, 0, -7)]:
		_prop(PILLAR, "Pillar", p, Vector3(0.35, 1.5, 0.35), 1.5, true)


func _box(box_name: String, pos: Vector3, size: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = pos
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	bm.material = mat
	mesh.mesh = bm
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	shape.shape = bs
	body.add_child(mesh)
	body.add_child(shape)
	add_child(body)


func _prop(
	scene: PackedScene,
	base: String,
	pos: Vector3,
	half: Vector3,
	center_y: float,
	cylinder := false
) -> void:
	var body := StaticBody3D.new()
	body.name = base
	body.position = pos
	body.add_child(scene.instantiate())
	var shape := CollisionShape3D.new()
	if cylinder:
		var cs := CylinderShape3D.new()
		cs.radius = half.x
		cs.height = half.y * 2
		shape.shape = cs
	else:
		var bs := BoxShape3D.new()
		bs.size = half * 2
		shape.shape = bs
	shape.position.y = center_y
	body.add_child(shape)
	add_child(body, true)
