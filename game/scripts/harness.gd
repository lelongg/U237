extends Node

const AUDIO_STOP_FRAMES := 2
const STUCK_GRACE_FRAMES := 5
const MONKEY_FINGERS := 3
const HUMAN_NODE := "@human"

var onboarding := true
var shader_warmup := true
var bots := -1
var random_seed := false

var _steps: Array = []
var _frame := 0
var _out_dir := ""
var _scenario_name := ""
var _failures: Array = []
var _events: Array = []
var _active := false
var _wait_started_ms := -1
var _check_stuck := true
var _touches := {}
var _held := {}
var _stuck := {}
var _stuck_reported := {}
var _monkey_until := -1
var _monkey_avoid: Array[Rect2] = []
var _monkey_hold := {}
var _rng := RandomNumberGenerator.new()
var _render_lead := -1
var _shot_frames: Array[int] = []
var _pace_usec := 0
var _pace_start_usec := 0
var _signals := {}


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
	shader_warmup = data.get("shader_warmup", false)
	bots = data.get("bots", -1)
	random_seed = data.get("random_seed", false)
	_check_stuck = data.get("check_stuck_input", true)
	_steps = data.get("steps", [])
	for i in _steps.size():
		_steps[i]["_order"] = i
	_steps.sort_custom(_step_before)
	if args.has("sparse-render") and not data.get("render_every_frame", false):
		_render_lead = int(args["sparse-render"])
		for step: Dictionary in _steps:
			if step["do"] == "screenshot":
				_shot_frames.append(int(step["at"]))
	if args.has("pace-fps"):
		_pace_usec = int(1000000.0 / float(args["pace-fps"]))
	_out_dir = args.get("out", "user://runs/%s" % _scenario_name)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_active = true
	print("harness: scenario=%s steps=%d out=%s" % [_scenario_name, _steps.size(), _out_dir])


func is_running() -> bool:
	return not _scenario_name.is_empty()


func fixed_seed() -> bool:
	return is_running() and not random_seed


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
	_pace()
	_update_render_loop()
	_monkey_tick()
	_check_stuck_input()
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
			_held[StringName(step["action"])] = true
		"release":
			Input.action_release(step["action"])
			_held.erase(StringName(step["action"]))
		"call":
			var base: Node = get_tree().get_first_node_in_group(&"level")
			var node := _call_target(base if base else get_tree().current_scene, step["node"])
			node.callv(step["method"], step.get("args", []))
		"touch":
			_touch(
				int(step.get("index", 0)), Vector2(step["x"], step["y"]), step.get("pressed", true)
			)
		"drag":
			var relative := Vector2(step.get("dx", 0.0), step.get("dy", 0.0))
			_drag(int(step.get("index", 0)), Vector2(step["x"], step["y"]), relative)
		"monkey":
			_rng.seed = int(step.get("seed", 1))
			_monkey_until = _frame + int(step["frames"])
			_monkey_avoid.clear()
			for r: Array in step.get("avoid", []):
				_monkey_avoid.append(Rect2(r[0], r[1], r[2], r[3]))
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
		"signal":
			_receive_signal.rpc(step["name"])
		"quit":
			_finish()
		_:
			push_error("harness: unknown step %s" % kind)


func _step_before(a: Dictionary, b: Dictionary) -> bool:
	if int(a["at"]) != int(b["at"]):
		return int(a["at"]) < int(b["at"])
	return int(a["_order"]) < int(b["_order"])


func _call_target(root: Node, path: String) -> Node:
	if not path.ends_with(HUMAN_NODE):
		return root.get_node(path)
	for child in root.get_node(path.trim_suffix("/" + HUMAN_NODE)).get_children():
		if child.has_node(^"PlayerInput"):
			return child
	return null


func _pace() -> void:
	if _pace_usec == 0:
		return
	if _pace_start_usec == 0:
		_pace_start_usec = Time.get_ticks_usec()
	var ahead := _pace_start_usec + _frame * _pace_usec - Time.get_ticks_usec()
	if ahead > 0:
		OS.delay_usec(ahead)


func _update_render_loop() -> void:
	if _render_lead < 0:
		return
	while not _shot_frames.is_empty() and _shot_frames[0] < _frame:
		_shot_frames.pop_front()
	var near := not _shot_frames.is_empty() and _shot_frames[0] - _frame <= _render_lead
	RenderingServer.render_loop_enabled = near or _frame < _render_lead


func _touch(index: int, position: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = position
	touch.pressed = pressed
	Input.parse_input_event(touch)
	if pressed:
		_touches[index] = position
	else:
		_touches.erase(index)


func _drag(index: int, position: Vector2, relative: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = index
	drag.position = position
	drag.relative = relative
	Input.parse_input_event(drag)
	_touches[index] = position


func _monkey_tick() -> void:
	if _monkey_until < 0:
		return
	if _frame >= _monkey_until:
		_monkey_until = -1
		for index: int in _touches.keys():
			_touch(index, _touches[index], false)
		_monkey_hold.clear()
		return
	var index := _rng.randi_range(0, MONKEY_FINGERS - 1)
	if not _touches.has(index):
		if _rng.randf() < 0.08:
			_monkey_press(index)
	elif _monkey_hold.has(index):
		_monkey_hold[index] -= 1
		if _monkey_hold[index] <= 0:
			_monkey_hold.erase(index)
			_touch(index, _touches[index], false)
	elif _rng.randf() < 0.1:
		_touch(index, _touches[index], false)
	else:
		var size := get_viewport().get_visible_rect().size
		var step := Vector2(_rng.randf_range(-25, 25), _rng.randf_range(-25, 25))
		var spot: Vector2 = (_touches[index] + step).clamp(Vector2.ZERO, size)
		_drag(index, spot, spot - _touches[index])


func _monkey_press(index: int) -> void:
	var size := get_viewport().get_visible_rect().size
	var spot := Vector2(_rng.randf_range(0, size.x), _rng.randf_range(0, size.y))
	var buttons := _visible_buttons()
	if not buttons.is_empty() and _rng.randf() < 0.5:
		spot = buttons[_rng.randi_range(0, buttons.size() - 1)].get_global_rect().get_center()
	if _monkey_avoid.any(func(r: Rect2) -> bool: return r.has_point(spot)):
		return
	_touch(index, spot, true)
	if _rng.randf() < 0.4:
		_monkey_hold[index] = _rng.randi_range(30, 600)


func _visible_buttons() -> Array[BaseButton]:
	var result: Array[BaseButton] = []
	for node in get_tree().root.find_children("*", "BaseButton", true, false):
		var button := node as BaseButton
		if button.is_visible_in_tree() and not button.disabled:
			result.append(button)
	return result


func _check_stuck_input() -> void:
	if not _check_stuck or not _touches.is_empty():
		_stuck.clear()
		return
	for action in InputMap.get_actions():
		if String(action).begins_with("ui_") or _held.has(action):
			continue
		if not Input.is_action_pressed(action):
			_stuck.erase(action)
			continue
		_stuck[action] = _stuck.get(action, 0) + 1
		if _stuck[action] == STUCK_GRACE_FRAMES and not _stuck_reported.has(action):
			_stuck_reported[action] = true
			var entry := {
				"frame": _frame, "invariant": "stuck_input", "action": action, "ok": false
			}
			_events.append(entry)
			_failures.append(entry)
			printerr("harness: STUCK INPUT %s pressed with no finger or key down" % action)


func collect_state() -> Dictionary:
	var state := {
		"frame": _frame,
		"time_s": _frame / float(Engine.physics_ticks_per_second),
		"fps": Engine.get_frames_per_second(),
		"nodes": {},
	}
	for node in get_tree().get_nodes_in_group("dumpable"):
		state["nodes"][node.name] = node.dump_state()
		if node.has_node(^"PlayerInput") and not state["nodes"].has(HUMAN_NODE):
			state["nodes"][HUMAN_NODE] = state["nodes"][node.name]
	state["nodes"]["Harness"] = {"signals": _signals}
	return state


@rpc("any_peer", "call_local", "reliable")
func _receive_signal(signal_name: String) -> void:
	if _active:
		_signals[signal_name] = true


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
	RenderingServer.render_loop_enabled = true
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
	get_tree().paused = true
	for type in ["AudioStreamPlayer", "AudioStreamPlayer3D"]:
		for player in get_tree().root.find_children("*", type, true, false):
			player.stop()
	for i in AUDIO_STOP_FRAMES:
		await get_tree().process_frame
