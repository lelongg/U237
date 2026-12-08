extends SceneTree


func _initialize() -> void:
	var out_path: String = OS.get_cmdline_user_args()[0]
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
	for child in district.get_children():
		if child.name.begins_with("TaskProp_"):
			child.free()
	region.bake_navigation_mesh(false)
	var mesh := region.navigation_mesh
	var vertices := []
	for v in mesh.get_vertices():
		vertices.append([snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)])
	var polygons := []
	for i in mesh.get_polygon_count():
		polygons.append(Array(mesh.get_polygon(i)))
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"vertices": vertices, "polygons": polygons}))
	quit()
