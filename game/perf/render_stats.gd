class_name RenderStats
extends Node

const BYTES_PER_MB := 1048576.0
const HITCH_MS := 250.0
const WORST_KEPT := 8

var _last_usec := 0
var _frame := 0
var _hitches: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("dumpable")


func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_usec > 0:
		var ms := (now - _last_usec) / 1000.0
		if ms >= HITCH_MS:
			_hitches.append({"frame": _frame, "ms": snappedf(ms, 1.0)})
			_hitches.sort_custom(
				func(a: Dictionary, b: Dictionary) -> bool: return a["ms"] > b["ms"]
			)
			_hitches.resize(mini(_hitches.size(), WORST_KEPT))
	_last_usec = now
	_frame += 1


func clear_hitches() -> void:
	_hitches.clear()


func dump_state() -> Dictionary:
	var viewport := get_viewport()
	return {
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"video_mem_mb":
		snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / BYTES_PER_MB, 0.1),
		"texture_mem_mb":
		snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / BYTES_PER_MB, 0.1),
		"lights": _visible_lights(),
		"scale_3d": snappedf(viewport.scaling_3d_scale, 0.01),
		"renderer": RenderingServer.get_current_rendering_method(),
		"hitches": _hitches.duplicate(),
		"worst_ms": _hitches[0]["ms"] if not _hitches.is_empty() else 0.0,
	}


func _visible_lights() -> int:
	var count := 0
	for light: Light3D in get_tree().root.find_children("*", "Light3D", true, false):
		if light.is_visible_in_tree():
			count += 1
	return count
