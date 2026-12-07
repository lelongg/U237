extends Node

const AUDIO_STOP_FRAMES := 2

var onboarding := true

var _steps: Array = []
var _frame := 0
var _out_dir := ""
var _scenario_name := ""
var _failures: Array = []
var _events: Array = []
var _active := false
var _wait_started_ms := -1


func _ready() -> void:
	var args := _parse_user_args()
	if not args.has("scenario"):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var path: String = args["scenario"]
	var text := FileAccess.get_file_as_string(path)
	var data = JSON.parse_string(text)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("harness: cannot parse scenario %s" % path)
		get_tree().quit(2)
		return
	_scenario_name = data.get("name", path.get_file().get_basename())
	onboarding = data.get("onboarding", false)
	_steps = data.get("steps", [])
	_steps.sort_custom(func(a, b): return int(a["at"]) < int(b["at"]))
	_out_dir = args.get("out", "user://runs/%s" % _scenario_name)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_active = true
	print("harness: scenario=%s steps=%d out=%s" % [_scenario_name, _steps.size(), _out_dir])


func is_running() -> bool:
	return not _scenario_name.is_empty()


func _parse_user_args() -> Dictionary:
	var result := {}
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--") and arg.contains("="):
			var kv := arg.substr(2).split("=", true, 1)
			result[kv[0]] = kv[1]
	return result


func _process(_delta: float) -> void:
	if not _active:
		return
	while not _steps.is_empty() and int(_steps[0]["at"]) <= _frame:
		if _steps[0]["do"] in ["wait_until", "wait"] and not _wait_over(_steps[0]):
			return
		await _run_step(_steps.pop_front())
		if not _active:
			return
	_frame += 1


func _run_step(step: Dictionary) -> void:
	var kind: String = step["do"]
	match kind:
		"press":
			Input.action_press(step["action"], step.get("strength", 1.0))
		"release":
			Input.action_release(step["action"])
		"call":
			var base: Node = get_tree().get_first_node_in_group(&"level")
			var node := (base if base else get_tree().current_scene).get_node(step["node"])
			node.callv(step["method"], step.get("args", []))
		"touch":
			var touch := InputEventScreenTouch.new()
			touch.index = step.get("index", 0)
			touch.position = Vector2(step["x"], step["y"])
			touch.pressed = step.get("pressed", true)
			Input.parse_input_event(touch)
		"drag":
			var drag := InputEventScreenDrag.new()
			drag.index = step.get("index", 0)
			drag.position = Vector2(step["x"], step["y"])
			drag.relative = Vector2(step.get("dx", 0.0), step.get("dy", 0.0))
			Input.parse_input_event(drag)
		"screenshot":
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var file := "%s/%s.png" % [_out_dir, step["name"]]
			img.save_png(file)
			_events.append({"frame": _frame, "screenshot": file})
		"dump":
			var file := "%s/%s.json" % [_out_dir, step["name"]]
			var f := FileAccess.open(file, FileAccess.WRITE)
			f.store_string(JSON.stringify(collect_state(), "  "))
			_events.append({"frame": _frame, "dump": file})
		"assert", "wait_until":
			_check(step)
		"wait":
			pass
		"quit":
			_finish()
		_:
			push_error("harness: unknown step %s" % kind)


func collect_state() -> Dictionary:
	var state := {
		"frame": _frame,
		"time_s": _frame / float(Engine.physics_ticks_per_second),
		"fps": Engine.get_frames_per_second(),
		"nodes": {},
	}
	for node in get_tree().get_nodes_in_group("dumpable"):
		state["nodes"][node.name] = node.dump_state()
	return state


func _lookup(state: Dictionary, key: String):
	var cur = state["nodes"]
	for part in key.split("."):
		if typeof(cur) == TYPE_ARRAY and part.is_valid_int() and int(part) < cur.size():
			cur = cur[int(part)]
		elif typeof(cur) == TYPE_DICTIONARY and cur.has(part):
			cur = cur[part]
		else:
			return null
	return cur


func _wait_over(step: Dictionary) -> bool:
	if _wait_started_ms < 0:
		_wait_started_ms = Time.get_ticks_msec()
	var limit_ms := float(step.get("timeout_s", step.get("seconds", 60.0))) * 1000.0
	var timed_out: bool = Time.get_ticks_msec() - _wait_started_ms > limit_ms
	if timed_out or (step["do"] == "wait_until" and _holds(step)):
		_wait_started_ms = -1
		return true
	return false


func _holds(step: Dictionary) -> bool:
	var value = _lookup(collect_state(), step["key"])
	var ok := true
	if step.has("equals"):
		ok = value == step["equals"]
	if step.has("lt"):
		ok = ok and value != null and float(value) < float(step["lt"])
	if step.has("gt"):
		ok = ok and value != null and float(value) > float(step["gt"])
	return ok


func _check(step: Dictionary) -> void:
	var state := collect_state()
	var key: String = step["key"]
	var value = _lookup(state, key)
	var ok := true
	if step.has("equals"):
		ok = value == step["equals"]
	if step.has("lt"):
		ok = ok and value != null and float(value) < float(step["lt"])
	if step.has("gt"):
		ok = ok and value != null and float(value) > float(step["gt"])
	var entry := {"frame": _frame, "assert": key, "value": value, "ok": ok, "step": step}
	_events.append(entry)
	if not ok:
		_failures.append(entry)
		printerr("harness: ASSERT FAILED %s = %s (%s)" % [key, value, step])


func _finish() -> void:
	_active = false
	var report := {
		"scenario": _scenario_name,
		"frames": _frame,
		"passed": _failures.is_empty(),
		"failures": _failures,
		"events": _events,
		"final_state": collect_state(),
	}
	var f := FileAccess.open("%s/report.json" % _out_dir, FileAccess.WRITE)
	f.store_string(JSON.stringify(report, "  "))
	f.close()
	print("harness: done frames=%d passed=%s" % [_frame, report["passed"]])
	await _stop_audio()
	get_tree().quit(0 if report["passed"] else 1)


func _stop_audio() -> void:
	for type in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in get_tree().root.find_children("*", type, true, false):
			player.stop()
	for i in AUDIO_STOP_FRAMES:
		await get_tree().process_frame
