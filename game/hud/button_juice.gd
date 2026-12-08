class_name ButtonJuice
extends RefCounted

const PRESSED_SCALE := Vector2(0.88, 0.88)
const POP_FROM := Vector2(0.75, 0.75)
const PRESS_SECONDS := 0.06
const RELEASE_SECONDS := 0.35
const POP_SECONDS := 0.3
const META := &"juice_tween"

static var pops := 0
static var punches := 0


static func attach(button: BaseButton) -> void:
	button.resized.connect(_center_pivot.bind(button))
	_center_pivot(button)
	button.button_down.connect(_press.bind(button))
	button.button_up.connect(_release.bind(button))
	button.visibility_changed.connect(_on_visibility.bind(button))


static func punch(button: BaseButton) -> void:
	if not button.is_visible_in_tree():
		return
	punches += 1
	var tween := _restart(button)
	button.scale = PRESSED_SCALE
	(
		tween
		. tween_property(button, "scale", Vector2.ONE, RELEASE_SECONDS)
		. set_trans(Tween.TRANS_ELASTIC)
		. set_ease(Tween.EASE_OUT)
	)


static func _press(button: BaseButton) -> void:
	punches += 1
	var tween := _restart(button)
	tween.tween_property(button, "scale", PRESSED_SCALE, PRESS_SECONDS)


static func _release(button: BaseButton) -> void:
	var tween := _restart(button)
	(
		tween
		. tween_property(button, "scale", Vector2.ONE, RELEASE_SECONDS)
		. set_trans(Tween.TRANS_ELASTIC)
		. set_ease(Tween.EASE_OUT)
	)


static func _on_visibility(button: BaseButton) -> void:
	if not button.visible:
		_restart(button).kill()
		button.scale = Vector2.ONE
		return
	pops += 1
	var tween := _restart(button)
	button.scale = POP_FROM
	(
		tween
		. tween_property(button, "scale", Vector2.ONE, POP_SECONDS)
		. set_trans(Tween.TRANS_BACK)
		. set_ease(Tween.EASE_OUT)
	)


static func _restart(button: BaseButton) -> Tween:
	var old: Tween = button.get_meta(META) if button.has_meta(META) else null
	if old and old.is_valid():
		old.kill()
	var tween := button.create_tween()
	button.set_meta(META, tween)
	return tween


static func _center_pivot(button: BaseButton) -> void:
	button.pivot_offset = button.size / 2.0
