class_name BelfryStairwell
extends RefCounted

const LAYOUT: JSON = preload("res://district/village_layout.json")
const CLIP_GROUP := &"invisible_clip"
const ENTRANCE := Vector3(0, 0, -3.0)
const DOOR := Vector3(0, 0, -1.5)
const TOP_MARGIN := 0.1
const LANDING_HALF := 0.5

static var _path: Curve3D


static func contains(feet: Vector3) -> bool:
	var data: Dictionary = LAYOUT.data["belfry"]
	var inner: float = data["inner"]
	return (
		absf(feet.x) < inner
		and absf(feet.z) < inner
		and feet.y > -0.5
		and feet.y < data["shaft_top"] - TOP_MARGIN
	)


static func path() -> Curve3D:
	if _path:
		return _path
	var data: Dictionary = LAYOUT.data["belfry"]
	var corners: Array[Vector3] = []
	var first: Array = data["landings"][0]
	corners.append(Vector3(first[0], 0, -first[2]))
	for box: Array in data["landings"]:
		corners.append(Vector3(box[0], box[1] + box[4] / 2.0, box[2]))
	_path = Curve3D.new()
	_path.bake_interval = 0.05
	_path.add_point(ENTRANCE)
	_path.add_point(DOOR)
	for i in corners.size():
		if i > 0:
			var run := corners[i] - corners[i - 1]
			var flat := Vector3(run.x, 0, run.z).normalized() * LANDING_HALF
			_path.add_point(corners[i - 1] + flat)
			_path.add_point(corners[i] - flat)
		_path.add_point(corners[i])
	return _path
