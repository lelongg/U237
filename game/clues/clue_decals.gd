class_name ClueDecals
extends RefCounted

const GRID := 4
const CELLS := [
	&"blood_pool_a",
	&"blood_pool_b",
	&"blood_pool_c",
	&"blood_splat",
	&"blood_drag",
	&"blood_wall_a",
	&"blood_wall_b",
	&"blood_drops",
	&"paw_front",
	&"paw_hind",
	&"mud_smear_a",
	&"mud_smear_b",
	&"glow_dust_a",
	&"glow_dust_b",
	&"bile_pool",
	&"claw_scratches",
]
const GLOW_CELLS := [&"glow_dust_a", &"glow_dust_b"]
const MATERIAL := preload("res://clues/decal_material.tres")
const GLOW_MATERIAL := preload("res://clues/decal_glow_material.tres")
const DECOR_MASK := 1
const LIFT := 0.015
const RAY_UP := 0.6
const RAY_DOWN := 1.5
const WALL_HEIGHT := 1.15
const WALL_REACH := 1.6
const WALL_RAYS := 12
const DRAG_ATTEMPTS := 4
const FIT_SCALES := [1.0, 0.75, 0.5]
const FIT_SPAN := 0.35
const FIT_DEPTH := 0.3
const FIT_TOLERANCE := 0.06

var _space: PhysicsDirectSpaceState3D
var _origin: Transform3D
var _rng := RandomNumberGenerator.new()
var _tools := {}


static func build(
	kind: String, root: Node3D, space: PhysicsDirectSpaceState3D, heading: float
) -> MeshInstance3D:
	var decals := ClueDecals.new()
	decals._space = space
	decals._origin = root.global_transform
	decals._rng.seed = hash(Vector3i((root.global_position * 100.0).round()))
	decals._stamp_kind(kind, heading)
	var instance := MeshInstance3D.new()
	instance.mesh = decals._commit()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.name = "Decals"
	root.add_child(instance)
	return instance


func _stamp_kind(kind: String, heading: float) -> void:
	match kind:
		ClueBoard.BODY:
			_body()
		ClueBoard.MUD:
			_paws(heading)
		ClueBoard.GLOW:
			_floor(&"glow_dust_a" if _rng.randf() < 0.5 else &"glow_dust_b", Vector2.ZERO, 1.7)
			_floor(&"glow_dust_a", _scatter(0.5, 0.9), 0.9)
		ClueBoard.POISON:
			_floor(&"bile_pool", Vector2.ZERO, 1.3)
			_floor(&"bile_pool", _scatter(0.6, 0.9), 0.55)
		ClueBoard.FORCED:
			_floor(&"claw_scratches", Vector2.ZERO, 1.1)
			_floor(&"mud_smear_a", _scatter(0.4, 0.8), 0.9)
			_floor(&"paw_front", _scatter(0.7, 1.0), 0.55)


func _body() -> void:
	var pool: StringName = [&"blood_pool_a", &"blood_pool_b", &"blood_pool_c"][_rng.randi() % 3]
	_floor(pool, Vector2.ZERO, _rng.randf_range(1.5, 1.9))
	_floor(&"blood_splat", _scatter(0.5, 0.9), _rng.randf_range(1.0, 1.4))
	_floor(&"blood_drops", _scatter(0.8, 1.3), _rng.randf_range(1.0, 1.4))
	var drag := _rng.randf() * TAU
	for attempt in DRAG_ATTEMPTS:
		var angle := drag + TAU * attempt / DRAG_ATTEMPTS
		if _floor(&"blood_drag", Vector2.from_angle(angle) * 1.15, 1.9, -angle, true):
			break
	_wall(&"blood_wall_a" if _rng.randf() < 0.5 else &"blood_wall_b", 1.7)


func _paws(heading: float) -> void:
	var forward := Vector2(-sin(heading), -cos(heading))
	var side := Vector2(-forward.y, forward.x)
	var yaw := heading + _rng.randf_range(-0.12, 0.12)
	for flank: float in [-1.0, 1.0]:
		var front := forward * (0.5 + _rng.randf_range(-0.05, 0.05)) + side * flank * 0.24
		_floor(&"paw_front", front, _rng.randf_range(0.66, 0.74), yaw + flank * 0.15)
		var hind := -forward * (0.45 + _rng.randf_range(-0.05, 0.05)) + side * flank * 0.3
		_floor(&"paw_hind", hind, _rng.randf_range(0.8, 0.9), yaw + flank * 0.08)
	if _rng.randf() < 0.6:
		var smear: StringName = &"mud_smear_a" if _rng.randf() < 0.5 else &"mud_smear_b"
		_floor(smear, -forward * 1.1, _rng.randf_range(0.9, 1.2), yaw - PI / 2.0)


func _scatter(near: float, far: float) -> Vector2:
	return Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(near, far)


func _floor(cell: StringName, offset: Vector2, size: float, yaw := INF, whole := false) -> bool:
	if yaw == INF:
		yaw = _rng.randf() * TAU
	var centre := _origin.origin + Vector3(offset.x, 0.0, offset.y)
	var normal := Vector3.UP
	var hit := _ray(centre + Vector3.UP * RAY_UP, centre + Vector3.DOWN * RAY_DOWN)
	if hit:
		centre = hit["position"]
		normal = hit["normal"]
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var down := right.cross(normal).normalized()
	right = normal.cross(down).normalized()
	var fitted := size * FIT_SCALES[-1]
	for scale: float in FIT_SCALES:
		if _fits(centre, right, down, normal, size * scale):
			fitted = size * scale
			break
	if whole and fitted < size:
		return false
	_quad(cell, centre + normal * LIFT, right, down, normal, fitted)
	return true


func _wall(cell: StringName, size: float) -> void:
	var from := _origin.origin + Vector3.UP * WALL_HEIGHT
	var best := {}
	var start := _rng.randf() * TAU
	for i in WALL_RAYS:
		var angle := start + TAU * i / WALL_RAYS
		var hit := _ray(from, from + Vector3(cos(angle), 0.0, sin(angle)) * WALL_REACH)
		if hit and absf(hit["normal"].y) < 0.3:
			if (
				best.is_empty()
				or from.distance_to(hit["position"]) < from.distance_to(best["position"])
			):
				best = hit
	if best.is_empty():
		return
	var normal: Vector3 = best["normal"]
	var right := Vector3.UP.cross(normal).normalized()
	for scale: float in FIT_SCALES:
		var centre: Vector3 = best["position"] + Vector3.DOWN * size * scale * 0.15
		if _fits(centre, right, Vector3.DOWN, normal, size * scale):
			_quad(cell, centre + normal * LIFT, right, Vector3.DOWN, normal, size * scale)
			return


func _fits(centre: Vector3, right: Vector3, down: Vector3, normal: Vector3, size: float) -> bool:
	if _space == null:
		return true
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var point := centre + (right * corner.x + down * corner.y) * size * FIT_SPAN
		var hit := _ray(point + normal * FIT_DEPTH, point - normal * FIT_DEPTH)
		if hit.is_empty() or absf(normal.dot(hit["position"] - centre)) > FIT_TOLERANCE:
			return false
	return true


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	if _space == null:
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, DECOR_MASK)
	return _space.intersect_ray(query)


func _quad(
	cell: StringName, centre: Vector3, right: Vector3, down: Vector3, normal: Vector3, size: float
) -> void:
	var index := CELLS.find(cell)
	var cell_size := 1.0 / GRID
	var uv0 := Vector2(index % GRID, index / GRID) * cell_size
	var tool := _tool_for(cell)
	var local := _origin.affine_inverse()
	var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var vertices: Array[Vector3] = []
	for c: Vector2 in corners:
		vertices.append(local * (centre + right * (c.x - 0.5) * size + down * (c.y - 0.5) * size))
	var local_normal := (local.basis * normal).normalized()
	for i in [0, 1, 2, 0, 2, 3]:
		tool.set_normal(local_normal)
		tool.set_uv(uv0 + corners[i] * cell_size)
		tool.add_vertex(vertices[i])


func _tool_for(cell: StringName) -> SurfaceTool:
	var glow := cell in GLOW_CELLS
	if not _tools.has(glow):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(GLOW_MATERIAL if glow else MATERIAL)
		_tools[glow] = tool
	return _tools[glow]


func _commit() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for glow: bool in _tools:
		var tool: SurfaceTool = _tools[glow]
		tool.generate_tangents()
		tool.commit(mesh)
	return mesh
