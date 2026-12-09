class_name PowerTimer
extends Control

const SWEEP_STEP_DEGREES := 4.0

@export var inset := 5.0
@export var bar_height := 7.0
@export var fill_alpha := 0.3
@export var bar_back := Color(0.0, 0.0, 0.0, 0.55)

var left := 0.0
var total := 0.0
var active := false

var _received := -1.0


static func attach(button: Button) -> PowerTimer:
	var timer := PowerTimer.new()
	timer.name = "PowerTimer"
	timer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer.set_anchors_preset(Control.PRESET_FULL_RECT)
	button.add_child(timer)
	return timer


static func seconds_text(text: String, seconds: float) -> String:
	if seconds <= 0.0 or text.is_empty():
		return text
	return "%s\n%d s" % [text, ceili(seconds)]


func show_timer(timer: Array) -> void:
	if timer.size() < 2 or float(timer[0]) <= 0.0 or float(timer[1]) <= 0.0:
		_received = -1.0
		if total > 0.0:
			total = 0.0
			queue_redraw()
		return
	var value := float(timer[0])
	active = timer.size() > 2 and bool(timer[2])
	if not is_equal_approx(value, _received):
		_received = value
		left = value
	total = float(timer[1])


func fraction() -> float:
	return clampf(left / total, 0.0, 1.0) if total > 0.0 else 0.0


func _process(delta: float) -> void:
	if total <= 0.0:
		return
	left = maxf(0.0, left - delta)
	queue_redraw()


func _draw() -> void:
	if total <= 0.0 or left <= 0.0:
		return
	var box := Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.0)
	if active:
		_draw_bar(box)
	else:
		_draw_sweep(box)


func _draw_bar(box: Rect2) -> void:
	var back := Rect2(box.position.x, box.end.y - bar_height, box.size.x, bar_height)
	draw_rect(back, bar_back)
	var fill := back
	fill.size.x *= fraction()
	draw_rect(fill, get_theme_color(&"font_hover_color", &"Button"))


func _draw_sweep(box: Rect2) -> void:
	var center := box.get_center()
	var half := box.size / 2.0
	var points := PackedVector2Array([center])
	var sweep := TAU * (1.0 - fraction())
	var steps := maxi(2, ceili(rad_to_deg(sweep) / SWEEP_STEP_DEGREES))
	for i in steps + 1:
		var angle := sweep * float(i) / steps
		var ray := Vector2(sin(angle), -cos(angle))
		var reach := minf(half.x / maxf(absf(ray.x), 0.0001), half.y / maxf(absf(ray.y), 0.0001))
		points.append(center + ray * reach)
	var gold := get_theme_color(&"font_hover_color", &"Button")
	var fill := Color(gold, fill_alpha)
	for i in range(1, points.size() - 1):
		draw_colored_polygon(PackedVector2Array([center, points[i], points[i + 1]]), fill)
