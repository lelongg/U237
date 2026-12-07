class_name StreetMud
extends RefCounted

const COLS := 4
const ROWS := 2
const CELLS := [
	&"mud_a", &"mud_b", &"mud_c", &"puddle_a", &"puddle_b", &"puddle_c", &"wet_a", &"wet_b"
]
const MATERIAL := preload("res://district/ground_decal_material.tres")
const LIFT := 0.03
const UV_INSET := 0.04


static func build(patches: Array) -> MeshInstance3D:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(MATERIAL)
	for patch: Array in patches:
		_quad(
			tool, CELLS.find(StringName(patch[0])), Vector2(patch[1], patch[2]), patch[3], patch[4]
		)
	tool.generate_tangents()
	var instance := MeshInstance3D.new()
	instance.name = "StreetMud"
	instance.mesh = tool.commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return instance


static func _quad(tool: SurfaceTool, cell: int, centre: Vector2, yaw: float, size: float) -> void:
	var origin := Vector2(cell % COLS, cell / COLS) / Vector2(COLS, ROWS)
	var span := Vector2(1.0 / COLS, 1.0 / ROWS)
	var corners := [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]
	var points: Array[Vector3] = []
	var uvs: Array[Vector2] = []
	for corner: Vector2 in corners:
		var p := centre + (corner * size).rotated(yaw)
		points.append(Vector3(p.x, LIFT, p.y))
		uvs.append(origin + (corner * (1.0 - 2.0 * UV_INSET) + Vector2(0.5, 0.5)) * span)
	for i: int in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(Vector3.UP)
		tool.set_uv(uvs[i])
		tool.add_vertex(points[i])
