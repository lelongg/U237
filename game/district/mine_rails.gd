class_name MineRails
extends RefCounted

const LAYOUT: JSON = preload("res://district/village_layout.json")
const SETTINGS: MineCartSettings = preload("res://district/minecart_settings.tres")
const MAX_HEIGHT := -2.0
const REACH := 1.5
const REVERSE := -0.7

static var _segments: Array = []
static var _stations: Array[Vector2] = []


static func _load() -> void:
	if not _segments.is_empty():
		return
	var tunnels: Dictionary = LAYOUT.data["tunnels"]
	for line: Array in tunnels["lines"]:
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			_segments.append([a, b])
	for id: String in tunnels["ladders"]:
		var data: Dictionary = tunnels["ladders"][id]
		var edge := Vector2(data["edge"][0], data["edge"][1])
		var dir := Vector2(data["dir"][0], data["dir"][1])
		_stations.append(edge + dir * float(data["depth"]))


static func on_rails(feet: Vector3) -> bool:
	_load()
	if feet.y > MAX_HEIGHT:
		return false
	var p := Vector2(feet.x, feet.z)
	for station in _stations:
		if p.distance_to(station) < SETTINGS.station_clear:
			return false
	for seg: Array in _segments:
		if _closest(seg, p).distance_to(p) < REACH:
			return true
	return false


static func ride_velocity(
	feet: Vector3, wanted: Vector3, current: Vector3, delta: float, speed_scale := 1.0
) -> Vector3:
	_load()
	var p := Vector2(feet.x, feet.z)
	var want := Vector2(wanted.x, wanted.z)
	var travel := Vector2(current.x, current.z)
	travel = travel.normalized() if travel.length() > 1.0 else Vector2.ZERO
	var best := Vector2.ZERO
	var best_seg: Array = []
	var best_dot := -INF
	for seg: Array in _segments:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var q := _closest(seg, p)
		var near_a := p.distance_to(a) < SETTINGS.fork_reach
		var near_b := p.distance_to(b) < SETTINGS.fork_reach
		if q.distance_to(p) >= REACH and not near_a and not near_b:
			continue
		var along := (b - a).normalized()
		for dir: Vector2 in [along, -along]:
			if near_b and not near_a and dir == along and _leaves(p, b, along):
				continue
			if near_a and not near_b and dir == -along and _leaves(p, a, -along):
				continue
			if dir.dot(travel) < REVERSE:
				continue
			var score := dir.dot(want)
			if score > best_dot:
				best_dot = score
				best = dir
				best_seg = seg
	if best_seg.is_empty() or want.length() < SETTINGS.dead_zone:
		return Vector3.ZERO
	var braking := want.normalized().dot(travel) < REVERSE
	if braking or (travel == Vector2.ZERO and best_dot < REVERSE):
		return Vector3.ZERO
	var speed := SETTINGS.speed * speed_scale
	var reach := speed * minf(1.0, want.length()) * delta
	var target := _advance(best_seg, best, _closest(best_seg, p), reach, want)
	var velocity := ((target - p) / delta).limit_length(speed * 1.5)
	return Vector3(velocity.x, 0, velocity.y)


static func _advance(
	seg: Array, dir: Vector2, from: Vector2, reach: float, want: Vector2
) -> Vector2:
	var at := from
	var heading := dir
	var current := seg
	for hop in 4:
		var end: Vector2 = current[1] if heading.dot(current[1] - current[0]) > 0.0 else current[0]
		var left := at.distance_to(end)
		if left >= reach:
			return at + heading * reach
		reach -= left
		at = end
		var next: Array = []
		var next_dir := Vector2.ZERO
		var next_score := -INF
		for other: Array in _segments:
			if other == current:
				continue
			var away := Vector2.ZERO
			if other[0].distance_to(end) < 0.05:
				away = (other[1] - other[0]).normalized()
			elif other[1].distance_to(end) < 0.05:
				away = (other[0] - other[1]).normalized()
			else:
				continue
			if away.dot(heading) < REVERSE:
				continue
			var score := away.dot(want)
			if score > next_score:
				next_score = score
				next = other
				next_dir = away
		if next.is_empty():
			return at
		current = next
		heading = next_dir
	return at


static func _leaves(p: Vector2, end: Vector2, dir: Vector2) -> bool:
	for station in _stations:
		if station.distance_to(end) < 0.05:
			return false
	return (end - p).dot(dir) < SETTINGS.fork_reach * 0.5


static func _closest(seg: Array, p: Vector2) -> Vector2:
	var a: Vector2 = seg[0]
	var b: Vector2 = seg[1]
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return a + ab * t
