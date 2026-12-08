extends SceneTree

const STARTS := [Vector3(0, 0, 6), Vector3(-28.6, 0, 1.3), Vector3(25.1, 0, -19.7)]
const TOLERANCE := 0.5


func _initialize() -> void:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	var region: NavigationRegion3D = main.get_node("NavigationRegion3D").duplicate()
	main.free()
	for child in region.get_children():
		child.free()
	var district := Node3D.new()
	district.set_script(load("res://district/district.gd"))
	region.add_child(district)
	root.add_child(region)
	await process_frame
	var with_props := _unreached(region, district)
	for child in district.get_children():
		if child.name.begins_with("TaskProp_"):
			child.free()
	var without := _unreached(region, district)
	var cut := with_props.filter(func(goal: String) -> bool: return goal not in without)
	for goal: String in cut:
		print("task props cut off %s" % goal)
	print("task props nav check: %d cut" % cut.size())
	quit(1 if cut else 0)


func _unreached(region: NavigationRegion3D, district: Node) -> Array:
	region.bake_navigation_mesh(false)
	var map := region.get_navigation_map()
	NavigationServer3D.map_force_update(map)
	var goals := {}
	for id: String in TaskBoard.STATIONS:
		goals["station " + id] = TaskBoard.STATIONS[id][1]
	for home: Dictionary in district.homes:
		goals["door %s" % home["door"]] = home["door"]
	var unreached := []
	for start: Vector3 in STARTS:
		for name: String in goals:
			var goal: Vector3 = goals[name]
			var path := NavigationServer3D.map_get_path(map, start, goal, true)
			var end: Vector3 = path[path.size() - 1] if path.size() > 0 else start
			var near := NavigationServer3D.map_get_closest_point(map, goal)
			if end.distance_to(near) > TOLERANCE and name not in unreached:
				unreached.append(name)
	return unreached
