class_name FaceTarget

const META := &"face_target_tween"
const HOLD := 0.7


static func turn(node: Node3D, point: Variant, seconds: float) -> void:
	var previous: Tween = node.get_meta(META) if node.has_meta(META) else null
	if previous:
		previous.kill()
	if not point is Vector3:
		node.rotation.y = 0.0
		return
	var to: Vector3 = point - node.global_position
	if Vector2(to.x, to.z).length_squared() < 0.01:
		return
	var parent_yaw := node.get_parent_node_3d().global_rotation.y
	node.rotation.y = wrapf(atan2(-to.x, -to.z) - parent_yaw, -PI, PI)
	var tween := node.create_tween()
	tween.tween_interval(seconds * HOLD)
	tween.tween_property(node, "rotation:y", 0.0, seconds * (1.0 - HOLD))
	node.set_meta(META, tween)
