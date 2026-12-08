class_name BelfryTop
extends RefCounted

const LAYOUT: JSON = preload("res://district/village_layout.json")
const MARGIN := 0.4


static func contains(pos: Vector3) -> bool:
	var data: Dictionary = LAYOUT.data["belfry"]
	var half: float = data["size"] / 2.0
	return (
		absf(pos.x) < half
		and absf(pos.z) < half
		and pos.y > data["shaft_top"] - MARGIN
		and pos.y < data["stage_top"]
	)


static func footprint(pos: Vector3) -> bool:
	var data: Dictionary = LAYOUT.data["belfry"]
	var half: float = data["size"] / 2.0
	return absf(pos.x) < half and absf(pos.z) < half and pos.y < data["stage_top"]


static func floor_height() -> float:
	return LAYOUT.data["belfry"]["shaft_top"]
