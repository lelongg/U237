class_name BelfryStairwell
extends RefCounted

const LAYOUT: JSON = preload("res://district/village_layout.json")
const CLIP_GROUP := &"invisible_clip"
const RAIL_BOTTOM := 1.0
const SLAB_CLEARANCE := 0.9


static func contains(pos: Vector3) -> bool:
	var data: Dictionary = LAYOUT.data["belfry"]
	var inner: float = data["inner"]
	return (
		absf(pos.x) < inner and absf(pos.z) < inner and pos.y > -0.5 and pos.y < data["shaft_top"]
	)


static func rail() -> Curve3D:
	var data: Dictionary = LAYOUT.data["belfry"]
	var slab: Array = data["slab"][0]
	var curve := Curve3D.new()
	curve.add_point(Vector3(0, RAIL_BOTTOM, 0))
	curve.add_point(Vector3(0, slab[1] - slab[4] / 2.0 - SLAB_CLEARANCE, 0))
	return curve
