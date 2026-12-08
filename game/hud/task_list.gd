class_name TaskList
extends VBoxContainer

const PENDING_MARK := "○ "
const ARROW_SIZE := 30.0
const HERE_METERS := 3.0

var origin := Vector3.ZERO
var has_origin := false
var text := ""

var _targets: Array[Vector3] = []
var _arrows: Array[CompassArrow] = []
var _distances: Array[Label] = []


func _ready() -> void:
	add_theme_constant_override("separation", 2)
	hide()


func show_rows(panel: String, targets: Array) -> void:
	var points: Array[Vector3] = []
	for t: Array in targets:
		points.append(Vector3(t[0], t[1], t[2]))
	if panel == text and points.size() == _targets.size():
		_targets = points
		return
	text = panel
	_targets = points
	_rebuild()


func directions() -> Array:
	var result := []
	for i in _arrows.size():
		result.append(
			{"angle": snappedf(rad_to_deg(_arrows[i].angle), 1.0), "here": _arrows[i].here}
		)
	return result


func _rebuild() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_arrows.clear()
	_distances.clear()
	visible = not text.is_empty()
	if text.is_empty():
		return
	for line in text.split("\n"):
		if line.begins_with(PENDING_MARK) and _arrows.size() < _targets.size():
			_add_target_row(line.trim_prefix(PENDING_MARK))
		else:
			add_child(_label(line))
	_update_arrows()


func _add_target_row(title: String) -> void:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	var arrow := CompassArrow.new()
	arrow.custom_minimum_size = Vector2(ARROW_SIZE, ARROW_SIZE)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow)
	var name_label := _label(title)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	var distance := _label("")
	distance.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	distance.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(distance)
	add_child(row)
	_arrows.append(arrow)
	_distances.append(distance)


func _label(line: String) -> Label:
	var label := Label.new()
	label.theme_type_variation = &"SmallLabel"
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = line
	return label


func _process(_delta: float) -> void:
	if visible and not _arrows.is_empty():
		_update_arrows()


func _update_arrows() -> void:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var from := origin if has_origin else camera.global_position
	var forward := -camera.global_basis.z
	forward = Vector3(forward.x, 0.0, forward.z).normalized()
	if forward.is_zero_approx():
		forward = Vector3(camera.global_basis.y.x, 0.0, camera.global_basis.y.z).normalized()
	var right := Vector3(-forward.z, 0.0, forward.x)
	for i in _arrows.size():
		var to := _targets[i] - from
		to.y = 0.0
		var meters := to.length()
		_arrows[i].here = meters < HERE_METERS
		_arrows[i].angle = atan2(to.dot(right), to.dot(forward))
		_distances[i].text = "ici" if meters < HERE_METERS else "%d m" % roundi(meters)
