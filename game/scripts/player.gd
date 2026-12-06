extends CharacterBody3D

@export var speed := 4.0
@export var camera_fallbacks: Array[Vector3] = [Vector3(0, 2.5, 5.0), Vector3(0, 4.0, 3.0), Vector3(0, 6.0, 0.8)]
@export var min_camera_distance := 2.5
@export var camera_margin := 0.3

const BODY_SAMPLES := [-0.9, 0.0, 0.8]

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	add_to_group("dumpable")


func _physics_process(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(input.x, 0, input.y)
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity.y -= 9.8 * delta
	move_and_slide()
	_update_camera()


func _update_camera() -> void:
	var head := global_position + Vector3(0, 1.5, 0)
	var best := head
	var best_score := -1.0
	for offset in camera_fallbacks:
		var pos := _arm_position(head, global_position + offset)
		var score := body_visibility(pos) + minf(pos.distance_to(head) / min_camera_distance, 1.0)
		if score > best_score:
			best = pos
			best_score = score
		if score >= 2.0:
			break
	camera.global_position = best
	camera.look_at(global_position + Vector3(0, 1, 0))


func _arm_position(head: Vector3, wanted: Vector3) -> Vector3:
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := SphereShape3D.new()
	probe.radius = camera_margin
	query.shape = probe
	query.transform = Transform3D(Basis(), head)
	query.motion = wanted - head
	query.exclude = [get_rid()]
	var fraction := get_world_3d().direct_space_state.cast_motion(query)
	return head.lerp(wanted, fraction[0])


func body_visibility(from: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var seen := 0
	for h in BODY_SAMPLES:
		var ray := PhysicsRayQueryParameters3D.create(from, global_position + Vector3(0, h, 0), 0xFFFFFFFF, [get_rid()])
		if space.intersect_ray(ray).is_empty():
			seen += 1
	return seen / float(BODY_SAMPLES.size())


func dump_state() -> Dictionary:
	var space := get_world_3d().direct_space_state
	var head := global_position + Vector3(0, 1.5, 0)
	var ray := PhysicsRayQueryParameters3D.create(head, camera.global_position, 0xFFFFFFFF, [get_rid()])
	var hit := space.intersect_ray(ray)
	var point := PhysicsPointQueryParameters3D.new()
	point.position = camera.global_position
	var inside := space.intersect_point(point)
	return {
		"position": _v(global_position),
		"velocity": _v(velocity),
		"on_floor": is_on_floor(),
		"camera": {
			"position": _v(camera.global_position),
			"view_blocked": not hit.is_empty(),
			"blocked_by": str(hit.get("collider").name) if not hit.is_empty() else "",
			"inside_geometry": not inside.is_empty(),
			"body_visible": body_visibility(camera.global_position),
			"distance_to_head": snappedf(camera.global_position.distance_to(head), 0.01),
		},
	}


static func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01), snappedf(v.z, 0.01)]
